class_name StressModifiers
extends Node
## Evaluates continuous and instantaneous psychological stress modifiers for 72 Horas (BR 72).
##
## Implements Stage 2 (Trilha 2C / T2C.2) per `docs/CONTRACTS.md` (Section 4.2) and GDD Section 4.1.
## - Continuous per-virtual-hour modifiers evaluated from `TimeManager` ticks:
##   * Pitch-black room (`!lighting.is_room_lit(room)`): `+5%/h` (skipped while sleeping).
##   * Gas regulator leak (`gas_stove.has_regulator_leak`): `+3%/h`.
##   * Lit candle or active flashlight in current room: `-4%/h`.
##   * Radio tuned to soothing music (`comms.is_playing_music()`): `-5%/h`.
## - Instantaneous panic (+) and relief (-) events:
##   * Disturbing/truncated radio broadcast: `+10%`.
##   * Windstorm gust on unlocked window: `+8%`.
##   * Shadows passing on the veranda: `+15%`.
##   * Day 3 07:00 veranda knocking: `+20%`.
##   * Hot coffee / tea: `-25%`.
##   * Calming medication: `-40%`.
##   * Family album / book reading (`10.0s` real-time): `-15%`.
##   * Applying bandages: `-5%`.
##   * Locking doors/windows during threats: `-10%` (door) / `-4%` (window).
## - Coordinates with `SurvivalVitals` (`is_in_darkness = false` while lighting is bound) and
##   `HouseHazardSystem` to prevent double-applying stress deltas.

signal stress_modifier_applied(source_id: String, delta: float)
signal album_reading_started(duration_sec: float)
signal album_reading_progress(elapsed_sec: float, duration_sec: float)
signal album_reading_completed(stress_relief: float)
signal album_reading_cancelled()
signal active_modifiers_changed(net_rate_per_hour: float, active_sources: Array[String])

## Canonical source identifiers emitted through `stress_modifier_applied`.
const SOURCE_DARK_ROOM: String = "dark_room"
const SOURCE_GAS_LEAK: String = "gas_regulator_leak"
const SOURCE_DISTURBING_RADIO: String = "radio_disturbing_broadcast"
const SOURCE_WINDSTORM_WINDOW: String = "windstorm_unlocked_window"
const SOURCE_VERANDA_SHADOW: String = "veranda_shadow"
const SOURCE_VERANDA_KNOCKING: String = "veranda_knocking"
const SOURCE_CANDLE_OR_FLASHLIGHT: String = "candle_or_flashlight_light"
const SOURCE_RADIO_MUSIC: String = "radio_music"
const SOURCE_HOT_DRINK: String = "hot_coffee_or_tea"
const SOURCE_CALMING_MEDS: String = "calming_meds"
const SOURCE_ALBUM_READING: String = "family_album_reading"
const SOURCE_BANDAGES: String = "bandages_applied"
const SOURCE_LOCK_WINDOW: String = "lock_window_windstorm_relief"
const SOURCE_LOCK_DOOR: String = "lock_door_veranda_relief"

## Continuous rates per virtual in-game hour (GDD Section 4.1 & 5.3).
const DARK_ROOM_STRESS_PER_HOUR: float = 5.0
const GAS_LEAK_STRESS_PER_HOUR: float = 3.0
const CANDLE_OR_FLASHLIGHT_RELIEF_PER_HOUR: float = -4.0
const RADIO_MUSIC_RELIEF_PER_HOUR: float = -5.0

## Instantaneous panic (+) and relief (-) deltas (GDD Section 4.1 & 7).
const DISTURBING_RADIO_STRESS: float = 10.0
const WINDSTORM_WINDOW_STRESS: float = 8.0
const VERANDA_SHADOW_STRESS: float = 15.0
const VERANDA_KNOCKING_STRESS: float = 20.0
const HOT_DRINK_RELIEF: float = -25.0
const CALMING_MEDS_RELIEF: float = -40.0
const ALBUM_READING_RELIEF: float = -15.0
const ALBUM_READING_DURATION_SEC: float = 10.0
const BANDAGE_RELIEF: float = -5.0
const LOCK_WINDOW_RELIEF: float = -4.0
const LOCK_DOOR_RELIEF: float = -10.0

