class_name HUD
extends Control
## Main Hi-DPI in-game HUD for *72 Horas* (`BR 72`).
##
## Displays the unified D0/72h clock, BRL balance, 5 survival vital bars + conditional
## badges (Minor Injury, Wet, Heavy Load), the Hybrid Inventory bar (4 pockets + 1 hands slot),
## SMS/event notification banner, radio/audio subtitle bar, and diegetic dialog toast.
## Fully i18n-compliant (zero hardcoded visible strings, `AUTOWRAP_WORD_SMART`,
## `LAYOUT_DIRECTION_LOCALE`, live updates on `NOTIFICATION_TRANSLATION_CHANGED`).

signal pocket_slot_clicked(slot_index: int, item: Variant)
signal hands_slot_clicked(item: Variant)

const POCKET_SLOT_COUNT: int = 4
const DEFAULT_DIALOG_DURATION_SEC: float = 4.5
const NORMAL_NOTIFICATION_DURATION_SEC: float = 6.0
const CRITICAL_NOTIFICATION_DURATION_SEC: float = 8.5

const COLOR_NORMAL_THIRST: Color = Color(0.24, 0.65, 0.88, 1.0)
const COLOR_NORMAL_HUNGER: Color = Color(0.84, 0.62, 0.24, 1.0)
const COLOR_NORMAL_TEMP: Color = Color(0.90, 0.48, 0.28, 1.0)
const COLOR_NORMAL_FATIGUE: Color = Color(0.46, 0.72, 0.42, 1.0)
const COLOR_NORMAL_STRESS: Color = Color(0.68, 0.42, 0.78, 1.0)
const COLOR_CRITICAL: Color = Color(0.88, 0.20, 0.20, 1.0)
const COLOR_WARNING: Color = Color(0.92, 0.64, 0.18, 1.0)
const COLOR_STATUS_OK: Color = Color(0.56, 0.82, 0.56, 1.0)
const COLOR_STATUS_OFF: Color = Color(0.92, 0.36, 0.32, 1.0)

@onready var _clock_label: Label = %ClockLabel
@onready var _time_scale_label: Label = %TimeScaleLabel
@onready var _phase_label: Label = %PhaseLabel
@onready var _isolation_progress_label: Label = %IsolationProgressLabel
@onready var _power_status_label: Label = %PowerStatusLabel
@onready var _water_status_label: Label = %WaterStatusLabel

@onready var _balance_panel: PanelContainer = %BalancePanel
@onready var _balance_label: Label = %BalanceLabel

@onready var _thirst_name_label: Label = %ThirstNameLabel
@onready var _thirst_bar: ProgressBar = %ThirstBar
@onready var _thirst_value_label: Label = %ThirstValueLabel

@onready var _hunger_name_label: Label = %HungerNameLabel
@onready var _hunger_bar: ProgressBar = %HungerBar
@onready var _hunger_value_label: Label = %HungerValueLabel

@onready var _temp_name_label: Label = %TemperatureNameLabel
@onready var _temp_bar: ProgressBar = %TemperatureBar
@onready var _temp_value_label: Label = %TemperatureValueLabel

@onready var _fatigue_name_label: Label = %FatigueNameLabel
@onready var _fatigue_bar: ProgressBar = %FatigueBar
@onready var _fatigue_value_label: Label = %FatigueValueLabel

@onready var _stress_name_label: Label = %StressNameLabel
@onready var _stress_bar: ProgressBar = %StressBar
@onready var _stress_value_label: Label = %StressValueLabel

@onready var _injured_badge: PanelContainer = %InjuredBadge
@onready var _injured_label: Label = %InjuredLabel
@onready var _wet_badge: PanelContainer = %WetBadge
@onready var _wet_label: Label = %WetLabel
@onready var _heavy_load_badge: PanelContainer = %HeavyLoadBadge
@onready var _heavy_load_label: Label = %HeavyLoadLabel

@onready var _notification_panel: PanelContainer = %NotificationPanel
@onready var _notification_title_label: Label = %NotificationTitleLabel
@onready var _notification_body_label: Label = %NotificationBodyLabel
@onready var _notification_close_button: Button = %NotificationCloseButton

@onready var _dialog_panel: PanelContainer = %DialogPanel
@onready var _dialog_label: Label = %DialogLabel

