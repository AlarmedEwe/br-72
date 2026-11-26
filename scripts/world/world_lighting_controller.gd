class_name WorldLightingController
extends Node
## Controls 3D day/afternoon/night lighting and household power/candle/flashlight states.
##
## Implements Stage 3B (T3B.3) per `docs/CONTRACTS.md` and GDD Sections 5.2, 5.5, and 7:
## - Binds to `HouseWorld` and `LightingAndBatterySystem` via `bind_world()`.
## - Drives smooth day/afternoon/night color, energy, and solar angle on `AmbientDirectionalLight`
##   based on `TimeManager` virtual time and `EventManager` weather states.
## - Shuts off all `OmniLight3D` nodes in group `room_light` on `power_grid_changed(false)` (D1 10:00),
##   preserving a minimal blackout ambient baseline while lighting warm flickering candle glow or
##   tactical flashlight illumination in rooms powered by `LightingAndBatterySystem`.

signal lighting_state_updated(is_power_online: bool, hour_of_day: float)

const EVENT_POWER_OUTAGE: String = "D1_1000_POWER_OUTAGE"
const WEATHER_CLEAR: String = "clear"
const WEATHER_LIGHT_RAIN: String = "light_rain"
const WEATHER_WINDSTORM: String = "windstorm"
const WEATHER_TORRENTIAL_RAIN: String = "torrential_rain"

## Minimal directional light energy preserved during night blackout so low-res silhouettes stay legible.
const MIN_BLACKOUT_AMBIENT_ENERGY: float = 0.08
const MIN_POWERED_NIGHT_ENERGY: float = 0.16

## Warm candle light appearance and subtle flicker parameters.
const CANDLE_LIGHT_COLOR: Color = Color(1.0, 0.66, 0.30, 1.0)
const CANDLE_BASE_ENERGY: float = 0.78
const CANDLE_FLICKER_AMPLITUDE: float = 0.09
const CANDLE_RANGE_SCALE: float = 0.78

## Cool tactical flashlight appearance when illuminating the player's current room.
const FLASHLIGHT_LIGHT_COLOR: Color = Color(0.88, 0.95, 1.0, 1.0)
const FLASHLIGHT_BASE_ENERGY: float = 0.95
const FLASHLIGHT_LOW_BATTERY_THRESHOLD: float = 15.0

## Keyframe colors and energies across the 24-hour cycle.
const COLOR_NIGHT: Color = Color(0.22, 0.28, 0.46, 1.0)
const COLOR_DAWN: Color = Color(1.0, 0.78, 0.56, 1.0)
const COLOR_DAY: Color = Color(1.0, 0.96, 0.88, 1.0)
const COLOR_AFTERNOON: Color = Color(1.0, 0.68, 0.42, 1.0)
const COLOR_DUSK: Color = Color(0.34, 0.36, 0.54, 1.0)

const COLOR_WINDSTORM_TINT: Color = Color(0.68, 0.74, 0.82, 1.0)
const COLOR_TORRENTIAL_TINT: Color = Color(0.50, 0.60, 0.62, 1.0)

@export var flicker_speed: float = 6.5

var is_power_online: bool = true
var current_weather: String = WEATHER_CLEAR

var _house_world: Node3D = null
var _lighting_system: LightingAndBatterySystem = null
var _ambient_light: DirectionalLight3D = null

## Maps `room_id: String` -> Dictionary { "node": OmniLight3D, "color": Color, "energy": float, "range": float, "phase": float }
var _room_lights: Dictionary = {}
var _flicker_time: float = 0.0
var _last_applied_hour: float = -1.0


func _ready() -> void:
	_connect_autoload_signals()
	_sync_from_autoloads()
	refresh_all_lights()


func _process(delta: float) -> void:
	_flicker_time += delta

	var time_manager := _get_time_manager()
	if time_manager != null:
		var hour_of_day: float = _get_hour_of_day_from_manager(time_manager)
		if absf(hour_of_day - _last_applied_hour) >= 0.01:
			update_day_night_cycle(hour_of_day)

	if not is_power_online:
		_update_offgrid_room_flicker()


