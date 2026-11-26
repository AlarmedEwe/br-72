class_name FridgeSystem
extends Node
## Thermal fridge simulation and perishable item spoilage system.
##
## Before the D1 10:00 power outage (`EventManager.is_power_online == true`),
## `residual_cold` stays at 100% and opening the door incurs no penalty.
## Once power is lost, `residual_cold` decays at `HOURLY_DECAY_CLOSED` (1.0%/h)
## while closed, loses `DOOR_OPEN_COLD_PENALTY` (8.0%) on every door opening,
## and spoils stored perishable items rapidly once `residual_cold < SPOILAGE_THRESHOLD` (20.0%).

signal residual_cold_changed(cold_percent: float)
signal item_spoiled(item: ItemData)

const DOOR_OPEN_COLD_PENALTY: float = 8.0
const HOURLY_DECAY_CLOSED: float = 1.0
const SPOILAGE_THRESHOLD: float = 20.0
## Spoilage progress per virtual hour when `residual_cold < SPOILAGE_THRESHOLD`.
## At 50.0%/h base (up to 75.0%/h at 0% cold), perishables spoil within ~1.3–2h.
const SPOILAGE_BASE_RATE_PER_HOUR: float = 50.0
const SPOILAGE_ZERO_COLD_BONUS_RATE: float = 25.0

var residual_cold: float = 100.0
var stored_items: Array[ItemData] = []

var _is_power_online: bool = true
var _last_processed_minute: int = -1
var _spoilage_progress: Dictionary = {} ## Key: ItemData instance, Value: float (0.0..100.0)


func _ready() -> void:
	_bind_autoloads()


## Resets the fridge to full cold, online power state, and clears stored items.
func reset_fridge() -> void:
	residual_cold = 100.0
	stored_items.clear()
	_spoilage_progress.clear()
	var event_mgr: Node = _get_autoload("EventManager")
	_is_power_online = bool(event_mgr.get("is_power_online")) if event_mgr != null else true
	var time_mgr: Node = _get_autoload("TimeManager")
	_last_processed_minute = int(time_mgr.get("elapsed_virtual_minutes")) if time_mgr != null else -1
	residual_cold_changed.emit(residual_cold)


## Updates whether grid electricity is supplying the fridge.
func set_power_online(online: bool) -> void:
	_is_power_online = online
	if _is_power_online and not is_equal_approx(residual_cold, 100.0):
		residual_cold = 100.0
		residual_cold_changed.emit(residual_cold)


## Opens the fridge door, applying `-8.0%` residual cold penalty when power is offline.
func open_door() -> void:
	var audio_mgr: Node = _get_autoload("AudioManager")
	if audio_mgr != null and audio_mgr.has_method("play_sfx"):
		audio_mgr.call("play_sfx", "fridge_door_open")

	if _is_power_online:
		return

	var previous_cold: float = residual_cold
	residual_cold = maxf(0.0, residual_cold - DOOR_OPEN_COLD_PENALTY)
	if not is_equal_approx(previous_cold, residual_cold):
		residual_cold_changed.emit(residual_cold)


## Alias for `open_door()` for convenience and backward compatibility.
func open_fridge() -> void:
	open_door()


## Stores `item` inside the fridge. Returns false if `item` is null.
func add_item(item: ItemData) -> bool:
	if item == null:
		return false
	stored_items.append(item)
	if item.is_perishable and not _spoilage_progress.has(item):
		_spoilage_progress[item] = 0.0
	return true


## Removes a single instance of `item` from the fridge. Returns true if found and removed.
func remove_item(item: ItemData) -> bool:
	if item == null:
		return false
	var idx: int = stored_items.find(item)
	if idx == -1:
		return false
	stored_items.remove_at(idx)
	if not stored_items.has(item):
		_spoilage_progress.erase(item)
	return true


## Returns true when residual cold is below the spoilage threshold (`< 20.0%`).
func is_spoilage_risk() -> bool:
	return residual_cold < SPOILAGE_THRESHOLD


## Advances the fridge thermal simulation by `virtual_hours`.
## Useful both for `TimeManager` minute ticks and deterministic unit tests.
func advance_virtual_hours(virtual_hours: float) -> void:
	if virtual_hours <= 0.0:
		return

	if _is_power_online:
		if not is_equal_approx(residual_cold, 100.0):
			residual_cold = 100.0
			residual_cold_changed.emit(residual_cold)
		return

	var previous_cold: float = residual_cold
	residual_cold = maxf(0.0, residual_cold - (HOURLY_DECAY_CLOSED * virtual_hours))
	if not is_equal_approx(previous_cold, residual_cold):
		residual_cold_changed.emit(residual_cold)

	if is_spoilage_risk():
		_advance_perishable_spoilage(virtual_hours)


func _advance_perishable_spoilage(virtual_hours: float) -> void:
	if stored_items.is_empty():
		return

	var cold_deficit_ratio: float = clampf((SPOILAGE_THRESHOLD - residual_cold) / SPOILAGE_THRESHOLD, 0.0, 1.0)
	var rate_per_hour: float = SPOILAGE_BASE_RATE_PER_HOUR + (SPOILAGE_ZERO_COLD_BONUS_RATE * cold_deficit_ratio)
	var delta_spoilage: float = rate_per_hour * virtual_hours

	var spoiled_items: Array[ItemData] = []
	var processed_unique: Dictionary = {}

	for item: ItemData in stored_items:
		if item == null or not item.is_perishable:
			continue
		if processed_unique.has(item):
			continue
		processed_unique[item] = true

		var current_progress: float = float(_spoilage_progress.get(item, 0.0)) + delta_spoilage
		if current_progress >= 100.0:
			spoiled_items.append(item)
		else:
			_spoilage_progress[item] = current_progress

	for spoiled: ItemData in spoiled_items:
		_spoilage_progress.erase(spoiled)
		while stored_items.has(spoiled):
			stored_items.erase(spoiled)
			item_spoiled.emit(spoiled)


func _bind_autoloads() -> void:
	var event_mgr: Node = _get_autoload("EventManager")
	if event_mgr != null:
		_is_power_online = bool(event_mgr.get("is_power_online"))
		if event_mgr.has_signal("power_grid_changed") and not event_mgr.is_connected("power_grid_changed", _on_power_grid_changed):
			event_mgr.connect("power_grid_changed", _on_power_grid_changed)

	var time_mgr: Node = _get_autoload("TimeManager")
	if time_mgr != null:
		_last_processed_minute = int(time_mgr.get("elapsed_virtual_minutes"))
		if time_mgr.has_signal("minute_passed") and not time_mgr.is_connected("minute_passed", _on_minute_passed):
			time_mgr.connect("minute_passed", _on_minute_passed)

	var game_mgr: Node = _get_autoload("GameManager")
	if game_mgr != null:
		if game_mgr.has_signal("session_reset") and not game_mgr.is_connected("session_reset", reset_fridge):
			game_mgr.connect("session_reset", reset_fridge)


func _on_power_grid_changed(is_online: bool) -> void:
	set_power_online(is_online)


func _on_minute_passed(total_minutes: int) -> void:
	if _last_processed_minute < 0:
		_last_processed_minute = total_minutes
		return
	var delta_minutes: int = total_minutes - _last_processed_minute
	if delta_minutes <= 0:
		return
	_last_processed_minute = total_minutes
	advance_virtual_hours(float(delta_minutes) / 60.0)


func _get_autoload(autoload_name: String) -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/" + autoload_name)