## Optional scene-tree bindings configured in the editor.
@export var vitals_path: NodePath
@export var lighting_path: NodePath
@export var comms_path: NodePath
@export var gas_stove_path: NodePath
@export var hazards_path: NodePath

## Current room occupied by the player (`docs/CONTRACTS.md` Section 5.1).
var player_room_id: String = "living_room"
var is_album_reading_active: bool = false
var album_reading_elapsed_sec: float = 0.0
var current_net_rate_per_hour: float = 0.0
var active_modifier_sources: Array[String] = []

var _vitals: SurvivalVitals = null
var _lighting: LightingAndBatterySystem = null
var _comms: CommsSystem = null
var _gas_stove: GasStoveSystem = null
var _hazards: HouseHazardSystem = null

var _last_processed_minute: int = -1


func _ready() -> void:
	_resolve_exported_paths()
	_connect_autoload_signals()
	_connect_system_signals()
	_sync_vitals_darkness_ownership()
	_sync_last_processed_minute()
	_refresh_active_modifiers_summary()


func _process(delta: float) -> void:
	if not is_album_reading_active:
		return
	if not _is_simulation_active():
		return
	advance_album_reading(delta)


## Resets transient modifier timers and reading state for a fresh session.
func reset_modifiers() -> void:
	var was_reading: bool = is_album_reading_active
	is_album_reading_active = false
	album_reading_elapsed_sec = 0.0
	player_room_id = "living_room"
	_sync_last_processed_minute()
	_sync_vitals_darkness_ownership()
	if was_reading:
		album_reading_cancelled.emit()
	_refresh_active_modifiers_summary()


## Binds sibling survival systems.
## Supports both the 4-argument contract signature `(vitals, lighting, stove, hazards)`
## and the 5-argument signature `(vitals, lighting, comms, gas_stove, hazards)`.
func bind_systems(
	vitals: SurvivalVitals,
	lighting: LightingAndBatterySystem = null,
	comms_or_stove: Node = null,
	stove_or_hazards: Node = null,
	hazards: HouseHazardSystem = null
) -> void:
	_disconnect_system_signals()

	_vitals = vitals
	_lighting = lighting
	_comms = null
	_gas_stove = null
	_hazards = null

	if hazards != null or comms_or_stove is CommsSystem:
		_comms = comms_or_stove as CommsSystem
		_gas_stove = stove_or_hazards as GasStoveSystem
		_hazards = hazards
	else:
		# 4-argument form (`docs/CONTRACTS.md` Section 4.2): (vitals, lighting, stove, hazards)
		if comms_or_stove is GasStoveSystem:
			_gas_stove = comms_or_stove as GasStoveSystem
		if stove_or_hazards is HouseHazardSystem:
			_hazards = stove_or_hazards as HouseHazardSystem
		elif stove_or_hazards is GasStoveSystem and _gas_stove == null:
			_gas_stove = stove_or_hazards as GasStoveSystem

	if _lighting != null and not _lighting.player_room_id.is_empty():
		player_room_id = _lighting.player_room_id

	_connect_system_signals()
	_sync_vitals_darkness_ownership()
	_refresh_active_modifiers_summary()


## Binds or updates the `CommsSystem` reference independently (useful after 4-arg `bind_systems`).
func bind_comms(comms: CommsSystem) -> void:
	if _comms == comms:
		return
	_disconnect_comms_signals()
	_comms = comms
	_connect_comms_signals()
	_refresh_active_modifiers_summary()


