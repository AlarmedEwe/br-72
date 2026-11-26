class_name FridgeInteractable
extends Interactable3D
## Kitchen thermal refrigerator interactable.
##
## Opening the door invokes `FridgeSystem.open_door()` (-8% residual cold when
## power is offline) and opens `StorageTransferUI` bound to `fridge`.

const CONTAINER_ID: String = "fridge"
const ACTION_OPEN_FRIDGE_ID: String = "open_fridge"

@export var fridge_system_path: NodePath

var _fridge_system: FridgeSystem = null


func _ready() -> void:
	if display_name_key.is_empty():
		display_name_key = "UI_CONTAINER_FRIDGE"
	if room_id.is_empty():
		room_id = "kitchen"
	super._ready()


func bind_fridge_system(system: FridgeSystem) -> void:
	_fridge_system = system


func get_context_actions(_player: Node3D) -> Array[Dictionary]:
	return [
		{
			"id": ACTION_OPEN_FRIDGE_ID,
			"label_key": "ACTION_OPEN",
			"enabled": true,
		}
	]


func execute_action(action_id: String, _player: Node3D) -> void:
	if action_id != ACTION_OPEN_FRIDGE_ID:
		return

	var fridge: FridgeSystem = _resolve_fridge_system()
	var items: Array = []
	var metadata: Dictionary = {"container_id": CONTAINER_ID}

	if fridge != null:
		fridge.open_door()
		items = fridge.stored_items
		metadata["fridge_system"] = fridge
		metadata["residual_cold"] = fridge.residual_cold
		metadata["is_spoilage_risk"] = fridge.is_spoilage_risk()
	elif AudioManager != null:
		AudioManager.play_sfx("fridge_door_open")

	if UIManager != null:
		UIManager.open_storage_transfer(CONTAINER_ID, "UI_CONTAINER_FRIDGE", items, metadata)


func _resolve_fridge_system() -> FridgeSystem:
	if is_instance_valid(_fridge_system):
		return _fridge_system
	if not fridge_system_path.is_empty():
		var node: Node = get_node_or_null(fridge_system_path)
		if node is FridgeSystem:
			_fridge_system = node as FridgeSystem
			return _fridge_system
	var tree: SceneTree = get_tree()
	if tree != null and tree.root != null:
		_fridge_system = _find_node_of_type(tree.root) as FridgeSystem
	return _fridge_system


func _find_node_of_type(root: Node) -> Node:
	if root is FridgeSystem:
		return root
	for child in root.get_children():
		var found: Node = _find_node_of_type(child)
		if found != null:
			return found
	return null
