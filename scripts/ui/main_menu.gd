class_name MainMenu
extends Control
## Main Menu flow screen for *72 Horas* (`BR 72`).
##
## Provides the localized title header, real-time language selector (`pt_BR`, `en`, `es`),
## New Game trigger, Credits overlay, and Quit action. Fully compliant with i18n rules:
## zero hardcoded visible strings, `AUTOWRAP_WORD_SMART`, `LAYOUT_DIRECTION_LOCALE`,
## elastic containers, and live `NOTIFICATION_TRANSLATION_CHANGED` updates.

signal start_game_requested()
signal quit_requested()
signal language_selected(locale_code: String)

const LOCALE_KEY_MAP: Dictionary = {
	"pt_BR": "UI_LANG_PT_BR",
	"en": "UI_LANG_EN",
	"es": "UI_LANG_ES",
}

@onready var _title_label: Label = %TitleLabel
@onready var _subtitle_label: Label = %SubtitleLabel
@onready var _language_header_label: Label = %LanguageHeaderLabel
@onready var _btn_lang_pt_br: Button = %BtnLangPtBr
@onready var _btn_lang_en: Button = %BtnLangEn
@onready var _btn_lang_es: Button = %BtnLangEs
@onready var _btn_start: Button = %BtnStart
@onready var _btn_credits: Button = %BtnCredits
@onready var _btn_quit: Button = %BtnQuit
@onready var _controls_hint_label: Label = %ControlsHintLabel

@onready var _credits_overlay: Control = %CreditsOverlay
@onready var _credits_title_label: Label = %CreditsTitleLabel
@onready var _credits_game_label: Label = %CreditsGameLabel
@onready var _credits_body_label: Label = %CreditsBodyLabel
@onready var _credits_controls_label: Label = %CreditsControlsLabel
@onready var _btn_close_credits: Button = %BtnCloseCredits


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layout_direction = Control.LAYOUT_DIRECTION_LOCALE

	_connect_signals()
	if _credits_overlay != null:
		_credits_overlay.visible = false

	_refresh_localized_texts()
	_sync_language_buttons()

	if visible and _btn_start != null:
		_btn_start.grab_focus()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_refresh_localized_texts()
		_sync_language_buttons()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if _credits_overlay != null and _credits_overlay.visible:
		if event.is_action_pressed("cancel_close") or event.is_action_pressed("ui_cancel"):
			close_credits()
			get_viewport().set_input_as_handled()


## Displays the Main Menu and focuses the Start button.
func open_menu() -> void:
	visible = true
	if _credits_overlay != null:
		_credits_overlay.visible = false
	_refresh_localized_texts()
	_sync_language_buttons()
	if _btn_start != null:
		_btn_start.grab_focus()


## Hides the Main Menu and any open sub-overlay.
func close_menu() -> void:
	if _credits_overlay != null:
		_credits_overlay.visible = false
	visible = false


## Opens the modal Credits overlay.
func open_credits() -> void:
	_play_ui_sfx("ui_click")
	if _credits_overlay != null:
		_credits_overlay.visible = true
		_refresh_localized_texts()
	if _btn_close_credits != null:
		_btn_close_credits.grab_focus()


## Closes the modal Credits overlay and returns focus to the Credits button.
func close_credits() -> void:
	_play_ui_sfx("ui_click")
	if _credits_overlay != null:
		_credits_overlay.visible = false
	if _btn_credits != null:
		_btn_credits.grab_focus()


## Switches the active locale in real time via `LocalizationManager.set_locale()`.
func select_locale(locale_code: String) -> void:
	_play_ui_sfx("ui_click")
	if LocalizationManager != null:
		LocalizationManager.set_locale(locale_code)
	else:
		TranslationServer.set_locale(locale_code)
	_refresh_localized_texts()
	_sync_language_buttons()
	language_selected.emit(locale_code)


