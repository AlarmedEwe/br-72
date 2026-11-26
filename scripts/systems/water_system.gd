class_name WaterSystem
extends Node
## Manages household water infrastructure, roof tank reserve, rainwater collection,
## traditional clay filter purification, chlorine purification, and water consumption.
##
## Implements Section 4.3 of `docs/CONTRACTS.md` and Section 5.1 of `docs/GDD.md`.

signal roof_tank_changed(current_liters: float, max_liters: float)
signal clay_filter_changed(dirty_liters: float, clean_liters: float)
signal dirty_water_consumed_penalty()

const ROOF_TANK_CAPACITY_LITERS: float = 500.0 ## 50 units of 10L each
const ROOF_TANK_UNIT_LITERS: float = 10.0
const CLAY_FILTER_CAPACITY_LITERS: float = 8.0
const CLAY_FILTER_SECONDS_PER_LITER: float = 15.0 ## 1.0L filtered every 15 real seconds

const THIRST_RESTORE_PER_LITER: float = 40.0 ## 0.5L potable water = +20% thirst
const DIRTY_WATER_THIRST_PENALTY_PER_LITER: float = 40.0 ## 0.5L dirty water = -20% thirst (nausea/vomiting)
const DIRTY_WATER_STRESS_DELTA: float = 12.0
const EPSILON: float = 0.0001

var roof_tank_liters: float = ROOF_TANK_CAPACITY_LITERS
var clay_filter_dirty_liters: float = 0.0
var clay_filter_clean_liters: float = 0.0
var is_water_grid_online: bool = true


func _ready() -> void:
	if EventManager != null:
		is_water_grid_online = EventManager.is_water_grid_online
		if not EventManager.water_grid_changed.is_connected(_on_water_grid_changed):
			EventManager.water_grid_changed.connect(_on_water_grid_changed)

	if GameManager != null:
		if not GameManager.session_reset.is_connected(reset_water):
			GameManager.session_reset.connect(reset_water)


func _process(delta: float) -> void:
	if GameManager != null and not GameManager.is_simulation_active():
		return

	_process_clay_filter(delta)


## Resets the roof tank and clay filter reservoirs to their initial Day 0 state.
func reset_water() -> void:
	is_water_grid_online = EventManager.is_water_grid_online if EventManager != null else true
	roof_tank_liters = ROOF_TANK_CAPACITY_LITERS
	clay_filter_dirty_liters = 0.0
	clay_filter_clean_liters = 0.0
	roof_tank_changed.emit(roof_tank_liters, ROOF_TANK_CAPACITY_LITERS)
	clay_filter_changed.emit(clay_filter_dirty_liters, clay_filter_clean_liters)


## Draws potable water from a household tap into `target`.
## While the public water grid is online (before D1 14:00), the roof tank stays full.
## After the cutoff, draws directly from `roof_tank_liters` until empty.
## Returns the actual amount of liters added to `target`.
func draw_from_tap(target: ContainerData, liters: float) -> float:
	if target == null or liters <= 0.0 or target.is_full():
		return 0.0

	if _is_grid_online():
		if roof_tank_liters < ROOF_TANK_CAPACITY_LITERS:
			roof_tank_liters = ROOF_TANK_CAPACITY_LITERS
			roof_tank_changed.emit(roof_tank_liters, ROOF_TANK_CAPACITY_LITERS)
		return target.add_liquid(liters, ContainerData.LiquidType.CLEAN_WATER)

	if roof_tank_liters <= EPSILON:
		return 0.0

	var available: float = minf(liters, roof_tank_liters)
	var added: float = target.add_liquid(available, ContainerData.LiquidType.CLEAN_WATER)
	if added > 0.0:
		roof_tank_liters = maxf(0.0, roof_tank_liters - added)
		if roof_tank_liters <= EPSILON:
			roof_tank_liters = 0.0
		roof_tank_changed.emit(roof_tank_liters, ROOF_TANK_CAPACITY_LITERS)
	return added


