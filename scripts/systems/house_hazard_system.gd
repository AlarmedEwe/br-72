class_name HouseHazardSystem
extends Node
## Manages household structural hazards, window/door locks, windstorm gusts,
## the Day 3 living room ceiling leak, and manual-repair minor injury triggers.
##
## Follows the interface contract defined in `docs/CONTRACTS.md` (Section 4.7)
## and gameplay rules from `docs/GDD.md` (Sections 4.1, 4.2, 5.5, and 7).

signal opening_lock_changed(opening_id: String, room_id: String, is_locked: bool)
signal ceiling_leak_state_changed(is_active: bool, is_sealed: bool, has_bucket: bool)
signal hazard_injury_triggered(reason_key: String)

## Additional integration signals for LightingAndBatterySystem, SurvivalVitals, StressModifiers, and HUD.
signal candles_extinguish_requested(room_id: String, reason: String)
signal windstorm_gust_triggered(room_id: String, stress_spike: float)
signal hazard_stress_delta_requested(delta: float, source_id: String)
signal leak_bucket_full(bucket: ContainerData)
signal living_room_flooding_changed(is_flooding: bool, flood_level: float)
signal flood_penalty_tick(room_id: String, temp_delta: float, stress_delta: float)

const ROOM_LIVING_ROOM: String = "living_room"
const ROOM_VERANDA: String = "veranda"

const OPENING_TYPE_WINDOW: String = "window"
const OPENING_TYPE_DOOR: String = "door"

const TAG_SEALS_LEAK: String = "SEALS_LEAK"
const TAG_INSULATING_TAPE: String = "INSULATING_TAPE"

## Windstorm & veranda knocking parameters (GDD Sections 4.1, 5.5, 7).
const WINDSTORM_GUST_STRESS_SPIKE: float = 8.0
const WINDSTORM_GUST_INTERVAL_HOURS: float = 1.0
const VERANDA_KNOCKING_STRESS_UNLOCKED: float = 20.0
const VERANDA_KNOCKING_STRESS_LOCKED: float = 10.0
const LOCK_WINDOW_WINDSTORM_RELIEF: float = -4.0
const LOCK_DOOR_VERANDA_RELIEF: float = -10.0

## Living room ceiling leak & flooding parameters (D3 18:00).
const LEAK_LITERS_PER_GAME_HOUR: float = 2.5
const FLOOD_RATE_PER_GAME_HOUR: float = 20.0
const FLOOD_DRY_RATE_PER_GAME_HOUR: float = 15.0
const FLOOD_TEMP_LOSS_IN_ROOM_PER_HOUR: float = 4.0
const FLOOD_TEMP_LOSS_AWAY_PER_HOUR: float = 1.0
const FLOOD_STRESS_IN_ROOM_PER_HOUR: float = 6.0
const FLOOD_STRESS_AWAY_PER_HOUR: float = 2.0
const FLOOD_WET_THRESHOLD: float = 50.0

## Minor injury risk parameters (GDD Section 4.2).
const FATIGUE_INJURY_THRESHOLD: float = 20.0
const INJURY_CHANCE_DARKNESS: float = 0.35
const INJURY_CHANCE_LOW_FATIGUE: float = 0.30
const INJURY_CHANCE_WINDSTORM_GLASS: float = 0.25

const INJURY_REASON_DARKNESS: String = "DIALOG_INJURY_DARKNESS"
const INJURY_REASON_LOW_FATIGUE: String = "DIALOG_INJURY_LOW_FATIGUE"
const INJURY_REASON_WINDSTORM_GLASS: String = "DIALOG_INJURY_WINDSTORM_GLASS"

## Canonical contract properties (CONTRACTS.md Section 4.7).
var locked_openings: Dictionary = {} ## Key: `opening_id: String`, Value: `bool`
var living_room_leak_active: bool = false
var living_room_leak_sealed: bool = false
var leak_bucket: ContainerData = null

## Auxiliary hazard state.
var is_windstorm_active: bool = false
var veranda_knocking_active: bool = false
var is_living_room_flooding: bool = false
var living_room_flood_level: float = 0.0
var player_room_id: String = ROOM_LIVING_ROOM

