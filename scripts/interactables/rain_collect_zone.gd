class_name RainCollectZone
extends Interactable3D
## External yard rainwater collection zone.
##
## During torrential rain (`EventManager.WEATHER_TORRENTIAL_RAIN`), collects
## `ContainerData.LiquidType.DIRTY_WATER` into a held bucket/container via `WaterSystem`.
## Also supports purifying collected dirty water with chlorine tablets (`PURIFIES_WATER`).

const ACTION_COLLECT_RAIN_ID: String = "collect_rain"
const ACTION_PURIFY_WATER_ID: String = "purify_water"

@export var collect_liters_per_action: float = 5.0
@export var water_system_path: NodePath

var _water_system: WaterSystem = null


func _ready() -> void:
	if display_name_key.is_empty():
		display_name_key = "ACTION_COLLECT_RAIN"
	if room_id.is_empty():
		room_id = "yard"
	super._ready()


func bind_water_system(water: WaterSystem) -> void:
	_water_system = water


func get_context_actions(player: Node3D) -> Array[Dictionary]:
	var water: WaterSystem = _resolve_water_system()
	var inv: HybridInventory = _resolve_inventory(player)
	var held_container: ContainerData = _get_or_preview_container(inv)
	var is_raining: bool = water != null and water.is_rain_collection_available()

	var actions: Array[Dictionary] = [
		{
			"id": ACTION_COLLECT_RAIN_ID,
			"label_key": "ACTION_COLLECT_RAIN",
			"enabled": is_raining and held_container != null and not held_container.is_full(),
		}
	]

	if held_container != null and held_container.liquid_type == ContainerData.LiquidType.DIRTY_WATER and held_container.current_liters > WaterSystem.EPSILON:
		var has_chlorine: bool = inv != null and inv.has_item_with_tag("PURIFIES_WATER")
		actions.append({
			"id": ACTION_PURIFY_WATER_ID,
			"label_key": "ACTION_PURIFY_WATER",
			"enabled": has_chlorine,
		})

	return actions


func execute_action(action_id: String, player: Node3D) -> void:
	var water: WaterSystem = _resolve_water_system()
	if water == null:
		return
	var inv: HybridInventory = _resolve_inventory(player)

	match action_id:
		ACTION_COLLECT_RAIN_ID:
			if not water.is_rain_collection_available():
				if UIManager != null:
					UIManager.show_dialog(tr("DIALOG_NOT_RAINING"))
				return
			var container: ContainerData = _ensure_held_container(inv)
			if container == null:
				if UIManager != null:
					UIManager.show_dialog(tr("DIALOG_NEED_BUCKET"))
				return
			var collected: float = water.collect_rain_water(container, collect_liters_per_action)
			if collected > WaterSystem.EPSILON:
				if AudioManager != null:
					AudioManager.play_sfx("rain_bucket_fill")
				if inv != null:
					inv.inventory_changed.emit()

		ACTION_PURIFY_WATER_ID:
			var container: ContainerData = inv.hands_container if inv != null else null
			if container == null or container.liquid_type != ContainerData.LiquidType.DIRTY_WATER:
				if UIManager != null:
					UIManager.show_dialog(tr("DIALOG_NEED_WATER"))
				return
			if inv == null or not inv.has_item_with_tag("PURIFIES_WATER"):
				if UIManager != null:
					UIManager.show_dialog(tr("DIALOG_NEED_CHLORINE"))
				return
			if water.purify_container_with_chlorine(container):
				inv.consume_item_with_tag("PURIFIES_WATER")
				if AudioManager != null:
					AudioManager.play_sfx("water_purify")
				if UIManager != null:
					UIManager.show_dialog(tr("DIALOG_WATER_PURIFIED"))


func _get_or_preview_container(inv: HybridInventory) -> ContainerData:
	if inv == null:
		return null
	if inv.hands_container != null:
		return inv.hands_container
	if inv.hands_item != null and inv.hands_item.special_tag in ["CONTAINER_BUCKET", "CONTAINER_GALLON_20L"]:
		return _create_container_for_item(inv.hands_item)
	return null


func _ensure_held_container(inv: HybridInventory) -> ContainerData:
	if inv == null:
		return null
	if inv.hands_container != null:
		return inv.hands_container
	if inv.hands_item != null and inv.hands_item.special_tag in ["CONTAINER_BUCKET", "CONTAINER_GALLON_20L"]:
		var container: ContainerData = _create_container_for_item(inv.hands_item)
		inv.clear_hands()
		inv.equip_container_in_hands(container)
		return container
	return null


func _create_container_for_item(item: ItemData) -> ContainerData:
	var c := ContainerData.new()
	if item.special_tag == "CONTAINER_GALLON_20L":
		c.container_id = "gallon_20l"
		c.name_key = "UI_CONTAINER_GALLON_20L"
		c.capacity_liters = 20.0
	else:
		c.container_id = "bucket_15l"
		c.name_key = "UI_CONTAINER_BUCKET_15L"
		c.capacity_liters = 15.0
	c.current_liters = 0.0
	c.liquid_type = ContainerData.LiquidType.EMPTY
	c.is_heavy = true
	return c


func _resolve_water_system() -> WaterSystem:
	if is_instance_valid(_water_system):
		return _water_system
	if not water_system_path.is_empty():
		var node: Node = get_node_or_null(water_system_path)
		if node is WaterSystem:
			_water_system = node as WaterSystem
			return _water_system
	var tree: SceneTree = get_tree()
	if tree != null and tree.root != null:
		_water_system = _find_node_matching(tree.root, func(n: Node) -> bool: return n is WaterSystem) as WaterSystem
	return _water_system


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
