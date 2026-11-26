class_name BedInteractable
extends Interactable3D
## Bedroom bed interactable for sleeping at 8.0x time acceleration.
##
## Activates `TimeManager.SCALE_SLEEP_BED` (`8.0x`) and automatically restores
## `TimeManager.SCALE_NORMAL` (`1.0x`) when the player starts moving again.

const ACTION_SLEEP_ID: String = "sleep"
const ACTION_WAKE_UP_ID: String = "wake_up"

var _is_sleeping: bool = false
var _sleeping_player: Node3D = null


func _ready() -> void:
	if display_name_key.is_empty():
		display_name_key = "ACTION_SLEEP"
	if room_id.is_empty():
		room_id = "bedroom"
	super._ready()

	if GameManager != null and not GameManager.session_reset.is_connected(_reset_sleep_state):
		GameManager.session_reset.connect(_reset_sleep_state)


func get_context_actions(_player: Node3D) -> Array[Dictionary]:
	if _is_sleeping and TimeManager != null and is_equal_approx(TimeManager.time_scale, TimeManager.SCALE_SLEEP_BED):
		return [
			{
				"id": ACTION_WAKE_UP_ID,
				"label_key": "ACTION_CLOSE",
				"enabled": true,
			}
		]
	return [
		{
			"id": ACTION_SLEEP_ID,
			"label_key": "ACTION_SLEEP",
			"enabled": true,
		}
	]


func execute_action(action_id: String, player: Node3D) -> void:
	match action_id:
		ACTION_SLEEP_ID:
			_start_sleeping(player)
		ACTION_WAKE_UP_ID:
			_stop_sleeping()


func _start_sleeping(player: Node3D) -> void:
	_disconnect_player_movement()
	_is_sleeping = true
	_sleeping_player = player
	if player != null and player.has_signal("movement_started"):
		if not player.is_connected("movement_started", _on_player_movement_started):
			player.connect("movement_started", _on_player_movement_started)
	if TimeManager != null:
		TimeManager.set_time_scale(TimeManager.SCALE_SLEEP_BED)
	if AudioManager != null:
		AudioManager.play_sfx("bed_lie_down")


func _stop_sleeping() -> void:
	_disconnect_player_movement()
	_is_sleeping = false
	if TimeManager != null and is_equal_approx(TimeManager.time_scale, TimeManager.SCALE_SLEEP_BED):
		TimeManager.set_time_scale(TimeManager.SCALE_NORMAL)


func _on_player_movement_started() -> void:
	_stop_sleeping()


func _reset_sleep_state() -> void:
	_disconnect_player_movement()
	_is_sleeping = false


func _disconnect_player_movement() -> void:
	if is_instance_valid(_sleeping_player) and _sleeping_player.has_signal("movement_started"):
		if _sleeping_player.is_connected("movement_started", _on_player_movement_started):
			_sleeping_player.disconnect("movement_started", _on_player_movement_started)
	_sleeping_player = null
