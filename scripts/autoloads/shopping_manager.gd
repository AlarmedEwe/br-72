extends Node
## Day 0 economy, store catalog, expedition time/cost calculation, and car trunk management.
##
## Registered as Autoload singleton `ShoppingManager`.
## Manages the R$ 650.00 budget, automatic loading of the 5 Day 0 `StoreData` resources,
## expedition validation/execution, and physical trunk loading/unloading.

signal balance_changed(new_balance_brl: float)
signal cargo_updated(cargo: CarCargo)
signal expedition_started(store_id: String, total_minutes: int)
signal expedition_completed(store_id: String, items_bought: Array[ItemData], total_cost_brl: float, total_minutes: int)
signal purchase_rejected(reason_key: String)

const INITIAL_BALANCE_BRL: float = 650.0
const STARTING_BALANCE_BRL: float = INITIAL_BALANCE_BRL
const STORES_DIR_PATH: String = "res://resources/stores"
const BALANCE_EPSILON: float = 0.0001
const FALLBACK_STORE_PATHS: Array[String] = [
	"res://resources/stores/store_mercadinho.tres",
	"res://resources/stores/store_atacadao.tres",
	"res://resources/stores/store_disk_gas.tres",
	"res://resources/stores/store_drogaria.tres",
	"res://resources/stores/store_casa_do_campo.tres",
]

var balance_brl: float = INITIAL_BALANCE_BRL
var car_cargo: CarCargo = CarCargo.new()
var stores: Array[StoreData] = []

var _known_item_weights: Dictionary = {}


func _ready() -> void:
	load_stores()
	if GameManager != null and not GameManager.session_reset.is_connected(reset_economy):
		GameManager.session_reset.connect(reset_economy)


## Resets bank balance to R$ 650.00 and clears the car trunk.
func reset_economy() -> void:
	balance_brl = INITIAL_BALANCE_BRL
	car_cargo.clear()
	balance_changed.emit(balance_brl)
	cargo_updated.emit(car_cargo)


## Loads all Day 0 `StoreData` resources from `res://resources/stores/`.
func load_stores() -> void:
	stores.clear()
	var store_paths: Array[String] = _collect_store_resource_paths()
	if store_paths.is_empty():
		store_paths = FALLBACK_STORE_PATHS.duplicate()

	for path: String in store_paths:
		if not ResourceLoader.exists(path):
			continue
		var loaded: Resource = ResourceLoader.load(path)
		if loaded is StoreData:
			var store_data: StoreData = loaded as StoreData
			stores.append(store_data)
			_register_catalog_weights(store_data)


## Returns the `StoreData` matching `store_id`, or `null` if not found.
func get_store_by_id(store_id: String) -> StoreData:
	for store: StoreData in stores:
		if store != null and store.store_id == store_id:
			return store
	return null


## Returns true if `store` is open at the current `TimeManager` clock time during Day 0.
func is_store_open_now(store: StoreData) -> bool:
	if store == null or TimeManager == null:
		return false
	if not TimeManager.is_d0:
		return false
	return store.is_open_at(
		TimeManager.get_current_hour_of_day(),
		TimeManager.get_current_minute_of_hour()
	)


## Calculates total expedition minutes: `store.travel_time_minutes + sum(item.search_and_queue_time_minutes)`.
func calculate_expedition_minutes(store: StoreData, cart_items: Array[StoreItem]) -> int:
	if store == null:
		return 0
	var total: int = store.travel_time_minutes
	for entry: StoreItem in cart_items:
		if entry != null and entry.item_data != null:
			total += entry.search_and_queue_time_minutes
	return total


## Calculates total cart cost in BRL.
func calculate_cart_cost(cart_items: Array[StoreItem]) -> float:
	var total: float = 0.0
	for entry: StoreItem in cart_items:
		if entry != null and entry.item_data != null:
			total += entry.price_brl
	return snappedf(total, 0.01)


## Calculates total cart weight in kilograms.
func calculate_cart_weight(cart_items: Array[StoreItem]) -> float:
	var total: float = 0.0
	for entry: StoreItem in cart_items:
		if entry != null and entry.item_data != null:
			total += entry.weight_kg
	return snappedf(total, 0.001)


## Validates whether an expedition can be confirmed.
## Returns `{"ok": bool, "reason_key": String}`.
func can_confirm_expedition(store: StoreData, cart_items: Array[StoreItem]) -> Dictionary:
	if TimeManager != null and not TimeManager.is_d0:
		return {"ok": false, "reason_key": "DIALOG_CAR_ROADS_BLOCKED"}

	if store == null or not is_store_open_now(store):
		return {"ok": false, "reason_key": "DIALOG_STORE_CLOSED"}

	var valid_count: int = 0
	for entry: StoreItem in cart_items:
		if entry != null and entry.item_data != null:
			valid_count += 1
	if valid_count == 0:
		return {"ok": false, "reason_key": "DIALOG_CART_EMPTY"}

	var total_cost: float = calculate_cart_cost(cart_items)
	if total_cost > balance_brl + BALANCE_EPSILON:
		return {"ok": false, "reason_key": "DIALOG_NOT_ENOUGH_MONEY"}

	var total_weight: float = calculate_cart_weight(cart_items)
	if not car_cargo.can_add(total_weight):
		return {"ok": false, "reason_key": "DIALOG_TRUNK_FULL"}

	return {"ok": true, "reason_key": ""}


