class_name PlayerController
extends CharacterBody3D
## Isometric Point & Click player controller for 72 Horas (BR 72).
##
## Implements T3A.1 per `docs/CONTRACTS.md` and GDD Sections 4, 6.1, and 6.2:
## - NavigationAgent3D movement (`move_to_position`, `move_to_interactable`, `cancel_movement`).
## - Dynamic movement speed scaling from `SurvivalVitals`, heavy two-handed carry penalty (-25%),
##   and sprint gating (`can_sprint()` requires hunger >= 20% and free hands).
## - Room tracking (`current_room_id`) propagating updates to `LightingAndBatterySystem`
##   and `StressModifiers`.
## - Diegetic two-handed prop attachment on `HandsAnchor` via `set_held_visual()`.

signal movement_started()
signal movement_finished()
signal room_changed(new_room_id: String)

const HEAVY_CARRY_SPEED_MULTIPLIER: float = 0.75 ## -25% speed when hands are occupied (GDD 6.2)
const DEFAULT_INTERACT_DISTANCE: float = 1.6
const DEFAULT_ARRIVAL_DISTANCE: float = 0.35
const INTERACT_ARRIVAL_TOLERANCE: float = 0.45
const OUTDOOR_ROOMS: Array[String] = ["yard"]

@export_group("Movement")
@export var base_walk_speed: float = 3.2
@export var sprint_speed_multiplier: float = 1.45
@export var turn_speed: float = 12.0
@export var arrival_distance: float = DEFAULT_ARRIVAL_DISTANCE
@export var gravity: float = 18.0

@export_group("State")
@export var current_room_id: String = "living_room"

@export_group("System References")
@export var survival_vitals: SurvivalVitals
@export var lighting_system: LightingAndBatterySystem
@export var stress_modifiers: Node

var is_carrying_heavy: bool = false
var is_sprinting: bool = false
var held_item: Variant = null

var _is_moving: bool = false
var _pending_interactable: Node3D = null
var _pending_interact_distance: float = DEFAULT_INTERACT_DISTANCE
var _pending_callback: Callable = Callable()

@onready var navigation_agent: NavigationAgent3D = $NavigationAgent3D
@onready var hands_anchor: Node3D = $HandsAnchor
@onready var room_detector: Area3D = get_node_or_null("RoomDetector")


func _ready() -> void:
	collision_layer = 2
	collision_mask = 1

	if navigation_agent != null:
		navigation_agent.path_desired_distance = arrival_distance
		navigation_agent.target_desired_distance = arrival_distance

	if room_detector != null and not room_detector.area_entered.is_connected(_on_room_detector_area_entered):
		room_detector.area_entered.connect(_on_room_detector_area_entered)

	var gm: Node = _get_game_manager()
	if gm != null and gm.has_signal("session_reset"):
		var reset_cb := Callable(self, "reset_player_state")
		if not gm.is_connected("session_reset", reset_cb):
			gm.connect("session_reset", reset_cb)

	if not current_room_id.is_empty():
		_notify_room_systems(current_room_id)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("cancel_close") and _is_moving:
		cancel_movement()


func _physics_process(delta: float) -> void:
	if not _is_simulation_active():
		velocity = Vector3.ZERO
		return

	if is_sprinting and not can_sprint():
		is_sprinting = false

	if not is_on_floor():
		velocity.y -= gravity * delta
	else:
		velocity.y = 0.0

	if _is_moving:
		_process_navigation(delta)
	else:
		velocity.x = 0.0
		velocity.z = 0.0

	move_and_slide()


## Binds Stage 2 simulation systems to the player controller.
func bind_systems(
	vitals: SurvivalVitals = null,
	lighting: LightingAndBatterySystem = null,
	stress_mod: Node = null
) -> void:
	if vitals != null:
		survival_vitals = vitals
		survival_vitals.set_carrying_heavy(is_carrying_heavy)
	if lighting != null:
		lighting_system = lighting
	if stress_mod != null:
		stress_modifiers = stress_mod

	if not current_room_id.is_empty():
		_notify_room_systems(current_room_id)


## Resets transient movement, sprint, and held-item state for a fresh session.
func reset_player_state() -> void:
	cancel_movement()
	is_sprinting = false
	set_held_visual(null)


## Navigates the player toward `world_pos` using `NavigationAgent3D`.
func move_to_position(world_pos: Vector3) -> void:
	_clear_pending_interaction()

	var flat_dist: float = _horizontal_distance_to(world_pos)
	if flat_dist <= arrival_distance:
		var was_moving: bool = _is_moving
		_is_moving = false
		velocity.x = 0.0
		velocity.z = 0.0
		if was_moving:
			movement_finished.emit()
		return

	if navigation_agent != null:
		navigation_agent.target_desired_distance = arrival_distance
		navigation_agent.target_position = world_pos

	var started_now: bool = not _is_moving
	_is_moving = true
	if started_now:
		movement_started.emit()


