class_name Weather3DController
extends Node3D
## Controls lightweight 3D weather particles (GL Compatibility) and exterior crisis visuals.
##
## Implements Stage 3B (T3B.3) per `docs/CONTRACTS.md` and GDD Section 7:
## - Drives `CPUParticles3D` emitters for light rain, severe windstorm (D1 22:00), and
##   acid/torrential rain (D2 08:00) in response to `EventManager.weather_changed`.
## - Smoothly animates `LakeWaterPlane` (group `lake_water`) from `Y = -0.25` to `Y = +0.06`
##   (reaching the veranda edge) when the D2 23:00 lake overflow fires.
## - Displays a lockdown barricade visual on `YardGate` (group `yard_gate`) at D1 01:00.

signal weather_visual_changed(weather_state: String)
signal lake_overflow_animation_started()
signal yard_gate_lockdown_changed(is_locked: bool)

const WEATHER_CLEAR: String = "clear"
const WEATHER_LIGHT_RAIN: String = "light_rain"
const WEATHER_WINDSTORM: String = "windstorm"
const WEATHER_TORRENTIAL_RAIN: String = "torrential_rain"

const EVENT_CRISIS_LOCKDOWN: String = "D1_0100_CRISIS_LOCKDOWN"
const EVENT_LAKE_OVERFLOW: String = "D2_2300_LAKE_OVERFLOW"

const LAKE_BASE_Y: float = -0.25
const LAKE_FLOODED_Y: float = 0.06
const LAKE_WAVE_AMPLITUDE: float = 0.008
const LAKE_WAVE_SPEED: float = 1.6

@export var lake_rise_duration_sec: float = 8.0

@onready var _light_rain_particles: CPUParticles3D = get_node_or_null("LightRainParticles")
@onready var _windstorm_particles: CPUParticles3D = get_node_or_null("WindstormParticles")
@onready var _torrential_rain_particles: CPUParticles3D = get_node_or_null("TorrentialRainParticles")
@onready var _rain_splash_particles: CPUParticles3D = get_node_or_null("RainSplashParticles")

var current_weather: String = WEATHER_CLEAR
var is_lake_overflowing: bool = false
var is_yard_gate_locked: bool = false

var _house_world: Node3D = null
var _lake_water_node: Node3D = null
var _yard_gate_node: Node3D = null
var _gate_barricade_node: Node3D = null
var _lake_tween: Tween = null
var _is_lake_rising: bool = false
var _elapsed_time: float = 0.0


func _ready() -> void:
	_connect_autoload_signals()
	_discover_world_targets()
	_sync_from_autoloads()


func _process(delta: float) -> void:
	_elapsed_time += delta

	# Subtle wind gust modulation on windstorm particles.
	if current_weather == WEATHER_WINDSTORM and _windstorm_particles != null and _windstorm_particles.emitting:
		var gust: float = 1.0 + 0.25 * sin(_elapsed_time * 1.9) + 0.15 * sin(_elapsed_time * 4.3)
		_windstorm_particles.speed_scale = clampf(gust, 0.75, 1.45)
	elif _windstorm_particles != null:
		_windstorm_particles.speed_scale = 1.0

	# Gentle water surface ripple once the lake has risen to the veranda edge.
	if is_lake_overflowing and not _is_lake_rising and _lake_water_node != null and is_instance_valid(_lake_water_node):
		var pos: Vector3 = _lake_water_node.position
		pos.y = LAKE_FLOODED_Y + sin(_elapsed_time * LAKE_WAVE_SPEED) * LAKE_WAVE_AMPLITUDE
		_lake_water_node.position = pos


## Binds this weather controller to a `HouseWorld` instance so it can drive `LakeWaterPlane` and `YardGate`.
func bind_world(house_world: Node3D) -> void:
	_house_world = house_world
	_gate_barricade_node = null
	_discover_world_targets()
	_sync_from_autoloads()


