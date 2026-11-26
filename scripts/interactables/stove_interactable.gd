class_name StoveInteractable
extends Interactable3D
## P13 LPG gas stove interactable in the kitchen.
##
## Integrates with `GasStoveSystem` to:
## - Boil dirty water (`boil_water`) into potable `BOILED_WATER`.
## - Brew hot coffee (`brew_coffee`) using coffee powder + potable water.
## - Cook a full meal (`cook_full_meal`, 3 portions) using rice + beans + potable water.
## - Replace the P13 gas cylinder (`replace_gas_cylinder`).
## - Repair a gas regulator leak (`repair_regulator`).

const ACTION_BOIL_WATER_ID: String = "boil_water"
const ACTION_BREW_COFFEE_ID: String = "brew_coffee"
const ACTION_COOK_MEAL_ID: String = "cook_meal"
const ACTION_REPLACE_GAS_ID: String = "replace_gas"
const ACTION_REPAIR_REGULATOR_ID: String = "repair_regulator"

const ITEM_ID_COFFEE_POWDER: String = "item_coffee_powder"
const ITEM_ID_RICE: String = "item_rice_5kg"
const ITEM_ID_BEANS: String = "item_beans_5kg"

@export var gas_stove_system_path: NodePath
@export var water_system_path: NodePath
@export var vitals_path: NodePath

var _stove_system: GasStoveSystem = null
var _water_system: WaterSystem = null
var _vitals: SurvivalVitals = null


func _ready() -> void:
	if display_name_key.is_empty():
		display_name_key = "UI_STATUS_GAS_LEVEL"
	if room_id.is_empty():
		room_id = "kitchen"
	super._ready()


func bind_systems(stove: GasStoveSystem, water: WaterSystem = null, vitals: SurvivalVitals = null) -> void:
	_stove_system = stove
	if water != null:
		_water_system = water
	if vitals != null:
		_vitals = vitals


func get_context_actions(player: Node3D) -> Array[Dictionary]:
	var stove: GasStoveSystem = _resolve_stove_system()
	var inv: HybridInventory = _resolve_inventory(player)

	var has_matches: bool = inv != null and inv.has_item_with_tag("MATCHES")
	var can_ignite_now: bool = stove != null and bool(stove.can_ignite(has_matches).get("ok", false))
	var held_container: ContainerData = inv.hands_container if inv != null else null

	var has_dirty_water: bool = (
		held_container != null
		and held_container.current_liters > 0.0
		and held_container.liquid_type == ContainerData.LiquidType.DIRTY_WATER
	)
	var has_coffee_water: bool = _has_potable_water(inv, GasStoveSystem.WATER_COST_COFFEE_LITERS)
	var has_meal_water: bool = _has_potable_water(inv, GasStoveSystem.WATER_COST_MEAL_LITERS)
	var has_coffee: bool = _has_item_id(inv, ITEM_ID_COFFEE_POWDER)
	var has_rice_and_beans: bool = _has_item_id(inv, ITEM_ID_RICE) and _has_item_id(inv, ITEM_ID_BEANS)
	var has_gas_cylinder: bool = inv != null and inv.has_item_with_tag("GAS_CYLINDER")
	var has_regulator: bool = inv != null and inv.has_item_with_tag("REPAIRS_GAS_REGULATOR")

	var actions: Array[Dictionary] = [
		{
			"id": ACTION_BOIL_WATER_ID,
			"label_key": "ACTION_BOIL_WATER",
			"enabled": can_ignite_now and has_dirty_water,
		},
		{
			"id": ACTION_BREW_COFFEE_ID,
			"label_key": "ACTION_BREW_COFFEE",
			"enabled": can_ignite_now and has_coffee and has_coffee_water,
		},
		{
			"id": ACTION_COOK_MEAL_ID,
			"label_key": "ACTION_COOK_MEAL",
			"enabled": can_ignite_now and has_rice_and_beans and has_meal_water,
		},
		{
			"id": ACTION_REPLACE_GAS_ID,
			"label_key": "ACTION_REPLACE_GAS",
			"enabled": has_gas_cylinder,
		},
	]

	if stove != null and stove.has_regulator_leak:
		actions.append({
			"id": ACTION_REPAIR_REGULATOR_ID,
			"label_key": "ACTION_REPAIR_REGULATOR",
			"enabled": has_regulator,
		})

	return actions


func execute_action(action_id: String, player: Node3D) -> void:
	var stove: GasStoveSystem = _resolve_stove_system()
	if stove == null:
		return

	var inv: HybridInventory = _resolve_inventory(player)
	var has_matches: bool = inv != null and inv.has_item_with_tag("MATCHES")

	match action_id:
		ACTION_BOIL_WATER_ID:
			_handle_boil_water(stove, inv, has_matches)
		ACTION_BREW_COFFEE_ID:
			_handle_brew_coffee(stove, inv, player, has_matches)
		ACTION_COOK_MEAL_ID:
			_handle_cook_meal(stove, inv, has_matches)
		ACTION_REPLACE_GAS_ID:
			_handle_replace_gas(stove, inv, player)
		ACTION_REPAIR_REGULATOR_ID:
			_handle_repair_regulator(stove, inv, player)


