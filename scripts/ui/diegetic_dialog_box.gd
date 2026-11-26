class_name DiegeticDialogBox
extends Control
## Diegetic dialog and Civil Defense SMS alert box.
##
## Listens to `UIManager.dialog_requested` and `UIManager.notification_requested`,
## queues overlapping messages cleanly, supports dynamic re-translation for keyed
## SMS/dialog entries, and can be dismissed by button click, box click, or RMB (`cancel_close`).

signal dialog_shown(text: String)
signal dialog_dismissed()

const URGENCY_CRITICAL_VALUES: Array[String] = ["critical", "emergency", "high", "sms"]

@onready var _dialog_panel: PanelContainer = $CenterWrapper/DialogPanel
@onready var _title_container: HBoxContainer = $CenterWrapper/DialogPanel/MarginContainer/VBoxContainer/TitleContainer
@onready var _title_label: Label = $CenterWrapper/DialogPanel/MarginContainer/VBoxContainer/TitleContainer/TitleLabel
@onready var _body_label: RichTextLabel = $CenterWrapper/DialogPanel/MarginContainer/VBoxContainer/BodyLabel
@onready var _dismiss_button: Button = $CenterWrapper/DialogPanel/MarginContainer/VBoxContainer/FooterRow/DismissButton

var _is_showing: bool = false
var _queue: Array[Dictionary] = []
var _active_entry: Dictionary = {}
var _normal_style: StyleBoxFlat
var _critical_style: StyleBoxFlat


func _ready() -> void:
	layout_direction = Control.LAYOUT_DIRECTION_LOCALE
	visible = false
	_cache_styles()
	_apply_static_texts()
	_connect_signals()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED:
		_apply_static_texts()
		if _is_showing:
			_render_active_entry()


func _unhandled_input(event: InputEvent) -> void:
	if not _is_showing:
		return
	if event.is_action_pressed("cancel_close") or event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		dismiss()


## Displays an already-localized text message (e.g., from `UIManager.show_dialog`).
func show_message(localized_text: String, title_key: String = "", urgency: String = "normal") -> void:
	if localized_text.is_empty():
		return
	var entry: Dictionary = {
		"raw_text": localized_text,
		"body_key": "",
		"title_key": title_key,
		"format_args": {},
		"urgency": urgency,
	}
	_enqueue_or_show(entry)


## Displays a keyed localized dialog or Civil Defense SMS alert.
## Automatically re-translates if the player changes locale while the box is open.
func show_keyed_message(body_key: String, title_key: String = "", format_args: Dictionary = {}, urgency: String = "normal") -> void:
	if body_key.is_empty():
		return
	var entry: Dictionary = {
		"raw_text": "",
		"body_key": body_key,
		"title_key": title_key,
		"format_args": format_args.duplicate(),
		"urgency": urgency,
	}
	_enqueue_or_show(entry)


## Dismisses the currently visible message and advances to the next queued one if any.
func dismiss() -> void:
	if not _is_showing:
		return

	_play_ui_sfx("ui_close")
	if not _queue.is_empty():
		_active_entry = _queue.pop_front()
		_render_active_entry()
		return

	_is_showing = false
	_active_entry.clear()
	visible = false
	dialog_dismissed.emit()


## Immediately clears all queued messages and hides the dialog box.
func clear_all() -> void:
	_queue.clear()
	_active_entry.clear()
	if _is_showing:
		_is_showing = false
		visible = false
		dialog_dismissed.emit()


## Returns true if a dialog or SMS alert is currently visible.
func is_showing() -> bool:
	return _is_showing


func _enqueue_or_show(entry: Dictionary) -> void:
	if _is_showing:
		_queue.append(entry)
		return
	_active_entry = entry
	_is_showing = true
	visible = true
	_render_active_entry()
	_play_ui_sfx("ui_open")