## Updates the current room occupied by the player and re-evaluates active room modifiers.
func set_current_room(room_id: String) -> void:
	if room_id.is_empty() or player_room_id == room_id:
		return
	player_room_id = room_id
	_sync_vitals_darkness_ownership()
	_refresh_active_modifiers_summary()


## Convenience alias for `set_current_room()`.
func set_player_room(room_id: String) -> void:
	set_current_room(room_id)


## Applies an instantaneous stress delta (`+` panic, `-` relief) to `SurvivalVitals`
## and emits `stress_modifier_applied(source_id, delta)` for UI/Audio/VFX feedback.
func apply_instant_event(source_id: String, delta: float) -> void:
	if is_zero_approx(delta):
		return
	if _vitals != null:
		_vitals.apply_stress_delta(delta, source_id)
	stress_modifier_applied.emit(source_id, delta)


## Begins reading the Family Album / Book (`10.0s` real-time -> `-15%` stress on completion).
func start_reading_album() -> void:
	if is_album_reading_active:
		return
	is_album_reading_active = true
	album_reading_elapsed_sec = 0.0
	album_reading_started.emit(ALBUM_READING_DURATION_SEC)
	album_reading_progress.emit(0.0, ALBUM_READING_DURATION_SEC)
	_play_sfx("album_page_turn")


## Alias for `start_reading_album()`.
func start_album_reading() -> void:
	start_reading_album()


## Cancels an in-progress Family Album reading session without granting stress relief.
func cancel_reading_album() -> void:
	if not is_album_reading_active:
		return
	is_album_reading_active = false
	album_reading_elapsed_sec = 0.0
	album_reading_cancelled.emit()


## Alias for `cancel_reading_album()`.
func cancel_album_reading() -> void:
	cancel_reading_album()


## Returns true if the protagonist is currently reading the Family Album / Book.
func is_reading_album() -> bool:
	return is_album_reading_active


## Returns normalized reading progress in `[0.0, 1.0]`.
func get_album_reading_progress() -> float:
	if not is_album_reading_active or ALBUM_READING_DURATION_SEC <= 0.0:
		return 0.0
	return clampf(album_reading_elapsed_sec / ALBUM_READING_DURATION_SEC, 0.0, 1.0)


## Advances the real-time Family Album reading timer by `real_delta_sec`.
## Exposed publicly for deterministic unit tests as well as `_process`.
func advance_album_reading(real_delta_sec: float) -> void:
	if not is_album_reading_active or real_delta_sec <= 0.0:
		return

	album_reading_elapsed_sec = minf(
		ALBUM_READING_DURATION_SEC,
		album_reading_elapsed_sec + real_delta_sec
	)
	album_reading_progress.emit(album_reading_elapsed_sec, ALBUM_READING_DURATION_SEC)

	if album_reading_elapsed_sec >= ALBUM_READING_DURATION_SEC:
		is_album_reading_active = false
		album_reading_elapsed_sec = 0.0
		apply_instant_event(SOURCE_ALBUM_READING, ALBUM_READING_RELIEF)
		album_reading_completed.emit(ALBUM_READING_RELIEF)
		_play_sfx("stress_relief_chime")


## Evaluates and applies all active continuous stress modifiers for `virtual_hours`.
## Returns the net stress delta applied during this interval.
func evaluate_continuous_modifiers(virtual_hours: float) -> float:
	if virtual_hours <= 0.0:
		return 0.0

	_sync_vitals_darkness_ownership()

	var rates: Dictionary = get_active_continuous_modifiers()
	var total_delta: float = 0.0

	for source_key in rates.keys():
		var source_id: String = str(source_key)
		var rate_per_hour: float = float(rates[source_key])
		var delta: float = rate_per_hour * virtual_hours
		if is_zero_approx(delta):
			continue
		total_delta += delta
		if _vitals != null:
			_vitals.apply_stress_delta(delta, source_id)
		stress_modifier_applied.emit(source_id, delta)

	_refresh_active_modifiers_summary(rates)
	return total_delta