func _handle_boil_water(stove: GasStoveSystem, inv: HybridInventory, has_matches: bool) -> void:
	if not _validate_ignition(stove, has_matches):
		return
	var container: ContainerData = inv.hands_container if inv != null else null
	if container == null or container.current_liters <= 0.0 or container.liquid_type != ContainerData.LiquidType.DIRTY_WATER:
		_show_dialog_key("DIALOG_NEED_WATER")
		return
	if stove.boil_water(container, has_matches):
		if inv != null:
			inv.inventory_changed.emit()
		_show_dialog_key("DIALOG_WATER_BOILED")
	else:
		_show_dialog_key("DIALOG_GAS_EMPTY")


func _handle_brew_coffee(stove: GasStoveSystem, inv: HybridInventory, player: Node3D, has_matches: bool) -> void:
	if not _validate_ignition(stove, has_matches):
		return
	if not _has_item_id(inv, ITEM_ID_COFFEE_POWDER):
		_show_dialog_key("DIALOG_NEED_INGREDIENTS")
		return
	var water_source: ContainerData = _acquire_potable_water_source(inv, GasStoveSystem.WATER_COST_COFFEE_LITERS)
	if water_source == null:
		_show_dialog_key("DIALOG_NEED_WATER")
		return

	var coffee_item: ItemData = stove.brew_coffee(water_source, has_matches)
	if coffee_item == null:
		_show_dialog_key("DIALOG_GAS_EMPTY")
		return

	_consume_item_id(inv, ITEM_ID_COFFEE_POWDER)
	if inv != null and not inv.add_to_pocket(coffee_item):
		var vitals: SurvivalVitals = _resolve_vitals(player)
		if vitals != null:
			vitals.consume_item(coffee_item)
	_show_dialog_key("DIALOG_COFFEE_BREWED")


func _handle_cook_meal(stove: GasStoveSystem, inv: HybridInventory, has_matches: bool) -> void:
	if not _validate_ignition(stove, has_matches):
		return
	if not (_has_item_id(inv, ITEM_ID_RICE) and _has_item_id(inv, ITEM_ID_BEANS)):
		_show_dialog_key("DIALOG_NEED_INGREDIENTS")
		return
	var water_source: ContainerData = _acquire_potable_water_source(inv, GasStoveSystem.WATER_COST_MEAL_LITERS)
	if water_source == null:
		_show_dialog_key("DIALOG_NEED_WATER")
		return

	var portions: Array[ItemData] = stove.cook_full_meal(water_source, has_matches)
	if portions.is_empty():
		_show_dialog_key("DIALOG_GAS_EMPTY")
		return

	_consume_item_id(inv, ITEM_ID_RICE)
	_consume_item_id(inv, ITEM_ID_BEANS)

	var fridge: FridgeSystem = _find_fridge_system()
	for portion in portions:
		if inv != null and inv.add_to_pocket(portion):
			continue
		if fridge != null:
			fridge.add_item(portion)
	_show_dialog_key("DIALOG_MEAL_COOKED")


func _handle_replace_gas(stove: GasStoveSystem, inv: HybridInventory, player: Node3D) -> void:
	if inv == null or not inv.has_item_with_tag("GAS_CYLINDER"):
		_show_dialog_key("DIALOG_NEED_GAS_CYLINDER")
		return
	inv.consume_item_with_tag("GAS_CYLINDER")
	_sync_player_held_visual(player, inv)
	stove.replace_gas_cylinder()
	if stove.has_regulator_leak:
		_show_dialog_key("DIALOG_GAS_LEAK_WARNING")
	else:
		_show_dialog_key("DIALOG_GAS_REPLACED")


func _handle_repair_regulator(stove: GasStoveSystem, inv: HybridInventory, player: Node3D) -> void:
	if not stove.has_regulator_leak:
		return
	if inv == null or not inv.has_item_with_tag("REPAIRS_GAS_REGULATOR"):
		_show_dialog_key("DIALOG_NEED_GAS_REGULATOR")
		return
	var item: ItemData = inv.consume_item_with_tag("REPAIRS_GAS_REGULATOR")
	_sync_player_held_visual(player, inv)
	if stove.repair_regulator_with_item(item):
		_show_dialog_key("DIALOG_GAS_REPAIRED")


func _validate_ignition(stove: GasStoveSystem, has_matches: bool) -> bool:
	var check: Dictionary = stove.can_ignite(has_matches)
	if bool(check.get("ok", false)):
		return true
	var raw_key: String = str(check.get("reason_key", "DIALOG_NEED_MATCHES"))
	var canonical_key: String = raw_key
	if raw_key == "DIALOG_STOVE_GAS_LEAK":
		canonical_key = "DIALOG_GAS_LEAK_WARNING"
	elif raw_key == "DIALOG_STOVE_NO_GAS":
		canonical_key = "DIALOG_GAS_EMPTY"
	_show_dialog_key(canonical_key)
	return false


