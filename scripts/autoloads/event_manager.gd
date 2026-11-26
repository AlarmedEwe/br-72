extends Node
## Scheduled timeline event dispatcher covering all 18 milestones from D0 07:00 to D4 01:00.
##
## Registered as Autoload singleton `EventManager`.
## Listens to `TimeManager.minute_passed` and `TimeManager.hour_passed`, guaranteeing
## chronological, single-fire execution even across instant expedition skips or 4x/8x speeds.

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

const LIVING_ROOM_ID: String = "living_room"
const VERANDA_KNOCKING_STRESS_DELTA: float = 20.0

## Chronological definition of all 18 events from GDD Section 7 (trigger minutes since D0 00:00).
const TIMELINE_SCHEDULE: Array[Dictionary] = [
	{
		"id": EVENT_D0_WAKE_UP_ALERT,
		"trigger_minute": 7 * 60, # D0 07:00 (420)
		"title_key": "EVENT_SMS_WAKE_UP_TITLE",
		"body_key": "EVENT_SMS_WAKE_UP",
		"urgency": "high",
	},
	{
		"id": EVENT_D0_LOCAL_STORES_OPEN,
		"trigger_minute": 8 * 60, # D0 08:00 (480)
		"title_key": "EVENT_LOCAL_STORES_OPEN_TITLE",
		"body_key": "EVENT_LOCAL_STORES_OPEN",
		"urgency": "normal",
		"stores_opened": ["store_mercadinho", "store_drogaria", "store_casa_do_campo"],
	},
	{
		"id": EVENT_D0_GAS_STORE_OPEN,
		"trigger_minute": 8 * 60 + 30, # D0 08:30 (510)
		"title_key": "EVENT_GAS_STORE_OPEN_TITLE",
		"body_key": "EVENT_GAS_STORE_OPEN",
		"urgency": "normal",
		"stores_opened": ["store_disk_gas"],
	},
	{
		"id": EVENT_D0_HARDWARE_CLOSE,
		"trigger_minute": 16 * 60 + 30, # D0 16:30 (990)
		"title_key": "EVENT_HARDWARE_CLOSE_TITLE",
		"body_key": "EVENT_HARDWARE_CLOSE",
		"urgency": "warning",
		"stores_closed": ["store_casa_do_campo"],
	},
	{
		"id": EVENT_D0_GAS_STORE_CLOSE,
		"trigger_minute": 17 * 60, # D0 17:00 (1020)
		"title_key": "EVENT_GAS_STORE_CLOSE_TITLE",
		"body_key": "EVENT_GAS_STORE_CLOSE",
		"urgency": "warning",
		"stores_closed": ["store_disk_gas"],
	},
	{
		"id": EVENT_D0_MARKET_CLOSE,
		"trigger_minute": 19 * 60, # D0 19:00 (1140)
		"title_key": "EVENT_MARKET_CLOSE_TITLE",
		"body_key": "EVENT_MARKET_CLOSE",
		"urgency": "warning",
		"stores_closed": ["store_mercadinho"],
	},
	{
		"id": EVENT_D0_PHARMACY_CLOSE,
		"trigger_minute": 20 * 60, # D0 20:00 (1200)
		"title_key": "EVENT_PHARMACY_CLOSE_TITLE",
		"body_key": "EVENT_PHARMACY_CLOSE",
		"urgency": "warning",
		"stores_closed": ["store_drogaria"],
	},
	{
		"id": EVENT_D0_ALL_STORES_CLOSE,
		"trigger_minute": 21 * 60, # D0 21:00 (1260)
		"title_key": "EVENT_ALL_STORES_CLOSE_TITLE",
		"body_key": "EVENT_ALL_STORES_CLOSE",
		"urgency": "high",
		"stores_closed": ["store_atacadao"],
	},
	{
		"id": EVENT_D1_CRISIS_LOCKDOWN,
		"trigger_minute": 25 * 60, # D1 01:00 / H00 (1500)
		"title_key": "EVENT_LOCKDOWN_SMS_TITLE",
		"body_key": "EVENT_LOCKDOWN_SMS",
		"urgency": "critical",
	},
	{
		"id": EVENT_D1_POWER_OUTAGE,
		"trigger_minute": 34 * 60, # D1 10:00 / H09 (2040)
		"title_key": "EVENT_POWER_OUTAGE_TITLE",
		"body_key": "EVENT_POWER_OUTAGE",
		"urgency": "critical",
	},
	{
		"id": EVENT_D1_WATER_CUTOFF,
		"trigger_minute": 38 * 60, # D1 14:00 / H13 (2280)
		"title_key": "EVENT_WATER_CUTOFF_TITLE",
		"body_key": "EVENT_WATER_CUTOFF",
		"urgency": "critical",
	},
	{
		"id": EVENT_D1_SEVERE_WINDSTORM,
		"trigger_minute": 46 * 60, # D1 22:00 / H21 (2760)
		"title_key": "EVENT_SEVERE_WINDSTORM_TITLE",
		"body_key": "EVENT_SEVERE_WINDSTORM",
		"urgency": "high",
		"weather": WEATHER_WINDSTORM,
	},
	{
		"id": EVENT_D2_TORRENTIAL_RAIN,
		"trigger_minute": 56 * 60, # D2 08:00 / H31 (3360)
		"title_key": "EVENT_TORRENTIAL_RAIN_TITLE",
		"body_key": "EVENT_TORRENTIAL_RAIN",
		"urgency": "high",
		"weather": WEATHER_TORRENTIAL_RAIN,
	},
	{
		"id": EVENT_D2_TRUNCATED_RADIO,
		"trigger_minute": 64 * 60, # D2 16:00 / H39 (3840)
		"title_key": "EVENT_TRUNCATED_RADIO_TITLE",
		"body_key": "EVENT_TRUNCATED_RADIO",
		"urgency": "high",
		"radio_subtitle_key": "RADIO_TRUNCATED_H39",
	},
	{
		"id": EVENT_D2_LAKE_OVERFLOW,
		"trigger_minute": 71 * 60, # D2 23:00 / H46 (4260)
		"title_key": "EVENT_LAKE_OVERFLOW_TITLE",
		"body_key": "EVENT_LAKE_OVERFLOW",
		"urgency": "critical",
	},
	{
		"id": EVENT_D3_VERANDA_KNOCKING,
		"trigger_minute": 79 * 60, # D3 07:00 / H54 (4740)
		"title_key": "EVENT_VERANDA_KNOCKING_TITLE",
		"body_key": "EVENT_VERANDA_KNOCKING",
		"urgency": "critical",
		"stress_delta": VERANDA_KNOCKING_STRESS_DELTA,
	},
	{
		"id": EVENT_D3_LIVING_ROOM_LEAK,
		"trigger_minute": 90 * 60, # D3 18:00 / H65 (5400)
		"title_key": "EVENT_LIVING_ROOM_LEAK_TITLE",
		"body_key": "EVENT_LIVING_ROOM_LEAK",
		"urgency": "critical",
		"room_id": LIVING_ROOM_ID,
	},
	{
		"id": EVENT_D4_SEVENTY_TWO_HOURS_END,
		"trigger_minute": 97 * 60, # D4 01:00 / H72 (5820)
		"title_key": "EVENT_72H_END_TITLE",
		"body_key": "EVENT_72H_END",
		"urgency": "critical",
		"radio_subtitle_key": "RADIO_FINAL_SIREN",
	},
]

