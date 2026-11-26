class_name RadialMenu
extends Control
## Contextual radial/popup action menu positioned near the clicked world object.
##
## Opens via `UIManager.radial_menu_requested(screen_pos, actions)` or `open_menu()`,
## renders localized action buttons (`id`, `label_key`, `enabled`, optional `callback`),
## emits `action_selected`, and closes on RMB (`cancel_close`) or backdrop click.

signal action_selected(action_id: String, action_data: Dictionary)
signal menu_closed()

const CURSOR_OFFSET: Vector2 = Vector2(18.0, 12.0)
const VIEWPORT_MARGIN: float = 16.0
const BUTTON_MIN_HEIGHT: float = 42.0

@onready var _backdrop: Control = $Backdrop
@onready var _menu_panel: PanelContainer = $MenuPanel
@onready var _actions_container: VBoxContainer = $MenuPanel/MarginContainer/VBoxContainer/ActionsContainer
@onready var _close_button: Button = $MenuPanel/MarginContainer/VBoxContainer/CloseButton

var _actions: Array[Dictionary] = []
var _anchor_screen_pos: Vector2 = Vector2.ZERO
var _is_open: bool = false


func _ready() -> void:
	layout_direction = Control.LAYOUT_DIRECTION_LOCALE
	visible = false
	_apply_locale_texts()
	_connect_signals()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED:
		_apply_locale_texts()
		if _is_open:
			_rebuild_action_buttons()
			call_deferred("_reposition_panel", _anchor_screen_pos)


func _unhandled_input(event: InputEvent) -> void:
	if not _is_open:
		return
	if event.is_action_pressed("cancel_close") or event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close_menu(true)


## Opens the contextual menu near `screen_pos` with `actions`.
## Each action dictionary supports: `{"id": String, "label_key": String, "enabled": bool, "callback": Callable}`.
func open_menu(screen_pos: Vector2, actions: Array[Dictionary]) -> void:
	_actions.clear()
	for action: Dictionary in actions:
		_actions.append(action.duplicate())

	_anchor_screen_pos = screen_pos
	_is_open = true
	visible = true

	_apply_locale_texts()
	_rebuild_action_buttons()
	call_deferred("_reposition_panel", _anchor_screen_pos)
	_play_ui_sfx("ui_open")


## Closes the contextual menu and optionally notifies `UIManager`.
func close_menu(notify_ui_manager: bool = true) -> void:
	if not _is_open and not visible:
		return

	_is_open = false
	visible = false
	_actions.clear()
	_clear_action_buttons()
	menu_closed.emit()

	if notify_ui_manager:
		var ui_mgr: Node = _get_autoload("UIManager")
		if ui_mgr != null and String(ui_mgr.get("active_overlay")) == "radial_menu":
			ui_mgr.call("close_active_menu")


## Returns a shallow copy of the currently active action descriptors.
func get_actions() -> Array[Dictionary]:
	return _actions.duplicate()


## Returns true while the radial menu is visible and interactive.
func is_menu_open() -> bool:
	return _is_open


func _connect_signals() -> void:
	if _backdrop != null:
		_backdrop.gui_input.connect(_on_backdrop_gui_input)
	if _close_button != null:
		_close_button.pressed.connect(_on_close_button_pressed)

	var ui_mgr: Node = _get_autoload("UIManager")
	if ui_mgr != null:
		if ui_mgr.has_signal("radial_menu_requested") and not ui_mgr.is_connected("radial_menu_requested", _on_radial_menu_requested):
			ui_mgr.connect("radial_menu_requested", _on_radial_menu_requested)
		if ui_mgr.has_signal("all_menus_closed") and not ui_mgr.is_connected("all_menus_closed", _on_all_menus_closed):
			ui_mgr.connect("all_menus_closed", _on_all_menus_closed)
		if ui_mgr.has_signal("active_overlay_changed") and not ui_mgr.is_connected("active_overlay_changed", _on_active_overlay_changed):
			ui_mgr.connect("active_overlay_changed", _on_active_overlay_changed)

	var loc_mgr: Node = _get_autoload("LocalizationManager")
	if loc_mgr != null and loc_mgr.has_signal("locale_changed"):
		if not loc_mgr.is_connected("locale_changed", _on_locale_changed):
			loc_mgr.connect("locale_changed", _on_locale_changed)