@onready var _subtitle_panel: PanelContainer = %SubtitlePanel
@onready var _subtitle_label: Label = %SubtitleLabel

@onready var _pockets_title_label: Label = %PocketsTitleLabel
@onready var _pockets_count_label: Label = %PocketsCountLabel
@onready var _hands_title_label: Label = %HandsTitleLabel
@onready var _hands_slot_panel: PanelContainer = %HandsSlotPanel
@onready var _hands_icon_rect: TextureRect = %HandsIconRect
@onready var _hands_item_label: Label = %HandsItemLabel
@onready var _hands_detail_label: Label = %HandsDetailLabel

@onready var _subtitle_timer: Timer = %SubtitleTimer
@onready var _dialog_timer: Timer = %DialogTimer
@onready var _notification_timer: Timer = %NotificationTimer

var _pocket_slot_panels: Array[PanelContainer] = []
var _pocket_slot_icons: Array[TextureRect] = []
var _pocket_slot_labels: Array[Label] = []

var _vitals_node: Node = null
var _inventory_node: Node = null

var _thirst: float = 100.0
var _hunger: float = 100.0
var _temperature: float = 100.0
var _fatigue: float = 100.0
var _stress: float = 0.0
var _is_injured: bool = false
var _is_wet: bool = false
var _is_carrying_heavy: bool = false

var _pocket_items: Array = [null, null, null, null]
var _hands_item: Variant = null

var _current_subtitle_key: String = ""
var _current_dialog_text: String = ""
var _current_notification_title_key: String = ""
var _current_notification_body_key: String = ""
var _current_notification_urgency: String = "normal"
var _notification_queue: Array[Dictionary] = []

var _bar_fill_styles: Dictionary = {}


func _ready() -> void:
	layout_direction = Control.LAYOUT_DIRECTION_LOCALE
	_cache_pocket_slots()
	_configure_styles()
	_connect_internal_signals()
	_connect_autoload_signals()
	_auto_bind_scene_systems()

	var ui_mgr: Node = get_node_or_null("/root/UIManager")
	if ui_mgr != null and ui_mgr.has_method("register_hud"):
		ui_mgr.call("register_hud", self)

	_refresh_all()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_refresh_all()


## Binds a `SurvivalVitals` node so HUD bars and condition badges update automatically.
func bind_vitals(vitals: Node) -> void:
	if _vitals_node == vitals:
		return
	if _vitals_node != null and is_instance_valid(_vitals_node):
		if _vitals_node.has_signal("vitals_changed") and _vitals_node.is_connected("vitals_changed", _on_vitals_changed):
			_vitals_node.disconnect("vitals_changed", _on_vitals_changed)
		if _vitals_node.has_signal("injury_state_changed") and _vitals_node.is_connected("injury_state_changed", _on_injury_state_changed):
			_vitals_node.disconnect("injury_state_changed", _on_injury_state_changed)

	_vitals_node = vitals
	if _vitals_node == null:
		return

	if _vitals_node.has_signal("vitals_changed") and not _vitals_node.is_connected("vitals_changed", _on_vitals_changed):
		_vitals_node.connect("vitals_changed", _on_vitals_changed)
	if _vitals_node.has_signal("injury_state_changed") and not _vitals_node.is_connected("injury_state_changed", _on_injury_state_changed):
		_vitals_node.connect("injury_state_changed", _on_injury_state_changed)

	_sync_from_bound_vitals()


## Binds a player inventory node (supporting `inventory_changed`, `pockets_changed`, or `hands_changed`).
func bind_inventory(inventory_node: Node) -> void:
	if _inventory_node == inventory_node:
		return
	_inventory_node = inventory_node
	if _inventory_node == null:
		return

	if _inventory_node.has_signal("inventory_changed") and not _inventory_node.is_connected("inventory_changed", _on_bound_inventory_changed):
		_inventory_node.connect("inventory_changed", _on_bound_inventory_changed)
	if _inventory_node.has_signal("pockets_changed") and not _inventory_node.is_connected("pockets_changed", _on_bound_pockets_changed):
		_inventory_node.connect("pockets_changed", _on_bound_pockets_changed)
	if _inventory_node.has_signal("hands_changed") and not _inventory_node.is_connected("hands_changed", _on_bound_hands_changed):
		_inventory_node.connect("hands_changed", _on_bound_hands_changed)

	_sync_from_bound_inventory()


