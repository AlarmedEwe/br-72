class_name PantryInteractable
extends Interactable3D
## Kitchen pantry cupboard for dry and non-perishable supplies.
##
## Opens `StorageTransferUI` bound to the canonical `pantry` container.

signal pantry_items_changed(items: Array[ItemData])

const CONTAINER_ID: String = "pantry"
const ACTION_OPEN_PANTRY_ID: String = "open_pantry"

var stored_items: Array[ItemData] = []


func _ready() -> void:
	if display_name_key.is_empty():
		display_name_key = "UI_CONTAINER_PANTRY"
	if room_id.is_empty():
		room_id = "kitchen"
	super._ready()

	if GameManager != null and not GameManager.session_reset.is_connected(reset_pantry):
		GameManager.session_reset.connect(reset_pantry)


func reset_pantry() -> void:
	stored_items.clear()
	pantry_items_changed.emit(stored_items)


func add_item(item: ItemData) -> bool:
	if item == null:
		return false
	stored_items.append(item)
	pantry_items_changed.emit(stored_items)
	return true


func remove_item(item: ItemData) -> bool:
	if item == null:
		return false
	var idx: int = stored_items.find(item)
	if idx == -1:
		return false
	stored_items.remove_at(idx)
	pantry_items_changed.emit(stored_items)
	return true


func get_context_actions(_player: Node3D) -> Array[Dictionary]:
	return [
		{
			"id": ACTION_OPEN_PANTRY_ID,
			"label_key": "ACTION_OPEN",
			"enabled": true,
		}
	]


func execute_action(action_id: String, _player: Node3D) -> void:
	if action_id != ACTION_OPEN_PANTRY_ID:
		return

	if AudioManager != null:
		AudioManager.play_sfx("pantry_open")
	if UIManager != null:
		UIManager.open_storage_transfer(
			CONTAINER_ID,
			"UI_CONTAINER_PANTRY",
			stored_items,
			{
				"container_id": CONTAINER_ID,
				"pantry": self,
			}
		)
