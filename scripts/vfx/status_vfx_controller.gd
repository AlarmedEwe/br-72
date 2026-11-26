class_name StatusVFXController
extends CanvasLayer
## Drives the critical survival status post-process overlay (`status_postprocess.gdshader`).
##
## Connects to `SurvivalVitals`, `GameManager`, and `EventManager` signals to smoothly
## interpolate normalized shader uniforms (`blur_amount`, `shake_amount`, `blackout_amount`,
## `panic_amount`) and execute the 2-second micro-blackout routine on critical fatigue.

signal micro_blackout_started(duration_sec: float)
signal micro_blackout_finished()

## Thresholds matching GDD Section 4 and CONTRACTS Section 4.1.
const THIRST_BLUR_THRESHOLD: float = 15.0
const TEMP_SHAKE_THRESHOLD: float = 30.0
const TEMP_HYPOTHERMIA_FLOOR: float = 10.0
const FATIGUE_BLACKOUT_THRESHOLD: float = 15.0
const STRESS_PANIC_THRESHOLD: float = 80.0

## Canonical status names emitted by `SurvivalVitals.critical_status_changed`.
const STATUS_THIRST_BLUR: String = "thirst_blur"
const STATUS_COLD_SHIVER: String = "cold_shiver"
const STATUS_FATIGUE_BLACKOUT: String = "fatigue_blackout"
const STATUS_STRESS_PANIC: String = "stress_panic"

const PARAM_BLUR: StringName = &"blur_amount"
const PARAM_SHAKE: StringName = &"shake_amount"
const PARAM_BLACKOUT: StringName = &"blackout_amount"
const PARAM_PANIC: StringName = &"panic_amount"

const ACTIVE_EPSILON: float = 0.001

@export var survival_vitals_path: NodePath
@export_range(0.5, 15.0, 0.1) var interpolation_speed: float = 3.5
@export_range(0.5, 5.0, 0.1) var default_blackout_duration: float = 2.0
@export_range(0.0, 0.4, 0.01) var drowsy_blackout_floor: float = 0.16
@export_range(0.1, 3.0, 0.05) var panic_pulse_decay_rate: float = 0.75

@onready var _post_process_rect: ColorRect = $PostProcessRect

var _shader_material: ShaderMaterial = null
var _bound_vitals: Node = null

## Target intensities derived from vitals & critical status flags.
var _target_blur: float = 0.0
var _target_shake: float = 0.0
var _target_drowsy_blackout: float = 0.0
var _target_panic: float = 0.0

## Current smoothed intensities written to the shader every frame.
var _current_blur: float = 0.0
var _current_shake: float = 0.0
var _current_blackout: float = 0.0
var _current_panic: float = 0.0

## Transient panic pulse (e.g. sudden veranda knocking).
var _panic_pulse: float = 0.0

## Micro-blackout routine state machine.
var _blackout_active: bool = false
var _blackout_elapsed: float = 0.0
var _blackout_duration: float = 2.0

## Critical status flags used as floor guarantees even before continuous updates arrive.
var _critical_flags: Dictionary = {
	STATUS_THIRST_BLUR: false,
	STATUS_COLD_SHIVER: false,
	STATUS_FATIGUE_BLACKOUT: false,
	STATUS_STRESS_PANIC: false,
}


func _ready() -> void:
	if _post_process_rect != null and _post_process_rect.material is ShaderMaterial:
		_shader_material = _post_process_rect.material as ShaderMaterial

	_connect_autoloads()

	if not survival_vitals_path.is_empty():
		var vitals_node := get_node_or_null(survival_vitals_path)
		if vitals_node != null:
			bind_vitals(vitals_node)

	_apply_shader_uniforms()


func _exit_tree() -> void:
	unbind_vitals()
	_disconnect_autoloads()