func _has_potable_water(inv: HybridInventory, liters_needed: float) -> bool:
	if inv != null and inv.hands_container != null:
		if inv.hands_container.is_potable() and inv.hands_container.current_liters >= liters_needed:
			return true
	var water: WaterSystem = _resolve_water_system()
	if water != null and water.clay_filter_clean_liters >= liters_needed:
		return true
	return false


func _acquire_potable_water_source(inv: HybridInventory, liters_needed: float) -> ContainerData:
	if inv != null and inv.hands_container != null:
		if inv.hands_container.is_potable() and inv.hands_container.current_liters >= liters_needed:
			return inv.hands_container
	var water: WaterSystem = _resolve_water_system()
	if water != null and water.clay_filter_clean_liters >= liters_needed:
		var pot := ContainerData.new()
		pot.container_id = "stove_pot"
		pot.capacity_liters = liters_needed
		if water.draw_from_clay_filter(pot, liters_needed) >= liters_needed - 0.001:
			return pot
	return null


func _has_item_id(inv: HybridInventory, item_id: String) -> bool:
	if inv == null:
		return false
	for item in inv.pocket_items:
		if item != null and item.id == item_id:
			return true
	if inv.hands_item != null and inv.hands_item.id == item_id:
		return true
	return false


func _consume_item_id(inv: HybridInventory, item_id: String) -> bool:
	if inv == null:
		return false
	for item in inv.pocket_items:
		if item != null and item.id == item_id:
			return inv.remove_from_pocket(item)
	if inv.hands_item != null and inv.hands_item.id == item_id:
		inv.clear_hands()
		return true
	return false


func _sync_player_held_visual(player: Node3D, inv: HybridInventory) -> void:
	if player != null and inv != null and player.has_method("set_held_visual"):
		var held: Resource = inv.hands_item if inv.hands_item != null else inv.hands_container
		player.call("set_held_visual", held)


func _show_dialog_key(key: String) -> void:
	if UIManager != null:
		UIManager.show_dialog(tr(key))


func _resolve_stove_system() -> GasStoveSystem:
	if is_instance_valid(_stove_system):
		return _stove_system
	if not gas_stove_system_path.is_empty():
		var node: Node = get_node_or_null(gas_stove_system_path)
		if node is GasStoveSystem:
			_stove_system = node as GasStoveSystem
			return _stove_system
	var tree: SceneTree = get_tree()
	if tree != null and tree.root != null:
		_stove_system = _find_node_matching(tree.root, func(n: Node) -> bool: return n is GasStoveSystem) as GasStoveSystem
	return _stove_system


func _resolve_water_system() -> WaterSystem:
	if is_instance_valid(_water_system):
		return _water_system
	if not water_system_path.is_empty():
		var node: Node = get_node_or_null(water_system_path)
		if node is WaterSystem:
			_water_system = node as WaterSystem
			return _water_system
	var tree: SceneTree = get_tree()
	if tree != null and tree.root != null:
		_water_system = _find_node_matching(tree.root, func(n: Node) -> bool: return n is WaterSystem) as WaterSystem
	return _water_system


func _resolve_vitals(player: Node3D) -> SurvivalVitals:
	if is_instance_valid(_vitals):
		return _vitals
	if player != null and "survival_vitals" in player and player.survival_vitals is SurvivalVitals:
		_vitals = player.survival_vitals
		return _vitals
	if not vitals_path.is_empty():
		var node: Node = get_node_or_null(vitals_path)
		if node is SurvivalVitals:
			_vitals = node as SurvivalVitals
			return _vitals
	var tree: SceneTree = get_tree()
	if tree != null and tree.root != null:
		_vitals = _find_node_matching(tree.root, func(n: Node) -> bool: return n is SurvivalVitals) as SurvivalVitals
	return _vitals


func _find_fridge_system() -> FridgeSystem:
	var tree: SceneTree = get_tree()
	if tree != null and tree.root != null:
		return _find_node_matching(tree.root, func(n: Node) -> bool: return n is FridgeSystem) as FridgeSystem
	return null


func _resolve_inventory(player: Node3D) -> HybridInventory:
	if player != null:
		var direct: Node = player.get_node_or_null("HybridInventory")
		if direct is HybridInventory:
			return direct as HybridInventory
		var child_inv: Node = _find_node_matching(player, func(n: Node) -> bool: return n is HybridInventory)
		if child_inv is HybridInventory:
			return child_inv as HybridInventory
	var tree: SceneTree = get_tree()
	if tree != null and tree.root != null:
		return _find_node_matching(tree.root, func(n: Node) -> bool: return n is HybridInventory) as HybridInventory
	return null


func _find_node_matching(root: Node, predicate: Callable) -> Node:
	if predicate.call(root):
		return root
	for child in root.get_children():
		var found: Node = _find_node_matching(child, predicate)
		if found != null:
			return found
	return null
