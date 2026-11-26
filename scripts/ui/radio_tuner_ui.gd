class_name RadioTunerUI
extends Control
## Diegetic battery-powered radio tuner interface.
##
## Provides station tuning (`OFF`, `CIVIL_DEFENSE`, `MUSIC`), AA battery level
## display, AA battery recharge button, visual frequency dial bar, and a
## dynamically localized broadcast transcription/subtitle area.

signal station_selected(station: int)
signal recharge_requested()
signal tuner_closed()

const DIAL_POS_OFF: float = 0.0
const DIAL_POS_CIVIL_DEFENSE: float = 42.0
const DIAL_POS_MUSIC: float = 84.0

@onready var _dim_backdrop: ColorRect = $DimBackdrop
@onready var _title_label: Label = $CenterContainer/RadioPanel/MarginContainer/RootVBox/HeaderRow/TitleLabel
@onready var _close_button: Button = $CenterContainer/RadioPanel/MarginContainer/RootVBox/HeaderRow/CloseButton

@onready var _battery_label: Label = $CenterContainer/RadioPanel/MarginContainer/RootVBox/BatteryRow/BatteryLabel
@onready var _battery_bar: ProgressBar = $CenterContainer/RadioPanel/MarginContainer/RootVBox/BatteryRow/BatteryBar
@onready var _recharge_button: Button = $CenterContainer/RadioPanel/MarginContainer/RootVBox/BatteryRow/RechargeButton

@onready var _dial_bar: ProgressBar = $CenterContainer/RadioPanel/MarginContainer/RootVBox/DialPanel/MarginContainer/DialVBox/DialBar
@onready var _signal_status_label: Label = $CenterContainer/RadioPanel/MarginContainer/RootVBox/DialPanel/MarginContainer/DialVBox/SignalStatusLabel
@onready var _btn_off: Button = $CenterContainer/RadioPanel/MarginContainer/RootVBox/DialPanel/MarginContainer/DialVBox/StationButtonsRow/StationOffButton
@onready var _btn_civil_defense: Button = $CenterContainer/RadioPanel/MarginContainer/RootVBox/DialPanel/MarginContainer/DialVBox/StationButtonsRow/StationCivilDefenseButton
@onready var _btn_music: Button = $CenterContainer/RadioPanel/MarginContainer/RootVBox/DialPanel/MarginContainer/DialVBox/StationButtonsRow/StationMusicButton

@onready var _transcript_label: RichTextLabel = $CenterContainer/RadioPanel/MarginContainer/RootVBox/TranscriptPanel/MarginContainer/TranscriptScroll/TranscriptLabel
@onready var _feedback_label: Label = $CenterContainer/RadioPanel/MarginContainer/RootVBox/FeedbackLabel

var _is_open: bool = false
var _comms_system: CommsSystem = null
var _consume_battery_callback: Callable = Callable()

var _current_station: CommsSystem.RadioStation = CommsSystem.RadioStation.OFF
var _battery_percent: float = 100.0
var _transcript_key: String = ""
var _is_transcript_disturbing: bool = false
var _feedback_key: String = ""


func _ready() -> void:
	layout_direction = Control.LAYOUT_DIRECTION_LOCALE
	visible = false
	_apply_static_texts()
	_connect_signals()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED:
		_apply_static_texts()
		if _is_open:
			_refresh_all()


func _unhandled_input(event: InputEvent) -> void:
	if not _is_open:
		return
	if event.is_action_pressed("cancel_close") or event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close_tuner(true)


## Binds the active `CommsSystem` and an optional callback that consumes an AA battery
## from the player's inventory (returning `true` if a battery was available and consumed).
func bind_comms_system(comms: CommsSystem, consume_battery_cb: Callable = Callable()) -> void:
	if _comms_system != null:
		if _comms_system.radio_state_changed.is_connected(_on_radio_state_changed):
			_comms_system.radio_state_changed.disconnect(_on_radio_state_changed)
		if _comms_system.radio_message_received.is_connected(_on_radio_message_received):
			_comms_system.radio_message_received.disconnect(_on_radio_message_received)

	_comms_system = comms
	_consume_battery_callback = consume_battery_cb

	if _comms_system != null:
		_current_station = _comms_system.current_station
		_battery_percent = _comms_system.radio_battery_percent
		if not _comms_system.radio_state_changed.is_connected(_on_radio_state_changed):
			_comms_system.radio_state_changed.connect(_on_radio_state_changed)
		if not _comms_system.radio_message_received.is_connected(_on_radio_message_received):
			_comms_system.radio_message_received.connect(_on_radio_message_received)

	if _is_open:
		_refresh_all()


