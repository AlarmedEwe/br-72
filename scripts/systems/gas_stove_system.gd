class_name GasStoveSystem
extends Node
## P13 LPG gas cylinder stove, regulator leak hazard, and cooking recipes system.
##
## Requires active matches to ignite, tracks P13 cylinder gas percentage (0..100%),
## supports swapping to a reserve P13 cylinder with a regulator leak risk, and
## implements the 3 canonical recipes: boiling dirty water, brewing hot coffee,
## and cooking a full rice + beans + water meal (3 portions, +50% hunger each).

signal gas_level_changed(gas_percent: float)
signal regulator_leak_changed(is_leaking: bool)
signal recipe_cooked(recipe_id: String)

const RECIPE_BOIL_WATER: String = "boil_water"
const RECIPE_BREW_COFFEE: String = "brew_coffee"
const RECIPE_COOK_FULL_MEAL: String = "cook_full_meal"

const TAG_REPAIRS_GAS_REGULATOR: String = "REPAIRS_GAS_REGULATOR"
const TAG_GAS_CYLINDER: String = "GAS_CYLINDER"

const GAS_COST_BOIL_WATER: float = 12.0
const GAS_COST_BREW_COFFEE: float = 10.0
const GAS_COST_COOK_FULL_MEAL: float = 20.0

const WATER_COST_COFFEE_LITERS: float = 0.5
const WATER_COST_MEAL_LITERS: float = 1.0
const FULL_MEAL_PORTIONS: int = 3

## Continuous stress penalty (+3%/h) referenced by `StressModifiers` while leaking.
const REGULATOR_LEAK_STRESS_PER_HOUR: float = 3.0

const HOT_COFFEE_ITEM_PATH: String = "res://resources/items/item_hot_coffee.tres"
const COOKED_MEAL_ITEM_PATH: String = "res://resources/items/item_cooked_meal.tres"

## Configurable probabilities (exposed for balancing and deterministic tests).
@export_range(0.0, 1.0, 0.05) var leak_chance_on_replace: float = 0.45
@export_range(0.0, 1.0, 0.05) var leak_chance_on_use: float = 0.10
@export var wear_uses_threshold: int = 4

var cylinder_gas_percent: float = 100.0
var has_regulator_leak: bool = false

var _uses_since_repair: int = 0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	var game_mgr: Node = _get_autoload("GameManager")
	if game_mgr != null and game_mgr.has_signal("session_reset"):
		if not game_mgr.is_connected("session_reset", reset_stove):
			game_mgr.connect("session_reset", reset_stove)


## Resets the stove to a full P13 cylinder with no regulator leak.
func reset_stove() -> void:
	cylinder_gas_percent = 100.0
	has_regulator_leak = false
	_uses_since_repair = 0
	gas_level_changed.emit(cylinder_gas_percent)
	regulator_leak_changed.emit(has_regulator_leak)


## Checks whether the stove can be safely ignited.
## Returns `{"ok": bool, "reason_key": String}` with a canonical `DIALOG_*` i18n key on failure.
func can_ignite(has_matches: bool) -> Dictionary:
	if has_regulator_leak:
		return {"ok": false, "reason_key": "DIALOG_STOVE_GAS_LEAK"}
	if cylinder_gas_percent <= 0.0:
		return {"ok": false, "reason_key": "DIALOG_STOVE_NO_GAS"}
	if not has_matches:
		return {"ok": false, "reason_key": "DIALOG_NEED_MATCHES"}
	return {"ok": true, "reason_key": ""}


## Replaces the current P13 gas cylinder with a full reserve cylinder (100%).
## Swapping the cylinder carries a risk of triggering a regulator seal leak.
func replace_gas_cylinder() -> bool:
	cylinder_gas_percent = 100.0
	gas_level_changed.emit(cylinder_gas_percent)
	_play_sfx("gas_cylinder_swap")

	if not has_regulator_leak and _rng.randf() < leak_chance_on_replace:
		trigger_regulator_leak()

	return true


## Repairs an active gas regulator leak. Returns true if a leak was repaired.
func repair_regulator() -> bool:
	if not has_regulator_leak:
		return false
	has_regulator_leak = false
	_uses_since_repair = 0
	_play_sfx("regulator_repair")
	regulator_leak_changed.emit(false)
	return true


## Validates a repair item (`special_tag == "REPAIRS_GAS_REGULATOR"`) and repairs the regulator.
func repair_regulator_with_item(item: ItemData) -> bool:
	if item == null or item.special_tag != TAG_REPAIRS_GAS_REGULATOR:
		return false
	return repair_regulator()


## Forces a regulator leak state (blocks safe ignition and signals `+3%/h` stress).
func trigger_regulator_leak() -> void:
	if has_regulator_leak:
		return
	has_regulator_leak = true
	_play_sfx("gas_leak_hiss")
	regulator_leak_changed.emit(true)