## Switches active 3D particle emitters for `"clear"`, `"light_rain"`, `"windstorm"`, or `"torrential_rain"`.
func set_weather(weather_state: String) -> void:
	var normalized: String = _normalize_weather_state(weather_state)
	current_weather = normalized

	var emit_light_rain: bool = false
	var emit_windstorm: bool = false
	var emit_torrential: bool = false
	var emit_splashes: bool = false

	match normalized:
		WEATHER_CLEAR:
			pass
		WEATHER_LIGHT_RAIN:
			emit_light_rain = true
		WEATHER_WINDSTORM:
			emit_light_rain = true
			emit_windstorm = true
		WEATHER_TORRENTIAL_RAIN:
			emit_torrential = true
			emit_windstorm = true
			emit_splashes = true

	_set_emitter_active(_light_rain_particles, emit_light_rain)
	_set_emitter_active(_windstorm_particles, emit_windstorm)
	_set_emitter_active(_torrential_rain_particles, emit_torrential)
	_set_emitter_active(_rain_splash_particles, emit_splashes)

	weather_visual_changed.emit(current_weather)


## Smoothly raises `LakeWaterPlane` from `Y = -0.25` to `Y = +0.06` (or immediately if `instant = true`).
func trigger_lake_overflow(instant: bool = false) -> void:
	_ensure_world_targets()
	is_lake_overflowing = true

	if _lake_water_node == null or not is_instance_valid(_lake_water_node):
		lake_overflow_animation_started.emit()
		return

	if _lake_tween != null and _lake_tween.is_valid():
		_lake_tween.kill()
		_lake_tween = null

	if instant or lake_rise_duration_sec <= 0.0 or not is_inside_tree():
		_is_lake_rising = false
		var pos: Vector3 = _lake_water_node.position
		pos.y = LAKE_FLOODED_Y
		_lake_water_node.position = pos
		lake_overflow_animation_started.emit()
		return

	_is_lake_rising = true
	_lake_tween = create_tween()
	_lake_tween.set_trans(Tween.TRANS_SINE)
	_lake_tween.set_ease(Tween.EASE_IN_OUT)
	_lake_tween.tween_property(_lake_water_node, "position:y", LAKE_FLOODED_Y, lake_rise_duration_sec)
	_lake_tween.tween_callback(_on_lake_rise_finished)
	lake_overflow_animation_started.emit()


## Toggles the D1 01:00 crisis lockdown barricade visual on `YardGate`.
func set_yard_gate_locked_visual(locked: bool) -> void:
	_ensure_world_targets()
	is_yard_gate_locked = locked

	if _yard_gate_node != null and is_instance_valid(_yard_gate_node):
		var barricade := _get_or_create_gate_barricade()
		if barricade != null:
			barricade.visible = locked

	yard_gate_lockdown_changed.emit(locked)


## Resets all weather emitters, lake water height, and yard gate lockdown visuals for a new session.
func reset_weather_and_world_visuals() -> void:
	if _lake_tween != null and _lake_tween.is_valid():
		_lake_tween.kill()
		_lake_tween = null

	_is_lake_rising = false
	is_lake_overflowing = false
	set_weather(WEATHER_CLEAR)
	set_yard_gate_locked_visual(false)

	_ensure_world_targets()
	if _lake_water_node != null and is_instance_valid(_lake_water_node):
		var pos: Vector3 = _lake_water_node.position
		pos.y = LAKE_BASE_Y
		_lake_water_node.position = pos


func _on_lake_rise_finished() -> void:
	_is_lake_rising = false


func _normalize_weather_state(weather_state: String) -> String:
	var lowered: String = weather_state.strip_edges().to_lower()
	match lowered:
		"", "clear", "none", "sunny":
			return WEATHER_CLEAR
		"light_rain", "rain", "drizzle":
			return WEATHER_LIGHT_RAIN
		"windstorm", "wind", "gale":
			return WEATHER_WINDSTORM
		"torrential_rain", "acid_rain", "storm", "heavy_rain":
			return WEATHER_TORRENTIAL_RAIN
		_:
			return WEATHER_CLEAR