## Navigates toward `target` until within `interact_distance`, then invokes `callback`.
func move_to_interactable(
	target: Node3D,
	interact_distance: float = DEFAULT_INTERACT_DISTANCE,
	callback: Callable = Callable()
) -> void:
	if target == null or not is_instance_valid(target):
		return

	var clamped_distance: float = maxf(0.25, interact_distance)
	_pending_interactable = target
	_pending_interact_distance = clamped_distance
	_pending_callback = callback

	if _horizontal_distance_to(target.global_position) <= clamped_distance:
		var was_moving: bool = _is_moving
		_is_moving = false
		velocity.x = 0.0
		velocity.z = 0.0
		if navigation_agent != null:
			navigation_agent.target_position = global_position
		_face_position_instant(target.global_position)
		if was_moving:
			movement_finished.emit()
		_execute_pending_interaction()
		return

	if navigation_agent != null:
		navigation_agent.target_desired_distance = clampf(clamped_distance * 0.85, 0.25, clamped_distance)
		navigation_agent.target_position = target.global_position

	var started_now: bool = not _is_moving
	_is_moving = true
	if started_now:
		movement_started.emit()


## Immediately halts movement and clears any queued interaction (RMB / `cancel_close`).
func cancel_movement() -> void:
	var was_moving: bool = _is_moving
	_is_moving = false
	_clear_pending_interaction()
	velocity.x = 0.0
	velocity.z = 0.0
	if navigation_agent != null:
		navigation_agent.target_position = global_position
	if was_moving:
		movement_finished.emit()


## Returns true if the player is currently navigating to a destination.
func is_moving() -> bool:
	return _is_moving


## Enables or disables sprinting if allowed by `can_sprint()`.
func set_sprinting(enabled: bool) -> void:
	is_sprinting = enabled and can_sprint()


## Returns true if the player can sprint (`hunger >= 20%` and hands not occupied).
func can_sprint() -> bool:
	if is_carrying_heavy:
		return false
	if survival_vitals != null and survival_vitals.has_method("can_sprint"):
		return survival_vitals.can_sprint()
	return true


## Updates the heavy two-handed carry state and synchronizes it with `SurvivalVitals`.
func set_carrying_heavy(carrying: bool) -> void:
	is_carrying_heavy = carrying
	if is_carrying_heavy:
		is_sprinting = false
	if survival_vitals != null:
		survival_vitals.set_carrying_heavy(carrying)


## Computes the effective movement speed in meters/second applying vitals, injury,
## heavy two-handed carry (-25%), and sprint modifiers.
func get_current_move_speed() -> float:
	var speed: float = base_walk_speed
	if is_sprinting and can_sprint():
		speed *= sprint_speed_multiplier

	if survival_vitals != null:
		var vitals_mult: float = survival_vitals.get_movement_speed_multiplier()
		if is_carrying_heavy and not survival_vitals.is_carrying_heavy:
			vitals_mult *= HEAVY_CARRY_SPEED_MULTIPLIER
		speed *= vitals_mult
	elif is_carrying_heavy:
		speed *= HEAVY_CARRY_SPEED_MULTIPLIER

	return maxf(0.5, speed)


## Updates `current_room_id`, notifies lighting/stress/vitals systems, and emits `room_changed`.
func set_current_room(new_room_id: String) -> void:
	if new_room_id.is_empty() or new_room_id == current_room_id:
		return
	current_room_id = new_room_id
	_notify_room_systems(current_room_id)
	room_changed.emit(current_room_id)


## Alias for room Area3D triggers calling into the player on entry.
func on_room_area_entered(room_id: String) -> void:
	set_current_room(room_id)


