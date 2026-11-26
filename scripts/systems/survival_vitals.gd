class_name SurvivalVitals
extends Node
## Survival vitals simulation for 72 Horas (BR 72).
##
## Manages the 5 core vital attributes (thirst, hunger, temperature, fatigue, stress),
## the conditional light-injury state (`is_injured`), critical status signals,
## micro-blackouts, movement/sprint penalties, item consumption, and Game Over triggers
## according to GDD Section 4 and `docs/CONTRACTS.md` Section 4.1.

signal vitals_changed(thirst: float, hunger: float, temperature: float, fatigue: float, stress: float)
signal injury_state_changed(is_injured: bool)
signal critical_status_changed(status_name: String, is_active: bool)
signal micro_blackout_triggered(duration_sec: float)

## Canonical critical status identifiers (`docs/CONTRACTS.md` Section 4.1).
const STATUS_THIRST_BLUR: String = "thirst_blur"
const STATUS_HUNGER_WEAK: String = "hunger_weak"
const STATUS_COLD_SHIVER: String = "cold_shiver"
const STATUS_FATIGUE_BLACKOUT: String = "fatigue_blackout"
const STATUS_STRESS_PANIC: String = "stress_panic"

## Canonical Game Over localization keys (`docs/CONTRACTS.md` Section 6).
const GAMEOVER_THIRST: String = "GAMEOVER_THIRST"
const GAMEOVER_HUNGER: String = "GAMEOVER_HUNGER"
const GAMEOVER_HYPOTHERMIA: String = "GAMEOVER_HYPOTHERMIA"
const GAMEOVER_PSYCHOSIS: String = "GAMEOVER_PSYCHOSIS"

## Value bounds & defaults.
const VITAL_MIN: float = 0.0
const VITAL_MAX: float = 100.0
const INITIAL_THIRST: float = 100.0
const INITIAL_HUNGER: float = 100.0
const INITIAL_TEMPERATURE: float = 100.0
const INITIAL_FATIGUE: float = 100.0
const INITIAL_STRESS: float = 0.0

## Base decay / gain rates per virtual hour (GDD Section 4).
const THIRST_DECAY_PER_HOUR: float = 10.0 / 6.0 ## -10% per 6h (~1.6667%/h)
const HUNGER_DECAY_PER_HOUR: float = 10.0 / 12.0 ## -10% per 12h (~0.8333%/h)
const FATIGUE_DECAY_PER_HOUR: float = 10.0 / 4.0 ## -10% per 4h (2.5%/h)
const DARKNESS_BASE_STRESS_PER_HOUR: float = 2.0 ## +2%/h base in darkness
const INJURY_STRESS_PER_HOUR: float = 4.0 ## +4%/h continuous pain stress

## Aggravators & environmental modifiers.
const DRY_FOOD_THIRST_PENALTY: float = 8.0
const HEAVY_CARRY_HUNGER_MULTIPLIER: float = 1.75
const SLEEP_DEPRIVATION_HOURS_THRESHOLD: float = 18.0
const SLEEP_DEPRIVATION_FATIGUE_MULTIPLIER: float = 1.5
const REAL_SECONDS_PER_GAME_HOUR: float = 25.0
const TIME_SCALE_REST_SOFA: float = 4.0
const TIME_SCALE_SLEEP_BED: float = 8.0
const WET_TEMP_DECAY_PER_REAL_MIN: float = 5.0 ## -5%/min real (GDD Section 4)
const DAWN_START_HOUR: int = 2
const DAWN_END_HOUR: int = 6
const DAWN_COLD_NO_POWER_PER_HOUR: float = 3.0
const DAWN_COLD_SHELTERED_PER_HOUR: float = 0.5
const OUTDOOR_COLD_PER_HOUR: float = 2.0
const SHELTERED_WARMUP_PER_HOUR: float = 4.0

## Rest & sleep fatigue recovery per virtual hour.
const REST_FATIGUE_RECOVERY_PER_HOUR: float = 6.0
const SLEEP_FATIGUE_RECOVERY_PER_HOUR: float = 12.5

## Critical thresholds & Game Over durations.
const THIRST_CRITICAL_THRESHOLD: float = 15.0
const HUNGER_CRITICAL_THRESHOLD: float = 20.0
const TEMP_CRITICAL_THRESHOLD: float = 30.0
const TEMP_HYPOTHERMIA_THRESHOLD: float = 10.0
const FATIGUE_CRITICAL_THRESHOLD: float = 15.0
const STRESS_CRITICAL_THRESHOLD: float = 80.0
const THIRST_ZERO_GAMEOVER_HOURS: float = 3.0
const STRESS_MAX_GAMEOVER_HOURS: float = 1.0

