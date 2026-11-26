class_name Interactable3D
extends StaticBody3D
## Base class for all clickable 3D world interactables in 72 Horas (BR 72).
##
## Resides on 3D physics layer 3 (`Interactable`, bitmask `4`), supports hover
## visual highlighting, and opens the contextual radial menu via `UIManager`.

signal highlight_changed(is_highlighted: bool)

const INTERACTABLE_COLLISION_LAYER: int = 4 ## Layer 3 (`Interactable`)

@export var display_name_key: String = ""
@export var room_id: String = ""
@export var interaction_distance: float = 1.8
@export var highlight_meshes: Array[MeshInstance3D] = []
@export var highlight_color: Color = Color(1.0, 0.92, 0.62, 0.28)
@export var radial_menu_y_offset: float = 0.8

var is_highlighted: bool = false

var _highlight_material: StandardMaterial3D = null


func _ready() -> void:
	collision_layer = INTERACTABLE_COLLISION_LAYER
	_ensure_highlight_material()
	if highlight_meshes.is_empty():
		_collect_child_meshes(self)


## Returns the localized display name of this interactable.
func get_localized_display_name() -> String:
	if display_name_key.is_empty():
		return name
	return tr(display_name_key)


## Returns the world-space position the player should approach to interact.
## Subclasses can override this to point to a dedicated approach marker.
func get_interaction_position() -> Vector3:
	return global_position


## Toggles the hover highlight overlay on this interactable's meshes.
func set_highlighted(enabled: bool) -> void:
	if is_highlighted == enabled:
		return

	is_highlighted = enabled
	_ensure_highlight_material()
	if highlight_meshes.is_empty():
		_collect_child_meshes(self)

	for mesh in highlight_meshes:
		if not is_instance_valid(mesh):
			continue
		if enabled:
			mesh.material_overlay = _highlight_material
		elif mesh.material_overlay == _highlight_material:
			mesh.material_overlay = null

	highlight_changed.emit(is_highlighted)


## Virtual method: returns contextual actions for the RadialMenu.
## Each entry must follow: `{"id": String, "label_key": String, "enabled": bool}`.
func get_context_actions(_player: Node3D) -> Array[Dictionary]:
	return []


## Virtual method: executes the action selected from the RadialMenu.
func execute_action(_action_id: String, _player: Node3D) -> void:
	pass


## Default interaction entry point called by `PlayerController` when the player
## reaches `interaction_distance`. Opens the contextual `RadialMenu` via `UIManager`.
func interact(player: Node3D) -> void:
	var raw_actions: Array[Dictionary] = get_context_actions(player)
	if raw_actions.is_empty():
		return

	var prepared_actions: Array[Dictionary] = []
	for action in raw_actions:
		var entry: Dictionary = action.duplicate()
		var action_id: String = str(entry.get("id", ""))
		if not entry.has("label_key"):
			entry["label_key"] = ""
		if not entry.has("enabled"):
			entry["enabled"] = true
		if not entry.has("callback"):
			entry["callback"] = execute_action.bind(action_id, player)
		prepared_actions.append(entry)

	if UIManager != null:
		UIManager.open_radial_menu(_compute_radial_screen_position(), prepared_actions)


func _compute_radial_screen_position() -> Vector2:
	var viewport: Viewport = get_viewport()
	if viewport == null:
		return Vector2.ZERO

	var screen_pos: Vector2 = viewport.get_mouse_position()
	var camera: Camera3D = viewport.get_camera_3d()
	if camera != null:
		var world_anchor: Vector3 = global_position + Vector3(0.0, radial_menu_y_offset, 0.0)
		if not camera.is_position_behind(world_anchor):
			screen_pos = camera.unproject_position(world_anchor)

	# Convert from low-res SubViewport (640x360) coordinates to native window UI coordinates.
	var tree: SceneTree = get_tree()
	if tree != null and tree.root != null and viewport != tree.root:
		var sub_size: Vector2 = viewport.get_visible_rect().size
		var root_size: Vector2 = tree.root.get_visible_rect().size
		if sub_size.x > 0.0 and sub_size.y > 0.0:
			screen_pos = Vector2(
				screen_pos.x * (root_size.x / sub_size.x),
				screen_pos.y * (root_size.y / sub_size.y)
			)
		var max_pos: Vector2 = Vector2(maxf(48.0, root_size.x - 48.0), maxf(48.0, root_size.y - 48.0))
		screen_pos = screen_pos.clamp(Vector2(48.0, 48.0), max_pos)

	return screen_pos


func _ensure_highlight_material() -> void:
	if _highlight_material != null:
		return
	_highlight_material = StandardMaterial3D.new()
	_highlight_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_highlight_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_highlight_material.albedo_color = highlight_color
	_highlight_material.cull_mode = BaseMaterial3D.CULL_BACK


func _collect_child_meshes(node: Node) -> void:
	for child in node.get_children():
		if child is MeshInstance3D:
			highlight_meshes.append(child as MeshInstance3D)
		_collect_child_meshes(child)
