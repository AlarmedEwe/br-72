extends Node
## Unified simulation clock from Day 0 (07:00) through Day 4 (01:00) — 90 virtual hours total.
##
## Registered as Autoload singleton `TimeManager`.
## Full timeline tick logic is implemented in Stage 2 (Trilha 2A / T2A.1).

signal minute_passed(total_minutes: int)
signal hour_passed(total_hours: int, display_time: String)
signal day_phase_changed(is_d0: bool)
signal crisis_started()
signal time_scale_changed(new_scale: float)

const REAL_SECONDS_PER_GAME_HOUR: float = 25.0
const D0_START_HOUR: int = 7 ## Starts at 07:00 on Day 0
const CRISIS_TRIGGER_HOUR: int = 25 ## D1 01:00 (18h after D0 07:00)
const TOTAL_GAME_HOURS: int = 97 ## D4 01:00 (18h D0 + 72h Isolation)

const SCALE_NORMAL: float = 1.0
const SCALE_REST_SOFA: float = 4.0
const SCALE_SLEEP_BED: float = 8.0

var elapsed_virtual_minutes: float = float(D0_START_HOUR) * 60.0
var time_scale: float = SCALE_NORMAL
var is_d0: bool = true
var last_emitted_hour: int = D0_START_HOUR


## Resets the clock back to Day 0, 07:00, with 1.0x speed.
func reset_clock() -> void:
	elapsed_virtual_minutes = float(D0_START_HOUR) * 60.0
	time_scale = SCALE_NORMAL
	is_d0 = true
	last_emitted_hour = D0_START_HOUR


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
	elapsed_virtual_minutes += float(minutes)


## Returns total elapsed virtual hours since Day 0 00:00.
func get_total_hours() -> int:
	return int(elapsed_virtual_minutes / 60.0)


## Returns the current hour of the day in 24-hour format (0..23).
func get_current_hour_of_day() -> int:
	return get_total_hours() % 24


## Returns the current minute within the hour (0..59).
func get_current_minute_of_hour() -> int:
	return int(elapsed_virtual_minutes) % 60


## Returns elapsed hours since the 72-hour crisis began (0.0 during Day 0).
func get_isolation_hours_elapsed() -> float:
	var crisis_start_minutes: float = float(CRISIS_TRIGGER_HOUR) * 60.0
	return maxf(0.0, (elapsed_virtual_minutes - crisis_start_minutes) / 60.0)


## Returns the localized clock display string using named placeholders (`UI_CLOCK_D0` / `UI_CLOCK_ISOLATION`).
func get_formatted_clock() -> String:
	var total_hours: int = get_total_hours()
	var h_str: String = "%02d" % get_current_hour_of_day()
	var m_str: String = "%02d" % get_current_minute_of_hour()
	if total_hours < CRISIS_TRIGGER_HOUR:
		return tr("UI_CLOCK_D0").format({"hour": h_str, "min": m_str})
	var isolation_hour: int = total_hours - CRISIS_TRIGGER_HOUR
	var isolation_day: int = int(isolation_hour / 24) + 1
	return tr("UI_CLOCK_ISOLATION").format({"day": isolation_day, "hour": h_str, "min": m_str})
