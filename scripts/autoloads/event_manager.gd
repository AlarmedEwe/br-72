extends Node
## Scheduled timeline event dispatcher covering all 18 milestones from D0 07:00 to D4 01:00.
##
## Registered as Autoload singleton `EventManager`.
## Full schedule evaluation logic is implemented in Stage 2 (Trilha 2A / T2A.2).

signal event_triggered(event_id: String, payload: Dictionary)
signal power_grid_changed(is_online: bool)
signal water_grid_changed(is_online: bool)
signal weather_changed(weather_state: String)
signal lake_overflow_started()
signal veranda_knocking_triggered()
signal ceiling_leak_triggered(room_id: String)

## Canonical event IDs matching GDD Section 7 (18 milestones).
const EVENT_D0_WAKE_UP_ALERT: String = "D0_0700_WAKE_UP_ALERT"
const EVENT_D0_LOCAL_STORES_OPEN: String = "D0_0800_LOCAL_STORES_OPEN"
const EVENT_D0_GAS_STORE_OPEN: String = "D0_0830_GAS_STORE_OPEN"
const EVENT_D0_HARDWARE_CLOSE: String = "D0_1630_HARDWARE_STORE_CLOSE"
const EVENT_D0_GAS_STORE_CLOSE: String = "D0_1700_GAS_STORE_CLOSE"
const EVENT_D0_MARKET_CLOSE: String = "D0_1900_MARKET_CLOSE"
const EVENT_D0_PHARMACY_CLOSE: String = "D0_2000_PHARMACY_CLOSE"
const EVENT_D0_ALL_STORES_CLOSE: String = "D0_2100_ALL_STORES_CLOSE"
const EVENT_D1_CRISIS_LOCKDOWN: String = "D1_0100_CRISIS_LOCKDOWN"
const EVENT_D1_POWER_OUTAGE: String = "D1_1000_POWER_OUTAGE"
const EVENT_D1_WATER_CUTOFF: String = "D1_1400_WATER_CUTOFF"
const EVENT_D1_SEVERE_WINDSTORM: String = "D1_2200_SEVERE_WINDSTORM"
const EVENT_D2_TORRENTIAL_RAIN: String = "D2_0800_TORRENTIAL_RAIN"
const EVENT_D2_TRUNCATED_RADIO: String = "D2_1600_TRUNCATED_RADIO"
const EVENT_D2_LAKE_OVERFLOW: String = "D2_2300_LAKE_OVERFLOW"
const EVENT_D3_VERANDA_KNOCKING: String = "D3_0700_VERANDA_KNOCKING"
const EVENT_D3_LIVING_ROOM_LEAK: String = "D3_1800_LIVING_ROOM_LEAK"
const EVENT_D4_SEVENTY_TWO_HOURS_END: String = "D4_0100_SEVENTY_TWO_HOURS_END"

const WEATHER_CLEAR: String = "clear"
const WEATHER_WINDSTORM: String = "windstorm"
const WEATHER_TORRENTIAL_RAIN: String = "torrential_rain"

var is_power_online: bool = true
var is_water_grid_online: bool = true
var current_weather: String = WEATHER_CLEAR
var triggered_events: Array[String] = []


## Resets all event flags and infrastructure states for a fresh session.
func reset_events() -> void:
	is_power_online = true
	is_water_grid_online = true
	current_weather = WEATHER_CLEAR
	triggered_events.clear()


## Returns true if the specified canonical `event_id` has already fired in this session.
func has_event_triggered(event_id: String) -> bool:
	return triggered_events.has(event_id)


## Evaluates and fires any scheduled events whose trigger minute is <= `total_virtual_minutes`.
func check_events_up_to_minutes(_total_virtual_minutes: float) -> void:
	pass