func _process(delta: float) -> void:
	if _is_game_paused():
		return

	var smooth_weight: float = 1.0 - exp(-interpolation_speed * delta)

	# Decay transient panic pulse.
	if _panic_pulse > 0.0:
		_panic_pulse = maxf(0.0, _panic_pulse - panic_pulse_decay_rate * delta)

	# Advance 2-second micro-blackout envelope when active.
	var blackout_override: float = 0.0
	if _blackout_active:
		_blackout_elapsed += delta
		blackout_override = _evaluate_blackout_curve(_blackout_elapsed, _blackout_duration)
		if _blackout_elapsed >= _blackout_duration:
			_blackout_active = false
			_blackout_elapsed = 0.0
			blackout_override = 0.0
			micro_blackout_finished.emit()

	var effective_panic_target: float = clampf(maxf(_target_panic, _panic_pulse), 0.0, 1.0)

	_current_blur = _approach(_current_blur, _target_blur, smooth_weight)
	_current_shake = _approach(_current_shake, _target_shake, smooth_weight)
	_current_panic = _approach(_current_panic, effective_panic_target, smooth_weight)

	if _blackout_active:
		_current_blackout = maxf(blackout_override, _target_drowsy_blackout)
	else:
		_current_blackout = _approach(_current_blackout, _target_drowsy_blackout, smooth_weight)

	_apply_shader_uniforms()


## Binds this VFX controller to a `SurvivalVitals` node using contract signal names.
func bind_vitals(vitals: Node) -> void:
	if _bound_vitals == vitals:
		return

	unbind_vitals()
	_bound_vitals = vitals

	if _bound_vitals == null:
		return

	if _bound_vitals.has_signal("vitals_changed"):
		_bound_vitals.connect("vitals_changed", _on_vitals_changed)
	if _bound_vitals.has_signal("critical_status_changed"):
		_bound_vitals.connect("critical_status_changed", _on_critical_status_changed)
	if _bound_vitals.has_signal("micro_blackout_triggered"):
		_bound_vitals.connect("micro_blackout_triggered", _on_micro_blackout_triggered)

	# Sync initial values if the vitals node already exposes them.
	if _has_vital_properties(_bound_vitals):
		_on_vitals_changed(
			float(_bound_vitals.get("thirst")),
			float(_bound_vitals.get("hunger")),
			float(_bound_vitals.get("temperature")),
			float(_bound_vitals.get("fatigue")),
			float(_bound_vitals.get("stress"))
		)


## Disconnects from the currently bound `SurvivalVitals` node, if any.
func unbind_vitals() -> void:
	if _bound_vitals == null or not is_instance_valid(_bound_vitals):
		_bound_vitals = null
		return

	if _bound_vitals.has_signal("vitals_changed") and _bound_vitals.is_connected("vitals_changed", _on_vitals_changed):
		_bound_vitals.disconnect("vitals_changed", _on_vitals_changed)
	if _bound_vitals.has_signal("critical_status_changed") and _bound_vitals.is_connected("critical_status_changed", _on_critical_status_changed):
		_bound_vitals.disconnect("critical_status_changed", _on_critical_status_changed)
	if _bound_vitals.has_signal("micro_blackout_triggered") and _bound_vitals.is_connected("micro_blackout_triggered", _on_micro_blackout_triggered):
		_bound_vitals.disconnect("micro_blackout_triggered", _on_micro_blackout_triggered)

	_bound_vitals = null


## Starts the micro-blackout visual sequence (default 2.0 seconds total).
func trigger_micro_blackout(duration_sec: float = -1.0) -> void:
	var resolved_duration: float = duration_sec if duration_sec > 0.0 else default_blackout_duration
	_blackout_duration = maxf(0.25, resolved_duration)
	_blackout_elapsed = 0.0
	_blackout_active = true
	micro_blackout_started.emit(_blackout_duration)


## Triggers a short-lived panic visual spike (chromatic aberration + vignette pulse).
func trigger_panic_pulse(strength: float = 0.65) -> void:
	_panic_pulse = maxf(_panic_pulse, clampf(strength, 0.0, 1.0))