## Opens the diegetic radio tuner overlay.
func open_tuner() -> void:
	if _comms_system != null:
		_current_station = _comms_system.current_station
		_battery_percent = _comms_system.radio_battery_percent

	_feedback_key = ""
	_is_open = true
	visible = true
	_refresh_all()
	_play_ui_sfx("ui_open")


## Closes the radio tuner overlay and optionally notifies `UIManager`.
func close_tuner(notify_ui_manager: bool = true) -> void:
	if not _is_open and not visible:
		return

	_is_open = false
	visible = false
	_feedback_key = ""
	tuner_closed.emit()

	if notify_ui_manager:
		var ui_mgr: Node = _get_autoload("UIManager")
		if ui_mgr != null and String(ui_mgr.get("active_overlay")) == "radio_tuner":
			ui_mgr.call("close_active_menu")


## Tunes the radio to the requested station (`CommsSystem.RadioStation`).
func select_station(station: CommsSystem.RadioStation) -> bool:
	_feedback_key = ""
	var ok: bool = true
	if _comms_system != null:
		ok = _comms_system.tune_radio(station)
		_current_station = _comms_system.current_station
		_battery_percent = _comms_system.radio_battery_percent
	else:
		if station != CommsSystem.RadioStation.OFF and _battery_percent <= 0.0:
			ok = false
			_current_station = CommsSystem.RadioStation.OFF
		else:
			_current_station = station

	if not ok:
		_feedback_key = "UI_RADIO_NO_BATTERY"
		_play_ui_sfx("ui_error")
	else:
		_play_ui_sfx("ui_click")
		if _current_station == CommsSystem.RadioStation.OFF:
			_transcript_key = ""
			_is_transcript_disturbing = false
		elif _current_station == CommsSystem.RadioStation.MUSIC and _transcript_key.is_empty():
			_transcript_key = "RADIO_MUSIC_SOFT"
			_is_transcript_disturbing = false

	station_selected.emit(int(_current_station))
	_refresh_all()
	return ok


## Attempts to recharge the radio battery with an AA battery.
func attempt_recharge() -> bool:
	_feedback_key = ""
	recharge_requested.emit()

	if _consume_battery_callback.is_valid():
		var consumed: bool = bool(_consume_battery_callback.call())
		if not consumed:
			_feedback_key = "DIALOG_NEED_BATTERY"
			_play_ui_sfx("ui_error")
			_refresh_all()
			return false

	var recharged: bool = true
	if _comms_system != null:
		recharged = _comms_system.recharge_radio_with_battery()
		_battery_percent = _comms_system.radio_battery_percent
		_current_station = _comms_system.current_station
	else:
		if _battery_percent >= 100.0:
			recharged = false
		else:
			_battery_percent = 100.0

	if recharged:
		_play_ui_sfx("ui_click")
	_refresh_all()
	return recharged


## Sets the current localized transcription key manually (e.g., for testing or scripted broadcasts).
func set_transcript_key(message_key: String, is_disturbing: bool = false) -> void:
	_transcript_key = message_key
	_is_transcript_disturbing = is_disturbing
	if _is_open:
		_refresh_transcript()


func _refresh_all() -> void:
	_apply_static_texts()
	_refresh_battery_ui()
	_refresh_dial_ui()
	_refresh_transcript()
	_refresh_feedback()