## Computes full expedition preview metrics (validation, duration, cost, weight, and remaining capacity).
func estimate_expedition(store: StoreData, cart_items: Array[StoreItem]) -> Dictionary:
	var validation: Dictionary = can_confirm_expedition(store, cart_items)
	var total_minutes: int = calculate_expedition_minutes(store, cart_items)
	var total_cost: float = calculate_cart_cost(cart_items)
	var total_weight: float = calculate_cart_weight(cart_items)
	return {
		"ok": validation["ok"],
		"reason_key": validation["reason_key"],
		"total_minutes": total_minutes,
		"total_cost_brl": total_cost,
		"total_weight_kg": total_weight,
		"remaining_balance_brl": snappedf(balance_brl - total_cost, 0.01),
		"remaining_capacity_kg": snappedf(car_cargo.get_remaining_capacity_kg() - total_weight, 0.001),
	}


## Executes the expedition: debits balance, adds items to `car_cargo`, and advances virtual time.
func confirm_expedition(store: StoreData, cart_items: Array[StoreItem]) -> bool:
	var validation: Dictionary = can_confirm_expedition(store, cart_items)
	if not validation["ok"]:
		purchase_rejected.emit(validation["reason_key"])
		return false

	var total_minutes: int = calculate_expedition_minutes(store, cart_items)
	var total_cost: float = calculate_cart_cost(cart_items)
	var items_bought: Array[ItemData] = []

	expedition_started.emit(store.store_id, total_minutes)

	balance_brl = maxf(0.0, snappedf(balance_brl - total_cost, 0.01))
	for entry: StoreItem in cart_items:
		if entry == null or entry.item_data == null:
			continue
		if car_cargo.add_item(entry.item_data, entry.weight_kg):
			items_bought.append(entry.item_data)
			if not entry.item_data.id.is_empty():
				_known_item_weights[entry.item_data.id] = entry.weight_kg

	balance_changed.emit(balance_brl)
	cargo_updated.emit(car_cargo)

	if TimeManager != null:
		TimeManager.advance_minutes_instant(total_minutes)

	expedition_completed.emit(store.store_id, items_bought, total_cost, total_minutes)
	return true


## Removes one `ItemData` from the physical car trunk when the player unloads it.
func take_item_from_trunk(item: ItemData) -> bool:
	if item == null:
		return false
	var recorded_weight: float = car_cargo.get_item_weight(item)
	if recorded_weight >= 0.0 and not item.id.is_empty():
		_known_item_weights[item.id] = recorded_weight
	var removed: bool = car_cargo.remove_item(item)
	if removed:
		cargo_updated.emit(car_cargo)
	return removed


## Returns one `ItemData` back into the physical car trunk if capacity allows.
## When `weight_kg < 0.0`, resolves the item's known catalog/recorded weight automatically.
func put_item_in_trunk(item: ItemData, weight_kg: float = -1.0) -> bool:
	if item == null:
		return false
	var resolved_weight: float = weight_kg if weight_kg >= 0.0 else get_known_item_weight_kg(item)
	if not car_cargo.add_item(item, resolved_weight):
		return false
	if not item.id.is_empty():
		_known_item_weights[item.id] = resolved_weight
	cargo_updated.emit(car_cargo)
	return true


## Returns the known weight (kg) for `item` based on store catalogs or previous trunk records.
func get_known_item_weight_kg(item: ItemData) -> float:
	if item == null:
		return 0.0
	if not item.id.is_empty() and _known_item_weights.has(item.id):
		return float(_known_item_weights[item.id])
	for store: StoreData in stores:
		if store == null:
			continue
		for entry: StoreItem in store.catalog:
			if entry != null and entry.item_data != null:
				if entry.item_data == item or (not item.id.is_empty() and entry.item_data.id == item.id):
					return entry.weight_kg
	return 0.0


func _collect_store_resource_paths() -> Array[String]:
	var paths: Array[String] = []
	var seen: Dictionary = {}
	var dir: DirAccess = DirAccess.open(STORES_DIR_PATH)
	if dir == null:
		return paths

	dir.list_dir_begin()
	var file_name: String = dir.get_next()
	while not file_name.is_empty():
		if not dir.current_is_dir() and not file_name.begins_with("."):
			var clean_name: String = file_name.trim_suffix(".remap")
			if clean_name.ends_with(".tres"):
				var full_path: String = "%s/%s" % [STORES_DIR_PATH, clean_name]
				if not seen.has(full_path):
					seen[full_path] = true
					paths.append(full_path)
		file_name = dir.get_next()
	dir.list_dir_end()
	paths.sort()
	return paths


func _register_catalog_weights(store_data: StoreData) -> void:
	if store_data == null:
		return
	for entry: StoreItem in store_data.catalog:
		if entry != null and entry.item_data != null and not entry.item_data.id.is_empty():
			if not _known_item_weights.has(entry.item_data.id):
				_known_item_weights[entry.item_data.id] = entry.weight_kg