## Micro-blackout timing when fatigue < 15%.
const MICRO_BLACKOUT_DURATION_SEC: float = 2.0
const MICRO_BLACKOUT_INTERVAL_SEC: float = 20.0

## Movement speed multipliers (GDD Sections 4, 4.2 & 6.2).
const THIRST_CRITICAL_SPEED_MULT: float = 0.70 ## -30% speed
const INJURY_SPEED_MULT: float = 0.85 ## -15% speed
const HEAVY_CARRY_SPEED_MULT: float = 0.75 ## -25% speed
const MIN_SPEED_MULT: float = 0.25

## Raw water & bandage fallback values (GDD Sections 4.1 & 5.1).
const RAW_WATER_THIRST_PENALTY: float = 20.0
const RAW_WATER_HUNGER_PENALTY: float = 10.0
const RAW_WATER_STRESS_PENALTY: float = 15.0
const INJURY_CURE_STRESS_RELIEF: float = 5.0

## Core vital properties (`docs/CONTRACTS.md` Section 4.1).
var thirst: float = INITIAL_THIRST
var hunger: float = INITIAL_HUNGER
var temperature: float = INITIAL_TEMPERATURE
var fatigue: float = INITIAL_FATIGUE
var stress: float = INITIAL_STRESS

## Conditional states (`docs/CONTRACTS.md` Section 4.1).
var is_injured: bool = false
var is_wet: bool = false
var is_carrying_heavy: bool = false

## Auxiliary environmental & activity states.
var is_in_darkness: bool = false
var is_sheltered: bool = true
var is_resting: bool = false
var is_sleeping: bool = false

## Timers & tracking.
var hours_without_sleep: float = 0.0
var thirst_zero_hours: float = 0.0
var stress_max_hours: float = 0.0

var _blackout_timer_sec: float = 0.0
var _critical_states: Dictionary = {
	STATUS_THIRST_BLUR: false,
	STATUS_HUNGER_WEAK: false,
	STATUS_COLD_SHIVER: false,
	STATUS_FATIGUE_BLACKOUT: false,
	STATUS_STRESS_PANIC: false,
}


func _ready() -> void:
	var gm: Node = _get_game_manager()
	if gm != null and gm.has_signal("session_reset"):
		if not gm.session_reset.is_connected(reset_vitals):
			gm.session_reset.connect(reset_vitals)


func _process(delta: float) -> void:
	var gm: Node = _get_game_manager()
	if gm != null and gm.has_method("is_simulation_active"):
		if not gm.is_simulation_active():
			return

	var time_scale: float = 1.0
	var tm: Node = _get_time_manager()
	if tm != null and "time_scale" in tm:
		time_scale = float(tm.time_scale)

	if REAL_SECONDS_PER_GAME_HOUR <= 0.0 or time_scale <= 0.0:
		return

	var virtual_hours: float = (delta / REAL_SECONDS_PER_GAME_HOUR) * time_scale
	advance_virtual_hours(virtual_hours, delta)


## Resets all vitals, conditional states, critical timers, and status flags to initial values.
func reset_vitals() -> void:
	var was_injured: bool = is_injured

	thirst = INITIAL_THIRST
	hunger = INITIAL_HUNGER
	temperature = INITIAL_TEMPERATURE
	fatigue = INITIAL_FATIGUE
	stress = INITIAL_STRESS

	is_injured = false
	is_wet = false
	is_carrying_heavy = false
	is_in_darkness = false
	is_sheltered = true
	is_resting = false
	is_sleeping = false

	hours_without_sleep = 0.0
	thirst_zero_hours = 0.0
	stress_max_hours = 0.0
	_blackout_timer_sec = 0.0

	if was_injured:
		injury_state_changed.emit(false)

	_update_critical_statuses()
	_emit_vitals_changed()


## Convenience alias for `reset_vitals()`.
func reset() -> void:
	reset_vitals()


