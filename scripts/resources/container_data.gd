class_name ContainerData
extends Resource
## Liquid container state for buckets (15L), water gallons (20L), and the clay filter (8L).

enum LiquidType {
	EMPTY,
	CLEAN_WATER,
	DIRTY_WATER,
	BOILED_WATER,
}

@export var container_id: String = ""
@export var name_key: String = "" ## Ex: "ITEM_BUCKET_NAME"
@export var capacity_liters: float = 15.0 ## Bucket 15L, Gallon 20L, Clay Filter 8L
@export var current_liters: float = 0.0
@export var liquid_type: LiquidType = LiquidType.EMPTY
@export var is_heavy: bool = true


## Returns the localized display name for this container.
func get_localized_name() -> String:
	return tr(name_key)


## Returns true if the container has reached its maximum liquid capacity.
func is_full() -> bool:
	return current_liters >= capacity_liters


## Returns true if the container holds potable water (clean or boiled).
func is_potable() -> bool:
	return liquid_type == LiquidType.CLEAN_WATER or liquid_type == LiquidType.BOILED_WATER


## Adds up to `liters` of `type` into the container and returns the actual amount added.
## Mixing `DIRTY_WATER` with any potable water contaminates the container to `DIRTY_WATER`.
func add_liquid(liters: float, type: LiquidType) -> float:
	if liters <= 0.0 or type == LiquidType.EMPTY or is_full():
		return 0.0

	var space: float = maxf(0.0, capacity_liters - current_liters)
	var added: float = minf(liters, space)
	if added <= 0.0:
		return 0.0

	if current_liters <= 0.0 or liquid_type == LiquidType.EMPTY:
		liquid_type = type
	elif liquid_type != type:
		if liquid_type == LiquidType.DIRTY_WATER or type == LiquidType.DIRTY_WATER:
			liquid_type = LiquidType.DIRTY_WATER
		else:
			liquid_type = LiquidType.CLEAN_WATER

	current_liters += added
	return added


## Drains up to `liters` from the container and returns the actual amount drained.
## Automatically resets `liquid_type` to `LiquidType.EMPTY` when emptied.
func drain_liquid(liters: float) -> float:
	if liters <= 0.0 or current_liters <= 0.0:
		return 0.0

	var drained: float = minf(liters, current_liters)
	current_liters = maxf(0.0, current_liters - drained)
	if current_liters <= 0.0001:
		current_liters = 0.0
		liquid_type = LiquidType.EMPTY
	return drained