func _apply_locale_texts() -> void:
	if _close_button != null:
		_close_button.text = tr("UI_BTN_CLOSE")
		_close_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_close_button.layout_direction = Control.LAYOUT_DIRECTION_LOCALE


func _rebuild_action_buttons() -> void:
	_clear_action_buttons()
	if _actions_container == null:
		return

	for action: Dictionary in _actions:
		var action_id: String = String(action.get("id", ""))
		var label_key: String = String(action.get("label_key", ""))
		var is_enabled: bool = bool(action.get("enabled", true))

		var btn := Button.new()
		btn.name = "Action_%s" % (action_id if not action_id.is_empty() else "item")
		btn.layout_direction = Control.LAYOUT_DIRECTION_LOCALE
		btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(210.0, BUTTON_MIN_HEIGHT)
		btn.disabled = not is_enabled
		btn.text = tr(label_key) if not label_key.is_empty() else tr("ACTION_USE")

		if action.has("icon") and action["icon"] is Texture2D:
			btn.icon = action["icon"] as Texture2D

		var action_copy: Dictionary = action.duplicate()
		btn.pressed.connect(func() -> void: _on_action_pressed(action_id, action_copy))
		_actions_container.add_child(btn)


func _clear_action_buttons() -> void:
	if _actions_container == null:
		return
	for child: Node in _actions_container.get_children():
		child.queue_free()


func _reposition_panel(screen_pos: Vector2) -> void:
	if _menu_panel == null or not is_inside_tree():
		return

	_menu_panel.reset_size()
	var panel_size: Vector2 = _menu_panel.get_combined_minimum_size()
	var viewport_size: Vector2 = get_viewport_rect().size

	var target_pos: Vector2 = screen_pos + CURSOR_OFFSET
	if target_pos.x + panel_size.x + VIEWPORT_MARGIN > viewport_size.x:
		target_pos.x = screen_pos.x - panel_size.x - CURSOR_OFFSET.x
	if target_pos.y + panel_size.y + VIEWPORT_MARGIN > viewport_size.y:
		target_pos.y = screen_pos.y - panel_size.y - CURSOR_OFFSET.y

	var max_x: float = maxf(VIEWPORT_MARGIN, viewport_size.x - panel_size.x - VIEWPORT_MARGIN)
	var max_y: float = maxf(VIEWPORT_MARGIN, viewport_size.y - panel_size.y - VIEWPORT_MARGIN)
	_menu_panel.position = Vector2(
		clampf(target_pos.x, VIEWPORT_MARGIN, max_x),
		clampf(target_pos.y, VIEWPORT_MARGIN, max_y)
	)


func _on_action_pressed(action_id: String, action_data: Dictionary) -> void:
	_play_ui_sfx("ui_click")
	var callback_variant: Variant = action_data.get("callback", null)
	close_menu(true)
	action_selected.emit(action_id, action_data)
	if callback_variant is Callable:
		var cb: Callable = callback_variant as Callable
		if cb.is_valid():
			cb.call()


func _on_backdrop_gui_input(event: InputEvent) -> void:
	if not _is_open:
		return
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed and (mb.button_index == MOUSE_BUTTON_LEFT or mb.button_index == MOUSE_BUTTON_RIGHT):
			get_viewport().set_input_as_handled()
			close_menu(true)


func _on_close_button_pressed() -> void:
	_play_ui_sfx("ui_close")
	close_menu(true)


func _on_radial_menu_requested(screen_pos: Vector2, actions: Array[Dictionary]) -> void:
	open_menu(screen_pos, actions)


func _on_all_menus_closed() -> void:
	close_menu(false)


func _on_active_overlay_changed(overlay_name: String) -> void:
	if _is_open and overlay_name != "radial_menu":
		close_menu(false)


func _on_locale_changed(_new_locale: String) -> void:
	_apply_locale_texts()
	if _is_open:
		_rebuild_action_buttons()
		call_deferred("_reposition_panel", _anchor_screen_pos)


func _play_ui_sfx(sfx_id: String) -> void:
	var audio_mgr: Node = _get_autoload("AudioManager")
	if audio_mgr != null and audio_mgr.has_method("play_ui_sfx"):
		audio_mgr.call("play_ui_sfx", sfx_id)


func _get_autoload(autoload_name: String) -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/" + autoload_name)
