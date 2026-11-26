extends Node
## Hi-DPI UI coordination singleton (decoupled from the 640x360 3D SubViewport).
##
## Registered as Autoload singleton `UIManager`.
## Centralizes modal/overlay lifecycle, HUD subtitles, diegetic dialogs, SMS/radio
## notifications, pause toggling (`pause_status`), and RMB modal dismissal (`cancel_close`).

signal dialog_requested(localized_text: String)
signal dialog_dismissed()
signal subtitle_requested(subtitle_key: String, duration_sec: float)
signal subtitle_cleared()
signal notification_requested(title_key: String, body_key: String, urgency: String)
signal notification_dismissed()
signal car_expedition_menu_requested()
signal storage_transfer_requested(container_id: String, container_title_key: String, container_items: Array, metadata: Dictionary)
signal radial_menu_requested(screen_pos: Vector2, actions: Array[Dictionary])
signal radio_tuner_requested()
signal document_viewer_requested(title_key: String, body_key: String)
signal expedition_transition_requested(duration_sec: float)
signal active_overlay_changed(overlay_name: String)
signal all_menus_closed()
signal pause_menu_toggled(is_open: bool)
signal return_to_main_menu_requested()
signal restart_game_requested()

const OVERLAY_CAR_EXPEDITION: String = "car_expedition"
const OVERLAY_STORAGE_TRANSFER: String = "storage_transfer"
const OVERLAY_RADIAL_MENU: String = "radial_menu"
const OVERLAY_RADIO_TUNER: String = "radio_tuner"
const OVERLAY_DOCUMENT_VIEWER: String = "document_viewer"

const URGENCY_NORMAL: String = "normal"
const URGENCY_WARNING: String = "warning"
const URGENCY_CRITICAL: String = "critical"

## Name of the currently active modal/contextual overlay (empty when none is open).
var active_overlay: String = ""

## Ordered stack of open modal/overlay identifiers (top of stack is `active_overlay`).
var overlay_stack: Array[String] = []

## Optional registry mapping overlay names to their `Control` panel instances.
var registered_panels: Dictionary = {}

## Optional references to primary persistent UI roots.
var hud_node: Control = null
var pause_menu_node: Control = null

## Runtime state snapshots for HUD recovery or inspection.
var current_dialog_text: String = ""
var current_subtitle_key: String = ""
var current_notification: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_connect_global_signals()


func _unhandled_input(event: InputEvent) -> void:
	if event == null or event.is_echo():
		return

	if event.is_action_pressed("cancel_close"):
		if is_any_menu_open():
			close_all_modals()
			_consume_input()
			return
		var gm: Node = _get_game_manager()
		if gm != null and "is_paused" in gm and bool(gm.is_paused):
			if gm.has_method("set_paused"):
				gm.set_paused(false)
			_consume_input()
			return

	if event.is_action_pressed("pause_status"):
		var gm: Node = _get_game_manager()
		if gm == null:
			return
		if ("is_game_over" in gm and bool(gm.is_game_over)) or ("is_victory" in gm and bool(gm.is_victory)):
			return
		if is_any_menu_open() and not ("is_paused" in gm and bool(gm.is_paused)):
			close_all_modals()
		if gm.has_method("toggle_pause"):
			gm.toggle_pause()
		_consume_input()


## Registers a modal/overlay `Control` panel under `overlay_name` so `close_all_modals()`
## and `close_active_menu()` can automatically hide it.
func register_panel(overlay_name: String, panel: Control) -> void:
	if overlay_name.is_empty() or panel == null:
		return
	registered_panels[overlay_name] = panel


## Unregisters a previously registered modal/overlay panel.
func unregister_panel(overlay_name: String) -> void:
	if registered_panels.has(overlay_name):
		registered_panels.erase(overlay_name)


## Registers the active HUD root `Control`.
func register_hud(hud: Control) -> void:
	hud_node = hud