var _opening_rooms: Dictionary = {} ## Key: `opening_id: String`, Value: `room_id: String`
var _opening_types: Dictionary = {} ## Key: `opening_id: String`, Value: `"window"` or `"door"`
var _windstorm_gust_accumulator_hours: float = 0.0
var _bucket_full_notified: bool = false
var _veranda_fear_relieved: bool = false
var _windstorm_relieved_rooms: Dictionary = {}
var _vitals_system: Node = null
var _lighting_system: Node = null
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	_connect_autoload_signals()


func _process(delta: float) -> void:
	if not _is_simulation_active():
		return
	var time_scale: float = TimeManager.time_scale if TimeManager != null else 1.0
	var seconds_per_hour: float = TimeManager.REAL_SECONDS_PER_GAME_HOUR if TimeManager != null else 25.0
	if seconds_per_hour <= 0.0 or time_scale <= 0.0:
		return
	var delta_virtual_hours: float = (delta * time_scale) / seconds_per_hour
	step_simulation(delta_virtual_hours)


## Optionally binds sibling systems (`SurvivalVitals`, `LightingAndBatterySystem`) for direct callbacks.
## Typed as `Node` to keep parallel modules decoupled while preserving full duck-typed integration.
func bind_systems(vitals: Node = null, lighting: Node = null) -> void:
	_vitals_system = vitals
	_lighting_system = lighting


## Updates the room currently occupied by the player (used for flood comfort/temperature impact).
func set_player_room(room_id: String) -> void:
	if room_id.is_empty():
		return
	player_room_id = room_id


## Resets all hazard states, locks, leak status, and flood levels for a fresh session.
func reset_hazards() -> void:
	locked_openings.clear()
	_opening_rooms.clear()
	_opening_types.clear()
	_windstorm_relieved_rooms.clear()

	living_room_leak_active = false
	living_room_leak_sealed = false
	leak_bucket = null

	is_windstorm_active = false
	veranda_knocking_active = false
	is_living_room_flooding = false
	living_room_flood_level = 0.0
	_windstorm_gust_accumulator_hours = 0.0
	_bucket_full_notified = false
	_veranda_fear_relieved = false

	ceiling_leak_state_changed.emit(false, false, false)
	living_room_flooding_changed.emit(false, 0.0)


## Registers a window or door opening in a specific room without triggering gameplay side-effects.
func register_opening(
	opening_id: String,
	room_id: String,
	opening_type: String = OPENING_TYPE_WINDOW,
	initially_locked: bool = false
) -> void:
	if opening_id.is_empty() or room_id.is_empty():
		return
	locked_openings[opening_id] = initially_locked
	_opening_rooms[opening_id] = room_id
	_opening_types[opening_id] = opening_type


## Convenience helper to register standard house windows and doors for the main 3D scene.
func register_default_house_openings() -> void:
	register_opening("window_living_front", ROOM_LIVING_ROOM, OPENING_TYPE_WINDOW, false)
	register_opening("window_kitchen_yard", "kitchen", OPENING_TYPE_WINDOW, false)
	register_opening("window_bedroom_side", "bedroom", OPENING_TYPE_WINDOW, false)
	register_opening("window_bathroom_vent", "bathroom", OPENING_TYPE_WINDOW, false)
	register_opening("door_veranda_front", ROOM_VERANDA, OPENING_TYPE_DOOR, false)
	register_opening("door_service_yard", "service_area", OPENING_TYPE_DOOR, false)


## Locks or unlocks an opening (`opening_id`) inside `room_id`.
## Handles windstorm glass injury risk when operating windows during a windstorm,
## and grants fear/stress relief when securing openings during active threats.
func set_opening_locked(opening_id: String, room_id: String, locked: bool) -> void:
	if opening_id.is_empty() or room_id.is_empty():
		return

	var had_previous: bool = locked_openings.has(opening_id)
	var was_locked: bool = bool(locked_openings.get(opening_id, false))
	var opening_type: String = _resolve_opening_type(opening_id)

	_opening_rooms[opening_id] = room_id
	_opening_types[opening_id] = opening_type
	locked_openings[opening_id] = locked

	if not had_previous or was_locked != locked:
		opening_lock_changed.emit(opening_id, room_id, locked)

		if AudioManager != null:
			AudioManager.play_sfx("lock_latch" if locked else "unlock_latch")

		if had_previous and was_locked != locked:
			if is_windstorm_active and opening_type == OPENING_TYPE_WINDOW:
				evaluate_window_windstorm_injury_risk()

			if locked and not was_locked:
				_apply_locking_fear_relief(room_id, opening_type)