func _apply_static_texts() -> void:
	if _title_label != null:
		_title_label.text = tr("UI_RADIO_TITLE")
		_title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if _close_button != null:
		_close_button.text = tr("UI_BTN_CLOSE")
		_close_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if _recharge_button != null:
		_recharge_button.text = tr("UI_RADIO_RECHARGE")
		_recharge_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if _btn_off != null:
		_btn_off.text = tr("UI_RADIO_STATION_OFF")
		_btn_off.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if _btn_civil_defense != null:
		_btn_civil_defense.text = tr("UI_RADIO_STATION_CIVIL_DEFENSE")
		_btn_civil_defense.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if _btn_music != null:
		_btn_music.text = tr("UI_RADIO_STATION_MUSIC")
		_btn_music.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func _refresh_battery_ui() -> void:
	var pct_int: int = int(round(clampf(_battery_percent, 0.0, 100.0)))
	if _battery_label != null:
		_battery_label.text = tr("UI_STATUS_RADIO_BATTERY").format({"value": pct_int})
	if _battery_bar != null:
		_battery_bar.value = clampf(_battery_percent, 0.0, 100.0)
		if _battery_percent <= 15.0:
			_battery_bar.modulate = Color(0.95, 0.3, 0.25, 1.0)
		elif _battery_percent <= 40.0:
			_battery_bar.modulate = Color(0.95, 0.74, 0.28, 1.0)
		else:
			_battery_bar.modulate = Color(0.45, 0.88, 0.52, 1.0)
	if _recharge_button != null:
		_recharge_button.disabled = _battery_percent >= 100.0


func _refresh_dial_ui() -> void:
	var has_battery: bool = _battery_percent > 0.0
	if _btn_off != null:
		_btn_off.button_pressed = (_current_station == CommsSystem.RadioStation.OFF)
	if _btn_civil_defense != null:
		_btn_civil_defense.button_pressed = (_current_station == CommsSystem.RadioStation.CIVIL_DEFENSE)
		_btn_civil_defense.disabled = not has_battery
	if _btn_music != null:
		_btn_music.button_pressed = (_current_station == CommsSystem.RadioStation.MUSIC)
		_btn_music.disabled = not has_battery

	if _dial_bar != null:
		match _current_station:
			CommsSystem.RadioStation.OFF:
				_dial_bar.value = DIAL_POS_OFF
			CommsSystem.RadioStation.CIVIL_DEFENSE:
				_dial_bar.value = DIAL_POS_CIVIL_DEFENSE
			CommsSystem.RadioStation.MUSIC:
				_dial_bar.value = DIAL_POS_MUSIC

	if _signal_status_label != null:
		if not has_battery:
			_signal_status_label.text = tr("UI_RADIO_NO_BATTERY")
			_signal_status_label.add_theme_color_override("font_color", Color(0.96, 0.4, 0.32, 1.0))
		elif _current_station == CommsSystem.RadioStation.OFF:
			_signal_status_label.text = tr("UI_RADIO_STATION_OFF")
			_signal_status_label.add_theme_color_override("font_color", Color(0.7, 0.72, 0.75, 1.0))
		elif _comms_system != null and _comms_system.is_radio_truncated_phase():
			_signal_status_label.text = tr("UI_RADIO_SIGNAL_STATIC")
			_signal_status_label.add_theme_color_override("font_color", Color(0.96, 0.65, 0.3, 1.0))
		elif _current_station == CommsSystem.RadioStation.CIVIL_DEFENSE:
			_signal_status_label.text = tr("UI_RADIO_STATION_CIVIL_DEFENSE")
			_signal_status_label.add_theme_color_override("font_color", Color(0.55, 0.88, 0.62, 1.0))
		else:
			_signal_status_label.text = tr("UI_RADIO_STATION_MUSIC")
			_signal_status_label.add_theme_color_override("font_color", Color(0.55, 0.82, 0.96, 1.0))


func _refresh_transcript() -> void:
	if _transcript_label == null:
		return

	if _battery_percent <= 0.0:
		_transcript_label.text = tr("UI_RADIO_NO_BATTERY")
		_transcript_label.modulate = Color(0.95, 0.55, 0.48, 1.0)
		return

	if _current_station == CommsSystem.RadioStation.OFF:
		_transcript_label.text = tr("UI_RADIO_STATION_OFF")
		_transcript_label.modulate = Color(0.68, 0.7, 0.74, 1.0)
		return

	var key_to_show: String = _transcript_key
	if key_to_show.is_empty():
		if _current_station == CommsSystem.RadioStation.MUSIC:
			key_to_show = "RADIO_MUSIC_SOFT"
		else:
			key_to_show = "RADIO_STATIC_ONLY"

	_transcript_label.text = tr(key_to_show)
	if _is_transcript_disturbing:
		_transcript_label.modulate = Color(1.0, 0.68, 0.52, 1.0)
	else:
		_transcript_label.modulate = Color(0.92, 0.94, 0.9, 1.0)