## Updates all 5 vital progress bars directly.
func update_vitals(thirst: float, hunger: float, temperature: float, fatigue: float, stress: float) -> void:
	_thirst = clampf(thirst, 0.0, 100.0)
	_hunger = clampf(hunger, 0.0, 100.0)
	_temperature = clampf(temperature, 0.0, 100.0)
	_fatigue = clampf(fatigue, 0.0, 100.0)
	_stress = clampf(stress, 0.0, 100.0)

	if _vitals_node != null and is_instance_valid(_vitals_node):
		if "is_wet" in _vitals_node:
			_is_wet = bool(_vitals_node.is_wet)
		if "is_carrying_heavy" in _vitals_node:
			_is_carrying_heavy = bool(_vitals_node.is_carrying_heavy)

	if is_node_ready():
		_refresh_vitals_ui()


## Sets visibility of the Minor Injury (`UI_STATUS_INJURED`) indicator badge.
func set_injured(injured: bool) -> void:
	_is_injured = injured
	if is_node_ready():
		_refresh_condition_badges()


## Sets visibility of the Wet (`UI_STATUS_WET`) indicator badge.
func set_wet(wet: bool) -> void:
	_is_wet = wet
	if is_node_ready():
		_refresh_condition_badges()


## Sets visibility of the Heavy Load (`UI_STATUS_HEAVY_LOAD`) indicator badge.
func set_carrying_heavy(carrying: bool) -> void:
	_is_carrying_heavy = carrying
	if is_node_ready():
		_refresh_condition_badges()


## Updates the entire hybrid inventory bar (up to 4 pocket items + 1 hands item).
func update_inventory(pocket_items: Array, hands_item: Variant = null) -> void:
	_pocket_items = [null, null, null, null]
	var limit: int = mini(POCKET_SLOT_COUNT, pocket_items.size())
	for i: int in range(limit):
		_pocket_items[i] = pocket_items[i]
	_hands_item = hands_item
	if is_node_ready():
		_refresh_inventory_ui()


## Updates a single pocket slot (0..3).
func update_pocket_slot(index: int, item: Variant) -> void:
	if index < 0 or index >= POCKET_SLOT_COUNT:
		return
	_pocket_items[index] = item
	if is_node_ready():
		_refresh_inventory_ui()


## Updates the bulky two-handed item slot.
func update_hands_slot(item: Variant) -> void:
	_hands_item = item
	if is_node_ready():
		_refresh_inventory_ui()


## Shows a localized subtitle in the bottom subtitle bar.
func show_subtitle_key(subtitle_key: String, duration_sec: float = 4.0) -> void:
	if subtitle_key.is_empty():
		return
	_current_subtitle_key = subtitle_key
	_refresh_subtitle_ui()
	if _subtitle_timer != null:
		_subtitle_timer.start(maxf(0.5, duration_sec))


## Hides the subtitle bar immediately.
func clear_subtitle() -> void:
	_current_subtitle_key = ""
	if _subtitle_timer != null:
		_subtitle_timer.stop()
	if _subtitle_panel != null:
		_subtitle_panel.visible = false


## Shows a diegetic dialog toast message.
func show_dialog_message(localized_text: String, duration_sec: float = DEFAULT_DIALOG_DURATION_SEC) -> void:
	if localized_text.is_empty():
		return
	_current_dialog_text = localized_text
	if _dialog_label != null:
		_dialog_label.text = _current_dialog_text
	if _dialog_panel != null:
		_dialog_panel.visible = true
	if _dialog_timer != null:
		_dialog_timer.start(maxf(1.0, duration_sec))


## Hides the diegetic dialog toast.
func clear_dialog_message() -> void:
	_current_dialog_text = ""
	if _dialog_timer != null:
		_dialog_timer.stop()
	if _dialog_panel != null:
		_dialog_panel.visible = false


## Enqueues and displays an SMS / Event notification banner.
func show_notification_keys(title_key: String, body_key: String, urgency: String = "normal") -> void:
	var entry: Dictionary = {
		"title_key": title_key,
		"body_key": body_key,
		"urgency": urgency,
	}
	if _notification_panel != null and _notification_panel.visible and urgency != "critical":
		_notification_queue.append(entry)
		return
	_display_notification(entry)