## Binds this controller to a `HouseWorld` instance and its `LightingAndBatterySystem`.
func bind_world(house_world: Node3D, lighting_system: LightingAndBatterySystem = null) -> void:
	_disconnect_lighting_system_signals()

	_house_world = house_world
	_lighting_system = lighting_system

	_discover_world_lights()
	_connect_lighting_system_signals()
	_sync_from_autoloads()
	refresh_all_lights()


## Forces a full refresh of both directional day/night lighting and all room lights.
func refresh_all_lights() -> void:
	var hour_of_day: float = 7.0
	var time_manager := _get_time_manager()
	if time_manager != null:
		hour_of_day = _get_hour_of_day_from_manager(time_manager)

	update_day_night_cycle(hour_of_day)
	_apply_all_room_lights()
	lighting_state_updated.emit(is_power_online, hour_of_day)


## Sets household electrical grid power state and updates all room lights immediately.
func set_power_grid_online(online: bool) -> void:
	if is_power_online == online and _last_applied_hour >= 0.0:
		return
	is_power_online = online
	refresh_all_lights()


## Updates weather tinting and attenuation applied to `AmbientDirectionalLight`.
func set_weather_state(weather_state: String) -> void:
	var normalized: String = weather_state if not weather_state.is_empty() else WEATHER_CLEAR
	if current_weather == normalized and _last_applied_hour >= 0.0:
		return
	current_weather = normalized
	var hour_of_day: float = _last_applied_hour if _last_applied_hour >= 0.0 else 7.0
	update_day_night_cycle(hour_of_day)


## Updates `AmbientDirectionalLight` color, energy, and orientation for `hour_of_day` (0.0–24.0).
func update_day_night_cycle(hour_of_day: float) -> void:
	var wrapped_hour: float = fposmod(hour_of_day, 24.0)
	_last_applied_hour = wrapped_hour

	if _ambient_light == null or not is_instance_valid(_ambient_light):
		return

	var base_color: Color = _sample_sky_color(wrapped_hour)
	var base_energy: float = _sample_sky_energy(wrapped_hour)

	# Attenuate and tint outdoor directional light under storm conditions.
	match current_weather:
		WEATHER_LIGHT_RAIN:
			base_color = base_color.lerp(COLOR_WINDSTORM_TINT, 0.25)
			base_energy *= 0.85
		WEATHER_WINDSTORM:
			base_color = base_color.lerp(COLOR_WINDSTORM_TINT, 0.45)
			base_energy *= 0.65
		WEATHER_TORRENTIAL_RAIN:
			base_color = base_color.lerp(COLOR_TORRENTIAL_TINT, 0.65)
			base_energy *= 0.45

	var min_energy: float = MIN_POWERED_NIGHT_ENERGY if is_power_online else MIN_BLACKOUT_AMBIENT_ENERGY
	if not is_power_online and (wrapped_hour < 6.0 or wrapped_hour >= 20.0):
		base_energy = minf(base_energy, MIN_BLACKOUT_AMBIENT_ENERGY)
	else:
		base_energy = maxf(base_energy, min_energy)

	_ambient_light.light_color = base_color
	_ambient_light.light_energy = base_energy

	# Smoothly sweep sun/moon azimuth while keeping an isometric-friendly downward pitch.
	var day_progress: float = clampf((wrapped_hour - 6.0) / 12.0, 0.0, 1.0)
	var yaw_deg: float = lerpf(-55.0, 55.0, day_progress)
	var sun_arc: float = sin(day_progress * PI)
	var pitch_deg: float = lerpf(-38.0, -60.0, sun_arc)
	_ambient_light.rotation_degrees = Vector3(pitch_deg, yaw_deg, 0.0)


## Returns all canonical room IDs currently bound to `OmniLight3D` nodes.
func get_tracked_room_ids() -> Array[String]:
	var ids: Array[String] = []
	for room_key in _room_lights.keys():
		ids.append(str(room_key))
	return ids


## Returns the bound `OmniLight3D` node for `room_id`, or `null` if unavailable.
func get_room_light(room_id: String) -> OmniLight3D:
	if not _room_lights.has(room_id):
		return null
	var entry: Dictionary = _room_lights[room_id]
	var light_node: Variant = entry.get("node", null)
	if light_node is OmniLight3D and is_instance_valid(light_node):
		return light_node
	return null


