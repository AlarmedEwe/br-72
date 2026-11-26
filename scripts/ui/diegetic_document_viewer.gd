class_name DiegeticDocumentViewer
extends Control
## Isolated diegetic document viewer for Civil Defense notices, letters, and notes.
##
## Follows GDD Section 9.3/9.4 and CONTRACTS.md i18n rules:
## - `LAYOUT_DIRECTION_LOCALE` for automatic RTL mirroring (`ar`, `he`, `fa`, `ur`).
## - `TextServer.AUTOWRAP_WORD_SMART` for CJK without word spaces.
## - Optional vertical Tategaki rendering (`TextServer.ORIENTATION_VERTICAL` on
##   `TextParagraph`, Godot 4.6's TTB vertical text pipeline) when
##   `enable_tategaki_if_locale` is active for vertical CJK locales.
## - Real-time retranslation on `NOTIFICATION_TRANSLATION_CHANGED` and closing
##   via RMB (`cancel_close`).

signal document_opened(title_key: String, body_key: String)
signal document_closed()

const CLOSE_BUTTON_KEY: String = "UI_BTN_CLOSE"
const TATEGAKI_COLUMN_GAP: float = 14.0
const TATEGAKI_PARAGRAPH_GAP: float = 20.0
const TATEGAKI_MIN_COLUMN_HEIGHT: float = 280.0
const TATEGAKI_INK_COLOR: Color = Color(0.14902, 0.129412, 0.105882, 1.0)

@export var title_key: String = ""
@export var body_key: String = ""
@export var enable_tategaki_if_locale: bool = true
@export var tategaki_locales: PackedStringArray = PackedStringArray(["ja", "zh_TW", "zh_HK", "zh_Hant"])
@export var close_on_cancel: bool = true
@export var auto_connect_ui_manager: bool = true

var _format_params: Dictionary = {}
var _tategaki_paragraphs: Array[TextParagraph] = []
var _is_closing_from_ui_manager: bool = false

@onready var _backdrop: ColorRect = $Backdrop
@onready var _title_label: Label = $CenterWrapper/DocumentCenter/DocumentPaper/PaperMargin/ContentVBox/HeaderBar/TitleLabel
@onready var _close_button: Button = $CenterWrapper/DocumentCenter/DocumentPaper/PaperMargin/ContentVBox/HeaderBar/CloseButton
@onready var _horizontal_scroll: ScrollContainer = $CenterWrapper/DocumentCenter/DocumentPaper/PaperMargin/ContentVBox/HorizontalScroll
@onready var _body_text: RichTextLabel = $CenterWrapper/DocumentCenter/DocumentPaper/PaperMargin/ContentVBox/HorizontalScroll/BodyText
@onready var _tategaki_scroll: ScrollContainer = $CenterWrapper/DocumentCenter/DocumentPaper/PaperMargin/ContentVBox/TategakiScroll
@onready var _tategaki_canvas: Control = $CenterWrapper/DocumentCenter/DocumentPaper/PaperMargin/ContentVBox/TategakiScroll/TategakiCanvas


func _ready() -> void:
	layout_direction = Control.LAYOUT_DIRECTION_LOCALE
	mouse_filter = Control.MOUSE_FILTER_STOP

	_title_label.layout_direction = Control.LAYOUT_DIRECTION_LOCALE
	_title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title_label.text_direction = Control.TEXT_DIRECTION_AUTO

	_body_text.layout_direction = Control.LAYOUT_DIRECTION_LOCALE
	_body_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body_text.text_direction = Control.TEXT_DIRECTION_AUTO

	_close_button.pressed.connect(close_document)
	_backdrop.gui_input.connect(_on_backdrop_gui_input)
	_tategaki_canvas.draw.connect(_on_tategaki_canvas_draw)
	_tategaki_scroll.resized.connect(_on_tategaki_scroll_resized)

	var loc_mgr: Node = get_node_or_null("/root/LocalizationManager")
	if loc_mgr != null and loc_mgr.has_signal("locale_changed"):
		loc_mgr.connect("locale_changed", _on_locale_changed)

	if auto_connect_ui_manager:
		var ui_mgr: Node = get_node_or_null("/root/UIManager")
		if ui_mgr != null:
			if ui_mgr.has_signal("document_viewer_requested"):
				ui_mgr.connect("document_viewer_requested", _on_ui_manager_document_requested)
			if ui_mgr.has_signal("all_menus_closed"):
				ui_mgr.connect("all_menus_closed", _on_ui_manager_all_menus_closed)

	refresh_document()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		refresh_document()