## Alias for `draw_from_tap` for convenience with interaction callers.
func fill_from_tap(container: ContainerData, liters: float) -> float:
	return draw_from_tap(container, liters)


## Pours water from `source` into the upper chamber of the clay filter (up to 8.0L).
## Returns the actual amount of liters transferred.
func pour_into_clay_filter(source: ContainerData, liters: float) -> float:
	if source == null or liters <= 0.0 or source.current_liters <= EPSILON:
		return 0.0
	if source.liquid_type == ContainerData.LiquidType.EMPTY:
		return 0.0

	var space: float = maxf(0.0, CLAY_FILTER_CAPACITY_LITERS - clay_filter_dirty_liters)
	if space <= EPSILON:
		return 0.0

	var to_transfer: float = minf(liters, space)
	var drained: float = source.drain_liquid(to_transfer)
	if drained > 0.0:
		clay_filter_dirty_liters = minf(CLAY_FILTER_CAPACITY_LITERS, clay_filter_dirty_liters + drained)
		clay_filter_changed.emit(clay_filter_dirty_liters, clay_filter_clean_liters)
	return drained


## Draws filtered potable water from the lower chamber of the clay filter into `target`.
## Returns the actual amount of liters added to `target`.
func draw_from_clay_filter(target: ContainerData, liters: float) -> float:
	if target == null or liters <= 0.0 or target.is_full() or clay_filter_clean_liters <= EPSILON:
		return 0.0

	var available: float = minf(liters, clay_filter_clean_liters)
	var added: float = target.add_liquid(available, ContainerData.LiquidType.CLEAN_WATER)
	if added > 0.0:
		clay_filter_clean_liters = maxf(0.0, clay_filter_clean_liters - added)
		if clay_filter_clean_liters <= EPSILON:
			clay_filter_clean_liters = 0.0
		clay_filter_changed.emit(clay_filter_dirty_liters, clay_filter_clean_liters)
	return added


## Collects external rainwater into `target` as `ContainerData.LiquidType.DIRTY_WATER`.
## Returns the actual amount of liters collected.
func collect_rain_water(target: ContainerData, liters: float) -> float:
	if target == null or liters <= 0.0 or target.is_full():
		return 0.0

	return target.add_liquid(liters, ContainerData.LiquidType.DIRTY_WATER)


## Alias for `collect_rain_water` for convenience with interaction callers.
func collect_rainwater(container: ContainerData, liters: float) -> float:
	return collect_rain_water(container, liters)


## Chemically purifies `DIRTY_WATER` inside `target` into `CLEAN_WATER` using a chlorine tablet.
## Returns true if purification occurred, false if the container was empty or already potable.
func purify_container_with_chlorine(target: ContainerData) -> bool:
	if target == null or target.current_liters <= EPSILON:
		return false
	if target.liquid_type != ContainerData.LiquidType.DIRTY_WATER:
		return false

	target.liquid_type = ContainerData.LiquidType.CLEAN_WATER
	return true


## Alias for `purify_container_with_chlorine` for convenience with interaction callers.
func purify_with_chlorine(container: ContainerData) -> bool:
	return purify_container_with_chlorine(container)


## Drinks up to `liters` from `source` and applies hydration or dirty-water penalties to `vitals`.
## Potable water (`CLEAN_WATER` / `BOILED_WATER`) restores thirst; `DIRTY_WATER` triggers
## nausea, severe dehydration, stress gain, and emits `dirty_water_consumed_penalty`.
func drink_from_container(source: ContainerData, vitals: SurvivalVitals, liters: float = 0.5) -> bool:
	if source == null or liters <= 0.0 or source.current_liters <= EPSILON:
		return false
	if source.liquid_type == ContainerData.LiquidType.EMPTY:
		return false

	var was_potable: bool = source.is_potable()
	var drained: float = source.drain_liquid(liters)
	if drained <= EPSILON:
		return false

	if was_potable:
		_apply_potable_hydration(vitals, drained)
	else:
		_apply_dirty_water_penalty(vitals, drained)

	return true