## Returns true if the given `opening_id` is currently locked.
func is_opening_locked(opening_id: String) -> bool:
	return bool(locked_openings.get(opening_id, false))


## Returns true if `room_id` has at least one registered window that is currently unlocked.
func has_unlocked_window_in_room(room_id: String) -> bool:
	for opening_id_variant in locked_openings.keys():
		var opening_id: String = str(opening_id_variant)
		if str(_opening_rooms.get(opening_id, "")) != room_id:
			continue
		if str(_opening_types.get(opening_id, OPENING_TYPE_WINDOW)) != OPENING_TYPE_WINDOW:
			continue
		if not bool(locked_openings[opening_id]):
			return true
	return false


## Returns true if `room_id` has at least one registered door that is currently unlocked.
func has_unlocked_door_in_room(room_id: String) -> bool:
	for opening_id_variant in locked_openings.keys():
		var opening_id: String = str(opening_id_variant)
		if str(_opening_rooms.get(opening_id, "")) != room_id:
			continue
		if str(_opening_types.get(opening_id, OPENING_TYPE_WINDOW)) != OPENING_TYPE_DOOR:
			continue
		if not bool(locked_openings[opening_id]):
			return true
	return false


## Returns a deduplicated list of `room_id`s that currently have unlocked windows.
func get_rooms_with_unlocked_windows() -> Array[String]:
	var affected_rooms: Array[String] = []
	for opening_id_variant in locked_openings.keys():
		var opening_id: String = str(opening_id_variant)
		if str(_opening_types.get(opening_id, OPENING_TYPE_WINDOW)) != OPENING_TYPE_WINDOW:
			continue
		if bool(locked_openings[opening_id]):
			continue
		var room_id: String = str(_opening_rooms.get(opening_id, ""))
		if not room_id.is_empty() and not affected_rooms.has(room_id):
			affected_rooms.append(room_id)
	return affected_rooms


## Places a `ContainerData` bucket underneath the active living room ceiling leak.
func place_bucket_under_leak(bucket: ContainerData) -> bool:
	if bucket == null:
		return false
	if not living_room_leak_active or living_room_leak_sealed:
		return false
	if leak_bucket != null:
		return false

	leak_bucket = bucket
	_bucket_full_notified = leak_bucket.is_full()
	ceiling_leak_state_changed.emit(living_room_leak_active, living_room_leak_sealed, true)
	if AudioManager != null:
		AudioManager.play_sfx("bucket_place")
	return true


## Removes and returns the bucket currently placed underneath the living room ceiling leak.
func remove_bucket_from_leak() -> ContainerData:
	if leak_bucket == null:
		return null

	var removed_bucket: ContainerData = leak_bucket
	leak_bucket = null
	_bucket_full_notified = false
	ceiling_leak_state_changed.emit(living_room_leak_active, living_room_leak_sealed, false)
	if AudioManager != null:
		AudioManager.play_sfx("bucket_pickup")
	return removed_bucket


## Validates whether the provided items satisfy the tarp + insulating tape requirement.
func can_seal_leak_with_items(tarp_item: ItemData, tape_item: ItemData) -> bool:
	if tarp_item == null or tape_item == null:
		return false
	return tarp_item.special_tag == TAG_SEALS_LEAK and tape_item.special_tag == TAG_INSULATING_TAPE


## Seals the living room ceiling leak permanently after validating tarp (`SEALS_LEAK`) and tape (`INSULATING_TAPE`).
func seal_leak_with_items(tarp_item: ItemData, tape_item: ItemData) -> bool:
	if not can_seal_leak_with_items(tarp_item, tape_item):
		return false
	return seal_leak_with_tarp()


## Permanently seals the living room ceiling leak (assumes caller verified/consumed tarp + insulating tape).
## Evaluates manual repair minor injury risk (total darkness or fatigue < 20%).
func seal_leak_with_tarp() -> bool:
	if not living_room_leak_active or living_room_leak_sealed:
		return false

	evaluate_manual_repair_injury_risk(ROOM_LIVING_ROOM)

	living_room_leak_sealed = true
	living_room_leak_active = false

	var was_flooding: bool = is_living_room_flooding
	is_living_room_flooding = false
	living_room_flood_level = 0.0

	ceiling_leak_state_changed.emit(false, true, leak_bucket != null)
	if was_flooding:
		living_room_flooding_changed.emit(false, 0.0)
	if AudioManager != null:
		AudioManager.play_sfx("tarp_seal")
	return true


