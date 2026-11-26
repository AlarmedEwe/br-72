class_name LightingAndBatterySystem
extends Node
## Manages household electrical grid lighting, per-room candles, and the tactical flashlight.
##
## Implements Stage 2 (Trilha 2D / T2D.4) per `docs/CONTRACTS.md` (Section 4.8) and GDD Section 5.5.
## - General power grid starts online on Day 0 and shuts off permanently on D1 10:00 (`D1_1000_POWER_OUTAGE`).
## - Candles burn for 4.0 virtual in-game hours per unit and can be extinguished early by windstorms.
## - Tactical flashlight illuminates `player_room_id` while switched on and drains battery (0.0–100.0%),
##   rechargeable with AA batteries.

signal room_lighting_changed(room_id: String, is_lit: bool)
signal candle_extinguished(room_id: String, reason: String)
signal flashlight_battery_changed(battery_percent: float, is_on: bool)

const CANDLE_BURN_HOURS: float = 4.0
const CANDLE_BURN_MINUTES: float = CANDLE_BURN_HOURS * 60.0
const FLASHLIGHT_MAX_BATTERY: float = 100.0
const FLASHLIGHT_DRAIN_PER_HOUR: float = 20.0
const FLASHLIGHT_AA_RECHARGE_PERCENT: float = 100.0

const EXTINGUISH_REASON_BURNED_OUT: String = "burned_out"
const EXTINGUISH_REASON_WINDSTORM: String = "windstorm"

const EVENT_POWER_OUTAGE: String = "D1_1000_POWER_OUTAGE"
const EVENT_POWER_GRID_CUT_ALIAS: String = "power_grid_cut"

const CANONICAL_ROOMS: Array[String] = [
	"kitchen",
	"living_room",
	"bedroom",
	"bathroom",
	"service_area",
	"garage",
	"veranda",
	"yard",
]

var is_power_grid_online: bool = true
var flashlight_on: bool = false
var flashlight_battery_percent: float = FLASHLIGHT_MAX_BATTERY
var player_room_id: String = ""

## Alias for `player_room_id` to support callers referencing `player_current_room`.
var player_current_room: String:
	get:
		return player_room_id
	set(value):
		set_player_room(value)

## Maps `room_id: String` -> `Array[float]` of remaining burn minutes for each active candle in that room.
var _active_candles_minutes: Dictionary = {}
## Tracks last emitted lighting state per known `room_id` to avoid redundant `room_lighting_changed` signals.
var _room_lit_cache: Dictionary = {}
## Tracks `TimeManager.elapsed_virtual_minutes` to advance burn/drain without double-counting.
var _last_tracked_virtual_minutes: float = -1.0


func _ready() -> void:
	_sync_from_autoloads()
	_connect_autoload_signals()
	_initialize_room_cache()


func _process(_delta: float) -> void:
	var game_manager := _get_game_manager()
	if game_manager != null and game_manager.has_method("is_simulation_active"):
		if not bool(game_manager.call("is_simulation_active")):
			return
	_sync_virtual_time_from_manager()


## Resets power grid state, active candles, flashlight battery, and tracked player room for a new session.
func reset_lighting() -> void:
	var previous_states: Dictionary = _snapshot_tracked_room_states()
	is_power_grid_online = true
	flashlight_on = false
	flashlight_battery_percent = FLASHLIGHT_MAX_BATTERY
	player_room_id = ""
	_active_candles_minutes.clear()

	var time_manager := _get_time_manager()
	if time_manager != null:
		_last_tracked_virtual_minutes = float(time_manager.get("elapsed_virtual_minutes"))
	else:
		_last_tracked_virtual_minutes = -1.0

	flashlight_battery_changed.emit(flashlight_battery_percent, flashlight_on)
	for room_key in previous_states.keys():
		var room_id: String = str(room_key)
		_update_room_lighting_if_changed(room_id, bool(previous_states[room_key]))