func _unhandled_input(event: InputEvent) -> void:
	if not visible or not close_on_cancel:
		return
	if _is_cancel_close_event(event):
		close_document()
		get_viewport().set_input_as_handled()


func _gui_input(event: InputEvent) -> void:
	if not visible or not close_on_cancel:
		return
	if _is_cancel_close_event(event):
		close_document()
		get_viewport().set_input_as_handled()


## Opens the document viewer with localized translation keys and optional `.format()` parameters.
func open_document(new_title_key: String, new_body_key: String, format_params: Dictionary = {}) -> void:
	title_key = new_title_key
	body_key = new_body_key
	_format_params = format_params.duplicate(true)
	visible = true
	refresh_document()
	document_opened.emit(title_key, body_key)


## Closes the document viewer and synchronizes `UIManager` when active.
func close_document() -> void:
	if not visible:
		return
	visible = false
	document_closed.emit()

	if not _is_closing_from_ui_manager and auto_connect_ui_manager:
		var ui_mgr: Node = get_node_or_null("/root/UIManager")
		if ui_mgr != null and ui_mgr.get("active_overlay") == "document_viewer":
			ui_mgr.call("close_active_menu")


## Returns true when vertical Tategaki rendering should be used for the active (or given) locale.
func is_tategaki_active(locale_override: String = "") -> bool:
	if not enable_tategaki_if_locale:
		return false
	var target_locale: String = locale_override if not locale_override.is_empty() else TranslationServer.get_locale()
	for vertical_locale: String in tategaki_locales:
		if target_locale == vertical_locale or target_locale.begins_with(vertical_locale + "_"):
			return true
	return false


## Returns `TextServer.ORIENTATION_VERTICAL` in Tategaki mode, else `TextServer.ORIENTATION_HORIZONTAL`.
func get_text_orientation(locale_override: String = "") -> TextServer.Orientation:
	if is_tategaki_active(locale_override):
		return TextServer.ORIENTATION_VERTICAL
	return TextServer.ORIENTATION_HORIZONTAL


## Re-resolves translation keys, updates layout direction, and switches horizontal/vertical layout.
func refresh_document() -> void:
	if not is_node_ready():
		return

	layout_direction = Control.LAYOUT_DIRECTION_LOCALE
	_title_label.text = _resolve_localized_text(title_key)
	_close_button.text = tr(CLOSE_BUTTON_KEY)

	var body_localized: String = _resolve_localized_text(body_key)
	var use_tategaki: bool = is_tategaki_active()

	_horizontal_scroll.visible = not use_tategaki
	_tategaki_scroll.visible = use_tategaki

	if use_tategaki:
		_rebuild_tategaki_paragraphs(body_localized)
	else:
		_body_text.text = body_localized


func _resolve_localized_text(key: String) -> String:
	if key.is_empty():
		return ""
	var translated: String = tr(key)
	if not _format_params.is_empty():
		return translated.format(_format_params)
	return translated


