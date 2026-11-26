class_name WindowDoorInteractable
extends Interactable3D
## House window or door interactable that can be locked/unlocked via `HouseHazardSystem`.
##
## Locking windows protects candles during the Day 1 22:00 windstorm; locking
## doors relieves fear during Day 3 07:00 veranda knocking.

const ACTION_LOCK_ID: String = "lock"
const ACTION_UNLOCK_ID: String = "unlock"

@export var opening_id: String = "window_living_front"
@export_enum("window", "door") var opening_type: String = "window"
@export var initially_locked: bool = false
@export var hazard_system_path: NodePath

var _hazard_system: HouseHazardSystem = null


func _ready() -> void:
	if display_name_key.is_empty():
		display_name_key = "ACTION_LOCK"
	if room_id.is_empty():
		room_id = "living_room"
	super._ready()
	call_deferred("_register_with_hazard_system")


func bind_hazard_system(hazards: HouseHazardSystem) -> void:
	_hazard_system = hazards
	_register_with_hazard_system()


func get_context_actions(_player: Node3D) -> Array[Dictionary]:
	var hazards: HouseHazardSystem = _resolve_hazard_system()
	var is_locked: bool = hazards.is_opening_locked(opening_id) if hazards != null else initially_locked

	if is_locked:
		return [
			{
				"id": ACTION_UNLOCK_ID,
				"label_key": "ACTION_UNLOCK",
				"enabled": true,
			}
		]
	return [
		{
			"id": ACTION_LOCK_ID,
			"label_key": "ACTION_LOCK",
			"enabled": true,
		}
	]


func execute_action(action_id: String, _player: Node3D) -> void:
	var hazards: HouseHazardSystem = _resolve_hazard_system()
	if hazards == null:
		return

	_register_with_hazard_system()
	match action_id:
		ACTION_LOCK_ID:
			hazards.set_opening_locked(opening_id, room_id, true)
		ACTION_UNLOCK_ID:
			hazards.set_opening_locked(opening_id, room_id, false)


func _register_with_hazard_system() -> void:
	var hazards: HouseHazardSystem = _resolve_hazard_system()
	if hazards == null or opening_id.is_empty() or room_id.is_empty():
		return
	if not hazards.locked_openings.has(opening_id):
		hazards.register_opening(opening_id, room_id, opening_type, initially_locked)


func _resolve_hazard_system() -> HouseHazardSystem:
	if is_instance_valid(_hazard_system):
		return _hazard_system
	if not hazard_system_path.is_empty():
		var node: Node = get_node_or_null(hazard_system_path)
		if node is HouseHazardSystem:
			_hazard_system = node as HouseHazardSystem
			return _hazard_system
	var tree: SceneTree = get_tree()
	if tree != null and tree.root != null:
		_hazard_system = _find_node_of_type(tree.root) as HouseHazardSystem
	return _hazard_system


func _find_node_of_type(root: Node) -> Node:
	if root is HouseHazardSystem:
		return root
	for child in root.get_children():
		var found: Node = _find_node_of_type(child)
		if found != null:
			return found
	return null
