extends Node
## Unified simulation clock from Day 0 (07:00) through Day 4 (01:00) — 90 virtual hours total.
##
## Registered as Autoload singleton `TimeManager`.
## Drives continuous time progression, speed multipliers (1x / 4x / 8x), instant expedition
## time skips, hourly/minute signals, the D1 01:00 crisis transition, and the D4 01:00 victory trigger.

signal minute_passed(total_minutes: int)
signal hour_passed(total_hours: int, display_time: String)
signal day_phase_changed(is_d0: bool)
signal crisis_started()
signal time_scale_changed(new_scale: float)

const REAL_SECONDS_PER_GAME_HOUR: float = 25.0
const D0_START_HOUR: int = 7 ## Starts at 07:00 on Day 0
const CRISIS_TRIGGER_HOUR: int = 25 ## D1 01:00 (18h after D0 07:00)
const TOTAL_GAME_HOURS: int = 97 ## D4 01:00 (18h D0 + 72h Isolation)
const MAX_VIRTUAL_MINUTES: float = float(TOTAL_GAME_HOURS) * 60.0

const SCALE_NORMAL: float = 1.0
const SCALE_REST_SOFA: float = 4.0
const SCALE_SLEEP_BED: float = 8.0

var elapsed_virtual_minutes: float = float(D0_START_HOUR) * 60.0
var time_scale: float = SCALE_NORMAL
var is_d0: bool = true
var last_emitted_hour: int = D0_START_HOUR

var _last_emitted_minute: int = D0_START_HOUR * 60
var _is_clock_paused: bool = false
var _victory_triggered: bool = false


func _ready() -> void:
	if GameManager != null and not GameManager.session_reset.is_connected(reset_clock):
		GameManager.session_reset.connect(reset_clock)


func _process(delta: float) -> void:
	if not _can_advance_time():
		return
	if time_scale <= 0.0:
		return

	var minutes_per_second: float = 60.0 / REAL_SECONDS_PER_GAME_HOUR
	elapsed_virtual_minutes = minf(
		elapsed_virtual_minutes + delta * minutes_per_second * time_scale,
		MAX_VIRTUAL_MINUTES
	)
	_check_timeline_events()


## Resets the clock back to Day 0, 07:00, with 1.0x speed.
func reset_clock() -> void:
	var previous_scale: float = time_scale
	var was_d0: bool = is_d0

	elapsed_virtual_minutes = float(D0_START_HOUR) * 60.0
	time_scale = SCALE_NORMAL
	is_d0 = true
	last_emitted_hour = D0_START_HOUR
	_last_emitted_minute = D0_START_HOUR * 60
	_is_clock_paused = false
	_victory_triggered = false

	if not is_equal_approx(previous_scale, time_scale):
		time_scale_changed.emit(time_scale)
	if not was_d0:
		day_phase_changed.emit(true)


## Alias for `reset_clock()`.
func reset() -> void:
	reset_clock()


## Pauses the simulation clock locally without altering global scene tree pause.
func pause() -> void:
	_is_clock_paused = true


## Resumes the local simulation clock (still respects `GameManager` pause and game-over states).
func resume() -> void:
	_is_clock_paused = false


## Returns true if the clock is currently paused locally, via `GameManager`, or via `SceneTree`.
func is_paused() -> bool:
	if _is_clock_paused:
		return true
	if get_tree() != null and get_tree().paused:
		return true
	if GameManager != null and GameManager.is_paused:
		return true
	return false


## Changes the simulation time scale (e.g., 1.0x normal, 4.0x sofa rest, 8.0x bed sleep).
func set_time_scale(new_scale: float) -> void:
	var clamped_scale: float = maxf(0.0, new_scale)
	if is_equal_approx(time_scale, clamped_scale):
		return
	time_scale = clamped_scale
	time_scale_changed.emit(time_scale)


## Advances virtual time immediately by `minutes` (used for Day 0 car expeditions).
func advance_minutes_instant(minutes: int) -> void:
	if minutes <= 0:
		return
	if GameManager != null and (GameManager.is_game_over or GameManager.is_victory):
		return

	elapsed_virtual_minutes = minf(
		elapsed_virtual_minutes + float(minutes),
		MAX_VIRTUAL_MINUTES
	)
	_check_timeline_events()


## Returns total elapsed virtual hours since Day 0 00:00.
func get_total_hours() -> int:
	return floori(elapsed_virtual_minutes / 60.0)


## Returns the current hour of the day in 24-hour format (0..23).
func get_current_hour_of_day() -> int:
	return get_total_hours() % 24


## Alias for `get_current_hour_of_day()`.
func get_current_hour() -> int:
	return get_current_hour_of_day()


## Returns the current minute within the hour (0..59).
func get_current_minute_of_hour() -> int:
	return floori(elapsed_virtual_minutes) % 60


## Alias for `get_current_minute_of_hour()`.
func get_current_minute() -> int:
	return get_current_minute_of_hour()


## Returns elapsed hours since the 72-hour crisis began (0.0 during Day 0).
func get_isolation_hours_elapsed() -> float:
	var crisis_start_minutes: float = float(CRISIS_TRIGGER_HOUR) * 60.0
	return maxf(0.0, (elapsed_virtual_minutes - crisis_start_minutes) / 60.0)


## Returns the localized clock display string using named placeholders (`UI_CLOCK_D0` / `UI_CLOCK_ISOLATION`).
func get_formatted_clock() -> String:
	return _format_clock(get_total_hours(), get_current_minute_of_hour())


func _can_advance_time() -> bool:
	if _is_clock_paused:
		return false
	if get_tree() != null and get_tree().paused:
		return false
	if GameManager != null:
		if GameManager.is_game_over or GameManager.is_victory or GameManager.is_paused:
			return false
		if not GameManager.is_simulation_active():
			return false
	return true


func _check_timeline_events() -> void:
	var current_total_minutes: int = floori(elapsed_virtual_minutes)
	while _last_emitted_minute < current_total_minutes:
		_last_emitted_minute += 1
		minute_passed.emit(_last_emitted_minute)

	var total_hours: int = get_total_hours()
	while last_emitted_hour < total_hours:
		last_emitted_hour += 1
		var emitted_display: String = _format_clock(last_emitted_hour, 0)
		hour_passed.emit(last_emitted_hour, emitted_display)

	if is_d0 and total_hours >= CRISIS_TRIGGER_HOUR:
		is_d0 = false
		day_phase_changed.emit(false)
		crisis_started.emit()

	if not _victory_triggered and total_hours >= TOTAL_GAME_HOURS:
		_victory_triggered = true
		if GameManager != null:
			GameManager.trigger_victory()


func _format_clock(total_hours: int, minute_of_hour: int) -> String:
	var h_str: String = "%02d" % (total_hours % 24)
	var m_str: String = "%02d" % (minute_of_hour % 60)
	if total_hours < CRISIS_TRIGGER_HOUR:
		return tr("UI_CLOCK_D0").format({"hour": h_str, "min": m_str})
	var isolation_hour: int = total_hours - CRISIS_TRIGGER_HOUR
	var isolation_day: int = floori(float(isolation_hour) / 24.0) + 1
	return tr("UI_CLOCK_ISOLATION").format({"day": isolation_day, "hour": h_str, "min": m_str})