## Recipe 1: Boils `DIRTY_WATER` in `container`, converting it into potable `BOILED_WATER`.
func boil_water(container: ContainerData, has_matches: bool) -> bool:
	if container == null or container.current_liters <= 0.0:
		return false
	if container.liquid_type != ContainerData.LiquidType.DIRTY_WATER:
		return false
	if not _can_run_recipe(has_matches, GAS_COST_BOIL_WATER):
		return false

	container.liquid_type = ContainerData.LiquidType.BOILED_WATER
	_consume_gas(GAS_COST_BOIL_WATER)
	_play_sfx("stove_ignite")
	recipe_cooked.emit(RECIPE_BOIL_WATER)
	_evaluate_wear_leak_risk()
	return true


## Recipe 2: Brews hot coffee (`-25%` stress, `+15%` temperature) using potable water.
## Returns the crafted `ItemData` on success, or `null` if requirements are not met.
func brew_coffee(water_source: ContainerData, has_matches: bool) -> ItemData:
	if water_source == null or not water_source.is_potable():
		return null
	if water_source.current_liters < WATER_COST_COFFEE_LITERS:
		return null
	if not _can_run_recipe(has_matches, GAS_COST_BREW_COFFEE):
		return null

	var drained: float = water_source.drain_liquid(WATER_COST_COFFEE_LITERS)
	if drained < WATER_COST_COFFEE_LITERS - 0.0001:
		return null

	_consume_gas(GAS_COST_BREW_COFFEE)
	_play_sfx("stove_ignite")
	var coffee_item: ItemData = _create_hot_coffee_item()
	recipe_cooked.emit(RECIPE_BREW_COFFEE)
	_evaluate_wear_leak_risk()
	return coffee_item


## Recipe 3: Cooks a full meal (rice + beans + potable water) yielding 3 portions (`+50%` hunger each).
## Returns an array of 3 `ItemData` portions on success, or an empty array on failure.
func cook_full_meal(water_source: ContainerData, has_matches: bool) -> Array[ItemData]:
	var portions: Array[ItemData] = []
	if water_source == null or not water_source.is_potable():
		return portions
	if water_source.current_liters < WATER_COST_MEAL_LITERS:
		return portions
	if not _can_run_recipe(has_matches, GAS_COST_COOK_FULL_MEAL):
		return portions

	var drained: float = water_source.drain_liquid(WATER_COST_MEAL_LITERS)
	if drained < WATER_COST_MEAL_LITERS - 0.0001:
		return portions

	_consume_gas(GAS_COST_COOK_FULL_MEAL)
	_play_sfx("stove_ignite")
	for _i: int in range(FULL_MEAL_PORTIONS):
		portions.append(_create_cooked_meal_portion())

	recipe_cooked.emit(RECIPE_COOK_FULL_MEAL)
	_evaluate_wear_leak_risk()
	return portions


func _can_run_recipe(has_matches: bool, gas_cost: float) -> bool:
	var ignition: Dictionary = can_ignite(has_matches)
	if not bool(ignition.get("ok", false)):
		return false
	return cylinder_gas_percent >= gas_cost


func _consume_gas(amount: float) -> void:
	cylinder_gas_percent = maxf(0.0, cylinder_gas_percent - amount)
	gas_level_changed.emit(cylinder_gas_percent)


func _evaluate_wear_leak_risk() -> void:
	_uses_since_repair += 1
	if has_regulator_leak:
		return
	if _uses_since_repair >= wear_uses_threshold and _rng.randf() < leak_chance_on_use:
		trigger_regulator_leak()


func _create_hot_coffee_item() -> ItemData:
	if ResourceLoader.exists(HOT_COFFEE_ITEM_PATH):
		var loaded: Resource = load(HOT_COFFEE_ITEM_PATH)
		if loaded is ItemData:
			var copy: ItemData = (loaded as ItemData).duplicate()
			copy.stress_relief = 25.0
			copy.temp_restore = 15.0
			return copy

	var item: ItemData = ItemData.new()
	item.id = "item_hot_coffee"
	item.name_key = "ITEM_HOT_COFFEE_NAME"
	item.desc_key = "ITEM_HOT_COFFEE_DESC"
	item.is_heavy = false
	item.is_perishable = false
	item.is_dry_food = false
	item.stress_relief = 25.0
	item.temp_restore = 15.0
	return item


func _create_cooked_meal_portion() -> ItemData:
	if ResourceLoader.exists(COOKED_MEAL_ITEM_PATH):
		var loaded: Resource = load(COOKED_MEAL_ITEM_PATH)
		if loaded is ItemData:
			var copy: ItemData = (loaded as ItemData).duplicate()
			copy.hunger_restore = 50.0
			return copy

	var item: ItemData = ItemData.new()
	item.id = "item_cooked_meal"
	item.name_key = "ITEM_COOKED_MEAL_NAME"
	item.desc_key = "ITEM_COOKED_MEAL_DESC"
	item.is_heavy = false
	item.is_perishable = true
	item.is_dry_food = false
	item.hunger_restore = 50.0
	return item


func _play_sfx(sfx_id: String) -> void:
	var audio_mgr: Node = _get_autoload("AudioManager")
	if audio_mgr != null and audio_mgr.has_method("play_sfx"):
		audio_mgr.call("play_sfx", sfx_id)


func _get_autoload(autoload_name: String) -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/" + autoload_name)
