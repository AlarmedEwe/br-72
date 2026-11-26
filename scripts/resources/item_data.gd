class_name ItemData
extends Resource
## Typed item definition for 72 Horas (BR 72).
##
## i18n rule: Never store raw display strings here. Store translation keys in
## `name_key` and `desc_key` and resolve them through `get_localized_name()` /
## `get_localized_desc()`.

@export var id: String = ""
@export var name_key: String = "" ## Ex: "ITEM_BUCKET_NAME"
@export var desc_key: String = "" ## Ex: "ITEM_BUCKET_DESC"
@export var icon: Texture2D
@export var is_heavy: bool = false
@export var is_perishable: bool = false
@export var is_dry_food: bool = false
@export var hunger_restore: float = 0.0
@export var thirst_restore: float = 0.0
@export var temp_restore: float = 0.0
@export var fatigue_restore: float = 0.0
@export var stress_relief: float = 0.0
@export var max_durability: float = 100.0
@export var special_tag: String = "" ## Canonical tags: "CURES_INJURY", "REPAIRS_GAS_REGULATOR", "PURIFIES_WATER", "SEALS_LEAK", "GAS_CYLINDER", "FLASHLIGHT", "BATTERY_AA", "MATCHES", "CANDLE", "INSULATING_TAPE", "CONTAINER_BUCKET", "CONTAINER_GALLON_20L", "CALMING_MEDS"


## Returns the localized display name for this item.
func get_localized_name() -> String:
	return tr(name_key)


## Returns the localized description for this item.
func get_localized_desc() -> String:
	return tr(desc_key)