## Updates the room currently occupied by the player and re-evaluates flashlight illumination.
func set_player_room(room_id: String) -> void:
	if player_room_id == room_id:
		return

	var previous_room: String = player_room_id
	var was_previous_lit: bool = is_room_lit(previous_room) if not previous_room.is_empty() else false
	var was_new_lit: bool = is_room_lit(room_id) if not room_id.is_empty() else false

	player_room_id = room_id

	if not previous_room.is_empty():
		_update_room_lighting_if_changed(previous_room, was_previous_lit)
	if not player_room_id.is_empty():
		_update_room_lighting_if_changed(player_room_id, was_new_lit)


## Lights a candle in `room_id` if the player has matches. Each candle burns for `CANDLE_BURN_HOURS` (4.0h).
func light_candle_in_room(room_id: String, has_matches: bool) -> bool:
	if room_id.is_empty() or not has_matches:
		return false

	_ensure_room_tracked(room_id)
	var was_lit: bool = is_room_lit(room_id)

	var candles: Array[float] = _get_room_candles(room_id)
	candles.append(CANDLE_BURN_MINUTES)
	_active_candles_minutes[room_id] = candles

	_update_room_lighting_if_changed(room_id, was_lit)
	return true


## Convenience wrapper enforcing both matches and candle availability before lighting a candle in `room_id`.
func light_candle(room_id: String, has_matches: bool = true, has_candle: bool = true) -> bool:
	if not has_candle:
		return false
	return light_candle_in_room(room_id, has_matches)


## Extinguishes all active candles in `room_id` (e.g. due to `"windstorm"` through an unlocked window).
func extinguish_candles_in_room(room_id: String, reason: String = EXTINGUISH_REASON_WINDSTORM) -> void:
	if room_id.is_empty() or not has_lit_candle(room_id):
		return

	var was_lit: bool = is_room_lit(room_id)
	_active_candles_minutes.erase(room_id)
	candle_extinguished.emit(room_id, reason)
	_update_room_lighting_if_changed(room_id, was_lit)


## Toggles the tactical flashlight on or off. Returns the resulting `flashlight_on` state.
func toggle_flashlight() -> bool:
	return set_flashlight_enabled(not flashlight_on)


## Explicitly turns the tactical flashlight on or off. Returns the resulting `flashlight_on` state.
func set_flashlight_enabled(enabled: bool) -> bool:
	var target_state: bool = enabled and flashlight_battery_percent > 0.0
	if flashlight_on == target_state:
		return flashlight_on

	var was_room_lit: bool = is_room_lit(player_room_id) if not player_room_id.is_empty() else false
	flashlight_on = target_state
	flashlight_battery_changed.emit(flashlight_battery_percent, flashlight_on)

	if not player_room_id.is_empty():
		_update_room_lighting_if_changed(player_room_id, was_room_lit)

	return flashlight_on


## Recharges the tactical flashlight battery using an AA battery. Returns false if already full.
func recharge_flashlight_with_battery() -> bool:
	if flashlight_battery_percent >= FLASHLIGHT_MAX_BATTERY:
		return false

	flashlight_battery_percent = minf(
		FLASHLIGHT_MAX_BATTERY,
		flashlight_battery_percent + FLASHLIGHT_AA_RECHARGE_PERCENT
	)
	flashlight_battery_changed.emit(flashlight_battery_percent, flashlight_on)
	return true


## Alias for `recharge_flashlight_with_battery()` matching AA battery terminology.
func recharge_flashlight_with_aa() -> bool:
	return recharge_flashlight_with_battery()


## Updates the general household power grid state and emits `room_lighting_changed` for affected rooms.
func set_power_grid_online(is_online: bool) -> void:
	if is_power_grid_online == is_online:
		return
	var previous_states: Dictionary = _snapshot_tracked_room_states()
	is_power_grid_online = is_online
	for room_key in previous_states.keys():
		var room_id: String = str(room_key)
		_update_room_lighting_if_changed(room_id, bool(previous_states[room_key]))


## Returns true if `room_id` is currently illuminated by the power grid, a lit candle, or the active flashlight.
func is_room_lit(room_id: String) -> bool:
	if room_id.is_empty():
		return false
	if is_power_grid_online:
		return true
	if has_lit_candle(room_id):
		return true
	if flashlight_on and flashlight_battery_percent > 0.0 and player_room_id == room_id:
		return true
	return false