func _set_emitter_active(emitter: CPUParticles3D, active: bool) -> void:
	if emitter == null or not is_instance_valid(emitter):
		return
	emitter.emitting = active


func _discover_world_targets() -> void:
	_lake_water_node = null
	_yard_gate_node = null

	if _house_world != null and is_instance_valid(_house_world):
		_lake_water_node = _find_node_in_group_under(_house_world, "lake_water")
		_yard_gate_node = _find_node_in_group_under(_house_world, "yard_gate")

	if _lake_water_node == null and is_inside_tree():
		var candidate: Node = get_tree().get_first_node_in_group("lake_water")
		if candidate is Node3D:
			_lake_water_node = candidate

	if _yard_gate_node == null and is_inside_tree():
		var gate_candidate: Node = get_tree().get_first_node_in_group("yard_gate")
		if gate_candidate is Node3D:
			_yard_gate_node = gate_candidate


func _ensure_world_targets() -> void:
	if _lake_water_node == null or not is_instance_valid(_lake_water_node) or _yard_gate_node == null or not is_instance_valid(_yard_gate_node):
		_discover_world_targets()


func _find_node_in_group_under(root: Node, group_name: StringName) -> Node3D:
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var current: Node = stack.pop_back()
		if current is Node3D and current.is_in_group(group_name):
			return current
		for child: Node in current.get_children():
			stack.append(child)
	return null


func _get_or_create_gate_barricade() -> Node3D:
	if _gate_barricade_node != null and is_instance_valid(_gate_barricade_node):
		return _gate_barricade_node
	if _yard_gate_node == null or not is_instance_valid(_yard_gate_node):
		return null

	var existing: Node = _yard_gate_node.get_node_or_null("LockdownBarricade")
	if existing is Node3D:
		_gate_barricade_node = existing
		return _gate_barricade_node

	var barricade := Node3D.new()
	barricade.name = "LockdownBarricade"
	barricade.visible = false

	# Hazard caution tape / civil defense lockdown beam across the metal gate.
	var tape_mat := StandardMaterial3D.new()
	tape_mat.albedo_color = Color(0.95, 0.72, 0.10, 1.0)
	tape_mat.roughness = 0.65

	var warning_mat := StandardMaterial3D.new()
	warning_mat.albedo_color = Color(0.86, 0.16, 0.14, 1.0)
	warning_mat.emission_enabled = true
	warning_mat.emission = Color(0.9, 0.18, 0.12, 1.0)
	warning_mat.emission_energy_multiplier = 0.8

	var upper_beam := MeshInstance3D.new()
	upper_beam.name = "CautionBeamUpper"
	var upper_mesh := BoxMesh.new()
	upper_mesh.size = Vector3(0.32, 0.18, 3.7)
	upper_mesh.material = tape_mat
	upper_beam.mesh = upper_mesh
	upper_beam.position = Vector3(0.0, 0.25, 0.0)
	upper_beam.rotation_degrees = Vector3(6.0, 0.0, 0.0)
	barricade.add_child(upper_beam)

	var lower_beam := MeshInstance3D.new()
	lower_beam.name = "CautionBeamLower"
	var lower_mesh := BoxMesh.new()
	lower_mesh.size = Vector3(0.32, 0.18, 3.7)
	lower_mesh.material = tape_mat
	lower_beam.mesh = lower_mesh
	lower_beam.position = Vector3(0.0, -0.25, 0.0)
	lower_beam.rotation_degrees = Vector3(-6.0, 0.0, 0.0)
	barricade.add_child(lower_beam)

	var seal_plate := MeshInstance3D.new()
	seal_plate.name = "LockdownSign"
	var sign_mesh := BoxMesh.new()
	sign_mesh.size = Vector3(0.36, 0.45, 0.75)
	sign_mesh.material = warning_mat
	seal_plate.mesh = sign_mesh
	seal_plate.position = Vector3(0.0, 0.0, 0.0)
	barricade.add_child(seal_plate)

	_yard_gate_node.add_child(barricade)
	_gate_barricade_node = barricade
	return _gate_barricade_node