## Attaches or clears the visual prop in `HandsAnchor` for heavy/two-handed items or containers.
## Accepts `ItemData`, `ContainerData`, a custom `Node3D`, a canonical item/container `String`, or `null`.
func set_held_visual(item_or_container: Variant) -> void:
	held_item = item_or_container
	_clear_hands_anchor()

	if item_or_container == null:
		set_carrying_heavy(false)
		return

	if item_or_container is Node3D:
		var custom_node: Node3D = item_or_container
		if custom_node.get_parent() != null:
			custom_node.get_parent().remove_child(custom_node)
		if hands_anchor != null:
			hands_anchor.add_child(custom_node)
			custom_node.transform = Transform3D.IDENTITY
		set_carrying_heavy(true)
		return

	var visual_key: String = ""
	var heavy_flag: bool = true
	var liquid_ratio: float = 0.0
	var liquid_potable: bool = true

	if item_or_container is ContainerData:
		var container: ContainerData = item_or_container
		heavy_flag = container.is_heavy
		visual_key = container.container_id.to_lower()
		if visual_key.is_empty():
			visual_key = container.name_key.to_lower()
		if container.capacity_liters > 0.0:
			liquid_ratio = clampf(container.current_liters / container.capacity_liters, 0.0, 1.0)
		liquid_potable = container.is_potable()
	elif item_or_container is ItemData:
		var item: ItemData = item_or_container
		heavy_flag = item.is_heavy
		visual_key = item.special_tag if not item.special_tag.is_empty() else item.id
	elif item_or_container is String:
		visual_key = str(item_or_container)

	set_carrying_heavy(heavy_flag)

	if hands_anchor != null:
		var prop: Node3D = _build_held_prop(visual_key, liquid_ratio, liquid_potable)
		if prop != null:
			hands_anchor.add_child(prop)


func _process_navigation(delta: float) -> void:
	if _pending_interactable != null:
		if not is_instance_valid(_pending_interactable):
			cancel_movement()
			return
		if _horizontal_distance_to(_pending_interactable.global_position) <= _pending_interact_distance:
			_finish_navigation(true)
			return

	if navigation_agent == null or navigation_agent.is_navigation_finished():
		var within_interact: bool = false
		if _pending_interactable != null and is_instance_valid(_pending_interactable):
			within_interact = (
				_horizontal_distance_to(_pending_interactable.global_position)
				<= _pending_interact_distance + INTERACT_ARRIVAL_TOLERANCE
			)
		_finish_navigation(within_interact)
		return

	var next_pos: Vector3 = navigation_agent.get_next_path_position()
	var to_next := Vector3(next_pos.x - global_position.x, 0.0, next_pos.z - global_position.z)
	if to_next.length_squared() <= 0.0004:
		velocity.x = 0.0
		velocity.z = 0.0
		return

	var direction: Vector3 = to_next.normalized()
	var speed: float = get_current_move_speed()
	velocity.x = direction.x * speed
	velocity.z = direction.z * speed

	var target_yaw: float = atan2(-direction.x, -direction.z)
	rotation.y = lerp_angle(rotation.y, target_yaw, minf(1.0, turn_speed * delta))


func _finish_navigation(trigger_interaction: bool) -> void:
	_is_moving = false
	velocity.x = 0.0
	velocity.z = 0.0

	var interact_target: Node3D = _pending_interactable
	var should_interact: bool = trigger_interaction and interact_target != null and is_instance_valid(interact_target)
	if should_interact:
		_face_position_instant(interact_target.global_position)

	movement_finished.emit()

	if should_interact:
		_execute_pending_interaction()
	else:
		_clear_pending_interaction()


func _execute_pending_interaction() -> void:
	var callback: Callable = _pending_callback
	_clear_pending_interaction()
	if callback.is_valid():
		callback.call()


func _clear_pending_interaction() -> void:
	_pending_interactable = null
	_pending_interact_distance = DEFAULT_INTERACT_DISTANCE
	_pending_callback = Callable()


func _face_position_instant(world_pos: Vector3) -> void:
	var to_target := Vector3(world_pos.x - global_position.x, 0.0, world_pos.z - global_position.z)
	if to_target.length_squared() > 0.0004:
		rotation.y = atan2(-to_target.x, -to_target.z)


func _horizontal_distance_to(world_pos: Vector3) -> float:
	var dx: float = world_pos.x - global_position.x
	var dz: float = world_pos.z - global_position.z
	return sqrt(dx * dx + dz * dz)


func _notify_room_systems(room_id: String) -> void:
	if lighting_system != null and lighting_system.has_method("set_player_room"):
		lighting_system.set_player_room(room_id)
	if stress_modifiers != null and stress_modifiers.has_method("set_current_room"):
		stress_modifiers.call("set_current_room", room_id)
	if survival_vitals != null and survival_vitals.has_method("set_sheltered"):
		survival_vitals.set_sheltered(not OUTDOOR_ROOMS.has(room_id))


func _on_room_detector_area_entered(area: Area3D) -> void:
	if area == null:
		return
	var detected_room_id: String = ""
	if "room_id" in area:
		detected_room_id = str(area.get("room_id"))
	elif area.has_meta("room_id"):
		detected_room_id = str(area.get_meta("room_id"))
	if not detected_room_id.is_empty():
		set_current_room(detected_room_id)