## Convenience alias for `evaluate_continuous_modifiers()` for simulation/test harnesses.
func advance_virtual_hours(virtual_hours: float) -> float:
	return evaluate_continuous_modifiers(virtual_hours)


## Returns a dictionary mapping each currently active continuous `source_id` to its hourly rate (`%/h`).
func get_active_continuous_modifiers() -> Dictionary:
	var rates: Dictionary = {}
	var room_id: String = _resolve_current_room()
	var sleeping: bool = _is_player_sleeping()

	# 1. Room lighting vs pitch darkness.
	if _lighting != null and not room_id.is_empty():
		if not _lighting.is_room_lit(room_id):
			if not sleeping:
				rates[SOURCE_DARK_ROOM] = DARK_ROOM_STRESS_PER_HOUR
		elif _has_comfort_light_in_room(room_id):
			rates[SOURCE_CANDLE_OR_FLASHLIGHT] = CANDLE_OR_FLASHLIGHT_RELIEF_PER_HOUR

	# 2. Gas regulator leak (+3%/h).
	if _gas_stove != null and _gas_stove.has_regulator_leak:
		rates[SOURCE_GAS_LEAK] = GAS_LEAK_STRESS_PER_HOUR

	# 3. Radio soothing music (-5%/h).
	if _comms != null and _comms.is_playing_music():
		rates[SOURCE_RADIO_MUSIC] = RADIO_MUSIC_RELIEF_PER_HOUR

	return rates


## Returns the combined net continuous stress rate (`%/h`) currently affecting the player.
func get_net_stress_rate_per_hour() -> float:
	var rates: Dictionary = get_active_continuous_modifiers()
	var net: float = 0.0
	for value in rates.values():
		net += float(value)
	return net


## Convenience triggers for canonical instantaneous panic/relief sources.
func trigger_windstorm_window_spike() -> void:
	apply_instant_event(SOURCE_WINDSTORM_WINDOW, WINDSTORM_WINDOW_STRESS)


func trigger_veranda_shadow() -> void:
	apply_instant_event(SOURCE_VERANDA_SHADOW, VERANDA_SHADOW_STRESS)


func trigger_veranda_knocking() -> void:
	apply_instant_event(SOURCE_VERANDA_KNOCKING, VERANDA_KNOCKING_STRESS)


func apply_hot_drink_relief() -> void:
	apply_instant_event(SOURCE_HOT_DRINK, HOT_DRINK_RELIEF)


func apply_calming_meds_relief() -> void:
	apply_instant_event(SOURCE_CALMING_MEDS, CALMING_MEDS_RELIEF)


func apply_bandage_relief() -> void:
	apply_instant_event(SOURCE_BANDAGES, BANDAGE_RELIEF)


func apply_lock_opening_relief(is_door: bool = false) -> void:
	if is_door:
		apply_instant_event(SOURCE_LOCK_DOOR, LOCK_DOOR_RELIEF)
	else:
		apply_instant_event(SOURCE_LOCK_WINDOW, LOCK_WINDOW_RELIEF)


func _has_comfort_light_in_room(room_id: String) -> bool:
	if _lighting == null or room_id.is_empty():
		return false
	if _lighting.has_lit_candle(room_id):
		return true
	if _lighting.flashlight_on and _lighting.flashlight_battery_percent > 0.0:
		if _lighting.player_room_id.is_empty() or _lighting.player_room_id == room_id:
			return true
	return false


func _resolve_current_room() -> String:
	if not player_room_id.is_empty():
		return player_room_id
	if _lighting != null and not _lighting.player_room_id.is_empty():
		return _lighting.player_room_id
	return "living_room"


