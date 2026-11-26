class_name PauseMenu
extends Control
## Pause & Detailed Status overlay for *72 Horas* (`BR 72`).
##
## Toggled via `pause_status` (`Space`) through `GameManager.game_paused_changed`.
## Displays a detailed breakdown of the 5 survival vitals, active conditions, domestic
## utilities, a live language selector (`pt_BR`, `en`, `es`), and Resume / Restart / Main Menu actions.
## Fully i18n-compliant (`AUTOWRAP_WORD_SMART`, `LAYOUT_DIRECTION_LOCALE`, live re-translation).

signal resume_requested()
signal restart_requested()
signal main_menu_requested()

const COLOR_NORMAL_THIRST: Color = Color(0.24, 0.65, 0.88, 1.0)
const COLOR_NORMAL_HUNGER: Color = Color(0.84, 0.62, 0.24, 1.0)
const COLOR_NORMAL_TEMP: Color = Color(0.90, 0.48, 0.28, 1.0)
const COLOR_NORMAL_FATIGUE: Color = Color(0.46, 0.72, 0.42, 1.0)
const COLOR_NORMAL_STRESS: Color = Color(0.68, 0.42, 0.78, 1.0)
const COLOR_CRITICAL: Color = Color(0.88, 0.20, 0.20, 1.0)
const COLOR_OK: Color = Color(0.56, 0.82, 0.56, 1.0)
const COLOR_OFF: Color = Color(0.92, 0.36, 0.32, 1.0)

@onready var _title_label: Label = %TitleLabel
@onready var _clock_label: Label = %PauseClockLabel
@onready var _phase_label: Label = %PausePhaseLabel
@onready var _balance_label: Label = %PauseBalanceLabel

@onready var _thirst_name_label: Label = %PauseThirstNameLabel
@onready var _thirst_bar: ProgressBar = %PauseThirstBar
@onready var _thirst_value_label: Label = %PauseThirstValueLabel
@onready var _thirst_crit_label: Label = %PauseThirstCritLabel

@onready var _hunger_name_label: Label = %PauseHungerNameLabel
@onready var _hunger_bar: ProgressBar = %PauseHungerBar
@onready var _hunger_value_label: Label = %PauseHungerValueLabel
@onready var _hunger_crit_label: Label = %PauseHungerCritLabel

@onready var _temp_name_label: Label = %PauseTempNameLabel
@onready var _temp_bar: ProgressBar = %PauseTempBar
@onready var _temp_value_label: Label = %PauseTempValueLabel
@onready var _temp_crit_label: Label = %PauseTempCritLabel

@onready var _fatigue_name_label: Label = %PauseFatigueNameLabel
@onready var _fatigue_bar: ProgressBar = %PauseFatigueBar
@onready var _fatigue_value_label: Label = %PauseFatigueValueLabel
@onready var _fatigue_crit_label: Label = %PauseFatigueCritLabel

@onready var _stress_name_label: Label = %PauseStressNameLabel
@onready var _stress_bar: ProgressBar = %PauseStressBar
@onready var _stress_value_label: Label = %PauseStressValueLabel
@onready var _stress_crit_label: Label = %PauseStressCritLabel

@onready var _injured_badge: PanelContainer = %PauseInjuredBadge
@onready var _injured_label: Label = %PauseInjuredLabel
@onready var _wet_badge: PanelContainer = %PauseWetBadge
@onready var _wet_label: Label = %PauseWetLabel
@onready var _heavy_badge: PanelContainer = %PauseHeavyBadge
@onready var _heavy_label: Label = %PauseHeavyLabel

@onready var _power_label: Label = %PausePowerLabel
@onready var _water_label: Label = %PauseWaterLabel
@onready var _roof_tank_label: Label = %PauseRoofTankLabel
@onready var _fridge_label: Label = %PauseFridgeLabel
@onready var _gas_label: Label = %PauseGasLabel
@onready var _gas_leak_label: Label = %PauseGasLeakLabel
@onready var _flashlight_label: Label = %PauseFlashlightLabel
@onready var _radio_label: Label = %PauseRadioLabel
@onready var _phone_label: Label = %PausePhoneLabel

@onready var _language_title_label: Label = %LanguageTitleLabel
@onready var _lang_pt_button: Button = %LangPtButton
@onready var _lang_en_button: Button = %LangEnButton
@onready var _lang_es_button: Button = %LangEsButton

@onready var _resume_button: Button = %ResumeButton
@onready var _restart_button: Button = %RestartButton
@onready var _main_menu_button: Button = %MainMenuButton
@onready var _controls_hint_label: Label = %ControlsHintLabel

