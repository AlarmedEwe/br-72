class_name RadioInteractable
extends Interactable3D
## Battery-powered AM/FM radio in the living room.
##
## Opens `RadioTunerUI` via `UIManager.open_radio_tuner()` and allows replacing
## the AA battery directly via `CommsSystem.recharge_radio_with_battery()`.

const ACTION_TUNE_RADIO_ID: String = "tune_radio"
const ACTION_RECHARGE_RADIO_ID: String = "recharge_radio"

@export var comms_system_path: NodePath

var _comms_system: CommsSystem = null


func _ready() -> void:
	if display_name_key.is_empty():
		display_name_key = "UI_RADIO_TITLE"
	if room_id.is_empty():
		room_id = "living_room"
	super._ready()


func bind_comms_system(comms: CommsSystem) -> void:
	_comms_system = comms


func get_context_actions(player: Node3D) -> Array[Dictionary]:
	var inv: HybridInventory = _resolve_inventory(player)
	var has_battery: bool = inv != null and inv.has_item_with_tag("BATTERY_AA")

	return [
		{
			"id": ACTION_TUNE_RADIO_ID,
			"label_key": "ACTION_TUNE_RADIO",
			"enabled": true,
		},
		{
			"id": ACTION_RECHARGE_RADIO_ID,
			"label_key": "ACTION_RECHARGE_RADIO",
			"enabled": has_battery,
		},
	]


func execute_action(action_id: String, player: Node3D) -> void:
	match action_id:
		ACTION_TUNE_RADIO_ID:
			if AudioManager != null:
				AudioManager.play_sfx("radio_dial_click")
			if UIManager != null:
				UIManager.open_radio_tuner()

		ACTION_RECHARGE_RADIO_ID:
			var inv: HybridInventory = _resolve_inventory(player)
			if inv == null or not inv.has_item_with_tag("BATTERY_AA"):
				if UIManager != null:
					UIManager.show_dialog(tr("DIALOG_NEED_BATTERY"))
				return
			var comms: CommsSystem = _resolve_comms_system()
			if comms != null and comms.recharge_radio_with_battery():
				inv.consume_item_with_tag("BATTERY_AA")
				if AudioManager != null:
					AudioManager.play_sfx("battery_insert")


func _resolve_comms_system() -> CommsSystem:
	if is_instance_valid(_comms_system):
		return _comms_system
	if not comms_system_path.is_empty():
		var node: Node = get_node_or_null(comms_system_path)
		if node is CommsSystem:
			_comms_system = node as CommsSystem
			return _comms_system
	var tree: SceneTree = get_tree()
	if tree != null and tree.root != null:
		_comms_system = _find_node_matching(tree.root, func(n: Node) -> bool: return n is CommsSystem) as CommsSystem
	return _comms_system


func _resolve_inventory(player: Node3D) -> HybridInventory:
	if player != null:
		var direct: Node = player.get_node_or_null("HybridInventory")
		if direct is HybridInventory:
			return direct as HybridInventory
		var child_inv: Node = _find_node_matching(player, func(n: Node) -> bool: return n is HybridInventory)
		if child_inv is HybridInventory:
			return child_inv as HybridInventory
	var tree: SceneTree = get_tree()
	if tree != null and tree.root != null:
		return _find_node_matching(tree.root, func(n: Node) -> bool: return n is HybridInventory) as HybridInventory
	return null


func _find_node_matching(root: Node, predicate: Callable) -> Node:
	if predicate.call(root):
		return root
	for child in root.get_children():
		var found: Node = _find_node_matching(child, predicate)
		if found != null:
			return found
	return null
