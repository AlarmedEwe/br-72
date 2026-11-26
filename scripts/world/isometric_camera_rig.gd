class_name IsometricCameraRig
extends Node3D

## Isometric 3/4 orthographic camera rig for BR 72 (72 Horas).
## Smoothly follows a target Node3D within property bounds and performs
## exact native-window -> SubViewport (640x360) coordinate conversion for raycasts.

const LAYER_MASK_WORLD: int = 1
const LAYER_MASK_INTERACTABLE: int = 4

@export var target: Node3D = null
@export var follow_smoothing: float = 7.0
@export var bounds_min: Vector2 = Vector2(-10.0, -7.0)
@export var bounds_max: Vector2 = Vector2(15.0, 12.0)
@export var follow_offset: Vector3 = Vector3.ZERO
@export var ortho_size: float = 13.0
@export var ray_length: float = 120.0
@export var target_subviewport_size: Vector2i = Vector2i(640, 360)

@onready var camera_pivot: Node3D = $CameraPivot
@onready var camera: Camera3D = $CameraPivot/Camera3D


func _ready() -> void:
	if camera != null and camera.projection == Camera3D.PROJECTION_ORTHOGONAL:
		camera.size = ortho_size
	if target != null and is_instance_valid(target):
		snap_to_target()


func _process(delta: float) -> void:
	if target == null or not is_instance_valid(target):
		return
	var desired := clamp_world_position(target.global_position + follow_offset)
	desired.y = follow_offset.y
	var weight := 1.0 - exp(-follow_smoothing * delta)
	global_position = global_position.lerp(desired, clampf(weight, 0.0, 1.0))


func set_target(new_target: Node3D, snap_immediately: bool = false) -> void:
	target = new_target
	if snap_immediately and target != null and is_instance_valid(target):
		snap_to_target()


func snap_to_target() -> void:
	if target == null or not is_instance_valid(target):
		return
	var desired := clamp_world_position(target.global_position + follow_offset)
	desired.y = follow_offset.y
	global_position = desired


func get_camera() -> Camera3D:
	return camera


func clamp_world_position(pos: Vector3) -> Vector3:
	return Vector3(
		clampf(pos.x, bounds_min.x, bounds_max.x),
		pos.y,
		clampf(pos.z, bounds_min.y, bounds_max.y)
	)


## Converts a native window / root viewport mouse position (e.g., in 1920x1080 or 1280x720)
## into exact coordinates inside the camera's SubViewport (e.g., 640x360).
func screen_to_subviewport_position(screen_pos: Vector2) -> Vector2:
	if camera == null:
		return screen_pos

	var cam_viewport := camera.get_viewport()
	if cam_viewport == null:
		return screen_pos

	if cam_viewport is SubViewport:
		var subvp := cam_viewport as SubViewport
		var subvp_size := Vector2(subvp.size)
		if subvp_size.x <= 0.0 or subvp_size.y <= 0.0:
			subvp_size = Vector2(target_subviewport_size)

		var container := subvp.get_parent() as SubViewportContainer
		if container != null:
			var container_rect := container.get_global_rect()
			if container_rect.size.x > 0.0 and container_rect.size.y > 0.0:
				var normalized := (screen_pos - container_rect.position) / container_rect.size
				return normalized * subvp_size

		var tree := get_tree()
		if tree != null and tree.root != null:
			var root_size := tree.root.get_visible_rect().size
			if root_size.x > 0.0 and root_size.y > 0.0:
				return (screen_pos / root_size) * subvp_size

	return screen_pos


## Performs a 3D physics raycast from a native window screen position,
## automatically converting coordinates into the SubViewport (640x360).
## Supports floor/world (mask = 1) and Interactable3D (mask = 4, Area3D or StaticBody3D).
func raycast_from_screen_position(viewport_mouse_pos: Vector2, mask: int = LAYER_MASK_WORLD) -> Dictionary:
	var subvp_pos := screen_to_subviewport_position(viewport_mouse_pos)
	return raycast_from_subviewport_position(subvp_pos, mask)


## Performs a 3D physics raycast using coordinates already in the camera's SubViewport space.
func raycast_from_subviewport_position(subviewport_pos: Vector2, mask: int = LAYER_MASK_WORLD) -> Dictionary:
	if camera == null or not is_inside_tree():
		return {}

	var world_3d := get_world_3d()
	if world_3d == null:
		return {}

	var space_state := world_3d.direct_space_state
	if space_state == null:
		return {}

	var origin := camera.project_ray_origin(subviewport_pos)
	var direction := camera.project_ray_normal(subviewport_pos)
	var end := origin + direction * ray_length

	var query := PhysicsRayQueryParameters3D.create(origin, end, mask)
	query.collide_with_bodies = true
	query.collide_with_areas = true

	return space_state.intersect_ray(query)


## Convenience raycast: checks Interactable3D (layer 3 / mask 4) first,
## then falls back to World floor/environment (layer 1 / mask 1).
func raycast_interactable_or_world(viewport_mouse_pos: Vector2) -> Dictionary:
	var interactable_hit := raycast_from_screen_position(viewport_mouse_pos, LAYER_MASK_INTERACTABLE)
	if not interactable_hit.is_empty():
		return interactable_hit
	return raycast_from_screen_position(viewport_mouse_pos, LAYER_MASK_WORLD)
