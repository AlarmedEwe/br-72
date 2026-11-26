class_name FamilyAlbumInteractable
extends Interactable3D
## Family photo album on the living room coffee table.
##
## Starts a 10-second reading session via `StressModifiers.start_reading_album()`,
## relieving `-15%` stress and displaying `DIALOG_ALBUM_CALM` upon completion.

const ACTION_READ_ALBUM_ID: String = "read_album"

@export var stress_modifiers_path: NodePath

var _stress_modifiers: StressModifiers = null


func _ready() -> void:
	if display_name_key.is_empty():
		display_name_key = "ACTION_READ_ALBUM"
	if room_id.is_empty():
		room_id = "living_room"
	super._ready()


func bind_stress_modifiers(modifiers: StressModifiers) -> void:
	_stress_modifiers = modifiers


func get_context_actions(player: Node3D) -> Array[Dictionary]:
	var modifiers: StressModifiers = _resolve_stress_modifiers(player)
	var is_reading: bool = modifiers != null and modifiers.is_album_reading_active

	return [
		{
			"id": ACTION_READ_ALBUM_ID,
			"label_key": "ACTION_READ_ALBUM",
			"enabled": not is_reading,
		}
	]


func execute_action(action_id: String, player: Node3D) -> void:
	if action_id != ACTION_READ_ALBUM_ID:
		return

	var modifiers: StressModifiers = _resolve_stress_modifiers(player)
	if modifiers == null:
		return
	if modifiers.is_album_reading_active:
		return

	if not modifiers.album_reading_completed.is_connected(_on_album_reading_completed):
		modifiers.album_reading_completed.connect(_on_album_reading_completed, CONNECT_ONE_SHOT)

	modifiers.start_reading_album()


func _on_album_reading_completed(_stress_relief: float) -> void:
	if UIManager != null:
		UIManager.show_dialog(tr("DIALOG_ALBUM_CALM"))


func _resolve_stress_modifiers(player: Node3D) -> StressModifiers:
	if is_instance_valid(_stress_modifiers):
		return _stress_modifiers
	if player != null and "stress_modifiers" in player and player.stress_modifiers is StressModifiers:
		_stress_modifiers = player.stress_modifiers
		return _stress_modifiers
	if not stress_modifiers_path.is_empty():
		var node: Node = get_node_or_null(stress_modifiers_path)
		if node is StressModifiers:
			_stress_modifiers = node as StressModifiers
			return _stress_modifiers
	var tree: SceneTree = get_tree()
	if tree != null and tree.root != null:
		_stress_modifiers = _find_node_of_type(tree.root) as StressModifiers
	return _stress_modifiers


func _find_node_of_type(root: Node) -> Node:
	if root is StressModifiers:
		return root
	for child in root.get_children():
		var found: Node = _find_node_of_type(child)
		if found != null:
			return found
	return null