## Advances vital simulation by `virtual_hours`. Pass `real_delta_sec` for real-time timers
## (if omitted or < 0, real seconds are derived from `virtual_hours` at 1.0x speed).
func advance_virtual_hours(virtual_hours: float, real_delta_sec: float = -1.0) -> void:
	if virtual_hours <= 0.0:
		return

	var effective_real_sec: float = real_delta_sec
	if effective_real_sec < 0.0:
		effective_real_sec = virtual_hours * REAL_SECONDS_PER_GAME_HOUR

	var prev_thirst: float = thirst
	var prev_hunger: float = hunger
	var prev_temp: float = temperature
	var prev_fatigue: float = fatigue
	var prev_stress: float = stress

	# 1. Thirst decay (-10% per 6h).
	thirst = clampf(thirst - THIRST_DECAY_PER_HOUR * virtual_hours, VITAL_MIN, VITAL_MAX)

	# 2. Hunger decay (-10% per 12h; aggravated while carrying heavy items).
	var hunger_rate: float = HUNGER_DECAY_PER_HOUR
	if is_carrying_heavy:
		hunger_rate *= HEAVY_CARRY_HUNGER_MULTIPLIER
	hunger = clampf(hunger - hunger_rate * virtual_hours, VITAL_MIN, VITAL_MAX)

	# 3. Temperature (wet clothes -5%/real min, dawn cold, outdoor exposure, or sheltered warmup).
	var temp_delta: float = 0.0
	if is_wet:
		temp_delta -= (WET_TEMP_DECAY_PER_REAL_MIN / 60.0) * effective_real_sec

	var is_dawn: bool = _is_dawn_hour()
	if is_dawn:
		if not is_sheltered or not _is_power_online():
			temp_delta -= DAWN_COLD_NO_POWER_PER_HOUR * virtual_hours
		else:
			temp_delta -= DAWN_COLD_SHELTERED_PER_HOUR * virtual_hours

	if not is_sheltered:
		temp_delta -= OUTDOOR_COLD_PER_HOUR * virtual_hours
	elif not is_wet and not is_dawn and temperature < VITAL_MAX:
		temp_delta += SHELTERED_WARMUP_PER_HOUR * virtual_hours

	temperature = clampf(temperature + temp_delta, VITAL_MIN, VITAL_MAX)

	# 4. Fatigue (sleeping/resting recovers; awake decays -10% per 4h, worse after 18h awake).
	var sleeping_now: bool = _is_effectively_sleeping()
	var resting_now: bool = _is_effectively_resting()
	if sleeping_now:
		fatigue = clampf(fatigue + SLEEP_FATIGUE_RECOVERY_PER_HOUR * virtual_hours, VITAL_MIN, VITAL_MAX)
		hours_without_sleep = 0.0
	elif resting_now:
		fatigue = clampf(fatigue + REST_FATIGUE_RECOVERY_PER_HOUR * virtual_hours, VITAL_MIN, VITAL_MAX)
	else:
		hours_without_sleep += virtual_hours
		var fatigue_rate: float = FATIGUE_DECAY_PER_HOUR
		if hours_without_sleep > SLEEP_DEPRIVATION_HOURS_THRESHOLD:
			fatigue_rate *= SLEEP_DEPRIVATION_FATIGUE_MULTIPLIER
		fatigue = clampf(fatigue - fatigue_rate * virtual_hours, VITAL_MIN, VITAL_MAX)

	# 5. Stress (base +2%/h in darkness, +4%/h continuous when injured; doubled if hunger < 20%).
	var stress_delta: float = 0.0
	if is_in_darkness and not sleeping_now:
		stress_delta += DARKNESS_BASE_STRESS_PER_HOUR * virtual_hours
	if is_injured:
		stress_delta += INJURY_STRESS_PER_HOUR * virtual_hours
	if stress_delta > 0.0:
		if hunger < HUNGER_CRITICAL_THRESHOLD:
			stress_delta *= 2.0
		stress = clampf(stress + stress_delta, VITAL_MIN, VITAL_MAX)

	# 6. Critical duration timers & micro-blackouts.
	if thirst <= VITAL_MIN:
		thirst_zero_hours += virtual_hours
	else:
		thirst_zero_hours = 0.0

	if stress >= VITAL_MAX:
		stress_max_hours += virtual_hours
	else:
		stress_max_hours = 0.0

	if fatigue < FATIGUE_CRITICAL_THRESHOLD and not sleeping_now:
		_blackout_timer_sec += effective_real_sec
		if _blackout_timer_sec >= MICRO_BLACKOUT_INTERVAL_SEC:
			_blackout_timer_sec = fmod(_blackout_timer_sec, MICRO_BLACKOUT_INTERVAL_SEC)
			micro_blackout_triggered.emit(MICRO_BLACKOUT_DURATION_SEC)
	else:
		_blackout_timer_sec = 0.0

	_update_critical_statuses()

	var changed: bool = (
		not is_equal_approx(prev_thirst, thirst)
		or not is_equal_approx(prev_hunger, hunger)
		or not is_equal_approx(prev_temp, temperature)
		or not is_equal_approx(prev_fatigue, fatigue)
		or not is_equal_approx(prev_stress, stress)
	)
	if changed:
		_emit_vitals_changed()

	_check_game_over_conditions()