func _discover_world_lights() -> void:
	_ambient_light = null
	_room_lights.clear()

	if _house_world == null or not is_instance_valid(_house_world):
		return

	var dir_candidate: Node = _house_world.find_child("AmbientDirectionalLight", true, false)
	if dir_candidate is DirectionalLight3D:
		_ambient_light = dir_candidate

	var phase_index: int = 0
	var stack: Array[Node] = [_house_world]
	while not stack.is_empty():
		var current: Node = stack.pop_back()
		if current is OmniLight3D and current.is_in_group("room_light"):
			var room_id: String = _resolve_room_id(current)
			if not room_id.is_empty():
				var omni: OmniLight3D = current
				_room_lights[room_id] = {
					"node": omni,
					"color": omni.light_color,
					"energy": omni.light_energy,
					"range": omni.omni_range,
					"phase": float(phase_index) * 1.73,
				}
				phase_index += 1
		for child: Node in current.get_children():
			stack.append(child)


func _resolve_room_id(light_node: Node) -> String:
	if light_node.has_meta("room_id"):
		return str(light_node.get_meta("room_id"))
	var node_name: String = light_node.name
	if node_name.begins_with("Light_"):
		return node_name.substr(6)
	return ""


func _apply_all_room_lights() -> void:
	for room_key in _room_lights.keys():
		_apply_room_light(str(room_key))


func _apply_room_light(room_id: String) -> void:
	if not _room_lights.has(room_id):
		return

	var entry: Dictionary = _room_lights[room_id]
	var light_node: Variant = entry.get("node", null)
	if not (light_node is OmniLight3D) or not is_instance_valid(light_node):
		return

	var omni: OmniLight3D = light_node
	var base_color: Color = entry["color"]
	var base_energy: float = float(entry["energy"])
	var base_range: float = float(entry["range"])

	if is_power_online:
		omni.visible = true
		omni.light_color = base_color
		omni.light_energy = base_energy
		omni.omni_range = base_range
		return

	var has_candle: bool = _has_lit_candle(room_id)
	var has_flashlight: bool = _has_active_flashlight(room_id)

	if has_candle and has_flashlight:
		omni.visible = true
		omni.light_color = CANDLE_LIGHT_COLOR.lerp(FLASHLIGHT_LIGHT_COLOR, 0.45)
		omni.omni_range = base_range * 0.92
		omni.light_energy = _compute_candle_energy(float(entry["phase"])) + 0.35
	elif has_candle:
		omni.visible = true
		omni.light_color = CANDLE_LIGHT_COLOR
		omni.omni_range = base_range * CANDLE_RANGE_SCALE
		omni.light_energy = _compute_candle_energy(float(entry["phase"]))
	elif has_flashlight:
		omni.visible = true
		omni.light_color = FLASHLIGHT_LIGHT_COLOR
		omni.omni_range = base_range * 0.88
		omni.light_energy = _compute_flashlight_energy(float(entry["phase"]))
	else:
		omni.visible = false
		omni.light_energy = 0.0


func _update_offgrid_room_flicker() -> void:
	for room_key in _room_lights.keys():
		var room_id: String = str(room_key)
		var entry: Dictionary = _room_lights[room_id]
		var light_node: Variant = entry.get("node", null)
		if not (light_node is OmniLight3D) or not is_instance_valid(light_node):
			continue

		var omni: OmniLight3D = light_node
		var has_candle: bool = _has_lit_candle(room_id)
		var has_flashlight: bool = _has_active_flashlight(room_id)

		if has_candle and has_flashlight:
			if not omni.visible:
				_apply_room_light(room_id)
			else:
				omni.light_energy = _compute_candle_energy(float(entry["phase"])) + 0.35
		elif has_candle:
			if not omni.visible:
				_apply_room_light(room_id)
			else:
				omni.light_energy = _compute_candle_energy(float(entry["phase"]))
		elif has_flashlight:
			if not omni.visible:
				_apply_room_light(room_id)
			else:
				omni.light_energy = _compute_flashlight_energy(float(entry["phase"]))
		elif omni.visible:
			omni.visible = false
			omni.light_energy = 0.0


