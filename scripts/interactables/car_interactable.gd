class_name CarInteractable
extends Interactable3D
## Popular car parked in the garage (D0 Expedition Hub).
##
## Opens the diegetic Car Expedition Menu while in Day 0 (`TimeManager.is_d0`).
## After the 01:00 lockdown (`not TimeManager.is_d0`), blocks departure and
## displays `DIALOG_CAR_ROADS_BLOCKED` per GDD Section 10.2.

const ACTION_USE_CAR_ID: String = "use_car"

@export var car_screen_scene: PackedScene


func _ready() -> void:
	if display_name_key.is_empty():
		display_name_key = "UI_CAR_TITLE"
	if room_id.is_empty():
		room_id = "garage"
	super._ready()


## Direct interaction entry point per GDD Section 10.2.
func interact(_player: Node3D) -> void:
	_trigger_car_interaction()


func get_context_actions(_player: Node3D) -> Array[Dictionary]:
	return [
		{
			"id": ACTION_USE_CAR_ID,
			"label_key": "ACTION_USE_CAR",
			"enabled": true,
		}
	]


func execute_action(action_id: String, _player: Node3D) -> void:
	if action_id == ACTION_USE_CAR_ID:
		_trigger_car_interaction()


func _trigger_car_interaction() -> void:
	if TimeManager != null and not TimeManager.is_d0:
		if AudioManager != null:
			AudioManager.play_sfx("car_door_locked")
		if UIManager != null:
			UIManager.show_dialog(tr("DIALOG_CAR_ROADS_BLOCKED"))
		return

	if AudioManager != null:
		AudioManager.play_sfx("car_door_open")
	if UIManager != null:
		UIManager.open_car_expedition_menu()