var _vitals_node: Node = null
var _water_system: Node = null
var _fridge_system: Node = null
var _stove_system: Node = null
var _lighting_system: Node = null
var _comms_system: Node = null

var _bar_fill_styles: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layout_direction = Control.LAYOUT_DIRECTION_LOCALE
	visible = false

	_configure_styles()
	_connect_buttons()
	_connect_autoloads()
	_auto_bind_scene_systems()

	var ui_mgr: Node = get_node_or_null("/root/UIManager")
	if ui_mgr != null and ui_mgr.has_method("register_pause_menu"):
		ui_mgr.call("register_pause_menu", self)

	var gm: Node = get_node_or_null("/root/GameManager")
	if gm != null and "is_paused" in gm:
		visible = bool(gm.is_paused)

	_refresh_all()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_refresh_all()


## Binds the `SurvivalVitals` node for detailed vital reporting.
func bind_vitals(vitals: Node) -> void:
	_vitals_node = vitals
	if is_node_ready():
		_refresh_vitals()


## Optionally binds domestic utility simulation systems for live status readouts.
func bind_systems(
	vitals: Node = null,
	water: Node = null,
	fridge: Node = null,
	stove: Node = null,
	lighting: Node = null,
	comms: Node = null
) -> void:
	if vitals != null:
		_vitals_node = vitals
	if water != null:
		_water_system = water
	if fridge != null:
		_fridge_system = fridge
	if stove != null:
		_stove_system = stove
	if lighting != null:
		_lighting_system = lighting
	if comms != null:
		_comms_system = comms
	if is_node_ready():
		_refresh_all()


## Opens the PauseMenu and refreshes all live status readouts.
func open() -> void:
	visible = true
	_refresh_all()
	if _resume_button != null and is_inside_tree():
		_resume_button.grab_focus()


## Closes the PauseMenu.
func close() -> void:
	visible = false


## Refreshes all localized labels, vitals, utilities, and active locale button states.
func refresh_status() -> void:
	if is_node_ready():
		_refresh_all()


func _configure_styles() -> void:
	_setup_bar_style(_thirst_bar, "thirst", COLOR_NORMAL_THIRST)
	_setup_bar_style(_hunger_bar, "hunger", COLOR_NORMAL_HUNGER)
	_setup_bar_style(_temp_bar, "temperature", COLOR_NORMAL_TEMP)
	_setup_bar_style(_fatigue_bar, "fatigue", COLOR_NORMAL_FATIGUE)
	_setup_bar_style(_stress_bar, "stress", COLOR_NORMAL_STRESS)


func _setup_bar_style(bar: ProgressBar, key: String, fill_color: Color) -> void:
	if bar == null:
		return
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.10, 0.11, 0.14, 0.92)
	bg.corner_radius_top_left = 3
	bg.corner_radius_top_right = 3
	bg.corner_radius_bottom_right = 3
	bg.corner_radius_bottom_left = 3

	var fill := StyleBoxFlat.new()
	fill.bg_color = fill_color
	fill.corner_radius_top_left = 3
	fill.corner_radius_top_right = 3
	fill.corner_radius_bottom_right = 3
	fill.corner_radius_bottom_left = 3

	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fill)
	_bar_fill_styles[key] = fill


func _connect_buttons() -> void:
	if _lang_pt_button != null:
		_lang_pt_button.pressed.connect(_on_language_selected.bind("pt_BR"))
	if _lang_en_button != null:
		_lang_en_button.pressed.connect(_on_language_selected.bind("en"))
	if _lang_es_button != null:
		_lang_es_button.pressed.connect(_on_language_selected.bind("es"))

	if _resume_button != null:
		_resume_button.pressed.connect(_on_resume_pressed)
	if _restart_button != null:
		_restart_button.pressed.connect(_on_restart_pressed)
	if _main_menu_button != null:
		_main_menu_button.pressed.connect(_on_main_menu_pressed)


func _connect_autoloads() -> void:
	var gm: Node = get_node_or_null("/root/GameManager")
	if gm != null and gm.has_signal("game_paused_changed"):
		if not gm.is_connected("game_paused_changed", _on_game_paused_changed):
			gm.connect("game_paused_changed", _on_game_paused_changed)

	var loc_mgr: Node = get_node_or_null("/root/LocalizationManager")
	if loc_mgr != null and loc_mgr.has_signal("locale_changed"):
		if not loc_mgr.is_connected("locale_changed", _on_locale_changed):
			loc_mgr.connect("locale_changed", _on_locale_changed)