func _connect_signals() -> void:
	if _btn_start != null:
		_btn_start.pressed.connect(_on_start_pressed)
	if _btn_credits != null:
		_btn_credits.pressed.connect(open_credits)
	if _btn_quit != null:
		_btn_quit.pressed.connect(_on_quit_pressed)
	if _btn_close_credits != null:
		_btn_close_credits.pressed.connect(close_credits)

	if _btn_lang_pt_br != null:
		_btn_lang_pt_br.pressed.connect(select_locale.bind("pt_BR"))
	if _btn_lang_en != null:
		_btn_lang_en.pressed.connect(select_locale.bind("en"))
	if _btn_lang_es != null:
		_btn_lang_es.pressed.connect(select_locale.bind("es"))

	if LocalizationManager != null and not LocalizationManager.locale_changed.is_connected(_on_locale_changed):
		LocalizationManager.locale_changed.connect(_on_locale_changed)


func _on_locale_changed(_new_locale: String) -> void:
	_refresh_localized_texts()
	_sync_language_buttons()


func _on_start_pressed() -> void:
	_play_ui_sfx("ui_confirm")
	close_menu()
	_start_new_session()
	start_game_requested.emit()


func _on_quit_pressed() -> void:
	_play_ui_sfx("ui_click")
	quit_requested.emit()
	if get_tree() != null:
		get_tree().quit()


func _start_new_session() -> void:
	if GameManager == null:
		return
	if GameManager.has_method("start_new_session"):
		GameManager.call("start_new_session")
	elif GameManager.has_method("start_new_game"):
		GameManager.start_new_game()


func _refresh_localized_texts() -> void:
	if _title_label != null:
		_title_label.text = tr("UI_GAME_TITLE")
	if _subtitle_label != null:
		_subtitle_label.text = tr("UI_GAME_SUBTITLE")
	if _language_header_label != null:
		_language_header_label.text = tr("UI_MENU_LANGUAGE")

	if _btn_lang_pt_br != null:
		_btn_lang_pt_br.text = tr(String(LOCALE_KEY_MAP["pt_BR"]))
	if _btn_lang_en != null:
		_btn_lang_en.text = tr(String(LOCALE_KEY_MAP["en"]))
	if _btn_lang_es != null:
		_btn_lang_es.text = tr(String(LOCALE_KEY_MAP["es"]))

	if _btn_start != null:
		_btn_start.text = tr("UI_MENU_NEW_GAME")
	if _btn_credits != null:
		_btn_credits.text = tr("UI_MENU_CREDITS")
	if _btn_quit != null:
		_btn_quit.text = tr("UI_MENU_QUIT")
	if _controls_hint_label != null:
		_controls_hint_label.text = tr("UI_PAUSE_CONTROLS_HINT")

	if _credits_title_label != null:
		_credits_title_label.text = tr("UI_MENU_CREDITS")
	if _credits_game_label != null:
		_credits_game_label.text = tr("UI_GAME_TITLE")
	if _credits_body_label != null:
		var custom_credits: String = tr("UI_CREDITS_BODY")
		if custom_credits != "UI_CREDITS_BODY":
			_credits_body_label.text = custom_credits
		else:
			_credits_body_label.text = tr("VICTORY_DEMO_HOOK")
	if _credits_controls_label != null:
		_credits_controls_label.text = tr("UI_PAUSE_CONTROLS_HINT")
	if _btn_close_credits != null:
		_btn_close_credits.text = tr("UI_BTN_CLOSE")


func _sync_language_buttons() -> void:
	var active_locale: String = _get_active_locale()
	if _btn_lang_pt_br != null:
		_btn_lang_pt_br.set_pressed_no_signal(active_locale == "pt_BR")
	if _btn_lang_en != null:
		_btn_lang_en.set_pressed_no_signal(active_locale == "en")
	if _btn_lang_es != null:
		_btn_lang_es.set_pressed_no_signal(active_locale == "es")


func _get_active_locale() -> String:
	var raw_locale: String = LocalizationManager.get_locale() if LocalizationManager != null else TranslationServer.get_locale()
	if raw_locale.begins_with("pt"):
		return "pt_BR"
	if raw_locale.begins_with("en"):
		return "en"
	if raw_locale.begins_with("es"):
		return "es"
	return "pt_BR"


func _play_ui_sfx(sfx_id: String) -> void:
	if AudioManager != null and AudioManager.has_method("play_ui_sfx"):
		AudioManager.play_ui_sfx(sfx_id)