## Dismisses the active notification banner (or advances to the next queued one).
func dismiss_current_notification() -> void:
	if _notification_timer != null:
		_notification_timer.stop()
	if not _notification_queue.is_empty():
		var next_entry: Dictionary = _notification_queue.pop_front()
		_display_notification(next_entry)
		return
	_current_notification_title_key = ""
	_current_notification_body_key = ""
	if _notification_panel != null:
		_notification_panel.visible = false


func _cache_pocket_slots() -> void:
	_pocket_slot_panels = [
		%PocketSlot0 as PanelContainer,
		%PocketSlot1 as PanelContainer,
		%PocketSlot2 as PanelContainer,
		%PocketSlot3 as PanelContainer,
	]
	_pocket_slot_icons = [
		%PocketIcon0 as TextureRect,
		%PocketIcon1 as TextureRect,
		%PocketIcon2 as TextureRect,
		%PocketIcon3 as TextureRect,
	]
	_pocket_slot_labels = [
		%PocketLabel0 as Label,
		%PocketLabel1 as Label,
		%PocketLabel2 as Label,
		%PocketLabel3 as Label,
	]


func _configure_styles() -> void:
	_setup_vital_bar_style(_thirst_bar, "thirst", COLOR_NORMAL_THIRST)
	_setup_vital_bar_style(_hunger_bar, "hunger", COLOR_NORMAL_HUNGER)
	_setup_vital_bar_style(_temp_bar, "temperature", COLOR_NORMAL_TEMP)
	_setup_vital_bar_style(_fatigue_bar, "fatigue", COLOR_NORMAL_FATIGUE)
	_setup_vital_bar_style(_stress_bar, "stress", COLOR_NORMAL_STRESS)


func _setup_vital_bar_style(bar: ProgressBar, key: String, fill_color: Color) -> void:
	if bar == null:
		return
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.10, 0.11, 0.13, 0.90)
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


func _connect_internal_signals() -> void:
	if _subtitle_timer != null:
		_subtitle_timer.timeout.connect(clear_subtitle)
	if _dialog_timer != null:
		_dialog_timer.timeout.connect(clear_dialog_message)
	if _notification_timer != null:
		_notification_timer.timeout.connect(dismiss_current_notification)
	if _notification_close_button != null:
		_notification_close_button.pressed.connect(dismiss_current_notification)

	for idx: int in range(_pocket_slot_panels.size()):
		var panel: PanelContainer = _pocket_slot_panels[idx]
		if panel != null:
			panel.gui_input.connect(_on_pocket_slot_gui_input.bind(idx))
	if _hands_slot_panel != null:
		_hands_slot_panel.gui_input.connect(_on_hands_slot_gui_input)