func _auto_bind_scene_systems() -> void:
	var tree: SceneTree = get_tree()
	if tree == null:
		return
	if _vitals_node == null:
		_vitals_node = tree.get_first_node_in_group("survival_vitals")
	if _water_system == null:
		_water_system = tree.get_first_node_in_group("water_system")
	if _fridge_system == null:
		_fridge_system = tree.get_first_node_in_group("fridge_system")
	if _stove_system == null:
		_stove_system = tree.get_first_node_in_group("gas_stove_system")
	if _lighting_system == null:
		_lighting_system = tree.get_first_node_in_group("lighting_system")
	if _comms_system == null:
		_comms_system = tree.get_first_node_in_group("comms_system")


func _refresh_all() -> void:
	if _title_label != null:
		_title_label.text = tr("UI_PAUSE_TITLE")
	if _language_title_label != null:
		_language_title_label.text = tr("UI_MENU_LANGUAGE")
	if _lang_pt_button != null:
		_lang_pt_button.text = tr("UI_LANG_PT_BR")
	if _lang_en_button != null:
		_lang_en_button.text = tr("UI_LANG_EN")
	if _lang_es_button != null:
		_lang_es_button.text = tr("UI_LANG_ES")
	if _resume_button != null:
		_resume_button.text = tr("UI_PAUSE_RESUME")
	if _restart_button != null:
		_restart_button.text = tr("UI_PAUSE_RESTART")
	if _main_menu_button != null:
		_main_menu_button.text = tr("UI_PAUSE_MAIN_MENU")
	if _controls_hint_label != null:
		_controls_hint_label.text = tr("UI_PAUSE_CONTROLS_HINT")

	_refresh_header_status()
	_refresh_vitals()
	_refresh_utilities()
	_refresh_language_buttons()


func _refresh_header_status() -> void:
	var time_mgr: Node = get_node_or_null("/root/TimeManager")
	if time_mgr != null:
		if _clock_label != null and time_mgr.has_method("get_formatted_clock"):
			_clock_label.text = String(time_mgr.call("get_formatted_clock"))
		var is_d0: bool = bool(time_mgr.is_d0) if "is_d0" in time_mgr else true
		if _phase_label != null:
			if is_d0:
				_phase_label.text = tr("UI_PHASE_D0")
			else:
				var elapsed_h: int = floori(float(time_mgr.call("get_isolation_hours_elapsed"))) if time_mgr.has_method("get_isolation_hours_elapsed") else 0
				_phase_label.text = "%s (%s)" % [
					tr("UI_PHASE_72H"),
					tr("UI_ISOLATION_PROGRESS").format({"hours": clampi(elapsed_h, 0, 72)}),
				]

	var shop_mgr: Node = get_node_or_null("/root/ShoppingManager")
	var loc_mgr: Node = get_node_or_null("/root/LocalizationManager")
	var balance: float = float(shop_mgr.balance_brl) if (shop_mgr != null and "balance_brl" in shop_mgr) else 650.0
	if _balance_label != null:
		if loc_mgr != null and loc_mgr.has_method("format_currency"):
			_balance_label.text = String(loc_mgr.call("format_currency", balance))
		else:
			_balance_label.text = tr("UI_CURRENCY_BRL").format({"value": "%.2f" % balance})


func _refresh_vitals() -> void:
	var thirst: float = 100.0
	var hunger: float = 100.0
	var temp: float = 100.0
	var fatigue: float = 100.0
	var stress: float = 0.0
	var is_injured: bool = false
	var is_wet: bool = false
	var is_heavy: bool = false

	if _vitals_node != null and is_instance_valid(_vitals_node):
		if "thirst" in _vitals_node:
			thirst = float(_vitals_node.thirst)
		if "hunger" in _vitals_node:
			hunger = float(_vitals_node.hunger)
		if "temperature" in _vitals_node:
			temp = float(_vitals_node.temperature)
		if "fatigue" in _vitals_node:
			fatigue = float(_vitals_node.fatigue)
		if "stress" in _vitals_node:
			stress = float(_vitals_node.stress)
		if "is_injured" in _vitals_node:
			is_injured = bool(_vitals_node.is_injured)
		if "is_wet" in _vitals_node:
			is_wet = bool(_vitals_node.is_wet)
		if "is_carrying_heavy" in _vitals_node:
			is_heavy = bool(_vitals_node.is_carrying_heavy)

	_apply_vital_row(_thirst_name_label, _thirst_bar, _thirst_value_label, _thirst_crit_label, "thirst", "UI_VITAL_THIRST", thirst, COLOR_NORMAL_THIRST, thirst < 15.0)
	_apply_vital_row(_hunger_name_label, _hunger_bar, _hunger_value_label, _hunger_crit_label, "hunger", "UI_VITAL_HUNGER", hunger, COLOR_NORMAL_HUNGER, hunger < 20.0)
	_apply_vital_row(_temp_name_label, _temp_bar, _temp_value_label, _temp_crit_label, "temperature", "UI_VITAL_TEMPERATURE", temp, COLOR_NORMAL_TEMP, temp < 30.0)
	_apply_vital_row(_fatigue_name_label, _fatigue_bar, _fatigue_value_label, _fatigue_crit_label, "fatigue", "UI_VITAL_FATIGUE", fatigue, COLOR_NORMAL_FATIGUE, fatigue < 15.0)
	_apply_vital_row(_stress_name_label, _stress_bar, _stress_value_label, _stress_crit_label, "stress", "UI_VITAL_STRESS", stress, COLOR_NORMAL_STRESS, stress > 80.0)

	if _injured_label != null:
		_injured_label.text = tr("UI_STATUS_INJURED")
	if _injured_badge != null:
		_injured_badge.visible = is_injured

	if _wet_label != null:
		_wet_label.text = tr("UI_STATUS_WET")
	if _wet_badge != null:
		_wet_badge.visible = is_wet

	if _heavy_label != null:
		_heavy_label.text = tr("UI_STATUS_HEAVY_LOAD")
	if _heavy_badge != null:
		_heavy_badge.visible = is_heavy


