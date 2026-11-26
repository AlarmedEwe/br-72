extends Node
## Day 0 economy, store catalog, expedition time/cost calculation, and car trunk management.
##
## Registered as Autoload singleton `ShoppingManager`.
## Full business logic is implemented in Stage 2 (Trilha 2B / T2B.2).

signal balance_changed(new_balance_brl: float)
signal cargo_updated(cargo: CarCargo)
signal expedition_started(store_id: String, total_minutes: int)
signal expedition_completed(store_id: String, items_bought: Array[ItemData], total_cost_brl: float, total_minutes: int)
signal purchase_rejected(reason_key: String)

const INITIAL_BALANCE_BRL: float = 650.0

var balance_brl: float = INITIAL_BALANCE_BRL
var car_cargo: CarCargo = CarCargo.new()
var stores: Array[StoreData] = []


## Resets bank balance to R$ 650.00 and clears the car trunk.
func reset_economy() -> void:
	balance_brl = INITIAL_BALANCE_BRL
	car_cargo.clear()
	balance_changed.emit(balance_brl)
	cargo_updated.emit(car_cargo)


## Loads all Day 0 `StoreData` resources from `res://resources/stores/`.
func load_stores() -> void:
	pass


## Returns the `StoreData` matching `store_id`, or `null` if not found.
func get_store_by_id(store_id: String) -> StoreData:
	for store: StoreData in stores:
		if store != null and store.store_id == store_id:
			return store
	return null


## Returns true if `store` is open at the current `TimeManager` clock time.
func is_store_open_now(store: StoreData) -> bool:
	if store == null:
		return false
	return store.is_open_at(TimeManager.get_current_hour_of_day(), TimeManager.get_current_minute_of_hour())


## Calculates total expedition minutes: `store.travel_time_minutes + sum(item.search_and_queue_time_minutes)`.
func calculate_expedition_minutes(store: StoreData, cart_items: Array[StoreItem]) -> int:
	if store == null:
		return 0
	var total: int = store.travel_time_minutes
	for entry: StoreItem in cart_items:
		if entry != null:
			total += entry.search_and_queue_time_minutes
	return total


## Calculates total cart cost in BRL.
func calculate_cart_cost(cart_items: Array[StoreItem]) -> float:
	var total: float = 0.0
	for entry: StoreItem in cart_items:
		if entry != null:
			total += entry.price_brl
	return total


## Calculates total cart weight in kilograms.
func calculate_cart_weight(cart_items: Array[StoreItem]) -> float:
	var total: float = 0.0
	for entry: StoreItem in cart_items:
		if entry != null:
			total += entry.weight_kg
	return total


## Validates whether an expedition can be confirmed.
## Returns `{"ok": bool, "reason_key": String}`.
func can_confirm_expedition(_store: StoreData, _cart_items: Array[StoreItem]) -> Dictionary:
	return {"ok": false, "reason_key": "DIALOG_STORE_CLOSED"}


## Executes the expedition: debits balance, adds items to `car_cargo`, and advances virtual time.
func confirm_expedition(_store: StoreData, _cart_items: Array[StoreItem]) -> bool:
	return false


## Removes one `ItemData` from the physical car trunk when the player unloads it.
func take_item_from_trunk(item: ItemData) -> bool:
	var removed: bool = car_cargo.remove_item(item)
	if removed:
		cargo_updated.emit(car_cargo)
	return removed