## Returns true if there is at least one burning candle in `room_id`.
func has_lit_candle(room_id: String) -> bool:
	if room_id.is_empty() or not _active_candles_minutes.has(room_id):
		return false
	var candles: Array[float] = _get_room_candles(room_id)
	for remaining: float in candles:
		if remaining > 0.0:
			return true
	return false


## Returns the longest remaining candle burn time in `room_id`, in virtual in-game hours.
func get_candle_remaining_hours(room_id: String) -> float:
	if not has_lit_candle(room_id):
		return 0.0
	var max_minutes: float = 0.0
	for remaining: float in _get_room_candles(room_id):
		if remaining > max_minutes:
			max_minutes = remaining
	return max_minutes / 60.0


## Returns the number of active burning candles in `room_id`.
func get_lit_candle_count(room_id: String) -> int:
	if not _active_candles_minutes.has(room_id):
		return 0
	return _get_room_candles(room_id).size()


## Advances candle burn timers and flashlight battery drain by `delta_minutes` virtual in-game minutes.
func advance_virtual_minutes(delta_minutes: float) -> void:
	if delta_minutes <= 0.0:
		return
	_tick_candles(delta_minutes)
	_tick_flashlight(delta_minutes)


func _tick_candles(delta_minutes: float) -> void:
	if _active_candles_minutes.is_empty():
		return

	var room_ids: Array = _active_candles_minutes.keys()
	for room_key in room_ids:
		var room_id: String = str(room_key)
		var was_lit: bool = is_room_lit(room_id)
		var candles: Array[float] = _get_room_candles(room_id)
		var remaining_candles: Array[float] = []
		var burned_out_count: int = 0

		for minutes_left: float in candles:
			var updated: float = minutes_left - delta_minutes
			if updated > 0.0:
				remaining_candles.append(updated)
			else:
				burned_out_count += 1

		if remaining_candles.is_empty():
			_active_candles_minutes.erase(room_id)
		else:
			_active_candles_minutes[room_id] = remaining_candles

		for _i in range(burned_out_count):
			candle_extinguished.emit(room_id, EXTINGUISH_REASON_BURNED_OUT)

		_update_room_lighting_if_changed(room_id, was_lit)


func _tick_flashlight(delta_minutes: float) -> void:
	if not flashlight_on or flashlight_battery_percent <= 0.0:
		return

	var delta_hours: float = delta_minutes / 60.0
	var drain: float = delta_hours * FLASHLIGHT_DRAIN_PER_HOUR
	if drain <= 0.0:
		return

	var prev_battery: float = flashlight_battery_percent
	var was_room_lit: bool = is_room_lit(player_room_id) if not player_room_id.is_empty() else false

	flashlight_battery_percent = maxf(0.0, flashlight_battery_percent - drain)
	if flashlight_battery_percent <= 0.0:
		flashlight_battery_percent = 0.0
		flashlight_on = false
		flashlight_battery_changed.emit(flashlight_battery_percent, false)
		if not player_room_id.is_empty():
			_update_room_lighting_if_changed(player_room_id, was_room_lit)
	elif not is_equal_approx(prev_battery, flashlight_battery_percent):
		flashlight_battery_changed.emit(flashlight_battery_percent, true)


func _sync_virtual_time_from_manager() -> void:
	var time_manager := _get_time_manager()
	if time_manager == null:
		return

	var current_minutes: float = float(time_manager.get("elapsed_virtual_minutes"))
	if _last_tracked_virtual_minutes < 0.0 or current_minutes < _last_tracked_virtual_minutes:
		_last_tracked_virtual_minutes = current_minutes
		return

	var delta_minutes: float = current_minutes - _last_tracked_virtual_minutes
	if delta_minutes > 0.0:
		_last_tracked_virtual_minutes = current_minutes
		advance_virtual_minutes(delta_minutes)


func _sync_from_autoloads() -> void:
	var event_manager := _get_event_manager()
	if event_manager != null:
		is_power_grid_online = bool(event_manager.get("is_power_online"))

	var time_manager := _get_time_manager()
	if time_manager != null:
		_last_tracked_virtual_minutes = float(time_manager.get("elapsed_virtual_minutes"))