## Applies the effects of consuming `item` (restores vitals, handles dry food thirst penalty,
## cures light injury if `special_tag == "CURES_INJURY"`, and applies stress relief).
func consume_item(item: ItemData) -> void:
	if item == null:
		return

	if item.hunger_restore != 0.0:
		hunger = clampf(hunger + item.hunger_restore, VITAL_MIN, VITAL_MAX)

	if item.thirst_restore != 0.0:
		thirst = clampf(thirst + item.thirst_restore, VITAL_MIN, VITAL_MAX)
		if thirst > VITAL_MIN:
			thirst_zero_hours = 0.0

	if item.is_dry_food and item.thirst_restore <= 0.0:
		thirst = clampf(thirst - DRY_FOOD_THIRST_PENALTY, VITAL_MIN, VITAL_MAX)

	if item.temp_restore != 0.0:
		temperature = clampf(temperature + item.temp_restore, VITAL_MIN, VITAL_MAX)

	if item.fatigue_restore != 0.0:
		fatigue = clampf(fatigue + item.fatigue_restore, VITAL_MIN, VITAL_MAX)

	if item.special_tag == "CURES_INJURY":
		var was_injured: bool = is_injured
		cure_injury()
		if was_injured and item.stress_relief <= 0.0:
			stress = clampf(stress - INJURY_CURE_STRESS_RELIEF, VITAL_MIN, VITAL_MAX)

	if item.stress_relief != 0.0:
		var stress_change: float = -item.stress_relief
		if stress_change > 0.0 and hunger < HUNGER_CRITICAL_THRESHOLD:
			stress_change *= 2.0
		stress = clampf(stress + stress_change, VITAL_MIN, VITAL_MAX)
		if stress < VITAL_MAX:
			stress_max_hours = 0.0

	_update_critical_statuses()
	_emit_vitals_changed()
	_check_game_over_conditions()


## Applies a stress delta (positive increases panic, negative relieves stress).
## Positive gains are automatically doubled when `hunger < 20%` (GDD Section 4).
func apply_stress_delta(delta: float, _source_id: String = "") -> void:
	if is_zero_approx(delta):
		return

	var adjusted_delta: float = delta
	if adjusted_delta > 0.0 and hunger < HUNGER_CRITICAL_THRESHOLD:
		adjusted_delta *= 2.0

	var prev_stress: float = stress
	stress = clampf(stress + adjusted_delta, VITAL_MIN, VITAL_MAX)
	if stress < VITAL_MAX:
		stress_max_hours = 0.0

	_update_critical_statuses()
	if not is_equal_approx(prev_stress, stress):
		_emit_vitals_changed()
	_check_game_over_conditions()


## Applies the nausea, vomiting, and dehydration penalty for drinking raw/dirty water (GDD 5.1).
func apply_raw_water_penalty() -> void:
	thirst = clampf(thirst - RAW_WATER_THIRST_PENALTY, VITAL_MIN, VITAL_MAX)
	hunger = clampf(hunger - RAW_WATER_HUNGER_PENALTY, VITAL_MIN, VITAL_MAX)
	var stress_gain: float = RAW_WATER_STRESS_PENALTY
	if hunger < HUNGER_CRITICAL_THRESHOLD:
		stress_gain *= 2.0
	stress = clampf(stress + stress_gain, VITAL_MIN, VITAL_MAX)

	_update_critical_statuses()
	_emit_vitals_changed()
	_check_game_over_conditions()


## Activates the Light Injury conditional state (-15% movement speed, +4%/h stress).
func apply_injury() -> void:
	if is_injured:
		return
	is_injured = true
	injury_state_changed.emit(true)


## Removes the Light Injury conditional state.
func cure_injury() -> void:
	if not is_injured:
		return
	is_injured = false
	injury_state_changed.emit(false)


## Sets the Light Injury conditional state explicitly.
func set_injured(injured: bool) -> void:
	if injured:
		apply_injury()
	else:
		cure_injury()


## Sets whether the protagonist's clothes are wet (causes rapid temperature loss).
func set_wet(wet: bool) -> void:
	is_wet = wet


## Sets whether the protagonist is carrying a heavy two-handed item.
func set_carrying_heavy(carrying: bool) -> void:
	is_carrying_heavy = carrying


## Sets whether the protagonist is currently in a dark area (applies base +2%/h stress).
func set_in_darkness(dark: bool) -> void:
	is_in_darkness = dark


## Sets whether the protagonist is currently sheltered indoors.
func set_sheltered(sheltered: bool) -> void:
	is_sheltered = sheltered