func _is_player_sleeping() -> bool:
	if _vitals != null and _vitals.is_sleeping:
		return true
	var tm: Node = _get_autoload("TimeManager")
	if tm != null and "time_scale" in tm:
		return float(tm.get("time_scale")) >= SurvivalVitals.TIME_SCALE_SLEEP_BED
	return false


## Prevents double-application of darkness stress between `SurvivalVitals` (+2%/h base)
## and `StressModifiers` (+5%/h pitch-black room) whenever lighting is managed here.
func _sync_vitals_darkness_ownership() -> void:
	if _vitals == null or _lighting == null:
		return
	if _vitals.is_in_darkness:
		_vitals.set_in_darkness(false)


func _refresh_active_modifiers_summary(precomputed_rates: Dictionary = {}) -> void:
	var rates: Dictionary = precomputed_rates if not precomputed_rates.is_empty() else get_active_continuous_modifiers()
	var net: float = 0.0
	var sources: Array[String] = []
	for source_key in rates.keys():
		var source_id: String = str(source_key)
		sources.append(source_id)
		net += float(rates[source_key])
	sources.sort()

	var changed: bool = not is_equal_approx(net, current_net_rate_per_hour) or sources != active_modifier_sources
	current_net_rate_per_hour = net
	active_modifier_sources = sources
	if changed:
		active_modifiers_changed.emit(current_net_rate_per_hour, active_modifier_sources.duplicate())


func _resolve_exported_paths() -> void:
	if _vitals == null and not vitals_path.is_empty():
		_vitals = get_node_or_null(vitals_path) as SurvivalVitals
	if _lighting == null and not lighting_path.is_empty():
		_lighting = get_node_or_null(lighting_path) as LightingAndBatterySystem
	if _comms == null and not comms_path.is_empty():
		_comms = get_node_or_null(comms_path) as CommsSystem
	if _gas_stove == null and not gas_stove_path.is_empty():
		_gas_stove = get_node_or_null(gas_stove_path) as GasStoveSystem
	if _hazards == null and not hazards_path.is_empty():
		_hazards = get_node_or_null(hazards_path) as HouseHazardSystem


func _connect_autoload_signals() -> void:
	var gm: Node = _get_autoload("GameManager")
	if gm != null and gm.has_signal("session_reset"):
		if not gm.is_connected("session_reset", reset_modifiers):
			gm.connect("session_reset", reset_modifiers)

	var tm: Node = _get_autoload("TimeManager")
	if tm != null and tm.has_signal("minute_passed"):
		if not tm.is_connected("minute_passed", _on_time_minute_passed):
			tm.connect("minute_passed", _on_time_minute_passed)

	var em: Node = _get_autoload("EventManager")
	if em != null and em.has_signal("veranda_knocking_triggered"):
		if not em.is_connected("veranda_knocking_triggered", _on_event_veranda_knocking):
			em.connect("veranda_knocking_triggered", _on_event_veranda_knocking)


func _connect_system_signals() -> void:
	_connect_comms_signals()

	if _lighting != null and not _lighting.room_lighting_changed.is_connected(_on_room_lighting_changed):
		_lighting.room_lighting_changed.connect(_on_room_lighting_changed)

	if _gas_stove != null and not _gas_stove.regulator_leak_changed.is_connected(_on_regulator_leak_changed):
		_gas_stove.regulator_leak_changed.connect(_on_regulator_leak_changed)

	if _hazards != null and not _hazards.hazard_stress_delta_requested.is_connected(_on_hazard_stress_delta_requested):
		_hazards.hazard_stress_delta_requested.connect(_on_hazard_stress_delta_requested)


func _disconnect_system_signals() -> void:
	_disconnect_comms_signals()

	if _lighting != null and _lighting.room_lighting_changed.is_connected(_on_room_lighting_changed):
		_lighting.room_lighting_changed.disconnect(_on_room_lighting_changed)

	if _gas_stove != null and _gas_stove.regulator_leak_changed.is_connected(_on_regulator_leak_changed):
		_gas_stove.regulator_leak_changed.disconnect(_on_regulator_leak_changed)

	if _hazards != null and _hazards.hazard_stress_delta_requested.is_connected(_on_hazard_stress_delta_requested):
		_hazards.hazard_stress_delta_requested.disconnect(_on_hazard_stress_delta_requested)