func _apply_vital_row(
	name_label: Label,
	bar: ProgressBar,
	value_label: Label,
	crit_label: Label,
	style_key: String,
	title_key: String,
	value: float,
	normal_color: Color,
	is_critical: bool
) -> void:
	if name_label != null:
		name_label.text = tr(title_key)
		name_label.modulate = COLOR_CRITICAL if is_critical else Color.WHITE
	if bar != null:
		bar.value = clampf(value, 0.0, 100.0)
	if value_label != null:
		value_label.text = tr("UI_UNIT_PERCENT").format({"value": int(round(value))})
		value_label.modulate = COLOR_CRITICAL if is_critical else Color.WHITE
	if crit_label != null:
		crit_label.text = tr("UI_STATUS_CRITICAL")
		crit_label.visible = is_critical
	if _bar_fill_styles.has(style_key):
		var fill := _bar_fill_styles[style_key] as StyleBoxFlat
		if fill != null:
			fill.bg_color = COLOR_CRITICAL if is_critical else normal_color


func _refresh_utilities() -> void:
	var event_mgr: Node = get_node_or_null("/root/EventManager")
	var power_on: bool = bool(event_mgr.is_power_online) if (event_mgr != null and "is_power_online" in event_mgr) else true
	var water_on: bool = bool(event_mgr.is_water_grid_online) if (event_mgr != null and "is_water_grid_online" in event_mgr) else true

	if _power_label != null:
		_power_label.text = tr("UI_STATUS_POWER_ON") if power_on else tr("UI_STATUS_POWER_OFF")
		_power_label.modulate = COLOR_OK if power_on else COLOR_OFF
	if _water_label != null:
		_water_label.text = tr("UI_STATUS_WATER_ON") if water_on else tr("UI_STATUS_WATER_OFF")
		_water_label.modulate = COLOR_OK if water_on else COLOR_OFF

	if _roof_tank_label != null:
		if _water_system != null and is_instance_valid(_water_system) and "roof_tank_liters" in _water_system:
			_roof_tank_label.visible = true
			_roof_tank_label.text = tr("UI_STATUS_ROOF_TANK").format({
				"current": int(round(float(_water_system.roof_tank_liters))),
				"max": 500,
			})
		else:
			_roof_tank_label.visible = false

	if _fridge_label != null:
		if _fridge_system != null and is_instance_valid(_fridge_system) and "residual_cold" in _fridge_system:
			_fridge_label.visible = true
			_fridge_label.text = tr("UI_STATUS_FRIDGE_COLD").format({
				"value": int(round(float(_fridge_system.residual_cold))),
			})
		else:
			_fridge_label.visible = false

	if _gas_label != null:
		if _stove_system != null and is_instance_valid(_stove_system) and "cylinder_gas_percent" in _stove_system:
			_gas_label.visible = true
			_gas_label.text = tr("UI_STATUS_GAS_LEVEL").format({
				"value": int(round(float(_stove_system.cylinder_gas_percent))),
			})
		else:
			_gas_label.visible = false

	if _gas_leak_label != null:
		var leaking: bool = _stove_system != null and is_instance_valid(_stove_system) and "has_regulator_leak" in _stove_system and bool(_stove_system.has_regulator_leak)
		_gas_leak_label.visible = leaking
		_gas_leak_label.text = tr("UI_STATUS_GAS_LEAK")

	if _flashlight_label != null:
		if _lighting_system != null and is_instance_valid(_lighting_system) and "flashlight_battery_percent" in _lighting_system:
			_flashlight_label.visible = true
			_flashlight_label.text = tr("UI_STATUS_FLASHLIGHT").format({
				"value": int(round(float(_lighting_system.flashlight_battery_percent))),
			})
		else:
			_flashlight_label.visible = false

	if _radio_label != null:
		if _comms_system != null and is_instance_valid(_comms_system) and "radio_battery_percent" in _comms_system:
			_radio_label.visible = true
			_radio_label.text = tr("UI_STATUS_RADIO_BATTERY").format({
				"value": int(round(float(_comms_system.radio_battery_percent))),
			})
		else:
			_radio_label.visible = false

	if _phone_label != null:
		if _comms_system != null and is_instance_valid(_comms_system) and "phone_battery_percent" in _comms_system:
			_phone_label.visible = true
			var phone_txt: String = tr("UI_STATUS_PHONE_BATTERY").format({
				"value": int(round(float(_comms_system.phone_battery_percent))),
			})
			if "phone_has_signal" in _comms_system and not bool(_comms_system.phone_has_signal):
				phone_txt = "%s — %s" % [phone_txt, tr("UI_STATUS_PHONE_NO_SIGNAL")]
			_phone_label.text = phone_txt
		else:
			_phone_label.visible = false