## Sets whether the protagonist is resting on the sofa (4x time scale).
func set_resting(resting: bool) -> void:
	is_resting = resting
	if resting:
		is_sleeping = false


## Sets whether the protagonist is sleeping in bed (8x time scale).
func set_sleeping(sleeping: bool) -> void:
	is_sleeping = sleeping
	if sleeping:
		is_resting = false


## Returns the combined movement speed multiplier accounting for thirst (<15%),
## light injury (-15%), and heavy two-handed items (-25%).
func get_movement_speed_multiplier() -> float:
	var mult: float = 1.0
	if thirst < THIRST_CRITICAL_THRESHOLD:
		mult *= THIRST_CRITICAL_SPEED_MULT
	if is_injured:
		mult *= INJURY_SPEED_MULT
	if is_carrying_heavy:
		mult *= HEAVY_CARRY_SPEED_MULT
	return maxf(MIN_SPEED_MULT, mult)


## Convenience alias for `get_movement_speed_multiplier()`.
func get_speed_multiplier() -> float:
	return get_movement_speed_multiplier()


## Returns true if the protagonist is allowed to sprint (blocked when hunger < 20% or carrying heavy items).
func can_sprint() -> bool:
	return hunger >= HUNGER_CRITICAL_THRESHOLD and not is_carrying_heavy


## Returns whether a canonical critical status (`STATUS_*`) is currently active.
func is_critical_status_active(status_name: String) -> bool:
	return bool(_critical_states.get(status_name, false))


func _update_critical_statuses() -> void:
	_set_critical_status(STATUS_THIRST_BLUR, thirst < THIRST_CRITICAL_THRESHOLD)
	_set_critical_status(STATUS_HUNGER_WEAK, hunger < HUNGER_CRITICAL_THRESHOLD)
	_set_critical_status(STATUS_COLD_SHIVER, temperature < TEMP_CRITICAL_THRESHOLD)
	_set_critical_status(STATUS_FATIGUE_BLACKOUT, fatigue < FATIGUE_CRITICAL_THRESHOLD)
	_set_critical_status(STATUS_STRESS_PANIC, stress > STRESS_CRITICAL_THRESHOLD)


func _set_critical_status(status_name: String, is_active: bool) -> void:
	var prev: bool = bool(_critical_states.get(status_name, false))
	if prev == is_active:
		return
	_critical_states[status_name] = is_active
	critical_status_changed.emit(status_name, is_active)


func _check_game_over_conditions() -> void:
	var gm: Node = _get_game_manager()
	if gm == null or not gm.has_method("trigger_game_over"):
		return
	if "is_game_over" in gm and bool(gm.is_game_over):
		return
	if "is_victory" in gm and bool(gm.is_victory):
		return

	if thirst <= VITAL_MIN and thirst_zero_hours >= THIRST_ZERO_GAMEOVER_HOURS:
		gm.trigger_game_over(GAMEOVER_THIRST)
	elif hunger <= VITAL_MIN:
		gm.trigger_game_over(GAMEOVER_HUNGER)
	elif temperature < TEMP_HYPOTHERMIA_THRESHOLD:
		gm.trigger_game_over(GAMEOVER_HYPOTHERMIA)
	elif stress >= VITAL_MAX and stress_max_hours >= STRESS_MAX_GAMEOVER_HOURS:
		gm.trigger_game_over(GAMEOVER_PSYCHOSIS)


func _emit_vitals_changed() -> void:
	vitals_changed.emit(thirst, hunger, temperature, fatigue, stress)


func _is_dawn_hour() -> bool:
	var tm: Node = _get_time_manager()
	if tm == null or not tm.has_method("get_current_hour_of_day"):
		return false
	var hour: int = int(tm.get_current_hour_of_day())
	return hour >= DAWN_START_HOUR and hour < DAWN_END_HOUR


func _is_power_online() -> bool:
	var em: Node = _get_event_manager()
	if em == null or not ("is_power_online" in em):
		return true
	return bool(em.is_power_online)


func _is_effectively_sleeping() -> bool:
	if is_sleeping:
		return true
	var tm: Node = _get_time_manager()
	if tm != null and "time_scale" in tm:
		return float(tm.time_scale) >= TIME_SCALE_SLEEP_BED
	return false


func _is_effectively_resting() -> bool:
	if is_resting:
		return true
	var tm: Node = _get_time_manager()
	if tm != null and "time_scale" in tm:
		var scale: float = float(tm.time_scale)
		return scale >= TIME_SCALE_REST_SOFA and scale < TIME_SCALE_SLEEP_BED
	return false


func _get_game_manager() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/GameManager")


func _get_time_manager() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/TimeManager")


func _get_event_manager() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/EventManager")