func _connect_autoload_signals() -> void:
	var loc_mgr: Node = get_node_or_null("/root/LocalizationManager")
	if loc_mgr != null and loc_mgr.has_signal("locale_changed"):
		if not loc_mgr.is_connected("locale_changed", _on_locale_changed):
			loc_mgr.connect("locale_changed", _on_locale_changed)

	var time_mgr: Node = get_node_or_null("/root/TimeManager")
	if time_mgr != null:
		if time_mgr.has_signal("minute_passed") and not time_mgr.is_connected("minute_passed", _on_minute_passed):
			time_mgr.connect("minute_passed", _on_minute_passed)
		if time_mgr.has_signal("hour_passed") and not time_mgr.is_connected("hour_passed", _on_hour_passed):
			time_mgr.connect("hour_passed", _on_hour_passed)
		if time_mgr.has_signal("day_phase_changed") and not time_mgr.is_connected("day_phase_changed", _on_day_phase_changed):
			time_mgr.connect("day_phase_changed", _on_day_phase_changed)
		if time_mgr.has_signal("time_scale_changed") and not time_mgr.is_connected("time_scale_changed", _on_time_scale_changed):
			time_mgr.connect("time_scale_changed", _on_time_scale_changed)

	var shop_mgr: Node = get_node_or_null("/root/ShoppingManager")
	if shop_mgr != null and shop_mgr.has_signal("balance_changed"):
		if not shop_mgr.is_connected("balance_changed", _on_balance_changed):
			shop_mgr.connect("balance_changed", _on_balance_changed)

	var event_mgr: Node = get_node_or_null("/root/EventManager")
	if event_mgr != null:
		if event_mgr.has_signal("power_grid_changed") and not event_mgr.is_connected("power_grid_changed", _on_infrastructure_changed):
			event_mgr.connect("power_grid_changed", _on_infrastructure_changed)
		if event_mgr.has_signal("water_grid_changed") and not event_mgr.is_connected("water_grid_changed", _on_infrastructure_changed):
			event_mgr.connect("water_grid_changed", _on_infrastructure_changed)

	var ui_mgr: Node = get_node_or_null("/root/UIManager")
	if ui_mgr != null:
		if ui_mgr.has_signal("subtitle_requested") and not ui_mgr.is_connected("subtitle_requested", show_subtitle_key):
			ui_mgr.connect("subtitle_requested", show_subtitle_key)
		if ui_mgr.has_signal("subtitle_cleared") and not ui_mgr.is_connected("subtitle_cleared", clear_subtitle):
			ui_mgr.connect("subtitle_cleared", clear_subtitle)
		if ui_mgr.has_signal("dialog_requested") and not ui_mgr.is_connected("dialog_requested", _on_dialog_requested):
			ui_mgr.connect("dialog_requested", _on_dialog_requested)
		if ui_mgr.has_signal("dialog_dismissed") and not ui_mgr.is_connected("dialog_dismissed", clear_dialog_message):
			ui_mgr.connect("dialog_dismissed", clear_dialog_message)
		if ui_mgr.has_signal("notification_requested") and not ui_mgr.is_connected("notification_requested", show_notification_keys):
			ui_mgr.connect("notification_requested", show_notification_keys)
		if ui_mgr.has_signal("notification_dismissed") and not ui_mgr.is_connected("notification_dismissed", dismiss_current_notification):
			ui_mgr.connect("notification_dismissed", dismiss_current_notification)

	var game_mgr: Node = get_node_or_null("/root/GameManager")
	if game_mgr != null and game_mgr.has_signal("session_reset"):
		if not game_mgr.is_connected("session_reset", _on_session_reset):
			game_mgr.connect("session_reset", _on_session_reset)


func _auto_bind_scene_systems() -> void:
	var tree: SceneTree = get_tree()
	if tree == null:
		return
	var vitals_candidate: Node = tree.get_first_node_in_group("survival_vitals")
	if vitals_candidate != null:
		bind_vitals(vitals_candidate)
	var inv_candidate: Node = tree.get_first_node_in_group("player_inventory")
	if inv_candidate != null:
		bind_inventory(inv_candidate)


func _sync_from_bound_vitals() -> void:
	if _vitals_node == null or not is_instance_valid(_vitals_node):
		return
	var t: float = float(_vitals_node.thirst) if "thirst" in _vitals_node else 100.0
	var h: float = float(_vitals_node.hunger) if "hunger" in _vitals_node else 100.0
	var temp: float = float(_vitals_node.temperature) if "temperature" in _vitals_node else 100.0
	var f: float = float(_vitals_node.fatigue) if "fatigue" in _vitals_node else 100.0
	var s: float = float(_vitals_node.stress) if "stress" in _vitals_node else 0.0
	_is_injured = bool(_vitals_node.is_injured) if "is_injured" in _vitals_node else false
	_is_wet = bool(_vitals_node.is_wet) if "is_wet" in _vitals_node else false
	_is_carrying_heavy = bool(_vitals_node.is_carrying_heavy) if "is_carrying_heavy" in _vitals_node else false
	update_vitals(t, h, temp, f, s)


func _sync_from_bound_inventory() -> void:
	if _inventory_node == null or not is_instance_valid(_inventory_node):
		return
	var pockets: Array = []
	if "pocket_items" in _inventory_node:
		pockets = _inventory_node.pocket_items
	elif "pockets" in _inventory_node:
		pockets = _inventory_node.pockets
	var hands: Variant = null
	if "hands_item" in _inventory_node:
		hands = _inventory_node.hands_item
	elif "held_item" in _inventory_node:
		hands = _inventory_node.held_item
	update_inventory(pockets, hands)