## Registers the active PauseMenu root `Control`.
func register_pause_menu(pause_menu: Control) -> void:
	pause_menu_node = pause_menu


## Displays a localized diegetic dialog message to the player.
func show_dialog(localized_text: String) -> void:
	if localized_text.is_empty():
		return
	current_dialog_text = localized_text
	dialog_requested.emit(localized_text)


## Dismisses the currently visible diegetic dialog message.
func dismiss_dialog() -> void:
	if current_dialog_text.is_empty():
		return
	current_dialog_text = ""
	dialog_dismissed.emit()


## Displays a localized subtitle line for audio/radio/Civil Defense alerts.
func show_subtitle(subtitle_key: String, duration_sec: float = 4.0) -> void:
	if subtitle_key.is_empty():
		return
	current_subtitle_key = subtitle_key
	subtitle_requested.emit(subtitle_key, maxf(0.5, duration_sec))


## Clears the active subtitle bar immediately.
func clear_subtitle() -> void:
	if current_subtitle_key.is_empty():
		return
	current_subtitle_key = ""
	subtitle_cleared.emit()


## Displays a localized HUD notification (e.g., SMS alert, store closing warning).
func show_notification(title_key: String, body_key: String, urgency: String = URGENCY_NORMAL) -> void:
	if title_key.is_empty() and body_key.is_empty():
		return
	var normalized_urgency: String = urgency if urgency in [URGENCY_NORMAL, URGENCY_WARNING, URGENCY_CRITICAL] else URGENCY_NORMAL
	current_notification = {
		"title_key": title_key,
		"body_key": body_key,
		"urgency": normalized_urgency,
	}
	notification_requested.emit(title_key, body_key, normalized_urgency)


## Dismisses the currently visible HUD notification banner.
func dismiss_notification() -> void:
	if current_notification.is_empty():
		return
	current_notification.clear()
	notification_dismissed.emit()


## Opens the Day 0 diegetic Car Expedition Menu.
func open_car_expedition_menu() -> void:
	_push_overlay(OVERLAY_CAR_EXPEDITION)
	car_expedition_menu_requested.emit()


## Opens the Storage Transfer UI between the player's hybrid inventory and one open container.
func open_storage_transfer(container_id: String, container_title_key: String, container_items: Array, metadata: Dictionary = {}) -> void:
	_push_overlay(OVERLAY_STORAGE_TRANSFER)
	storage_transfer_requested.emit(container_id, container_title_key, container_items, metadata)


## Opens the contextual Radial Menu at `screen_pos` with localized action descriptors.
## Each action dictionary uses: `{"id": String, "label_key": String, "enabled": bool, "callback": Callable}`.
func open_radial_menu(screen_pos: Vector2, actions: Array[Dictionary]) -> void:
	_push_overlay(OVERLAY_RADIAL_MENU)
	radial_menu_requested.emit(screen_pos, actions)


## Opens the Radio Tuner UI.
func open_radio_tuner() -> void:
	_push_overlay(OVERLAY_RADIO_TUNER)
	radio_tuner_requested.emit()


## Opens the Diegetic Document Viewer (supports vertical TTB layout for CJK when required).
func open_document_viewer(title_key: String, body_key: String) -> void:
	_push_overlay(OVERLAY_DOCUMENT_VIEWER)
	document_viewer_requested.emit(title_key, body_key)


## Plays the dark screen fade transition during a Day 0 car expedition.
func play_expedition_transition(duration_sec: float = 1.5) -> void:
	expedition_transition_requested.emit(maxf(0.1, duration_sec))


## Closes the currently active UI menu/overlay (typically triggered by RMB / `cancel_close`).
func close_active_menu() -> void:
	if active_overlay.is_empty() and overlay_stack.is_empty():
		return

	var closing_overlay: String = active_overlay
	if not closing_overlay.is_empty():
		_hide_registered_panel(closing_overlay)
		overlay_stack.erase(closing_overlay)

	if overlay_stack.is_empty():
		active_overlay = ""
		active_overlay_changed.emit(active_overlay)
		all_menus_closed.emit()
		_play_ui_sfx("ui_close")
	else:
		active_overlay = overlay_stack[overlay_stack.size() - 1]
		_show_registered_panel(active_overlay)
		active_overlay_changed.emit(active_overlay)
		_play_ui_sfx("ui_close")


