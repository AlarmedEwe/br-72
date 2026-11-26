class_name SofaInteractable
extends Interactable3D
## Living room sofa interactable for resting at 4.0x time acceleration.
##
## Activates `TimeManager.SCALE_REST_SOFA` (`4.0x`) and automatically restores
## `TimeManager.SCALE_NORMAL` (`1.0x`) when the player starts moving again.

const ACTION_REST_ID: String = "rest"
const ACTION_STOP_REST_ID: String = "stop_rest"

var _is_resting: bool = false
var _resting_player: Node3D = null


func _ready() -> void:
	if display_name_key.is_empty():
		display_name_key = "ACTION_REST"
	if room_id.is_empty():
		room_id = "living_room"
	super._ready()

	if GameManager != null and not GameManager.session_reset.is_connected(_reset_rest_state):
		GameManager.session_reset.connect(_reset_rest_state)


func get_context_actions(_player: Node3D) -> Array[Dictionary]:
	if _is_resting and TimeManager != null and is_equal_approx(TimeManager.time_scale, TimeManager.SCALE_REST_SOFA):
		return [
			{
				"id": ACTION_STOP_REST_ID,
				"label_key": "ACTION_CLOSE",
				"enabled": true,
			}
		]
	return [
		{
			"id": ACTION_REST_ID,
			"label_key": "ACTION_REST",
			"enabled": true,
		}
	]


func execute_action(action_id: String, player: Node3D) -> void:
	match action_id:
		ACTION_REST_ID:
			_start_resting(player)
		ACTION_STOP_REST_ID:
			_stop_resting()


func _start_resting(player: Node3D) -> void:
	_disconnect_player_movement()
	_is_resting = true
	_resting_player = player
	if player != null and player.has_signal("movement_started"):
		if not player.is_connected("movement_started", _on_player_movement_started):
			player.connect("movement_started", _on_player_movement_started)
	if TimeManager != null:
		TimeManager.set_time_scale(TimeManager.SCALE_REST_SOFA)
	if AudioManager != null:
		AudioManager.play_sfx("sofa_sit")


func _stop_resting() -> void:
	_disconnect_player_movement()
	_is_resting = false
	if TimeManager != null and is_equal_approx(TimeManager.time_scale, TimeManager.SCALE_REST_SOFA):
		TimeManager.set_time_scale(TimeManager.SCALE_NORMAL)


func _on_player_movement_started() -> void:
	_stop_resting()


func _reset_rest_state() -> void:
	_disconnect_player_movement()
	_is_resting = false


func _disconnect_player_movement() -> void:
	if is_instance_valid(_resting_player) and _resting_player.has_signal("movement_started"):
		if _resting_player.is_connected("movement_started", _on_player_movement_started):
			_resting_player.disconnect("movement_started", _on_player_movement_started)
	_resting_player = null