## Resets all VFX targets, smoothed values, and active routines back to neutral.
func reset_vfx() -> void:
	_target_blur = 0.0
	_target_shake = 0.0
	_target_drowsy_blackout = 0.0
	_target_panic = 0.0
	_current_blur = 0.0
	_current_shake = 0.0
	_current_blackout = 0.0
	_current_panic = 0.0
	_panic_pulse = 0.0
	_blackout_active = false
	_blackout_elapsed = 0.0
	for key in _critical_flags.keys():
		_critical_flags[key] = false
	_apply_shader_uniforms()


## Returns the current normalized shader intensities for debugging or automated tests.
func get_current_intensities() -> Dictionary:
	return {
		"blur_amount": _current_blur,
		"shake_amount": _current_shake,
		"blackout_amount": _current_blackout,
		"panic_amount": _current_panic,
	}


func _on_vitals_changed(
	thirst: float,
	_hunger: float,
	temperature: float,
	fatigue: float,
	stress: float
) -> void:
	# Thirst < 15%: blurred vision ramps from 0.30 to 1.0 as thirst approaches 0%.
	if thirst < THIRST_BLUR_THRESHOLD:
		var t_ratio: float = clampf((THIRST_BLUR_THRESHOLD - thirst) / THIRST_BLUR_THRESHOLD, 0.0, 1.0)
		_target_blur = lerpf(0.30, 1.0, t_ratio)
	else:
		_target_blur = 0.30 if _critical_flags[STATUS_THIRST_BLUR] else 0.0

	# Temperature < 30%: shivering screen shake ramps from 0.25 to 1.0 down to 10% hypothermia.
	if temperature < TEMP_SHAKE_THRESHOLD:
		var temp_span: float = maxf(1.0, TEMP_SHAKE_THRESHOLD - TEMP_HYPOTHERMIA_FLOOR)
		var c_ratio: float = clampf((TEMP_SHAKE_THRESHOLD - temperature) / temp_span, 0.0, 1.0)
		_target_shake = lerpf(0.25, 1.0, c_ratio)
	else:
		_target_shake = 0.25 if _critical_flags[STATUS_COLD_SHIVER] else 0.0

	# Fatigue < 15%: heavy drowsy eyelid vignette floor between 2s micro-blackouts.
	if fatigue < FATIGUE_BLACKOUT_THRESHOLD:
		var f_ratio: float = clampf((FATIGUE_BLACKOUT_THRESHOLD - fatigue) / FATIGUE_BLACKOUT_THRESHOLD, 0.0, 1.0)
		_target_drowsy_blackout = lerpf(drowsy_blackout_floor * 0.6, drowsy_blackout_floor, f_ratio)
	else:
		_target_drowsy_blackout = drowsy_blackout_floor if _critical_flags[STATUS_FATIGUE_BLACKOUT] else 0.0

	# Stress > 80%: chromatic aberration + pulsing vignette ramps from 0.30 to 1.0 at 100%.
	if stress > STRESS_PANIC_THRESHOLD:
		var s_span: float = maxf(1.0, 100.0 - STRESS_PANIC_THRESHOLD)
		var s_ratio: float = clampf((stress - STRESS_PANIC_THRESHOLD) / s_span, 0.0, 1.0)
		_target_panic = lerpf(0.30, 1.0, s_ratio)
	else:
		_target_panic = 0.30 if _critical_flags[STATUS_STRESS_PANIC] else 0.0


