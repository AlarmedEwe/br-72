class_name CarTrunkInteractable
extends Interactable3D
## Physical car trunk in the garage connected to `ShoppingManager.car_cargo`.
##
## Opens `StorageTransferUI` so the player can unload purchased Day 0 supplies
## into pockets or two-handed carry slots.

const CONTAINER_ID: String = "car_trunk"
const ACTION_OPEN_TRUNK_ID: String = "open_trunk"


func _ready() -> void:
	if display_name_key.is_empty():
		display_name_key = "UI_CONTAINER_CAR_TRUNK"
	if room_id.is_empty():
		room_id = "garage"
	super._ready()


func get_context_actions(_player: Node3D) -> Array[Dictionary]:
	return [
		{
			"id": ACTION_OPEN_TRUNK_ID,
			"label_key": "ACTION_OPEN_TRUNK",
			"enabled": true,
		}
	]


func execute_action(action_id: String, _player: Node3D) -> void:
	if action_id != ACTION_OPEN_TRUNK_ID:
		return

	var items: Array = []
	var metadata: Dictionary = {
		"container_id": CONTAINER_ID,
		"max_weight_kg": CarCargo.MAX_WEIGHT_KG,
		"current_weight_kg": 0.0,
	}

	if ShoppingManager != null and ShoppingManager.car_cargo != null:
		items = ShoppingManager.car_cargo.stored_items
		metadata["cargo"] = ShoppingManager.car_cargo
		metadata["current_weight_kg"] = ShoppingManager.car_cargo.current_weight_kg

	if AudioManager != null:
		AudioManager.play_sfx("trunk_open")
	if UIManager != null:
		UIManager.open_storage_transfer(CONTAINER_ID, "UI_CONTAINER_CAR_TRUNK", items, metadata)