func _rebuild_tategaki_paragraphs(body_localized: String) -> void:
	_tategaki_paragraphs.clear()

	var font: Font = _body_text.get_theme_font("normal_font")
	if font == null:
		font = ThemeDB.fallback_font
	var font_size: int = _body_text.get_theme_font_size("normal_font_size")
	if font_size <= 0:
		font_size = 16

	var column_height: float = maxf(TATEGAKI_MIN_COLUMN_HEIGHT, _tategaki_scroll.size.y - 24.0)
	var active_locale: String = TranslationServer.get_locale()
	var blocks: PackedStringArray = body_localized.split("\n", true)

	var total_width: float = 24.0
	for block: String in blocks:
		var para: TextParagraph = TextParagraph.new()
		para.orientation = TextServer.ORIENTATION_VERTICAL
		para.direction = TextServer.DIRECTION_AUTO
		para.break_flags = (
			TextServer.BREAK_MANDATORY
			| TextServer.BREAK_WORD_BOUND
			| TextServer.BREAK_GRAPHEME_BOUND
			| TextServer.BREAK_ADAPTIVE
		)
		para.width = column_height
		para.add_string(block, font, font_size, active_locale)
		_tategaki_paragraphs.append(para)

		var line_count: int = para.get_line_count()
		if line_count == 0:
			total_width += float(font_size) + TATEGAKI_PARAGRAPH_GAP
		else:
			for line_idx: int in range(line_count):
				var line_size: Vector2 = para.get_line_size(line_idx)
				total_width += maxf(line_size.x, float(font_size)) + TATEGAKI_COLUMN_GAP
			total_width += TATEGAKI_PARAGRAPH_GAP

	_tategaki_canvas.custom_minimum_size = Vector2(maxf(total_width, _tategaki_scroll.size.x), column_height)
	_tategaki_canvas.queue_redraw()


func _on_tategaki_canvas_draw() -> void:
	if _tategaki_paragraphs.is_empty():
		return

	var ink_color: Color = _body_text.get_theme_color("default_color")
	if ink_color.a <= 0.0:
		ink_color = TATEGAKI_INK_COLOR

	var font_size: int = _body_text.get_theme_font_size("normal_font_size")
	if font_size <= 0:
		font_size = 16

	var canvas_rid: RID = _tategaki_canvas.get_canvas_item()
	var cursor_x: float = _tategaki_canvas.size.x - 16.0
	var top_y: float = 12.0

	for para: TextParagraph in _tategaki_paragraphs:
		var line_count: int = para.get_line_count()
		if line_count == 0:
			cursor_x -= float(font_size) + TATEGAKI_PARAGRAPH_GAP
			continue

		for line_idx: int in range(line_count):
			var line_size: Vector2 = para.get_line_size(line_idx)
			var col_width: float = maxf(line_size.x, float(font_size))
			cursor_x -= col_width
			para.draw_line(canvas_rid, Vector2(cursor_x, top_y), line_idx, ink_color)
			cursor_x -= TATEGAKI_COLUMN_GAP

		cursor_x -= TATEGAKI_PARAGRAPH_GAP


func _on_tategaki_scroll_resized() -> void:
	if visible and is_tategaki_active():
		_rebuild_tategaki_paragraphs(_resolve_localized_text(body_key))


func _on_backdrop_gui_input(event: InputEvent) -> void:
	if not visible or not close_on_cancel:
		return
	if _is_cancel_close_event(event):
		close_document()
		get_viewport().set_input_as_handled()


func _on_locale_changed(_new_locale: String) -> void:
	if is_node_ready():
		refresh_document()


func _on_ui_manager_document_requested(new_title_key: String, new_body_key: String) -> void:
	open_document(new_title_key, new_body_key)


func _on_ui_manager_all_menus_closed() -> void:
	if not visible:
		return
	_is_closing_from_ui_manager = true
	close_document()
	_is_closing_from_ui_manager = false


func _is_cancel_close_event(event: InputEvent) -> bool:
	if InputMap.has_action("cancel_close") and event.is_action_pressed("cancel_close"):
		return true
	if event is InputEventMouseButton:
		var mouse_event: InputEventMouseButton = event as InputEventMouseButton
		return mouse_event.button_index == MOUSE_BUTTON_RIGHT and mouse_event.pressed
	return false