var is_power_online: bool = true
var is_water_grid_online: bool = true
var current_weather: String = WEATHER_CLEAR
var is_lake_overflowing: bool = false
var triggered_events: Array[String] = []

var _fired_events: Dictionary = {}


func _ready() -> void:
	_connect_autoload_signals()


## Resets all event flags and infrastructure states for a fresh session.
func reset_events() -> void:
	var power_was_offline: bool = not is_power_online
	var water_was_offline: bool = not is_water_grid_online
	var weather_was_not_clear: bool = current_weather != WEATHER_CLEAR

	is_power_online = true
	is_water_grid_online = true
	current_weather = WEATHER_CLEAR
	is_lake_overflowing = false
	triggered_events.clear()
	_fired_events.clear()

	if power_was_offline:
		power_grid_changed.emit(true)
	if water_was_offline:
		water_grid_changed.emit(true)
	if weather_was_not_clear:
		weather_changed.emit(WEATHER_CLEAR)


## Returns true if the specified canonical `event_id` has already fired in this session.
func has_event_triggered(event_id: String) -> bool:
	return _fired_events.has(event_id)


## Returns a shallow copy of the 18 scheduled timeline event definitions.
func get_scheduled_events() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for entry: Dictionary in TIMELINE_SCHEDULE:
		result.append(entry.duplicate(true))
	return result


