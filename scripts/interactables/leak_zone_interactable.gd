class_name LeakZoneInteractable
extends Interactable3D
## Living room ceiling leak hazard zone (D3 18:00 event).
##
## Integrates with `HouseHazardSystem` to:
## - Place a held bucket underneath the leak (`place_bucket_under_leak`).
## - Retrieve the placed bucket (`remove_bucket_from_leak`).
## - Permanently seal the leak with heavy black tarp + insulating tape (`seal_leak_with_items`).

const ACTION_PLACE_BUCKET_ID: String = "place_bucket"
const ACTION_REMOVE_BUCKET_ID: String = "remove_bucket"
const ACTION_SEAL_LEAK_ID: String = "seal_leak"

@export var hazard_system_path: NodePath

var _hazard_system: HouseHazardSystem = null


func _ready() -> void:
	if display_name_key.is_empty():
		display_name_key = "EVENT_LIVING_ROOM_LEAK_TITLE"
	if room_id.is_empty():
		room_id = "living_room"
	super._ready()


func bind_hazard_system(hazards: HouseHazardSystem) -> void:
	_hazard_system = hazards


func get_context_actions(player: Node3D) -> Array[Dictionary]:
	var hazards: HouseHazardSystem = _resolve_hazard_system()
	if hazards == null:
		return []

	var inv: HybridInventory = _resolve_inventory(player)
	var actions: Array[Dictionary] = []

	if hazards.leak_bucket != null:
		actions.append({
			"id": ACTION_REMOVE_BUCKET_ID,
			"label_key": "ACTION_REMOVE_BUCKET",
			"enabled": inv == null or not inv.is_hands_occupied(),
		})
	elif hazards.living_room_leak_active and not hazards.living_room_leak_sealed:
		var has_bucket: bool = _has_bucket_in_hands(inv)
		actions.append({
			"id": ACTION_PLACE_BUCKET_ID,
			"label_key": "ACTION_PLACE_BUCKET",
			"enabled": has_bucket,
		})

	if hazards.living_room_leak_active and not hazards.living_room_leak_sealed:
		var has_tarp: bool = inv != null and inv.has_item_with_tag("SEALS_LEAK")
		var has_tape: bool = inv != null and inv.has_item_with_tag("INSULATING_TAPE")
		actions.append({
			"id": ACTION_SEAL_LEAK_ID,
			"label_key": "ACTION_SEAL_LEAK",
			"enabled": has_tarp and has_tape,
		})

	return actions


func execute_action(action_id: String, player: Node3D) -> void:
	var hazards: HouseHazardSystem = _resolve_hazard_system()
	if hazards == null:
		return
	var inv: HybridInventory = _resolve_inventory(player)

	match action_id:
		ACTION_PLACE_BUCKET_ID:
			if inv == null or not _has_bucket_in_hands(inv):
				if UIManager != null:
					UIManager.show_dialog(tr("DIALOG_NEED_BUCKET"))
				return
			var bucket: ContainerData = _extract_bucket_container(inv)
			if bucket == null:
				if UIManager != null:
					UIManager.show_dialog(tr("DIALOG_NEED_BUCKET"))
				return
			if hazards.place_bucket_under_leak(bucket):
				inv.clear_hands()
				_sync_player_held_visual(player, inv)

		ACTION_REMOVE_BUCKET_ID:
			if inv != null and inv.is_hands_occupied():
				if UIManager != null:
					UIManager.show_dialog(tr("DIALOG_HANDS_OCCUPIED"))
				return
			var removed: ContainerData = hazards.remove_bucket_from_leak()
			if removed != null and inv != null:
				inv.equip_container_in_hands(removed)
				_sync_player_held_visual(player, inv)

		ACTION_SEAL_LEAK_ID:
			if inv == null or not inv.has_item_with_tag("SEALS_LEAK") or not inv.has_item_with_tag("INSULATING_TAPE"):
				if UIManager != null:
					UIManager.show_dialog(tr("DIALOG_NEED_TARP"))
				return
			var tarp_item: ItemData = inv.find_item_with_tag("SEALS_LEAK")
			var tape_item: ItemData = inv.find_item_with_tag("INSULATING_TAPE")
			if hazards.seal_leak_with_items(tarp_item, tape_item):
				inv.consume_item_with_tag("SEALS_LEAK")
				inv.consume_item_with_tag("INSULATING_TAPE")
				_sync_player_held_visual(player, inv)
				if UIManager != null:
					UIManager.show_dialog(tr("DIALOG_LEAK_SEALED"))


func _has_bucket_in_hands(inv: HybridInventory) -> bool:
	if inv == null:
		return false
	if inv.hands_container != null:
		return true
	if inv.hands_item != null and inv.hands_item.special_tag == "CONTAINER_BUCKET":
		return true
	return false


func _extract_bucket_container(inv: HybridInventory) -> ContainerData:
	if inv.hands_container != null:
		return inv.hands_container
	if inv.hands_item != null and inv.hands_item.special_tag == "CONTAINER_BUCKET":
		var bucket := ContainerData.new()
		bucket.container_id = "bucket_15l"
		bucket.name_key = "UI_CONTAINER_BUCKET_15L"
		bucket.capacity_liters = 15.0
		bucket.current_liters = 0.0
		bucket.liquid_type = ContainerData.LiquidType.EMPTY
		bucket.is_heavy = true
		return bucket
	return null


func _sync_player_held_visual(player: Node3D, inv: HybridInventory) -> void:
	if player != null and inv != null and player.has_method("set_held_visual"):
		var held: Resource = inv.hands_item if inv.hands_item != null else inv.hands_container
		player.call("set_held_visual", held)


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
		_hazard_system = _find_node_matching(tree.root, func(n: Node) -> bool: return n is HouseHazardSystem) as HouseHazardSystem
	return _hazard_system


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