func _refresh_language_buttons() -> void:
	var active_locale: String = TranslationServer.get_locale()
	var loc_mgr: Node = get_node_or_null("/root/LocalizationManager")
	if loc_mgr != null and loc_mgr.has_method("get_locale"):
		active_locale = String(loc_mgr.call("get_locale"))

	_set_lang_button_state(_lang_pt_button, active_locale.begins_with("pt"))
	_set_lang_button_state(_lang_en_button, active_locale.begins_with("en"))
	_set_lang_button_state(_lang_es_button, active_locale.begins_with("es"))


func _set_lang_button_state(btn: Button, is_selected: bool) -> void:
	if btn == null:
		return
	btn.button_pressed = is_selected
	btn.modulate = Color(1.0, 0.90, 0.62, 1.0) if is_selected else Color(0.82, 0.84, 0.88, 1.0)


func _on_game_paused_changed(is_paused: bool) -> void:
	if is_paused:
		open()
	else:
		close()


func _on_locale_changed(_new_locale: String) -> void:
	if is_node_ready():
		_refresh_all()


func _on_language_selected(locale_code: String) -> void:
	_play_ui_sfx("ui_click")
	var loc_mgr: Node = get_node_or_null("/root/LocalizationManager")
	if loc_mgr != null and loc_mgr.has_method("set_locale"):
		loc_mgr.call("set_locale", locale_code)
	else:
		TranslationServer.set_locale(locale_code)
	_refresh_all()


func _on_resume_pressed() -> void:
	_play_ui_sfx("ui_click")
	var gm: Node = get_node_or_null("/root/GameManager")
	if gm != null and gm.has_method("set_paused"):
		gm.set_paused(false)
	else:
		close()
	resume_requested.emit()


func _on_restart_pressed() -> void:
	_play_ui_sfx("ui_click")
	var ui_mgr: Node = get_node_or_null("/root/UIManager")
	if ui_mgr != null and ui_mgr.has_method("request_restart_game"):
		ui_mgr.call("request_restart_game")
	else:
		var gm: Node = get_node_or_null("/root/GameManager")
		if gm != null:
			if gm.has_method("set_paused"):
				gm.set_paused(false)
			if gm.has_method("start_new_game"):
				gm.start_new_game()
	close()
	restart_requested.emit()


func _on_main_menu_pressed() -> void:
	_play_ui_sfx("ui_click")
	var ui_mgr: Node = get_node_or_null("/root/UIManager")
	if ui_mgr != null and ui_mgr.has_method("request_return_to_main_menu"):
		ui_mgr.call("request_return_to_main_menu")
	else:
		var gm: Node = get_node_or_null("/root/GameManager")
		if gm != null and gm.has_method("set_paused"):
			gm.set_paused(false)
	close()
	main_menu_requested.emit()


func _play_ui_sfx(sfx_id: String) -> void:
	var audio_mgr: Node = get_node_or_null("/root/AudioManager")
	if audio_mgr != null and audio_mgr.has_method("play_ui_sfx"):
		audio_mgr.call("play_ui_sfx", sfx_id)