func _refresh_feedback() -> void:
	if _feedback_label == null:
		return
	_feedback_label.visible = not _feedback_key.is_empty()
	_feedback_label.text = tr(_feedback_key) if not _feedback_key.is_empty() else ""


func _connect_signals() -> void:
	if _close_button != null:
		_close_button.pressed.connect(_on_close_button_pressed)
	if _recharge_button != null:
		_recharge_button.pressed.connect(attempt_recharge)
	if _btn_off != null:
		_btn_off.pressed.connect(func() -> void: select_station(CommsSystem.RadioStation.OFF))
	if _btn_civil_defense != null:
		_btn_civil_defense.pressed.connect(func() -> void: select_station(CommsSystem.RadioStation.CIVIL_DEFENSE))
	if _btn_music != null:
		_btn_music.pressed.connect(func() -> void: select_station(CommsSystem.RadioStation.MUSIC))
	if _dim_backdrop != null:
		_dim_backdrop.gui_input.connect(_on_backdrop_gui_input)

	var ui_mgr: Node = _get_autoload("UIManager")
	if ui_mgr != null:
		if ui_mgr.has_signal("radio_tuner_requested") and not ui_mgr.is_connected("radio_tuner_requested", _on_radio_tuner_requested):
			ui_mgr.connect("radio_tuner_requested", _on_radio_tuner_requested)
		if ui_mgr.has_signal("all_menus_closed") and not ui_mgr.is_connected("all_menus_closed", _on_all_menus_closed):
			ui_mgr.connect("all_menus_closed", _on_all_menus_closed)
		if ui_mgr.has_signal("active_overlay_changed") and not ui_mgr.is_connected("active_overlay_changed", _on_active_overlay_changed):
			ui_mgr.connect("active_overlay_changed", _on_active_overlay_changed)

	var audio_mgr: Node = _get_autoload("AudioManager")
	if audio_mgr != null and audio_mgr.has_signal("radio_broadcast_started"):
		if not audio_mgr.is_connected("radio_broadcast_started", _on_radio_broadcast_started):
			audio_mgr.connect("radio_broadcast_started", _on_radio_broadcast_started)

	var loc_mgr: Node = _get_autoload("LocalizationManager")
	if loc_mgr != null and loc_mgr.has_signal("locale_changed"):
		if not loc_mgr.is_connected("locale_changed", _on_locale_changed):
			loc_mgr.connect("locale_changed", _on_locale_changed)


func _on_radio_state_changed(station: CommsSystem.RadioStation, battery_percent: float) -> void:
	_current_station = station
	_battery_percent = battery_percent
	if _is_open:
		_refresh_all()


func _on_radio_message_received(message_key: String, is_disturbing: bool) -> void:
	_transcript_key = message_key
	_is_transcript_disturbing = is_disturbing
	if _is_open:
		_refresh_transcript()


func _on_radio_broadcast_started(_broadcast_id: String, subtitle_key: String) -> void:
	if not subtitle_key.is_empty():
		_transcript_key = subtitle_key
		if _is_open:
			_refresh_transcript()


func _on_radio_tuner_requested() -> void:
	open_tuner()


func _on_close_button_pressed() -> void:
	_play_ui_sfx("ui_close")
	close_tuner(true)


func _on_backdrop_gui_input(event: InputEvent) -> void:
	if not _is_open:
		return
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_RIGHT:
			get_viewport().set_input_as_handled()
			close_tuner(true)


func _on_all_menus_closed() -> void:
	close_tuner(false)


func _on_active_overlay_changed(overlay_name: String) -> void:
	if _is_open and overlay_name != "radio_tuner":
		close_tuner(false)


func _on_locale_changed(_new_locale: String) -> void:
	_apply_static_texts()
	if _is_open:
		_refresh_all()


func _play_ui_sfx(sfx_id: String) -> void:
	var audio_mgr: Node = _get_autoload("AudioManager")
	if audio_mgr != null and audio_mgr.has_method("play_ui_sfx"):
		audio_mgr.call("play_ui_sfx", sfx_id)


func _get_autoload(autoload_name: String) -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/" + autoload_name)