func _compute_candle_energy(phase: float) -> float:
	var t: float = _flicker_time * flicker_speed + phase
	var wave: float = sin(t) * 0.65 + sin(t * 2.37 + 1.1) * 0.35
	return maxf(0.15, CANDLE_BASE_ENERGY + wave * CANDLE_FLICKER_AMPLITUDE)


func _compute_flashlight_energy(phase: float) -> float:
	if _lighting_system == null or not is_instance_valid(_lighting_system):
		return FLASHLIGHT_BASE_ENERGY
	if _lighting_system.flashlight_battery_percent < FLASHLIGHT_LOW_BATTERY_THRESHOLD:
		var t: float = _flicker_time * (flicker_speed * 1.4) + phase
		var dip: float = 0.14 * maxf(0.0, sin(t) * sin(t * 3.1))
		return maxf(0.35, FLASHLIGHT_BASE_ENERGY * 0.78 - dip)
	return FLASHLIGHT_BASE_ENERGY


func _has_lit_candle(room_id: String) -> bool:
	if _lighting_system == null or not is_instance_valid(_lighting_system):
		return false
	return _lighting_system.has_lit_candle(room_id)


func _has_active_flashlight(room_id: String) -> bool:
	if _lighting_system == null or not is_instance_valid(_lighting_system):
		return false
	return (
		_lighting_system.flashlight_on
		and _lighting_system.flashlight_battery_percent > 0.0
		and _lighting_system.player_room_id == room_id
	)


func _sample_sky_color(hour: float) -> Color:
	if hour < 5.0:
		return COLOR_NIGHT
	if hour < 7.0:
		return COLOR_NIGHT.lerp(COLOR_DAWN, (hour - 5.0) / 2.0)
	if hour < 9.0:
		return COLOR_DAWN.lerp(COLOR_DAY, (hour - 7.0) / 2.0)
	if hour < 15.5:
		return COLOR_DAY
	if hour < 18.5:
		return COLOR_DAY.lerp(COLOR_AFTERNOON, (hour - 15.5) / 3.0)
	if hour < 20.0:
		return COLOR_AFTERNOON.lerp(COLOR_DUSK, (hour - 18.5) / 1.5)
	if hour < 21.5:
		return COLOR_DUSK.lerp(COLOR_NIGHT, (hour - 20.0) / 1.5)
	return COLOR_NIGHT


func _sample_sky_energy(hour: float) -> float:
	if hour < 5.0:
		return 0.16
	if hour < 7.0:
		return lerpf(0.16, 0.75, (hour - 5.0) / 2.0)
	if hour < 9.0:
		return lerpf(0.75, 1.12, (hour - 7.0) / 2.0)
	if hour < 15.5:
		return 1.12
	if hour < 18.5:
		return lerpf(1.12, 0.72, (hour - 15.5) / 3.0)
	if hour < 20.0:
		return lerpf(0.72, 0.28, (hour - 18.5) / 1.5)
	if hour < 21.5:
		return lerpf(0.28, 0.16, (hour - 20.0) / 1.5)
	return 0.16


func _sync_from_autoloads() -> void:
	var event_manager := _get_event_manager()
	if event_manager != null:
		is_power_online = bool(event_manager.get("is_power_online"))
		var weather_val: Variant = event_manager.get("current_weather")
		if weather_val != null and not str(weather_val).is_empty():
			current_weather = str(weather_val)
	elif _lighting_system != null and is_instance_valid(_lighting_system):
		is_power_online = _lighting_system.is_power_grid_online