func _on_critical_status_changed(status_name: String, is_active: bool) -> void:
	if not _critical_flags.has(status_name):
		return

	_critical_flags[status_name] = is_active

	match status_name:
		STATUS_THIRST_BLUR:
			if is_active:
				_target_blur = maxf(_target_blur, 0.30)
			else:
				_target_blur = 0.0
		STATUS_COLD_SHIVER:
			if is_active:
				_target_shake = maxf(_target_shake, 0.25)
			else:
				_target_shake = 0.0
		STATUS_FATIGUE_BLACKOUT:
			if is_active:
				_target_drowsy_blackout = maxf(_target_drowsy_blackout, drowsy_blackout_floor)
			else:
				_target_drowsy_blackout = 0.0
		STATUS_STRESS_PANIC:
			if is_active:
				_target_panic = maxf(_target_panic, 0.30)
			else:
				_target_panic = 0.0


func _on_micro_blackout_triggered(duration_sec: float) -> void:
	trigger_micro_blackout(duration_sec)


func _on_session_reset() -> void:
	reset_vfx()


func _on_veranda_knocking_triggered() -> void:
	trigger_panic_pulse(0.70)


func _evaluate_blackout_curve(elapsed: float, duration: float) -> float:
	if duration <= 0.0:
		return 0.0
	var p: float = clampf(elapsed / duration, 0.0, 1.0)
	# 0.00..0.18: rapid eyelid closure -> 0.18..0.70: full darkness -> 0.70..1.00: disoriented recovery.
	if p < 0.18:
		return smoothstep(0.0, 0.18, p)
	if p < 0.70:
		return 1.0
	return 1.0 - smoothstep(0.70, 1.0, p)


func _approach(current: float, target: float, weight: float) -> float:
	var next_val: float = lerpf(current, target, clampf(weight, 0.0, 1.0))
	if absf(next_val - target) <= 0.0005:
		return target
	return next_val


func _apply_shader_uniforms() -> void:
	if _shader_material == null or _post_process_rect == null:
		return

	var has_active_effect: bool = (
		_current_blur > ACTIVE_EPSILON
		or _current_shake > ACTIVE_EPSILON
		or _current_blackout > ACTIVE_EPSILON
		or _current_panic > ACTIVE_EPSILON
	)
	_post_process_rect.visible = has_active_effect

	_shader_material.set_shader_parameter(PARAM_BLUR, _current_blur)
	_shader_material.set_shader_parameter(PARAM_SHAKE, _current_shake)
	_shader_material.set_shader_parameter(PARAM_BLACKOUT, _current_blackout)
	_shader_material.set_shader_parameter(PARAM_PANIC, _current_panic)


func _connect_autoloads() -> void:
	var game_manager := get_node_or_null("/root/GameManager")
	if game_manager != null and game_manager.has_signal("session_reset"):
		if not game_manager.is_connected("session_reset", _on_session_reset):
			game_manager.connect("session_reset", _on_session_reset)

	var event_manager := get_node_or_null("/root/EventManager")
	if event_manager != null and event_manager.has_signal("veranda_knocking_triggered"):
		if not event_manager.is_connected("veranda_knocking_triggered", _on_veranda_knocking_triggered):
			event_manager.connect("veranda_knocking_triggered", _on_veranda_knocking_triggered)


func _disconnect_autoloads() -> void:
	var game_manager := get_node_or_null("/root/GameManager")
	if game_manager != null and game_manager.has_signal("session_reset"):
		if game_manager.is_connected("session_reset", _on_session_reset):
			game_manager.disconnect("session_reset", _on_session_reset)

	var event_manager := get_node_or_null("/root/EventManager")
	if event_manager != null and event_manager.has_signal("veranda_knocking_triggered"):
		if event_manager.is_connected("veranda_knocking_triggered", _on_veranda_knocking_triggered):
			event_manager.disconnect("veranda_knocking_triggered", _on_veranda_knocking_triggered)


func _is_game_paused() -> bool:
	var game_manager := get_node_or_null("/root/GameManager")
	if game_manager != null and bool(game_manager.get("is_paused")):
		return true
	return false


func _has_vital_properties(node: Node) -> bool:
	return (
		node.get("thirst") != null
		and node.get("hunger") != null
		and node.get("temperature") != null
		and node.get("fatigue") != null
		and node.get("stress") != null
	)