func _refresh_all() -> void:
	_refresh_clock_ui()
	_refresh_balance_ui()
	_refresh_infrastructure_ui()
	_refresh_vitals_ui()
	_refresh_condition_badges()
	_refresh_inventory_ui()
	_refresh_subtitle_ui()
	_refresh_notification_ui()
	if _notification_close_button != null:
		_notification_close_button.text = tr("UI_BTN_CLOSE")


func _refresh_clock_ui() -> void:
	var time_mgr: Node = get_node_or_null("/root/TimeManager")
	if time_mgr == null:
		return

	if _clock_label != null and time_mgr.has_method("get_formatted_clock"):
		_clock_label.text = String(time_mgr.call("get_formatted_clock"))

	var is_d0: bool = bool(time_mgr.is_d0) if "is_d0" in time_mgr else true
	if _phase_label != null:
		_phase_label.text = tr("UI_PHASE_D0") if is_d0 else tr("UI_PHASE_72H")

	if _isolation_progress_label != null:
		_isolation_progress_label.visible = not is_d0
		if not is_d0 and time_mgr.has_method("get_isolation_hours_elapsed"):
			var elapsed_h: int = floori(float(time_mgr.call("get_isolation_hours_elapsed")))
			_isolation_progress_label.text = tr("UI_ISOLATION_PROGRESS").format({"hours": clampi(elapsed_h, 0, 72)})

	var scale_val: float = float(time_mgr.time_scale) if "time_scale" in time_mgr else 1.0
	if _time_scale_label != null:
		_time_scale_label.visible = scale_val > 1.01
		if _time_scale_label.visible:
			_time_scale_label.text = tr("UI_TIME_SCALE").format({"scale": int(round(scale_val))})


func _refresh_balance_ui() -> void:
	var shop_mgr: Node = get_node_or_null("/root/ShoppingManager")
	var loc_mgr: Node = get_node_or_null("/root/LocalizationManager")
	var time_mgr: Node = get_node_or_null("/root/TimeManager")

	var balance: float = float(shop_mgr.balance_brl) if (shop_mgr != null and "balance_brl" in shop_mgr) else 650.0
	if _balance_label != null:
		if loc_mgr != null and loc_mgr.has_method("format_currency"):
			_balance_label.text = String(loc_mgr.call("format_currency", balance))
		else:
			_balance_label.text = tr("UI_CURRENCY_BRL").format({"value": "%.2f" % balance})

	if _balance_panel != null and time_mgr != null and "is_d0" in time_mgr:
		_balance_panel.modulate = Color(1.0, 1.0, 1.0, 1.0) if bool(time_mgr.is_d0) else Color(0.70, 0.70, 0.70, 0.75)


func _refresh_infrastructure_ui() -> void:
	var event_mgr: Node = get_node_or_null("/root/EventManager")
	var power_on: bool = bool(event_mgr.is_power_online) if (event_mgr != null and "is_power_online" in event_mgr) else true
	var water_on: bool = bool(event_mgr.is_water_grid_online) if (event_mgr != null and "is_water_grid_online" in event_mgr) else true

	if _power_status_label != null:
		_power_status_label.text = tr("UI_STATUS_POWER_ON") if power_on else tr("UI_STATUS_POWER_OFF")
		_power_status_label.modulate = COLOR_STATUS_OK if power_on else COLOR_STATUS_OFF

	if _water_status_label != null:
		_water_status_label.text = tr("UI_STATUS_WATER_ON") if water_on else tr("UI_STATUS_WATER_OFF")
		_water_status_label.modulate = COLOR_STATUS_OK if water_on else COLOR_STATUS_OFF


func _refresh_vitals_ui() -> void:
	_update_single_vital(_thirst_name_label, _thirst_bar, _thirst_value_label, "thirst", "UI_VITAL_THIRST", _thirst, COLOR_NORMAL_THIRST, _thirst < 15.0)
	_update_single_vital(_hunger_name_label, _hunger_bar, _hunger_value_label, "hunger", "UI_VITAL_HUNGER", _hunger, COLOR_NORMAL_HUNGER, _hunger < 20.0)
	_update_single_vital(_temp_name_label, _temp_bar, _temp_value_label, "temperature", "UI_VITAL_TEMPERATURE", _temperature, COLOR_NORMAL_TEMP, _temperature < 30.0)
	_update_single_vital(_fatigue_name_label, _fatigue_bar, _fatigue_value_label, "fatigue", "UI_VITAL_FATIGUE", _fatigue, COLOR_NORMAL_FATIGUE, _fatigue < 15.0)
	_update_single_vital(_stress_name_label, _stress_bar, _stress_value_label, "stress", "UI_VITAL_STRESS", _stress, COLOR_NORMAL_STRESS, _stress > 80.0)
	_refresh_condition_badges()