## Evaluates and fires any scheduled events whose trigger minute is <= `total_virtual_minutes`.
## Guarantees chronological order and single-fire deduplication across jumps and time scales.
func check_events_up_to_minutes(total_virtual_minutes: float) -> void:
	var game_mgr: Node = get_node_or_null("/root/GameManager")
	if game_mgr != null and game_mgr.is_game_over:
		return

	for entry: Dictionary in TIMELINE_SCHEDULE:
		var trigger_minute: float = float(entry["trigger_minute"])
		if total_virtual_minutes < trigger_minute:
			break
		var event_id: String = String(entry["id"])
		if _fired_events.has(event_id):
			continue
		_dispatch_event(entry)


func _connect_autoload_signals() -> void:
	var game_mgr: Node = get_node_or_null("/root/GameManager")
	if game_mgr != null and game_mgr.has_signal("session_reset"):
		if not game_mgr.is_connected("session_reset", reset_events):
			game_mgr.connect("session_reset", reset_events)

	var time_mgr: Node = get_node_or_null("/root/TimeManager")
	if time_mgr != null:
		if time_mgr.has_signal("minute_passed") and not time_mgr.is_connected("minute_passed", _on_minute_passed):
			time_mgr.connect("minute_passed", _on_minute_passed)
		if time_mgr.has_signal("hour_passed") and not time_mgr.is_connected("hour_passed", _on_hour_passed):
			time_mgr.connect("hour_passed", _on_hour_passed)


func _on_minute_passed(total_minutes: int) -> void:
	check_events_up_to_minutes(float(total_minutes))


func _on_hour_passed(total_hours: int, _display_time: String) -> void:
	check_events_up_to_minutes(float(total_hours * 60))


func _dispatch_event(entry: Dictionary) -> void:
	var event_id: String = String(entry["id"])
	_fired_events[event_id] = true
	triggered_events.append(event_id)

	var payload: Dictionary = entry.duplicate(true)
	var title_key: String = String(entry.get("title_key", ""))
	var body_key: String = String(entry.get("body_key", ""))
	var urgency: String = String(entry.get("urgency", "normal"))

	_apply_event_effects(event_id, payload)
	_notify_ui(title_key, body_key, urgency)
	_play_event_audio(event_id)

	event_triggered.emit(event_id, payload)


func _apply_event_effects(event_id: String, payload: Dictionary) -> void:
	match event_id:
		EVENT_D1_CRISIS_LOCKDOWN:
			var game_mgr: Node = get_node_or_null("/root/GameManager")
			if game_mgr != null and not game_mgr.is_game_over and not game_mgr.is_victory:
				game_mgr.set_phase(game_mgr.GamePhase.PHASE_72H_SURVIVAL)
		EVENT_D1_POWER_OUTAGE:
			if is_power_online:
				is_power_online = false
				power_grid_changed.emit(false)
		EVENT_D1_WATER_CUTOFF:
			if is_water_grid_online:
				is_water_grid_online = false
				water_grid_changed.emit(false)
		EVENT_D1_SEVERE_WINDSTORM:
			if current_weather != WEATHER_WINDSTORM:
				current_weather = WEATHER_WINDSTORM
				weather_changed.emit(WEATHER_WINDSTORM)
		EVENT_D2_TORRENTIAL_RAIN:
			if current_weather != WEATHER_TORRENTIAL_RAIN:
				current_weather = WEATHER_TORRENTIAL_RAIN
				weather_changed.emit(WEATHER_TORRENTIAL_RAIN)
		EVENT_D2_LAKE_OVERFLOW:
			if not is_lake_overflowing:
				is_lake_overflowing = true
				lake_overflow_started.emit()
		EVENT_D3_VERANDA_KNOCKING:
			veranda_knocking_triggered.emit()
		EVENT_D3_LIVING_ROOM_LEAK:
			var room_id: String = String(payload.get("room_id", LIVING_ROOM_ID))
			ceiling_leak_triggered.emit(room_id)
		EVENT_D4_SEVENTY_TWO_HOURS_END:
			var game_mgr: Node = get_node_or_null("/root/GameManager")
			if game_mgr != null and not game_mgr.is_game_over and not game_mgr.is_victory:
				game_mgr.trigger_victory()