func _clear_hands_anchor() -> void:
	if hands_anchor == null:
		return
	for child: Node in hands_anchor.get_children():
		child.queue_free()


func _build_held_prop(visual_key: String, liquid_ratio: float, liquid_potable: bool) -> Node3D:
	var key_upper: String = visual_key.to_upper()
	var root := Node3D.new()
	root.name = "HeldProp"

	if key_upper.contains("BUCKET") or key_upper.contains("BALDE"):
		var bucket_mesh := CylinderMesh.new()
		bucket_mesh.top_radius = 0.17
		bucket_mesh.bottom_radius = 0.13
		bucket_mesh.height = 0.32
		bucket_mesh.radial_segments = 10
		var bucket_node := _create_mesh_part("BucketBody", bucket_mesh, Color(0.24, 0.48, 0.68))
		root.add_child(bucket_node)

		if liquid_ratio > 0.02:
			var water_mesh := CylinderMesh.new()
			var surface_radius: float = lerpf(0.125, 0.155, liquid_ratio)
			water_mesh.top_radius = surface_radius
			water_mesh.bottom_radius = surface_radius
			water_mesh.height = 0.03
			water_mesh.radial_segments = 10
			var water_color: Color = Color(0.32, 0.72, 0.92) if liquid_potable else Color(0.45, 0.42, 0.25)
			var water_node := _create_mesh_part("BucketLiquid", water_mesh, water_color)
			water_node.position.y = lerpf(-0.12, 0.12, liquid_ratio)
			root.add_child(water_node)
		return root

	if key_upper.contains("GALLON") or key_upper.contains("GARRAFAO"):
		var gallon_mesh := CylinderMesh.new()
		gallon_mesh.top_radius = 0.16
		gallon_mesh.bottom_radius = 0.16
		gallon_mesh.height = 0.42
		gallon_mesh.radial_segments = 10
		var gallon_node := _create_mesh_part("GallonBody", gallon_mesh, Color(0.42, 0.78, 0.95))
		root.add_child(gallon_node)

		var neck_mesh := CylinderMesh.new()
		neck_mesh.top_radius = 0.05
		neck_mesh.bottom_radius = 0.07
		neck_mesh.height = 0.09
		neck_mesh.radial_segments = 8
		var neck_node := _create_mesh_part("GallonNeck", neck_mesh, Color(0.18, 0.42, 0.78))
		neck_node.position.y = 0.24
		root.add_child(neck_node)
		return root

	if key_upper.contains("GAS") or key_upper.contains("P13"):
		var tank_mesh := CylinderMesh.new()
		tank_mesh.top_radius = 0.17
		tank_mesh.bottom_radius = 0.17
		tank_mesh.height = 0.44
		tank_mesh.radial_segments = 10
		var tank_node := _create_mesh_part("GasCylinderBody", tank_mesh, Color(0.56, 0.62, 0.65))
		root.add_child(tank_node)

		var collar_mesh := CylinderMesh.new()
		collar_mesh.top_radius = 0.10
		collar_mesh.bottom_radius = 0.12
		collar_mesh.height = 0.09
		collar_mesh.radial_segments = 10
		var collar_node := _create_mesh_part("GasCylinderCollar", collar_mesh, Color(0.36, 0.40, 0.44))
		collar_node.position.y = 0.25
		root.add_child(collar_node)
		return root

	if key_upper.contains("TARP") or key_upper.contains("SEALS_LEAK") or key_upper.contains("LONA"):
		var roll_mesh := CylinderMesh.new()
		roll_mesh.top_radius = 0.09
		roll_mesh.bottom_radius = 0.09
		roll_mesh.height = 0.50
		roll_mesh.radial_segments = 8
		var roll_node := _create_mesh_part("BlackTarpRoll", roll_mesh, Color(0.14, 0.15, 0.18))
		roll_node.rotation_degrees.z = 90.0
		root.add_child(roll_node)
		return root

	# Default heavy prop: supply crate / grocery box from car trunk.
	var box_mesh := BoxMesh.new()
	box_mesh.size = Vector3(0.38, 0.26, 0.30)
	var box_node := _create_mesh_part("SupplyBox", box_mesh, Color(0.72, 0.55, 0.36))
	root.add_child(box_node)
	return root


func _create_mesh_part(part_name: String, mesh: Mesh, albedo: Color) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = part_name
	instance.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = albedo
	mat.roughness = 0.85
	instance.material_override = mat
	return instance


func _is_simulation_active() -> bool:
	var gm: Node = _get_game_manager()
	if gm != null and gm.has_method("is_simulation_active"):
		return bool(gm.call("is_simulation_active"))
	return true


func _get_game_manager() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/GameManager")