## Activates the severe living room ceiling leak event (D3 18:00).
func trigger_living_room_leak() -> void:
	if living_room_leak_sealed or living_room_leak_active:
		return
	living_room_leak_active = true
	ceiling_leak_state_changed.emit(true, false, leak_bucket != null)
	if AudioManager != null:
		AudioManager.play_sfx("ceiling_leak_drip")
	if UIManager != null:
		UIManager.show_notification("EVENT_LIVING_ROOM_LEAK_TITLE", "EVENT_LIVING_ROOM_LEAK_BODY", "high")


## Triggers windstorm gusts across every room with unlocked windows:
## extinguishes candles in those rooms and applies a +8% stress spike.
func trigger_windstorm_gusts() -> Array[String]:
	var affected_rooms: Array[String] = get_rooms_with_unlocked_windows()
	if affected_rooms.is_empty():
		return affected_rooms

	for room_id in affected_rooms:
		candles_extinguish_requested.emit(room_id, "windstorm")
		if _lighting_system != null and _lighting_system.has_method("extinguish_candles_in_room"):
			_lighting_system.extinguish_candles_in_room(room_id, "windstorm")
		windstorm_gust_triggered.emit(room_id, WINDSTORM_GUST_STRESS_SPIKE)

	_apply_stress_delta(WINDSTORM_GUST_STRESS_SPIKE, "windstorm_unlocked_window")
	if AudioManager != null:
		AudioManager.play_sfx("windstorm_window_rattle")
	return affected_rooms


## Evaluates minor injury risk when executing a manual repair (e.g., sealing leak, regulator repair)
## in total darkness or while player fatigue is below 20%.
## Optional overrides (`is_dark_override`, `fatigue_override`, `roll_override`) allow deterministic unit tests.
func evaluate_manual_repair_injury_risk(
	room_id: String,
	is_dark_override: Variant = null,
	fatigue_override: Variant = null,
	roll_override: float = -1.0
) -> bool:
	var is_dark: bool = _is_room_in_total_darkness(room_id)
	if is_dark_override is bool:
		is_dark = is_dark_override

	var current_fatigue: float = _get_current_fatigue()
	if fatigue_override is float or fatigue_override is int:
		current_fatigue = float(fatigue_override)

	var is_low_fatigue: bool = current_fatigue < FATIGUE_INJURY_THRESHOLD
	if not is_dark and not is_low_fatigue:
		return false

	var risk_chance: float = 0.0
	var reason_key: String = ""
	if is_dark and is_low_fatigue:
		risk_chance = minf(1.0, INJURY_CHANCE_DARKNESS + INJURY_CHANCE_LOW_FATIGUE)
		reason_key = INJURY_REASON_DARKNESS
	elif is_dark:
		risk_chance = INJURY_CHANCE_DARKNESS
		reason_key = INJURY_REASON_DARKNESS
	else:
		risk_chance = INJURY_CHANCE_LOW_FATIGUE
		reason_key = INJURY_REASON_LOW_FATIGUE

	var roll: float = roll_override if roll_override >= 0.0 else _rng.randf()
	if roll < risk_chance:
		_trigger_injury(reason_key)
		return true
	return false


## Evaluates minor injury risk from window glass/frame impact when operating a window during a windstorm.
func evaluate_window_windstorm_injury_risk(roll_override: float = -1.0) -> bool:
	if not is_windstorm_active:
		return false
	var roll: float = roll_override if roll_override >= 0.0 else _rng.randf()
	if roll < INJURY_CHANCE_WINDSTORM_GLASS:
		_trigger_injury(INJURY_REASON_WINDSTORM_GLASS)
		return true
	return false