func _notify_ui(title_key: String, body_key: String, urgency: String) -> void:
	if title_key.is_empty() and body_key.is_empty():
		return
	var ui_mgr: Node = get_node_or_null("/root/UIManager")
	if ui_mgr != null and ui_mgr.has_method("show_notification"):
		ui_mgr.call("show_notification", title_key, body_key, urgency)


func _play_event_audio(event_id: String) -> void:
	var audio_mgr: Node = get_node_or_null("/root/AudioManager")
	if audio_mgr == null:
		return

	match event_id:
		EVENT_D0_WAKE_UP_ALERT:
			if audio_mgr.has_method("play_alert"):
				audio_mgr.call("play_alert", "sms_wake_up", "EVENT_SMS_WAKE_UP", 5.0)
			elif audio_mgr.has_method("play_sfx"):
				audio_mgr.call("play_sfx", "sms_wake_up")
		EVENT_D0_LOCAL_STORES_OPEN, EVENT_D0_GAS_STORE_OPEN:
			if audio_mgr.has_method("play_ui_sfx"):
				audio_mgr.call("play_ui_sfx", "notification_soft")
		EVENT_D0_HARDWARE_CLOSE, EVENT_D0_GAS_STORE_CLOSE, EVENT_D0_MARKET_CLOSE, EVENT_D0_PHARMACY_CLOSE, EVENT_D0_ALL_STORES_CLOSE:
			if audio_mgr.has_method("play_ui_sfx"):
				audio_mgr.call("play_ui_sfx", "notification_warning")
		EVENT_D1_CRISIS_LOCKDOWN:
			if audio_mgr.has_method("play_alert"):
				audio_mgr.call("play_alert", "siren_lockdown", "EVENT_LOCKDOWN_SMS", 6.0)
			elif audio_mgr.has_method("play_sfx"):
				audio_mgr.call("play_sfx", "siren_lockdown")
		EVENT_D1_POWER_OUTAGE:
			if audio_mgr.has_method("play_sfx"):
				audio_mgr.call("play_sfx", "power_outage")
		EVENT_D1_WATER_CUTOFF:
			if audio_mgr.has_method("play_sfx"):
				audio_mgr.call("play_sfx", "water_pipes_dry")
		EVENT_D1_SEVERE_WINDSTORM:
			if audio_mgr.has_method("play_sfx"):
				audio_mgr.call("play_sfx", "wind_gust_heavy")
		EVENT_D2_TORRENTIAL_RAIN:
			if audio_mgr.has_method("play_sfx"):
				audio_mgr.call("play_sfx", "thunder_distant")
		EVENT_D2_TRUNCATED_RADIO:
			if audio_mgr.has_method("play_radio_broadcast"):
				audio_mgr.call("play_radio_broadcast", "radio_truncated_h39", "RADIO_TRUNCATED_H39", 6.0)
		EVENT_D2_LAKE_OVERFLOW:
			if audio_mgr.has_method("play_sfx"):
				audio_mgr.call("play_sfx", "lake_flood_surge")
		EVENT_D3_VERANDA_KNOCKING:
			if audio_mgr.has_method("play_sfx"):
				audio_mgr.call("play_sfx", "veranda_door_knock")
		EVENT_D3_LIVING_ROOM_LEAK:
			if audio_mgr.has_method("play_sfx"):
				audio_mgr.call("play_sfx", "roof_tile_crack")
		EVENT_D4_SEVENTY_TWO_HOURS_END:
			if audio_mgr.has_method("play_alert"):
				audio_mgr.call("play_alert", "siren_final_72h", "RADIO_FINAL_SIREN", 6.0)
			elif audio_mgr.has_method("play_sfx"):
				audio_mgr.call("play_sfx", "siren_final_72h")
