class_name CarCargo
extends Resource
## Car trunk cargo container used during Day 0 expeditions and physical unloading.

const MAX_WEIGHT_KG: float = 100.0
const WEIGHT_EPSILON: float = 0.0001

@export var current_weight_kg: float = 0.0
@export var stored_items: Array[ItemData] = []

var _item_weights: Array[float] = []


## Returns true if an additional item of `weight` kg fits inside the trunk.
func can_add(weight: float) -> bool:
	if is_nan(weight) or is_inf(weight) or weight < 0.0:
		return false
	return current_weight_kg + weight <= MAX_WEIGHT_KG + WEIGHT_EPSILON


## Adds `item` with the given `weight` (kg) to the trunk if capacity allows.
func add_item(item: ItemData, weight: float) -> bool:
	if item == null or not can_add(weight):
		return false
	_sync_weight_array_if_needed()
	stored_items.append(item)
	_item_weights.append(weight)
	_recalculate_weight()
	return true


## Removes the first matching `item` from the trunk and updates `current_weight_kg`.
## If `weight` is omitted or < 0.0, subtracts the exact weight recorded when the item was added.
func remove_item(item: ItemData, weight: float = -1.0) -> bool:
	if item == null:
		return false
	var idx: int = stored_items.find(item)
	if idx == -1:
		return false

	stored_items.remove_at(idx)
	if idx < _item_weights.size():
		_item_weights.remove_at(idx)
		if _item_weights.size() == stored_items.size():
			_recalculate_weight()
			return true

	if weight > 0.0:
		current_weight_kg = maxf(0.0, snappedf(current_weight_kg - weight, 0.001))
	if stored_items.is_empty():
		current_weight_kg = 0.0
	return true


## Empties all items from the trunk and resets weight to zero.
func clear() -> void:
	stored_items.clear()
	_item_weights.clear()
	current_weight_kg = 0.0


## Returns remaining trunk capacity in kilograms.
func get_remaining_capacity_kg() -> float:
	return maxf(0.0, snappedf(MAX_WEIGHT_KG - current_weight_kg, 0.001))


## Alias for `get_remaining_capacity_kg()`.
func get_remaining_weight_kg() -> float:
	return get_remaining_capacity_kg()


## Returns the exact recorded weight (kg) of the first matching `item`, or -1.0 if not found.
func get_item_weight(item: ItemData) -> float:
	if item == null:
		return -1.0
	var idx: int = stored_items.find(item)
	if idx == -1 or idx >= _item_weights.size():
		return -1.0
	return _item_weights[idx]


## Returns the number of items currently stored in the trunk.
func get_item_count() -> int:
	return stored_items.size()


## Returns true if the trunk contains no items.
func is_empty() -> bool:
	return stored_items.is_empty()


func _sync_weight_array_if_needed() -> void:
	while _item_weights.size() < stored_items.size():
		_item_weights.append(0.0)
	while _item_weights.size() > stored_items.size():
		_item_weights.pop_back()


func _recalculate_weight() -> void:
	var total: float = 0.0
	for w: float in _item_weights:
		total += maxf(0.0, w)
	current_weight_kg = maxf(0.0, snappedf(total, 0.001))
