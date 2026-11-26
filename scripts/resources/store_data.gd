class_name StoreData
extends Resource
## Definition of a Day 0 commercial establishment, operating hours, travel time, and catalog.
##
## Supports minute-precision opening/closing hours (e.g., 08:30 and 16:30).

@export var store_id: String = ""
@export var store_name_key: String = "" ## Ex: "STORE_MERCADINHO_NAME"
@export var open_hour: int = 8
@export var open_minute: int = 0
@export var close_hour: int = 19
@export var close_minute: int = 0
@export var travel_time_minutes: int = 40
@export var catalog: Array[StoreItem] = []


## Returns the localized store name.
func get_localized_name() -> String:
	return tr(store_name_key)


## Returns true if the store is open at the given 24-hour clock time (`hour`, `minute`).
func is_open_at(hour: int, minute: int) -> bool:
	var current_min: int = hour * 60 + minute
	var open_min: int = open_hour * 60 + open_minute
	var close_min: int = close_hour * 60 + close_minute
	return current_min >= open_min and current_min < close_min
