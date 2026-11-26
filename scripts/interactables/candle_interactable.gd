class_name CandleInteractable
extends Interactable3D
## Candle holder interactable for room illumination during the blackout.
##
## Lights a candle (4h burn duration) via `LightingAndBatterySystem.light_candle_in_room()`,
## consuming both a candle (`CANDLE`) and matches (`MATCHES`) from `HybridInventory`.

const ACTION_LIGHT_CANDLE_ID: String = "light_candle"

@export var lighting_system_path: NodePath

var _lighting_system: LightingAndBatterySystem = null

@onready var _candle_light: OmniLight3D = get_node_or_null("CandleLight")


func _ready() -> void:
	if display_name_key.is_empty():
		display_name_key = "ITEM_CANDLES_PACK_NAME"
	if room_id.is_empty():
		room_id = "living_room"
	super._ready()
	if _candle_light != null:
		_candle_light.visible = false
	call_deferred("_connect_lighting_signals")


func bind_lighting_system(lighting: LightingAndBatterySystem) -> void:
	_lighting_system = lighting
	_connect_lighting_signals()


func get_context_actions(player: Node3D) -> Array[Dictionary]:
	var inv: HybridInventory = _resolve_inventory(player)
	var has_matches: bool = inv != null and inv.has_item_with_tag("MATCHES")
	var has_candle: bool = inv != null and inv.has_item_with_tag("CANDLE")

	return [
		{
			"id": ACTION_LIGHT_CANDLE_ID,
			"label_key": "ACTION_LIGHT_CANDLE",
			"enabled": has_matches and has_candle,
		}
	]


func execute_action(action_id: String, player: Node3D) -> void:
	if action_id != ACTION_LIGHT_CANDLE_ID:
		return

	var inv: HybridInventory = _resolve_inventory(player)
	if inv == null or not inv.has_item_with_tag("MATCHES"):
		if UIManager != null:
			UIManager.show_dialog(tr("DIALOG_NEED_MATCHES"))
		return
	if not inv.has_item_with_tag("CANDLE"):
		if UIManager != null:
			UIManager.show_dialog(tr("DIALOG_NEED_CANDLE"))
		return

	var lighting: LightingAndBatterySystem = _resolve_lighting_system()
	if lighting == null:
		return

	_connect_lighting_signals()
	if lighting.light_candle_in_room(room_id, true):
		inv.consume_item_with_tag("CANDLE")
		inv.consume_item_with_tag("MATCHES")
		if AudioManager != null:
			AudioManager.play_sfx("match_strike")
		if _candle_light != null:
			_candle_light.visible = true


func _connect_lighting_signals() -> void:
	var lighting: LightingAndBatterySystem = _resolve_lighting_system()
	if lighting == null:
		return
	if not lighting.candle_extinguished.is_connected(_on_candle_extinguished):
		lighting.candle_extinguished.connect(_on_candle_extinguished)


func _on_candle_extinguished(extinguished_room_id: String, _reason: String) -> void:
	if extinguished_room_id != room_id:
		return
	if _candle_light != null:
		_candle_light.visible = false


func _resolve_lighting_system() -> LightingAndBatterySystem:
	if is_instance_valid(_lighting_system):
		return _lighting_system
	if not lighting_system_path.is_empty():
		var node: Node = get_node_or_null(lighting_system_path)
		if node is LightingAndBatterySystem:
			_lighting_system = node as LightingAndBatterySystem
			return _lighting_system
	var tree: SceneTree = get_tree()
	if tree != null and tree.root != null:
		_lighting_system = _find_node_matching(tree.root, func(n: Node) -> bool: return n is LightingAndBatterySystem) as LightingAndBatterySystem
	return _lighting_system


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