func _update_single_vital(
	name_label: Label,
	bar: ProgressBar,
	value_label: Label,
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
		bar.value = value
	if value_label != null:
		value_label.text = tr("UI_UNIT_PERCENT").format({"value": int(round(value))})
		value_label.modulate = COLOR_CRITICAL if is_critical else Color.WHITE
	if _bar_fill_styles.has(style_key):
		var fill := _bar_fill_styles[style_key] as StyleBoxFlat
		if fill != null:
			fill.bg_color = COLOR_CRITICAL if is_critical else normal_color


func _refresh_condition_badges() -> void:
	if _injured_label != null:
		_injured_label.text = tr("UI_STATUS_INJURED")
	if _injured_badge != null:
		_injured_badge.visible = _is_injured

	if _wet_label != null:
		_wet_label.text = tr("UI_STATUS_WET")
	if _wet_badge != null:
		_wet_badge.visible = _is_wet

	if _heavy_load_label != null:
		_heavy_load_label.text = tr("UI_STATUS_HEAVY_LOAD")
	if _heavy_load_badge != null:
		_heavy_load_badge.visible = _is_carrying_heavy


func _refresh_inventory_ui() -> void:
	if _pockets_title_label != null:
		_pockets_title_label.text = tr("UI_INVENTORY_POCKETS")
	if _hands_title_label != null:
		_hands_title_label.text = tr("UI_INVENTORY_HANDS")

	var occupied: int = 0
	for i: int in range(POCKET_SLOT_COUNT):
		var item: Variant = _pocket_items[i] if i < _pocket_items.size() else null
		if item != null:
			occupied += 1
		_apply_slot_visual(
			_pocket_slot_icons[i] if i < _pocket_slot_icons.size() else null,
			_pocket_slot_labels[i] if i < _pocket_slot_labels.size() else null,
			item,
			"UI_INVENTORY_EMPTY"
		)

	if _pockets_count_label != null:
		_pockets_count_label.text = tr("UI_INVENTORY_SLOT_COUNT").format({
			"current": occupied,
			"max": POCKET_SLOT_COUNT,
		})

	_apply_slot_visual(_hands_icon_rect, _hands_item_label, _hands_item, "UI_INVENTORY_HANDS_EMPTY")
	if _hands_detail_label != null:
		if _hands_item is ContainerData:
			var container := _hands_item as ContainerData
			_hands_detail_label.visible = true
			_hands_detail_label.text = tr("UI_LITERS_RATIO").format({
				"current": _format_decimal_short(container.current_liters),
				"max": _format_decimal_short(container.capacity_liters),
			})
		else:
			_hands_detail_label.visible = false
			_hands_detail_label.text = ""


func _apply_slot_visual(icon_rect: TextureRect, label: Label, item: Variant, empty_key: String) -> void:
	if item == null:
		if icon_rect != null:
			icon_rect.texture = null
			icon_rect.visible = false
		if label != null:
			label.text = tr(empty_key)
			label.modulate = Color(0.65, 0.67, 0.72, 0.85)
		return

	var item_name: String = ""
	var item_icon: Texture2D = null
	if item is ItemData:
		var data := item as ItemData
		item_name = data.get_localized_name()
		item_icon = data.icon
	elif item is ContainerData:
		var container := item as ContainerData
		item_name = container.get_localized_name()
	elif item is Dictionary:
		var dict_item := item as Dictionary
		if dict_item.has("name_key"):
			item_name = tr(String(dict_item["name_key"]))
		elif dict_item.has("label_key"):
			item_name = tr(String(dict_item["label_key"]))
		if dict_item.has("icon") and dict_item["icon"] is Texture2D:
			item_icon = dict_item["icon"] as Texture2D
	elif item is String:
		item_name = tr(String(item))

	if icon_rect != null:
		icon_rect.texture = item_icon
		icon_rect.visible = item_icon != null
	if label != null:
		label.text = item_name if not item_name.is_empty() else tr(empty_key)
		label.modulate = Color.WHITE


func _refresh_subtitle_ui() -> void:
	if _subtitle_panel == null or _subtitle_label == null:
		return
	if _current_subtitle_key.is_empty():
		_subtitle_panel.visible = false
		return
	_subtitle_label.text = tr(_current_subtitle_key)
	_subtitle_panel.visible = true


func _display_notification(entry: Dictionary) -> void:
	_current_notification_title_key = String(entry.get("title_key", ""))
	_current_notification_body_key = String(entry.get("body_key", ""))
	_current_notification_urgency = String(entry.get("urgency", "normal"))
	_refresh_notification_ui()

	if _notification_panel != null:
		_notification_panel.visible = true
	if _notification_timer != null:
		var duration: float = CRITICAL_NOTIFICATION_DURATION_SEC if _current_notification_urgency == "critical" else NORMAL_NOTIFICATION_DURATION_SEC
		_notification_timer.start(duration)


func _refresh_notification_ui() -> void:
	if _notification_panel == null:
		return
	if _current_notification_title_key.is_empty() and _current_notification_body_key.is_empty():
		return

	if _notification_title_label != null:
		_notification_title_label.text = tr(_current_notification_title_key) if not _current_notification_title_key.is_empty() else ""
		_notification_title_label.visible = not _current_notification_title_key.is_empty()
		match _current_notification_urgency:
			"critical":
				_notification_title_label.modulate = COLOR_CRITICAL
			"warning":
				_notification_title_label.modulate = COLOR_WARNING
			_:
				_notification_title_label.modulate = Color(0.95, 0.92, 0.80, 1.0)

	if _notification_body_label != null:
		_notification_body_label.text = tr(_current_notification_body_key) if not _current_notification_body_key.is_empty() else ""
		_notification_body_label.visible = not _current_notification_body_key.is_empty()


func _format_decimal_short(value: float) -> String:
	var txt: String = "%.1f" % value
	var loc_mgr: Node = get_node_or_null("/root/LocalizationManager")
	if loc_mgr != null and loc_mgr.has_method("get_locale"):
		var loc: String = String(loc_mgr.call("get_locale"))
		if loc.begins_with("pt") or loc.begins_with("es"):
			txt = txt.replace(".", ",")
	return txt


func _on_locale_changed(_new_locale: String) -> void:
	_refresh_all()


func _on_minute_passed(_total_minutes: int) -> void:
	_refresh_clock_ui()


func _on_hour_passed(_total_hours: int, _display_time: String) -> void:
	_refresh_clock_ui()


func _on_day_phase_changed(_is_d0: bool) -> void:
	_refresh_clock_ui()
	_refresh_balance_ui()


func _on_time_scale_changed(_new_scale: float) -> void:
	_refresh_clock_ui()


func _on_balance_changed(_new_balance_brl: float) -> void:
	_refresh_balance_ui()


func _on_infrastructure_changed(_is_online: bool) -> void:
	_refresh_infrastructure_ui()


func _on_vitals_changed(thirst: float, hunger: float, temperature: float, fatigue: float, stress: float) -> void:
	update_vitals(thirst, hunger, temperature, fatigue, stress)


func _on_injury_state_changed(is_injured: bool) -> void:
	set_injured(is_injured)


func _on_bound_inventory_changed(pockets: Array, hands: Variant) -> void:
	update_inventory(pockets, hands)


func _on_bound_pockets_changed(pockets: Array) -> void:
	update_inventory(pockets, _hands_item)


func _on_bound_hands_changed(hands: Variant) -> void:
	update_hands_slot(hands)


func _on_dialog_requested(localized_text: String) -> void:
	show_dialog_message(localized_text)


func _on_session_reset() -> void:
	_notification_queue.clear()
	dismiss_current_notification()
	clear_subtitle()
	clear_dialog_message()
	_refresh_all()


func _on_pocket_slot_gui_input(event: InputEvent, slot_index: int) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			var item: Variant = _pocket_items[slot_index] if slot_index < _pocket_items.size() else null
			pocket_slot_clicked.emit(slot_index, item)


func _on_hands_slot_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			hands_slot_clicked.emit(_hands_item)
