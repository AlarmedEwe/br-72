class_name GameOverScreen
extends Control
## Game Over flow screen for *72 Horas* (`BR 72`).
##
## Displays the localized cause of death (`GAMEOVER_THIRST`, `GAMEOVER_HUNGER`,
## `GAMEOVER_HYPOTHERMIA`, `GAMEOVER_PSYCHOSIS`), elapsed survival hours, final clock
## snapshot, and Retry / Main Menu actions. Automatically reacts to `GameManager`
## signals and `NOTIFICATION_TRANSLATION_CHANGED`.

signal retry_requested()
signal main_menu_requested()

const VALID_CAUSE_KEYS: Array[String] = [
	"GAMEOVER_THIRST",
	"GAMEOVER_HUNGER",
	"GAMEOVER_HYPOTHERMIA",
	"GAMEOVER_PSYCHOSIS",
]

var _current_cause_key: String = "GAMEOVER_THIRST"
var _survived_hours: float = 0.0
var _final_clock_is_d0: bool = true

@onready var _title_label: Label = %TitleLabel
@onready var _cause_label: Label = %CauseLabel
@onready var _phase_label: Label = %PhaseLabel
@onready var _hours_survived_label: Label = %HoursSurvivedLabel
@onready var _clock_snapshot_label: Label = %ClockSnapshotLabel
@onready var _btn_retry: Button = %BtnRetry
@onready var _btn_main_menu: Button = %BtnMainMenu


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layout_direction = Control.LAYOUT_DIRECTION_LOCALE

	_connect_signals()
	visible = false

	if GameManager != null and GameManager.is_game_over:
		show_game_over(GameManager.game_over_cause_key)
	else:
		_refresh_localized_texts()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_refresh_localized_texts()


## Displays the Game Over screen with the localized death cause and survival duration.
## When `survived_hours < 0.0`, reads the current isolation hours from `TimeManager`.
func show_game_over(cause_key: String = "", survived_hours: float = -1.0) -> void:
	_current_cause_key = _resolve_cause_key(cause_key)

	if survived_hours >= 0.0:
		_survived_hours = clampf(survived_hours, 0.0, 72.0)
		_final_clock_is_d0 = _survived_hours <= 0.0 and (TimeManager == null or TimeManager.is_d0)
	elif TimeManager != null:
		_survived_hours = clampf(TimeManager.get_isolation_hours_elapsed(), 0.0, 72.0)
		_final_clock_is_d0 = TimeManager.is_d0
	else:
		_survived_hours = 0.0
		_final_clock_is_d0 = true

	_refresh_localized_texts()
	visible = true

	if _btn_retry != null:
		_btn_retry.grab_focus()


## Hides the Game Over screen.
func hide_screen() -> void:
	visible = false


func _connect_signals() -> void:
	if _btn_retry != null:
		_btn_retry.pressed.connect(_on_retry_pressed)
	if _btn_main_menu != null:
		_btn_main_menu.pressed.connect(_on_main_menu_pressed)

	if GameManager != null:
		if not GameManager.game_over_triggered.is_connected(_on_game_over_triggered):
			GameManager.game_over_triggered.connect(_on_game_over_triggered)
		if not GameManager.session_reset.is_connected(hide_screen):
			GameManager.session_reset.connect(hide_screen)

	if LocalizationManager != null and not LocalizationManager.locale_changed.is_connected(_on_locale_changed):
		LocalizationManager.locale_changed.connect(_on_locale_changed)


func _on_game_over_triggered(cause_key: String) -> void:
	show_game_over(cause_key)


func _on_locale_changed(_new_locale: String) -> void:
	_refresh_localized_texts()


func _on_retry_pressed() -> void:
	_play_ui_sfx("ui_confirm")
	hide_screen()
	_start_new_session()
	retry_requested.emit()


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


func _resolve_cause_key(cause_key: String) -> String:
	if not cause_key.is_empty():
		return cause_key
	if GameManager != null and not GameManager.game_over_cause_key.is_empty():
		return GameManager.game_over_cause_key
	return VALID_CAUSE_KEYS[0]


func _refresh_localized_texts() -> void:
	if _title_label != null:
		_title_label.text = tr("GAMEOVER_TITLE")
	if _cause_label != null:
		_cause_label.text = tr(_current_cause_key)
	if _phase_label != null:
		_phase_label.text = tr("UI_PHASE_D0") if _final_clock_is_d0 else tr("UI_PHASE_72H")
	if _hours_survived_label != null:
		var whole_hours: int = floori(_survived_hours)
		_hours_survived_label.text = tr("UI_ISOLATION_PROGRESS").format({"hours": whole_hours})
	if _clock_snapshot_label != null:
		if TimeManager != null:
			_clock_snapshot_label.text = TimeManager.get_formatted_clock()
		else:
			_clock_snapshot_label.text = tr("UI_CLOCK_D0").format({"hour": "07", "min": "00"})
	if _btn_retry != null:
		_btn_retry.text = tr("GAMEOVER_RETRY")
	if _btn_main_menu != null:
		_btn_main_menu.text = tr("UI_PAUSE_MAIN_MENU")


func _play_ui_sfx(sfx_id: String) -> void:
	if AudioManager != null and AudioManager.has_method("play_ui_sfx"):
		AudioManager.play_ui_sfx(sfx_id)