func _connect_comms_signals() -> void:
	if _comms == null:
		return
	if not _comms.radio_message_received.is_connected(_on_radio_message_received):
		_comms.radio_message_received.connect(_on_radio_message_received)
	if not _comms.radio_state_changed.is_connected(_on_radio_state_changed):
		_comms.radio_state_changed.connect(_on_radio_state_changed)


func _disconnect_comms_signals() -> void:
	if _comms == null:
		return
	if _comms.radio_message_received.is_connected(_on_radio_message_received):
		_comms.radio_message_received.disconnect(_on_radio_message_received)
	if _comms.radio_state_changed.is_connected(_on_radio_state_changed):
		_comms.radio_state_changed.disconnect(_on_radio_state_changed)


func _on_time_minute_passed(total_minutes: int) -> void:
	if _last_processed_minute < 0 or total_minutes < _last_processed_minute:
		_last_processed_minute = total_minutes
		return
	var delta_minutes: int = total_minutes - _last_processed_minute
	if delta_minutes <= 0:
		return
	_last_processed_minute = total_minutes
	evaluate_continuous_modifiers(float(delta_minutes) / 60.0)


func _on_radio_message_received(_message_key: String, is_disturbing: bool) -> void:
	if not is_disturbing:
		return
	apply_instant_event(SOURCE_DISTURBING_RADIO, DISTURBING_RADIO_STRESS)


func _on_radio_state_changed(_station: CommsSystem.RadioStation, _battery_percent: float) -> void:
	_refresh_active_modifiers_summary()


func _on_room_lighting_changed(room_id: String, _is_lit: bool) -> void:
	if room_id == _resolve_current_room():
		_refresh_active_modifiers_summary()


func _on_regulator_leak_changed(_is_leaking: bool) -> void:
	_refresh_active_modifiers_summary()


## Bridges `HouseHazardSystem` stress spikes/reliefs (windstorm unlocked windows, veranda knocking,
## door/window lock relief, living room flooding) without double-applying when `HouseHazardSystem`
## is already bound directly to the same `SurvivalVitals` instance.
func _on_hazard_stress_delta_requested(delta: float, source_id: String) -> void:
	if is_zero_approx(delta):
		return
	var hazards_applied_directly: bool = (
		_hazards != null
		and _vitals != null
		and _hazards.get("_vitals_system") == _vitals
	)
	if hazards_applied_directly:
		stress_modifier_applied.emit(source_id, delta)
	else:
		apply_instant_event(source_id, delta)


## Fallback handler for Day 3 07:00 veranda knocking when `HouseHazardSystem` is not bound.
func _on_event_veranda_knocking() -> void:
	if _hazards != null:
		return
	trigger_veranda_knocking()


func _sync_last_processed_minute() -> void:
	var tm: Node = _get_autoload("TimeManager")
	if tm != null and "elapsed_virtual_minutes" in tm:
		_last_processed_minute = floori(float(tm.get("elapsed_virtual_minutes")))
	else:
		_last_processed_minute = -1


func _is_simulation_active() -> bool:
	var gm: Node = _get_autoload("GameManager")
	if gm != null and gm.has_method("is_simulation_active"):
		return bool(gm.call("is_simulation_active"))
	return true


func _play_sfx(sfx_id: String) -> void:
	var audio_mgr: Node = _get_autoload("AudioManager")
	if audio_mgr != null and audio_mgr.has_method("play_sfx"):
		audio_mgr.call("play_sfx", sfx_id)


func _get_autoload(autoload_name: String) -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/" + autoload_name)