## Advances continuous hazard simulation (windstorm gusts, leak bucket collection, and room flooding)
## by `delta_virtual_hours`.
func step_simulation(delta_virtual_hours: float) -> void:
	if delta_virtual_hours <= 0.0:
		return

	if is_windstorm_active:
		_windstorm_gust_accumulator_hours += delta_virtual_hours
		while _windstorm_gust_accumulator_hours >= WINDSTORM_GUST_INTERVAL_HOURS:
			_windstorm_gust_accumulator_hours -= WINDSTORM_GUST_INTERVAL_HOURS
			trigger_windstorm_gusts()

	_step_living_room_leak(delta_virtual_hours)


func _step_living_room_leak(delta_virtual_hours: float) -> void:
	if not living_room_leak_active or living_room_leak_sealed:
		if living_room_flood_level > 0.0:
			living_room_flood_level = maxf(0.0, living_room_flood_level - delta_virtual_hours * FLOOD_DRY_RATE_PER_GAME_HOUR)
			var still_flooding: bool = living_room_flood_level > 0.0
			if still_flooding != is_living_room_flooding:
				is_living_room_flooding = still_flooding
				living_room_flooding_changed.emit(is_living_room_flooding, living_room_flood_level)
		return

	var drip_liters: float = delta_virtual_hours * LEAK_LITERS_PER_GAME_HOUR
	var leak_contained: bool = false

	if leak_bucket != null and not leak_bucket.is_full():
		var added: float = leak_bucket.add_liquid(drip_liters, ContainerData.LiquidType.DIRTY_WATER)
		if added > 0.0:
			leak_contained = true
		if leak_bucket.is_full() and not _bucket_full_notified:
			_bucket_full_notified = true
			leak_bucket_full.emit(leak_bucket)
			if UIManager != null:
				UIManager.show_notification("EVENT_LEAK_BUCKET_FULL_TITLE", "EVENT_LEAK_BUCKET_FULL_BODY", "high")

	if leak_contained:
		if is_living_room_flooding:
			is_living_room_flooding = false
			living_room_flooding_changed.emit(false, living_room_flood_level)
		return

	# Unmitigated leak (no bucket or bucket overflowing): living room floods and degrades comfort/temperature/stress.
	var prev_flooding: bool = is_living_room_flooding
	living_room_flood_level = clampf(living_room_flood_level + delta_virtual_hours * FLOOD_RATE_PER_GAME_HOUR, 0.0, 100.0)
	is_living_room_flooding = true
	if not prev_flooding:
		living_room_flooding_changed.emit(true, living_room_flood_level)

	var in_living_room: bool = player_room_id == ROOM_LIVING_ROOM
	var temp_delta: float = -(FLOOD_TEMP_LOSS_IN_ROOM_PER_HOUR if in_living_room else FLOOD_TEMP_LOSS_AWAY_PER_HOUR) * delta_virtual_hours
	var stress_delta: float = (FLOOD_STRESS_IN_ROOM_PER_HOUR if in_living_room else FLOOD_STRESS_AWAY_PER_HOUR) * delta_virtual_hours

	flood_penalty_tick.emit(ROOM_LIVING_ROOM, temp_delta, stress_delta)
	_apply_stress_delta(stress_delta, "living_room_flood")

	if _vitals_system != null and in_living_room:
		var current_temp_variant: Variant = _vitals_system.get("temperature")
		if current_temp_variant is float or current_temp_variant is int:
			_vitals_system.set("temperature", clampf(float(current_temp_variant) + temp_delta, 0.0, 100.0))
		if living_room_flood_level >= FLOOD_WET_THRESHOLD and _vitals_system.has_method("set_wet"):
			_vitals_system.set_wet(true)


func _apply_locking_fear_relief(room_id: String, opening_type: String) -> void:
	if is_windstorm_active and opening_type == OPENING_TYPE_WINDOW:
		if not has_unlocked_window_in_room(room_id) and not bool(_windstorm_relieved_rooms.get(room_id, false)):
			_windstorm_relieved_rooms[room_id] = true
			_apply_stress_delta(LOCK_WINDOW_WINDSTORM_RELIEF, "lock_window_windstorm_relief")

	if veranda_knocking_active and not _veranda_fear_relieved and opening_type == OPENING_TYPE_DOOR:
		if room_id == ROOM_VERANDA or room_id == ROOM_LIVING_ROOM:
			_veranda_fear_relieved = true
			_apply_stress_delta(LOCK_DOOR_VERANDA_RELIEF, "lock_door_veranda_relief")


