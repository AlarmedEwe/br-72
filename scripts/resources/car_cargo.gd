class_name CarCargo
extends Resource
## Car trunk cargo container used during Day 0 expeditions and physical unloading.

const MAX_WEIGHT_KG: float = 100.0

@export var current_weight_kg: float = 0.0
@export var stored_items: Array[ItemData] = []

var _item_weights: Array[float] = []


## Returns true if an additional item of `weight` kg fits inside the trunk.
func can_add(weight: float) -> bool:
	if weight < 0.0:
		return false
	return current_weight_kg + weight <= MAX_WEIGHT_KG


## Adds `item` with the given `weight` (kg) to the trunk if capacity allows.
func add_item(item: ItemData, weight: float) -> bool:
	if item == null or not can_add(weight):
		return false
	stored_items.append(item)
	_item_weights.append(weight)
	current_weight_kg += weight
	return true


## Removes the first matching `item` from the trunk and updates `current_weight_kg`.
## If `weight` is omitted or <= 0.0, subtracts the weight recorded when the item was added.
func remove_item(item: ItemData, weight: float = -1.0) -> bool:
	var idx: int = stored_items.find(item)
	if idx == -1:
		return false
	var weight_to_remove: float = weight
	if weight_to_remove < 0.0 and idx < _item_weights.size():
		weight_to_remove = _item_weights[idx]
	stored_items.remove_at(idx)
	if idx < _item_weights.size():
		_item_weights.remove_at(idx)
	current_weight_kg = maxf(0.0, current_weight_kg - maxf(0.0, weight_to_remove))
	return true


## Empties all items from the trunk and resets weight to zero.
func clear() -> void:
	stored_items.clear()
	_item_weights.clear()
	current_weight_kg = 0.0


## Returns remaining trunk capacity in kilograms.
func get_remaining_capacity_kg() -> float:
	return maxf(0.0, MAX_WEIGHT_KG - current_weight_kg)
