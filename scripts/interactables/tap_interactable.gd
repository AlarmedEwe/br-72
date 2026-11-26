class_name TapInteractable
extends Interactable3D
## Kitchen or bathroom water tap interactable.
##
## Uses `WaterSystem.draw_from_tap()` to fill a held `ContainerData` or let the
## player drink directly from the tap while grid water or roof tank reserve lasts.

const ACTION_FILL_CONTAINER_ID: String = "fill_container"
const ACTION_DRINK_ID: String = "drink"
const DRINK_LITERS: float = 0.5

@export var water_system_path: NodePath
@export var vitals_path: NodePath

var _water_system: WaterSystem = null
var _vitals: SurvivalVitals = null


func _ready() -> void:
	if display_name_key.is_empty():
		display_name_key = "UI_STATUS_WATER_ON"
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
	var tap_available: bool = water == null or water.is_tap_available()

	return [
		{
			"id": ACTION_FILL_CONTAINER_ID,
			"label_key": "ACTION_FILL_CONTAINER",
			"enabled": held_container != null and not held_container.is_full(),
		},
		{
			"id": ACTION_DRINK_ID,
			"label_key": "ACTION_DRINK",
			"enabled": tap_available,
		},
	]


func execute_action(action_id: String, player: Node3D) -> void:
	var water: WaterSystem = _resolve_water_system()
	if water == null:
		return

	if not water.is_tap_available():
		if AudioManager != null:
			AudioManager.play_sfx("tap_dry")
		if UIManager != null:
			UIManager.show_dialog(tr("DIALOG_WATER_TAP_DRY"))
		return

	match action_id:
		ACTION_FILL_CONTAINER_ID:
			var inv: HybridInventory = _resolve_inventory(player)
			var held_container: ContainerData = inv.hands_container if inv != null else null
			if held_container == null:
				if UIManager != null:
					UIManager.show_dialog(tr("DIALOG_NEED_BUCKET"))
				return
			var needed: float = maxf(0.0, held_container.capacity_liters - held_container.current_liters)
			var added: float = water.draw_from_tap(held_container, needed)
			if added <= WaterSystem.EPSILON:
				if UIManager != null:
					UIManager.show_dialog(tr("DIALOG_WATER_TAP_DRY"))
				return
			if AudioManager != null:
				AudioManager.play_sfx("water_fill")
			if inv != null:
				inv.inventory_changed.emit()

		ACTION_DRINK_ID:
			var cup := ContainerData.new()
			cup.container_id = "tap_cup"
			cup.capacity_liters = DRINK_LITERS
			var drawn: float = water.draw_from_tap(cup, DRINK_LITERS)
			if drawn <= WaterSystem.EPSILON:
				if UIManager != null:
					UIManager.show_dialog(tr("DIALOG_WATER_TAP_DRY"))
				return
			var vitals: SurvivalVitals = _resolve_vitals(player)
			water.drink_from_container(cup, vitals, drawn)
			if AudioManager != null:
				AudioManager.play_sfx("water_drink")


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
