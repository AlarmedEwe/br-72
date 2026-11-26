class_name StoreItem
extends Resource
## Catalog entry pairing an `ItemData` with store-specific price, queue time, and weight.

@export var item_data: ItemData
@export var price_brl: float = 20.0
@export var search_and_queue_time_minutes: int = 10
@export var weight_kg: float = 2.0