func _trigger_injury(reason_key: String) -> void:
	if _vitals_system != null and _vitals_system.has_method("apply_injury"):
		_vitals_system.apply_injury()
	hazard_injury_triggered.emit(reason_key)
	if AudioManager != null:
		AudioManager.play_sfx("player_injury_cut")


func _apply_stress_delta(delta: float, source_id: String) -> void:
	if is_zero_approx(delta):
		return
	hazard_stress_delta_requested.emit(delta, source_id)
	if _vitals_system != null and _vitals_system.has_method("apply_stress_delta"):
		_vitals_system.apply_stress_delta(delta, source_id)


func _resolve_opening_type(opening_id: String) -> String:
	if _opening_types.has(opening_id):
		return str(_opening_types[opening_id])
	var lower_id: String = opening_id.to_lower()
	if lower_id.contains("door") or lower_id.contains("gate") or lower_id.contains("porta"):
		return OPENING_TYPE_DOOR
	return OPENING_TYPE_WINDOW


func _is_room_in_total_darkness(room_id: String) -> bool:
	if _lighting_system != null and _lighting_system.has_method("is_room_lit"):
		return not bool(_lighting_system.is_room_lit(room_id))
	if EventManager != null:
		return not EventManager.is_power_online
	return false


func _get_current_fatigue() -> float:
	if _vitals_system != null:
		var fatigue_variant: Variant = _vitals_system.get("fatigue")
		if fatigue_variant is float or fatigue_variant is int:
			return float(fatigue_variant)
	return 100.0


func _is_simulation_active() -> bool:
	if GameManager != null:
		return GameManager.is_simulation_active()
	return true


func _connect_autoload_signals() -> void:
	if GameManager != null and not GameManager.session_reset.is_connected(reset_hazards):
		GameManager.session_reset.connect(reset_hazards)

	if EventManager != null:
		if not EventManager.weather_changed.is_connected(_on_weather_changed):
			EventManager.weather_changed.connect(_on_weather_changed)
		if not EventManager.event_triggered.is_connected(_on_event_triggered):
			EventManager.event_triggered.connect(_on_event_triggered)
		if not EventManager.veranda_knocking_triggered.is_connected(_on_veranda_knocking_triggered):
			EventManager.veranda_knocking_triggered.connect(_on_veranda_knocking_triggered)
		if not EventManager.ceiling_leak_triggered.is_connected(_on_ceiling_leak_triggered):
			EventManager.ceiling_leak_triggered.connect(_on_ceiling_leak_triggered)


func _on_weather_changed(weather_state: String) -> void:
	var was_windstorm: bool = is_windstorm_active
	is_windstorm_active = weather_state == EventManager.WEATHER_WINDSTORM
	if is_windstorm_active and not was_windstorm:
		_windstorm_gust_accumulator_hours = 0.0
		trigger_windstorm_gusts()


func _on_event_triggered(event_id: String, _payload: Dictionary) -> void:
	if event_id == EventManager.EVENT_D1_SEVERE_WINDSTORM:
		if not is_windstorm_active:
			is_windstorm_active = true
			_windstorm_gust_accumulator_hours = 0.0
			trigger_windstorm_gusts()
	elif event_id == EventManager.EVENT_D3_VERANDA_KNOCKING:
		_on_veranda_knocking_triggered()
	elif event_id == EventManager.EVENT_D3_LIVING_ROOM_LEAK:
		trigger_living_room_leak()


func _on_veranda_knocking_triggered() -> void:
	if veranda_knocking_active:
		return
	veranda_knocking_active = true
	_veranda_fear_relieved = false

	var veranda_door_unlocked: bool = has_unlocked_door_in_room(ROOM_VERANDA) or has_unlocked_door_in_room(ROOM_LIVING_ROOM)
	var stress_spike: float = VERANDA_KNOCKING_STRESS_UNLOCKED if veranda_door_unlocked else VERANDA_KNOCKING_STRESS_LOCKED
	_apply_stress_delta(stress_spike, "veranda_knocking")
	if AudioManager != null:
		AudioManager.play_sfx("veranda_knocking")


func _on_ceiling_leak_triggered(room_id: String) -> void:
	if room_id.is_empty() or room_id == ROOM_LIVING_ROOM:
		trigger_living_room_leak()