## Drinks potable water directly from the clay filter's lower clean reservoir.
func drink_from_filter(vitals: SurvivalVitals, liters: float = 0.5) -> bool:
	if liters <= 0.0 or clay_filter_clean_liters <= EPSILON:
		return false

	var drained: float = minf(liters, clay_filter_clean_liters)
	clay_filter_clean_liters = maxf(0.0, clay_filter_clean_liters - drained)
	if clay_filter_clean_liters <= EPSILON:
		clay_filter_clean_liters = 0.0
	clay_filter_changed.emit(clay_filter_dirty_liters, clay_filter_clean_liters)

	_apply_potable_hydration(vitals, drained)
	return true


## Returns the remaining roof tank reserve expressed in discrete 10L units (0..50).
func get_roof_tank_units() -> int:
	return ceili(roof_tank_liters / ROOF_TANK_UNIT_LITERS)


## Returns true if household taps can still supply water (grid online or reserve remaining).
func is_tap_available() -> bool:
	return _is_grid_online() or roof_tank_liters > EPSILON


## Returns true if external torrential rain is currently active for rainwater collection.
func is_rain_collection_available() -> bool:
	return EventManager != null and EventManager.current_weather == EventManager.WEATHER_TORRENTIAL_RAIN


func _process_clay_filter(delta: float) -> void:
	if delta <= 0.0 or clay_filter_dirty_liters <= EPSILON:
		return

	var clean_space: float = maxf(0.0, CLAY_FILTER_CAPACITY_LITERS - clay_filter_clean_liters)
	if clean_space <= EPSILON:
		return

	var filter_rate_lps: float = 1.0 / CLAY_FILTER_SECONDS_PER_LITER
	var filtered: float = minf(delta * filter_rate_lps, minf(clay_filter_dirty_liters, clean_space))
	if filtered <= 0.0:
		return

	clay_filter_dirty_liters = maxf(0.0, clay_filter_dirty_liters - filtered)
	clay_filter_clean_liters = minf(CLAY_FILTER_CAPACITY_LITERS, clay_filter_clean_liters + filtered)

	if clay_filter_dirty_liters <= EPSILON:
		clay_filter_dirty_liters = 0.0
	if CLAY_FILTER_CAPACITY_LITERS - clay_filter_clean_liters <= EPSILON:
		clay_filter_clean_liters = CLAY_FILTER_CAPACITY_LITERS

	clay_filter_changed.emit(clay_filter_dirty_liters, clay_filter_clean_liters)


func _apply_potable_hydration(vitals: SurvivalVitals, liters_consumed: float) -> void:
	if vitals == null or liters_consumed <= 0.0:
		return

	var water_portion := ItemData.new()
	water_portion.id = "water_portion"
	water_portion.thirst_restore = liters_consumed * THIRST_RESTORE_PER_LITER
	vitals.consume_item(water_portion)


func _apply_dirty_water_penalty(vitals: SurvivalVitals, liters_consumed: float) -> void:
	dirty_water_consumed_penalty.emit()
	if vitals == null or liters_consumed <= 0.0:
		return

	var thirst_loss: float = liters_consumed * DIRTY_WATER_THIRST_PENALTY_PER_LITER
	vitals.thirst = clampf(vitals.thirst - thirst_loss, 0.0, 100.0)
	vitals.apply_stress_delta(DIRTY_WATER_STRESS_DELTA, "dirty_water_nausea")
	vitals.vitals_changed.emit(vitals.thirst, vitals.hunger, vitals.temperature, vitals.fatigue, vitals.stress)


func _is_grid_online() -> bool:
	if EventManager != null:
		return EventManager.is_water_grid_online
	return is_water_grid_online


func _on_water_grid_changed(is_online: bool) -> void:
	is_water_grid_online = is_online
	if is_online and roof_tank_liters < ROOF_TANK_CAPACITY_LITERS:
		roof_tank_liters = ROOF_TANK_CAPACITY_LITERS
		roof_tank_changed.emit(roof_tank_liters, ROOF_TANK_CAPACITY_LITERS)