func _connect_autoload_signals() -> void:
	var game_manager := _get_game_manager()
	if game_manager != null and game_manager.has_signal("session_reset"):
		var reset_cb := Callable(self, "reset_lighting")
		if not game_manager.is_connected("session_reset", reset_cb):
			game_manager.connect("session_reset", reset_cb)

	var event_manager := _get_event_manager()
	if event_manager != null:
		if event_manager.has_signal("power_grid_changed"):
			var power_cb := Callable(self, "_on_power_grid_changed")
			if not event_manager.is_connected("power_grid_changed", power_cb):
				event_manager.connect("power_grid_changed", power_cb)
		if event_manager.has_signal("event_triggered"):
			var event_cb := Callable(self, "_on_event_triggered")
			if not event_manager.is_connected("event_triggered", event_cb):
				event_manager.connect("event_triggered", event_cb)

	var time_manager := _get_time_manager()
	if time_manager != null and time_manager.has_signal("minute_passed"):
		var minute_cb := Callable(self, "_on_time_minute_passed")
		if not time_manager.is_connected("minute_passed", minute_cb):
			time_manager.connect("minute_passed", minute_cb)


func _on_power_grid_changed(is_online: bool) -> void:
	set_power_grid_online(is_online)


func _on_event_triggered(event_id: String, _payload: Dictionary) -> void:
	if event_id == EVENT_POWER_OUTAGE or event_id == EVENT_POWER_GRID_CUT_ALIAS:
		set_power_grid_online(false)


func _on_time_minute_passed(_total_minutes: int) -> void:
	_sync_virtual_time_from_manager()


func _initialize_room_cache() -> void:
	_room_lit_cache.clear()
	for room_id: String in CANONICAL_ROOMS:
		_room_lit_cache[room_id] = is_room_lit(room_id)


func _ensure_room_tracked(room_id: String) -> void:
	if room_id.is_empty():
		return
	if not _room_lit_cache.has(room_id):
		_room_lit_cache[room_id] = is_room_lit(room_id)


func _snapshot_tracked_room_states() -> Dictionary:
	var snapshot: Dictionary = {}
	for room_id: String in CANONICAL_ROOMS:
		snapshot[room_id] = is_room_lit(room_id)
	for room_key in _room_lit_cache.keys():
		var room_id: String = str(room_key)
		snapshot[room_id] = is_room_lit(room_id)
	for room_key in _active_candles_minutes.keys():
		var room_id: String = str(room_key)
		snapshot[room_id] = is_room_lit(room_id)
	if not player_room_id.is_empty():
		snapshot[player_room_id] = is_room_lit(player_room_id)
	return snapshot


func _refresh_all_tracked_rooms() -> void:
	for room_id: String in CANONICAL_ROOMS:
		_ensure_room_tracked(room_id)
	var keys: Array = _room_lit_cache.keys()
	for room_key in keys:
		_refresh_room_lighting(str(room_key))


func _refresh_room_lighting(room_id: String) -> void:
	if room_id.is_empty():
		return
	var current_lit: bool = is_room_lit(room_id)
	var had_cached: bool = _room_lit_cache.has(room_id)
	var previous_lit: bool = bool(_room_lit_cache.get(room_id, not current_lit))
	_room_lit_cache[room_id] = current_lit
	if not had_cached or previous_lit != current_lit:
		room_lighting_changed.emit(room_id, current_lit)


func _update_room_lighting_if_changed(room_id: String, was_lit: bool) -> void:
	if room_id.is_empty():
		return
	var current_lit: bool = is_room_lit(room_id)
	_room_lit_cache[room_id] = current_lit
	if was_lit != current_lit:
		room_lighting_changed.emit(room_id, current_lit)


func _get_room_candles(room_id: String) -> Array[float]:
	var result: Array[float] = []
	if not _active_candles_minutes.has(room_id):
		return result
	var raw_list: Variant = _active_candles_minutes[room_id]
	if raw_list is Array:
		for entry in raw_list:
			result.append(float(entry))
	return result


func _get_game_manager() -> Node:
	return get_node_or_null("/root/GameManager")


func _get_event_manager() -> Node:
	return get_node_or_null("/root/EventManager")


func _get_time_manager() -> Node:
	return get_node_or_null("/root/TimeManager")
