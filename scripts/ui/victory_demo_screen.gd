class_name VictoryDemoScreen
extends Control
## Victory / End-of-Demo flow screen for *72 Horas* (`BR 72`).
##
## Displayed upon completing the 72 hours of isolation (D4 01:00). Presents the
## distant siren / phantom rescue narrative hook (`VICTORY_*`, `RADIO_FINAL_SIREN`)
## and Play Again / Main Menu actions. Fully compliant with i18n rules.

signal play_again_requested()
signal main_menu_requested()

@onready var _progress_badge_label: Label = %ProgressBadgeLabel
@onready var _title_label: Label = %TitleLabel
@onready var _subtitle_label: Label = %SubtitleLabel
@onready var _radio_transmission_label: Label = %RadioTransmissionLabel
@onready var _body_label: Label = %BodyLabel
@onready var _demo_hook_label: Label = %DemoHookLabel
@onready var _btn_play_again: Button = %BtnPlayAgain
@onready var _btn_main_menu: Button = %BtnMainMenu


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layout_direction = Control.LAYOUT_DIRECTION_LOCALE

	_connect_signals()
	visible = false

	if GameManager != null and GameManager.is_victory:
		show_victory()
	else:
		_refresh_localized_texts()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_refresh_localized_texts()


## Displays the Victory Demo screen with the phantom rescue narrative hook.
func show_victory() -> void:
	_refresh_localized_texts()
	visible = true

	if _btn_play_again != null:
		_btn_play_again.grab_focus()


## Hides the Victory Demo screen.
func hide_screen() -> void:
	visible = false


func _connect_signals() -> void:
	if _btn_play_again != null:
		_btn_play_again.pressed.connect(_on_play_again_pressed)
	if _btn_main_menu != null:
		_btn_main_menu.pressed.connect(_on_main_menu_pressed)

	if GameManager != null:
		if not GameManager.victory_triggered.is_connected(show_victory):
			GameManager.victory_triggered.connect(show_victory)
		if not GameManager.session_reset.is_connected(hide_screen):
			GameManager.session_reset.connect(hide_screen)

	if LocalizationManager != null and not LocalizationManager.locale_changed.is_connected(_on_locale_changed):
		LocalizationManager.locale_changed.connect(_on_locale_changed)


func _on_locale_changed(_new_locale: String) -> void:
	_refresh_localized_texts()


func _on_play_again_pressed() -> void:
	_play_ui_sfx("ui_confirm")
	hide_screen()
	_start_new_session()
	play_again_requested.emit()


func _on_main_menu_pressed() -> void:
	_play_ui_sfx("ui_click")
	hide_screen()
	main_menu_requested.emit()


func _start_new_session() -> void:
	if GameManager == null:
		return
	if GameManager.has_method("start_new_session"):
		GameManager.call("start_new_session")
	elif GameManager.has_method("start_new_game"):
		GameManager.start_new_game()


func _refresh_localized_texts() -> void:
	if _progress_badge_label != null:
		_progress_badge_label.text = tr("UI_ISOLATION_PROGRESS").format({"hours": 72})
	if _title_label != null:
		_title_label.text = tr("VICTORY_TITLE")
	if _subtitle_label != null:
		_subtitle_label.text = tr("VICTORY_SUBTITLE")
	if _radio_transmission_label != null:
		_radio_transmission_label.text = tr("RADIO_FINAL_SIREN")
	if _body_label != null:
		_body_label.text = tr("VICTORY_BODY")
	if _demo_hook_label != null:
		_demo_hook_label.text = tr("VICTORY_DEMO_HOOK")
	if _btn_play_again != null:
		_btn_play_again.text = tr("UI_MENU_NEW_GAME")
	if _btn_main_menu != null:
		_btn_main_menu.text = tr("UI_PAUSE_MAIN_MENU")


func _play_ui_sfx(sfx_id: String) -> void:
	if AudioManager != null and AudioManager.has_method("play_ui_sfx"):
		AudioManager.play_ui_sfx(sfx_id)