func _connect_autoload_signals() -> void:
	var game_manager := _get_game_manager()
	if game_manager != null and game_manager.has_signal("session_reset"):
		var reset_cb := Callable(self, "_on_session_reset")
		if not game_manager.is_connected("session_reset", reset_cb):
			game_manager.connect("session_reset", reset_cb)

	var event_manager := _get_event_manager()
	if event_manager != null:
		if event_manager.has_signal("power_grid_changed"):
			var power_cb := Callable(self, "_on_power_grid_changed")
			if not event_manager.is_connected("power_grid_changed", power_cb):
				event_manager.connect("power_grid_changed", power_cb)
		if event_manager.has_signal("weather_changed"):
			var weather_cb := Callable(self, "_on_weather_changed")
			if not event_manager.is_connected("weather_changed", weather_cb):
				event_manager.connect("weather_changed", weather_cb)
		if event_manager.has_signal("event_triggered"):
			var event_cb := Callable(self, "_on_event_triggered")
			if not event_manager.is_connected("event_triggered", event_cb):
				event_manager.connect("event_triggered", event_cb)

	var time_manager := _get_time_manager()
	if time_manager != null and time_manager.has_signal("minute_passed"):
		var minute_cb := Callable(self, "_on_minute_passed")
		if not time_manager.is_connected("minute_passed", minute_cb):
			time_manager.connect("minute_passed", minute_cb)


func _connect_lighting_system_signals() -> void:
	if _lighting_system == null or not is_instance_valid(_lighting_system):
		return

	var room_cb := Callable(self, "_on_room_lighting_changed")
	if not _lighting_system.room_lighting_changed.is_connected(room_cb):
		_lighting_system.room_lighting_changed.connect(room_cb)

	var candle_cb := Callable(self, "_on_candle_extinguished")
	if not _lighting_system.candle_extinguished.is_connected(candle_cb):
		_lighting_system.candle_extinguished.connect(candle_cb)

	var flash_cb := Callable(self, "_on_flashlight_battery_changed")
	if not _lighting_system.flashlight_battery_changed.is_connected(flash_cb):
		_lighting_system.flashlight_battery_changed.connect(flash_cb)


func _disconnect_lighting_system_signals() -> void:
	if _lighting_system == null or not is_instance_valid(_lighting_system):
		return

	var room_cb := Callable(self, "_on_room_lighting_changed")
	if _lighting_system.room_lighting_changed.is_connected(room_cb):
		_lighting_system.room_lighting_changed.disconnect(room_cb)

	var candle_cb := Callable(self, "_on_candle_extinguished")
	if _lighting_system.candle_extinguished.is_connected(candle_cb):
		_lighting_system.candle_extinguished.disconnect(candle_cb)

	var flash_cb := Callable(self, "_on_flashlight_battery_changed")
	if _lighting_system.flashlight_battery_changed.is_connected(flash_cb):
		_lighting_system.flashlight_battery_changed.disconnect(flash_cb)


func _on_session_reset() -> void:
	is_power_online = true
	current_weather = WEATHER_CLEAR
	_last_applied_hour = -1.0
	refresh_all_lights()


func _on_power_grid_changed(online: bool) -> void:
	set_power_grid_online(online)


func _on_weather_changed(weather_state: String) -> void:
	set_weather_state(weather_state)


func _on_event_triggered(event_id: String, _payload: Dictionary) -> void:
	if event_id == EVENT_POWER_OUTAGE:
		set_power_grid_online(false)


func _on_minute_passed(_total_minutes: int) -> void:
	var time_manager := _get_time_manager()
	if time_manager != null:
		update_day_night_cycle(_get_hour_of_day_from_manager(time_manager))


func _on_room_lighting_changed(room_id: String, _is_lit: bool) -> void:
	if _room_lights.has(room_id):
		_apply_room_light(room_id)
	else:
		_apply_all_room_lights()


func _on_candle_extinguished(room_id: String, _reason: String) -> void:
	if _room_lights.has(room_id):
		_apply_room_light(room_id)


func _on_flashlight_battery_changed(_battery_percent: float, _is_on: bool) -> void:
	_apply_all_room_lights()


func _get_hour_of_day_from_manager(time_manager: Node) -> float:
	var elapsed_minutes: float = float(time_manager.get("elapsed_virtual_minutes"))
	return fposmod(elapsed_minutes / 60.0, 24.0)


func _get_game_manager() -> Node:
	return get_node_or_null("/root/GameManager")


func _get_event_manager() -> Node:
	return get_node_or_null("/root/EventManager")


func _get_time_manager() -> Node:
	return get_node_or_null("/root/TimeManager")