func _sync_from_autoloads() -> void:
	var event_manager := _get_event_manager()
	if event_manager != null:
		var weather_val: Variant = event_manager.get("current_weather")
		if weather_val != null:
			set_weather(str(weather_val))
		else:
			set_weather(WEATHER_CLEAR)

		if bool(event_manager.get("is_lake_overflowing")):
			trigger_lake_overflow(true)

		if event_manager.has_method("has_event_triggered"):
			if bool(event_manager.call("has_event_triggered", EVENT_CRISIS_LOCKDOWN)):
				set_yard_gate_locked_visual(true)
			if bool(event_manager.call("has_event_triggered", EVENT_LAKE_OVERFLOW)) and not is_lake_overflowing:
				trigger_lake_overflow(true)
	else:
		set_weather(WEATHER_CLEAR)

	var time_manager := _get_time_manager()
	if time_manager != null and not bool(time_manager.get("is_d0")):
		set_yard_gate_locked_visual(true)


func _connect_autoload_signals() -> void:
	var game_manager := _get_game_manager()
	if game_manager != null and game_manager.has_signal("session_reset"):
		var reset_cb := Callable(self, "reset_weather_and_world_visuals")
		if not game_manager.is_connected("session_reset", reset_cb):
			game_manager.connect("session_reset", reset_cb)

	var event_manager := _get_event_manager()
	if event_manager != null:
		if event_manager.has_signal("weather_changed"):
			var weather_cb := Callable(self, "_on_weather_changed")
			if not event_manager.is_connected("weather_changed", weather_cb):
				event_manager.connect("weather_changed", weather_cb)

		if event_manager.has_signal("lake_overflow_started"):
			var lake_cb := Callable(self, "_on_lake_overflow_started")
			if not event_manager.is_connected("lake_overflow_started", lake_cb):
				event_manager.connect("lake_overflow_started", lake_cb)

		if event_manager.has_signal("lake_overflow_triggered"):
			var lake_alias_cb := Callable(self, "_on_lake_overflow_started")
			if not event_manager.is_connected("lake_overflow_triggered", lake_alias_cb):
				event_manager.connect("lake_overflow_triggered", lake_alias_cb)

		if event_manager.has_signal("event_triggered"):
			var event_cb := Callable(self, "_on_event_triggered")
			if not event_manager.is_connected("event_triggered", event_cb):
				event_manager.connect("event_triggered", event_cb)

	var time_manager := _get_time_manager()
	if time_manager != null and time_manager.has_signal("crisis_started"):
		var crisis_cb := Callable(self, "_on_crisis_started")
		if not time_manager.is_connected("crisis_started", crisis_cb):
			time_manager.connect("crisis_started", crisis_cb)


func _on_weather_changed(weather_state: String) -> void:
	set_weather(weather_state)


func _on_lake_overflow_started() -> void:
	if not is_lake_overflowing:
		trigger_lake_overflow(false)


func _on_crisis_started() -> void:
	set_yard_gate_locked_visual(true)


func _on_event_triggered(event_id: String, _payload: Dictionary) -> void:
	if event_id == EVENT_CRISIS_LOCKDOWN:
		set_yard_gate_locked_visual(true)
	elif event_id == EVENT_LAKE_OVERFLOW and not is_lake_overflowing:
		trigger_lake_overflow(false)


func _get_game_manager() -> Node:
	return get_node_or_null("/root/GameManager")


func _get_event_manager() -> Node:
	return get_node_or_null("/root/EventManager")


func _get_time_manager() -> Node:
	return get_node_or_null("/root/TimeManager")
