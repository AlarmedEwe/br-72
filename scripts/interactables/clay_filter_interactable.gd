class_name ClayFilterInteractable
extends Interactable3D
## Traditional Brazilian clay water filter (8L capacity, 1L / 15s filtration).
##
## Integrates with `WaterSystem` and `ContainerData` to:
## - Pour water from a held `ContainerData` into the upper filter chamber.
## - Drink filtered potable water directly from the lower chamber.
## - Fill a held `ContainerData` with filtered potable water.

const ACTION_POUR_FILTER_ID: String = "pour_filter"
const ACTION_DRINK_FILTER_ID: String = "drink_filter"
const ACTION_FILL_CONTAINER_ID: String = "fill_container"
const DEFAULT_DRINK_LITERS: float = 0.5

@export var water_system_path: NodePath
@export var vitals_path: NodePath

var _water_system: WaterSystem = null
var _vitals: SurvivalVitals = null


func _ready() -> void:
	if display_name_key.is_empty():
		display_name_key = "UI_CONTAINER_CLAY_FILTER"
	if room_id.is_empty():
		room_id = "kitchen"
	super._ready()


func bind_systems(water: WaterSystem, vitals: SurvivalVitals = null) -> void:
	_water_system = water
	if vitals != null:
		_vitals = vitals


func get_context_actions(player: Node3D) -> Array[Dictionary]:
	var water: WaterSystem = _resolve_water_system()
	var inv: HybridInventory = _resolve_inventory(player)
	var held_container: ContainerData = inv.hands_container if inv != null else null

	var has_clean_water: bool = water != null and water.clay_filter_clean_liters > WaterSystem.EPSILON
	var can_pour: bool = held_container != null and held_container.current_liters > WaterSystem.EPSILON
	var can_fill: bool = held_container != null and not held_container.is_full() and has_clean_water

	return [
		{
			"id": ACTION_POUR_FILTER_ID,
			"label_key": "ACTION_POUR_FILTER",
			"enabled": can_pour,
		},
		{
			"id": ACTION_DRINK_FILTER_ID,
			"label_key": "ACTION_DRINK_FILTER",
			"enabled": has_clean_water,
		},
		{
			"id": ACTION_FILL_CONTAINER_ID,
			"label_key": "ACTION_FILL_CONTAINER",
			"enabled": can_fill,
		},
	]


func execute_action(action_id: String, player: Node3D) -> void:
	var water: WaterSystem = _resolve_water_system()
	if water == null:
		return

	var inv: HybridInventory = _resolve_inventory(player)
	var held_container: ContainerData = inv.hands_container if inv != null else null

	match action_id:
		ACTION_POUR_FILTER_ID:
			if held_container == null or held_container.current_liters <= WaterSystem.EPSILON:
				if UIManager != null:
					UIManager.show_dialog(tr("DIALOG_NEED_WATER"))
				return
			var transferred: float = water.pour_into_clay_filter(held_container, held_container.current_liters)
			if transferred <= WaterSystem.EPSILON:
				if UIManager != null:
					UIManager.show_dialog(tr("DIALOG_WATER_FILTER_FULL"))
				return
			if AudioManager != null:
				AudioManager.play_sfx("water_pour")
			if inv != null:
				inv.inventory_changed.emit()

		ACTION_DRINK_FILTER_ID:
			var vitals: SurvivalVitals = _resolve_vitals(player)
			if not water.drink_from_filter(vitals, DEFAULT_DRINK_LITERS):
				if UIManager != null:
					UIManager.show_dialog(tr("DIALOG_WATER_FILTER_EMPTY"))
				return
			if AudioManager != null:
				AudioManager.play_sfx("water_drink")

		ACTION_FILL_CONTAINER_ID:
			if held_container == null:
				if UIManager != null:
					UIManager.show_dialog(tr("DIALOG_NEED_BUCKET"))
				return
			var needed: float = maxf(0.0, held_container.capacity_liters - held_container.current_liters)
			var drawn: float = water.draw_from_clay_filter(held_container, needed)
			if drawn <= WaterSystem.EPSILON:
				if UIManager != null:
					UIManager.show_dialog(tr("DIALOG_WATER_FILTER_EMPTY"))
				return
			if AudioManager != null:
				AudioManager.play_sfx("water_fill")
			if inv != null:
				inv.inventory_changed.emit()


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


func _resolve_vitals(player: Node3D) -> SurvivalVitals:
	if is_instance_valid(_vitals):
		return _vitals
	if player != null and "survival_vitals" in player and player.survival_vitals is SurvivalVitals:
		_vitals = player.survival_vitals
		return _vitals
	if not vitals_path.is_empty():
		var node: Node = get_node_or_null(vitals_path)
		if node is SurvivalVitals:
			_vitals = node as SurvivalVitals
			return _vitals
	var tree: SceneTree = get_tree()
	if tree != null and tree.root != null:
		_vitals = _find_node_matching(tree.root, func(n: Node) -> bool: return n is SurvivalVitals) as SurvivalVitals
	return _vitals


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