## Closes all open modal and contextual overlays immediately (bound to RMB / `cancel_close`).
func close_all_modals() -> void:
	var had_open: bool = not active_overlay.is_empty() or not overlay_stack.is_empty()
	for overlay_name: String in overlay_stack:
		_hide_registered_panel(overlay_name)
	if not active_overlay.is_empty():
		_hide_registered_panel(active_overlay)

	overlay_stack.clear()
	active_overlay = ""

	if had_open:
		active_overlay_changed.emit(active_overlay)
		all_menus_closed.emit()
		_play_ui_sfx("ui_close")


## Returns true if a modal or contextual overlay is currently open.
func is_any_menu_open() -> bool:
	return not active_overlay.is_empty()


## Requests returning to the Main Menu (handled by scene coordinator or PauseMenu).
func request_return_to_main_menu() -> void:
	close_all_modals()
	var gm: Node = _get_game_manager()
	if gm != null and gm.has_method("set_paused"):
		gm.set_paused(false)
	return_to_main_menu_requested.emit()


## Requests restarting the current run from Day 0 07:00.
func request_restart_game() -> void:
	close_all_modals()
	var gm: Node = _get_game_manager()
	if gm != null:
		if gm.has_method("set_paused"):
			gm.set_paused(false)
		if gm.has_method("start_new_game"):
			gm.start_new_game()
	restart_game_requested.emit()


func _push_overlay(overlay_name: String) -> void:
	if overlay_name.is_empty():
		return
	if not active_overlay.is_empty() and active_overlay != overlay_name:
		_hide_registered_panel(active_overlay)

	overlay_stack.erase(overlay_name)
	overlay_stack.append(overlay_name)
	active_overlay = overlay_name
	_show_registered_panel(overlay_name)
	active_overlay_changed.emit(active_overlay)
	_play_ui_sfx("ui_open")


func _show_registered_panel(overlay_name: String) -> void:
	if not registered_panels.has(overlay_name):
		return
	var panel: Variant = registered_panels[overlay_name]
	if is_instance_valid(panel) and panel is Control:
		(panel as Control).visible = true


func _hide_registered_panel(overlay_name: String) -> void:
	if not registered_panels.has(overlay_name):
		return
	var panel: Variant = registered_panels[overlay_name]
	if is_instance_valid(panel) and panel is Control:
		(panel as Control).visible = false


func _connect_global_signals() -> void:
	var gm: Node = _get_game_manager()
	if gm != null:
		if gm.has_signal("session_reset") and not gm.is_connected("session_reset", _on_session_reset):
			gm.connect("session_reset", _on_session_reset)
		if gm.has_signal("game_paused_changed") and not gm.is_connected("game_paused_changed", _on_game_paused_changed):
			gm.connect("game_paused_changed", _on_game_paused_changed)


func _on_session_reset() -> void:
	close_all_modals()
	dismiss_dialog()
	clear_subtitle()
	dismiss_notification()


func _on_game_paused_changed(is_paused: bool) -> void:
	if is_paused and is_any_menu_open():
		close_all_modals()
	pause_menu_toggled.emit(is_paused)


func _play_ui_sfx(sfx_id: String) -> void:
	var audio_mgr: Node = get_node_or_null("/root/AudioManager")
	if audio_mgr != null and audio_mgr.has_method("play_ui_sfx"):
		audio_mgr.call("play_ui_sfx", sfx_id)


func _get_game_manager() -> Node:
	return get_node_or_null("/root/GameManager")


func _consume_input() -> void:
	var vp: Viewport = get_viewport()
	if vp != null:
		vp.set_input_as_handled()