func _render_active_entry() -> void:
	if _active_entry.is_empty():
		return

	var title_key: String = String(_active_entry.get("title_key", ""))
	var body_key: String = String(_active_entry.get("body_key", ""))
	var urgency: String = String(_active_entry.get("urgency", "normal")).to_lower()

	var resolved_body: String = ""
	if not body_key.is_empty():
		resolved_body = tr(body_key)
		var format_args: Dictionary = _active_entry.get("format_args", {})
		if not format_args.is_empty():
			resolved_body = resolved_body.format(format_args)
	else:
		resolved_body = String(_active_entry.get("raw_text", ""))

	if _title_container != null and _title_label != null:
		var has_title: bool = not title_key.is_empty()
		_title_container.visible = has_title
		if has_title:
			_title_label.text = tr(title_key)

	if _body_label != null:
		_body_label.text = resolved_body

	_apply_urgency_style(URGENCY_CRITICAL_VALUES.has(urgency))
	dialog_shown.emit(resolved_body)


func _apply_static_texts() -> void:
	if _dismiss_button != null:
		_dismiss_button.text = tr("UI_BTN_OK")
		_dismiss_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_dismiss_button.layout_direction = Control.LAYOUT_DIRECTION_LOCALE
	if _title_label != null:
		_title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_title_label.layout_direction = Control.LAYOUT_DIRECTION_LOCALE
	if _body_label != null:
		_body_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_body_label.layout_direction = Control.LAYOUT_DIRECTION_LOCALE


func _cache_styles() -> void:
	if _dialog_panel == null:
		return
	var base_style := _dialog_panel.get_theme_stylebox("panel")
	if base_style is StyleBoxFlat:
		_normal_style = (base_style as StyleBoxFlat).duplicate() as StyleBoxFlat
		_critical_style = (base_style as StyleBoxFlat).duplicate() as StyleBoxFlat
		_critical_style.border_color = Color(0.92, 0.36, 0.24, 0.98)
		_critical_style.bg_color = Color(0.14, 0.08, 0.08, 0.96)


func _apply_urgency_style(is_critical: bool) -> void:
	if _dialog_panel == null:
		return
	if is_critical and _critical_style != null:
		_dialog_panel.add_theme_stylebox_override("panel", _critical_style)
	elif _normal_style != null:
		_dialog_panel.add_theme_stylebox_override("panel", _normal_style)


func _connect_signals() -> void:
	if _dismiss_button != null:
		_dismiss_button.pressed.connect(dismiss)
	if _dialog_panel != null:
		_dialog_panel.gui_input.connect(_on_panel_gui_input)

	var ui_mgr: Node = _get_autoload("UIManager")
	if ui_mgr != null:
		if ui_mgr.has_signal("dialog_requested") and not ui_mgr.is_connected("dialog_requested", _on_dialog_requested):
			ui_mgr.connect("dialog_requested", _on_dialog_requested)
		if ui_mgr.has_signal("notification_requested") and not ui_mgr.is_connected("notification_requested", _on_notification_requested):
			ui_mgr.connect("notification_requested", _on_notification_requested)
		if ui_mgr.has_signal("all_menus_closed") and not ui_mgr.is_connected("all_menus_closed", _on_all_menus_closed):
			ui_mgr.connect("all_menus_closed", _on_all_menus_closed)

	var loc_mgr: Node = _get_autoload("LocalizationManager")
	if loc_mgr != null and loc_mgr.has_signal("locale_changed"):
		if not loc_mgr.is_connected("locale_changed", _on_locale_changed):
			loc_mgr.connect("locale_changed", _on_locale_changed)


func _on_panel_gui_input(event: InputEvent) -> void:
	if not _is_showing:
		return
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed and (mb.button_index == MOUSE_BUTTON_LEFT or mb.button_index == MOUSE_BUTTON_RIGHT):
			get_viewport().set_input_as_handled()
			dismiss()


func _on_dialog_requested(localized_text: String) -> void:
	show_message(localized_text)


func _on_notification_requested(title_key: String, body_key: String, urgency: String) -> void:
	show_keyed_message(body_key, title_key, {}, urgency)


func _on_all_menus_closed() -> void:
	if _is_showing:
		dismiss()


func _on_locale_changed(_new_locale: String) -> void:
	_apply_static_texts()
	if _is_showing:
		_render_active_entry()


func _play_ui_sfx(sfx_id: String) -> void:
	var audio_mgr: Node = _get_autoload("AudioManager")
	if audio_mgr != null and audio_mgr.has_method("play_ui_sfx"):
		audio_mgr.call("play_ui_sfx", sfx_id)


func _get_autoload(autoload_name: String) -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/" + autoload_name)
