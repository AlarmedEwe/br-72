class_name CarExpeditionMenu
extends Control
## Diegetic Day 0 vehicle dashboard & expedition menu ("Diário de Bordo & Expedição").
##
## Displays current clock, available balance (BRL), trunk load meter (kg / 100 kg),
## the 5 São Paulo regional stores with dynamic open/closed status, per-store catalog
## with [+]/[-] cart controls, estimated total time/cost/weight preview, localized
## validation feedback, dark fade expedition transition, and optional windshield rain shader.

signal menu_opened()
signal menu_closed()
signal expedition_confirmed(store_id: String, total_minutes: int)

const RAIN_INTENSITY_CLEAR: float = 0.0
const RAIN_INTENSITY_WINDSTORM: float = 0.35
const RAIN_INTENSITY_TORRENTIAL: float = 0.85

const COLOR_OPEN: Color = Color(0.55, 0.86, 0.58, 1.0)
const COLOR_CLOSED: Color = Color(0.92, 0.42, 0.38, 1.0)
const COLOR_WARNING: Color = Color(0.95, 0.72, 0.34, 1.0)
const COLOR_ERROR: Color = Color(0.96, 0.44, 0.40, 1.0)
const COLOR_TEXT_MUTED: Color = Color(0.73, 0.75, 0.78, 1.0)
const COLOR_TEXT_PRIMARY: Color = Color(0.94, 0.93, 0.88, 1.0)
const COLOR_ACCENT_AMBER: Color = Color(0.91, 0.75, 0.42, 1.0)

@export var transition_fade_sec: float = 0.55
@export var transition_hold_sec: float = 0.55

@onready var _rain_overlay: ColorRect = %WindshieldRainOverlay
@onready var _title_label: Label = %TitleLabel
@onready var _clock_label: Label = %ClockLabel
@onready var _balance_label: Label = %BalanceLabel
@onready var _trunk_label: Label = %TrunkLabel
@onready var _trunk_progress_bar: ProgressBar = %TrunkProgressBar
@onready var _destinations_header_label: Label = %DestinationsHeaderLabel
@onready var _stores_list: VBoxContainer = %StoresList
@onready var _catalog_title_label: Label = %CatalogTitleLabel
@onready var _selected_store_status_label: Label = %SelectedStoreStatusLabel
@onready var _selected_store_desc_label: Label = %SelectedStoreDescLabel
@onready var _catalog_list: VBoxContainer = %CatalogList
@onready var _cart_summary_title_label: Label = %CartSummaryTitleLabel
@onready var _cart_summary_items_label: Label = %CartSummaryItemsLabel
@onready var _feedback_label: Label = %FeedbackLabel
@onready var _estimated_time_label: Label = %EstimatedTimeLabel
@onready var _estimated_cost_label: Label = %EstimatedCostLabel
@onready var _estimated_weight_label: Label = %EstimatedWeightLabel
@onready var _confirm_button: Button = %ConfirmButton
@onready var _exit_button: Button = %ExitButton
@onready var _transition_overlay: ColorRect = %TransitionOverlay
@onready var _transition_label: Label = %TransitionLabel

var _stores: Array[StoreData] = []
var _selected_store: StoreData = null
var _cart_counts: Dictionary = {} ## Key: catalog index (int), Value: quantity (int)
var _is_transitioning: bool = false
var _feedback_key: String = ""
var _feedback_is_error: bool = true
var _transition_tween: Tween = null


func _ready() -> void:
	layout_direction = Control.LAYOUT_DIRECTION_LOCALE
	if _transition_overlay != null:
		_transition_overlay.visible = false
		_transition_overlay.modulate.a = 0.0

	if _confirm_button != null and not _confirm_button.pressed.is_connected(_on_confirm_pressed):
		_confirm_button.pressed.connect(_on_confirm_pressed)
	if _exit_button != null and not _exit_button.pressed.is_connected(_on_exit_pressed):
		_exit_button.pressed.connect(_on_exit_pressed)

	_connect_autoload_signals()
	_sync_rain_shader_with_weather()
	_reload_stores()
	refresh_ui()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED:
		if is_node_ready():
			refresh_ui()


func _unhandled_input(event: InputEvent) -> void:
	if not visible or _is_transitioning:
		return
	if event.is_action_pressed("cancel_close") or event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close_menu()


## Opens the Car Expedition Menu, refreshes stores/economy/clock, and emits `menu_opened`.
func open_menu() -> void:
	if _is_transitioning:
		return
	_cart_counts.clear()
	_clear_feedback()
	_reload_stores()
	_sync_rain_shader_with_weather()
	visible = true
	refresh_ui()
	if AudioManager != null:
		AudioManager.play_ui_sfx("ui_open")
	menu_opened.emit()


## Closes the Car Expedition Menu and notifies `UIManager`.
func close_menu() -> void:
	if _is_transitioning:
		return
	var was_visible: bool = visible
	visible = false
	_cart_counts.clear()
	_clear_feedback()
	if was_visible:
		if AudioManager != null:
			AudioManager.play_ui_sfx("ui_close")
		if UIManager != null and UIManager.active_overlay == "car_expedition":
			UIManager.close_active_menu()
		menu_closed.emit()


## Sets the procedural windshield rain shader intensity (0.0 = dry, 1.0 = torrential rain).
func set_rain_intensity(intensity: float) -> void:
	if _rain_overlay == null:
		return
	var clamped: float = clampf(intensity, 0.0, 1.0)
	var mat := _rain_overlay.material as ShaderMaterial
	if mat != null:
		mat.set_shader_parameter("rain_intensity", clamped)
	_rain_overlay.visible = clamped > 0.001


## Re-renders all localized labels, store list, catalog rows, cart summary, and footer previews.
func refresh_ui() -> void:
	if not is_node_ready():
		return
	_update_static_texts()
	_update_header_metrics()
	_rebuild_stores_list()
	_rebuild_catalog_list()
	_update_cart_and_footer()
	_update_feedback_display()


func _connect_autoload_signals() -> void:
	if TimeManager != null:
		if not TimeManager.minute_passed.is_connected(_on_time_minute_passed):
			TimeManager.minute_passed.connect(_on_time_minute_passed)
		if not TimeManager.day_phase_changed.is_connected(_on_day_phase_changed):
			TimeManager.day_phase_changed.connect(_on_day_phase_changed)

	if ShoppingManager != null:
		if not ShoppingManager.balance_changed.is_connected(_on_economy_changed):
			ShoppingManager.balance_changed.connect(_on_economy_changed)
		if not ShoppingManager.cargo_updated.is_connected(_on_cargo_updated):
			ShoppingManager.cargo_updated.connect(_on_cargo_updated)
		if not ShoppingManager.purchase_rejected.is_connected(_on_purchase_rejected):
			ShoppingManager.purchase_rejected.connect(_on_purchase_rejected)

	if UIManager != null:
		if not UIManager.car_expedition_menu_requested.is_connected(_on_ui_open_requested):
			UIManager.car_expedition_menu_requested.connect(_on_ui_open_requested)
		if not UIManager.all_menus_closed.is_connected(_on_ui_all_menus_closed):
			UIManager.all_menus_closed.connect(_on_ui_all_menus_closed)

	if LocalizationManager != null:
		if not LocalizationManager.locale_changed.is_connected(_on_locale_changed):
			LocalizationManager.locale_changed.connect(_on_locale_changed)

	if EventManager != null:
		if not EventManager.weather_changed.is_connected(_on_weather_changed):
			EventManager.weather_changed.connect(_on_weather_changed)


func _reload_stores() -> void:
	_stores = _fetch_stores()
	if _stores.is_empty():
		_selected_store = null
		return
	if _selected_store == null or not _stores.has(_selected_store):
		_selected_store = _pick_default_store()


func _fetch_stores() -> Array[StoreData]:
	var result: Array[StoreData] = []
	if ShoppingManager == null:
		return result

	var raw_stores: Variant = null
	if ShoppingManager.has_method("get_stores"):
		raw_stores = ShoppingManager.call("get_stores")
	elif "stores" in ShoppingManager:
		raw_stores = ShoppingManager.stores

	if raw_stores is Array:
		for entry: Variant in raw_stores:
			if entry is StoreData:
				result.append(entry as StoreData)

	if result.is_empty() and ShoppingManager.has_method("load_stores"):
		ShoppingManager.load_stores()
		if ShoppingManager.has_method("get_stores"):
			raw_stores = ShoppingManager.call("get_stores")
		elif "stores" in ShoppingManager:
			raw_stores = ShoppingManager.stores
		if raw_stores is Array:
			for entry: Variant in raw_stores:
				if entry is StoreData:
					result.append(entry as StoreData)

	return result


func _pick_default_store() -> StoreData:
	for store: StoreData in _stores:
		if _is_store_open(store):
			return store
	return _stores[0] if not _stores.is_empty() else null


func _update_static_texts() -> void:
	_title_label.text = tr("UI_CAR_TITLE")
	_destinations_header_label.text = tr("UI_CAR_DESTINATIONS")
	_catalog_title_label.text = tr("UI_CAR_CATALOG_TITLE")
	_cart_summary_title_label.text = tr("UI_CAR_CART_TITLE")
	_confirm_button.text = tr("UI_CAR_CONFIRM_TRIP")
	_exit_button.text = tr("UI_CAR_EXIT")


func _update_header_metrics() -> void:
	var clock_str: String = TimeManager.get_formatted_clock() if TimeManager != null else ""
	_clock_label.text = clock_str

	var balance: float = _get_current_balance()
	var formatted_balance: String = _format_currency(balance)
	_balance_label.text = tr("UI_CAR_BALANCE").format({"value": formatted_balance})

	var current_trunk: float = _get_current_trunk_weight()
	var cart_weight: float = _calculate_cart_weight()
	var projected_weight: float = current_trunk + cart_weight
	var max_weight: float = CarCargo.MAX_WEIGHT_KG

	_trunk_label.text = tr("UI_CAR_TRUNK_CAPACITY").format({
		"weight": _format_number(projected_weight, 1),
		"max_weight": _format_number(max_weight, 0),
	})

	_trunk_progress_bar.max_value = max_weight
	_trunk_progress_bar.value = clampf(projected_weight, 0.0, max_weight)

	if projected_weight > max_weight + 0.001:
		_trunk_label.add_theme_color_override("font_color", COLOR_ERROR)
	elif projected_weight >= max_weight * 0.85:
		_trunk_label.add_theme_color_override("font_color", COLOR_WARNING)
	else:
		_trunk_label.add_theme_color_override("font_color", COLOR_TEXT_PRIMARY)


func _rebuild_stores_list() -> void:
	for child: Node in _stores_list.get_children():
		child.queue_free()

	for store: StoreData in _stores:
		var is_selected: bool = (store == _selected_store)
		var is_open: bool = _is_store_open(store)
		var card := _create_store_card(store, is_selected, is_open)
		_stores_list.add_child(card)


func _create_store_card(store: StoreData, is_selected: bool, is_open: bool) -> Control:
	var panel := PanelContainer.new()
	panel.layout_direction = Control.LAYOUT_DIRECTION_LOCALE
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", _build_card_stylebox(is_selected, is_open))

	var btn := Button.new()
	btn.layout_direction = Control.LAYOUT_DIRECTION_LOCALE
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.flat = true
	btn.focus_mode = Control.FOCUS_ALL
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.pressed.connect(_on_store_selected.bind(store))

	var margin := MarginContainer.new()
	margin.layout_direction = Control.LAYOUT_DIRECTION_LOCALE
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 10)

	var vbox := VBoxContainer.new()
	vbox.layout_direction = Control.LAYOUT_DIRECTION_LOCALE
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_theme_constant_override("separation", 4)

	var header_row := HBoxContainer.new()
	header_row.layout_direction = Control.LAYOUT_DIRECTION_LOCALE
	header_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header_row.add_theme_constant_override("separation", 8)

	var name_label := _create_wrapped_label(store.get_localized_name(), 15, COLOR_ACCENT_AMBER if is_selected else COLOR_TEXT_PRIMARY)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var status_key: String = "STORE_STATUS_OPEN" if is_open else "STORE_STATUS_CLOSED"
	var status_label := _create_wrapped_label(tr(status_key), 13, COLOR_OPEN if is_open else COLOR_CLOSED)
	status_label.size_flags_horizontal = Control.SIZE_SHRINK_END

	header_row.add_child(name_label)
	header_row.add_child(status_label)

	var meta_row := HBoxContainer.new()
	meta_row.layout_direction = Control.LAYOUT_DIRECTION_LOCALE
	meta_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	meta_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	meta_row.add_theme_constant_override("separation", 12)

	var open_str: String = _format_time_hm(store.open_hour, store.open_minute)
	var close_str: String = _format_time_hm(store.close_hour, store.close_minute)
	var hours_text: String = tr("UI_CAR_STORE_HOURS").format({"open": open_str, "close": close_str})
	var hours_label := _create_wrapped_label(hours_text, 12, COLOR_TEXT_MUTED)
	hours_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var travel_text: String = tr("UI_CAR_TRAVEL_TIME").format({"time": _format_duration(store.travel_time_minutes)})
	var travel_label := _create_wrapped_label(travel_text, 12, COLOR_TEXT_MUTED)
	travel_label.size_flags_horizontal = Control.SIZE_SHRINK_END

	meta_row.add_child(hours_label)
	meta_row.add_child(travel_label)

	vbox.add_child(header_row)
	vbox.add_child(meta_row)
	margin.add_child(vbox)

	# Stack clickable Button underneath/over the margin content cleanly inside PanelContainer.
	panel.add_child(btn)
	panel.add_child(margin)
	return panel


func _rebuild_catalog_list() -> void:
	for child: Node in _catalog_list.get_children():
		child.queue_free()

	if _selected_store == null:
		_selected_store_status_label.text = ""
		_selected_store_desc_label.text = ""
		_selected_store_desc_label.visible = false
		return

	var is_open: bool = _is_store_open(_selected_store)
	_selected_store_status_label.text = tr("STORE_STATUS_OPEN") if is_open else tr("STORE_STATUS_CLOSED")
	_selected_store_status_label.add_theme_color_override("font_color", COLOR_OPEN if is_open else COLOR_CLOSED)

	var desc_key: String = _get_store_desc_key(_selected_store)
	var localized_desc: String = tr(desc_key) if not desc_key.is_empty() else ""
	if not desc_key.is_empty() and localized_desc != desc_key:
		_selected_store_desc_label.text = localized_desc
		_selected_store_desc_label.visible = true
	else:
		_selected_store_desc_label.text = ""
		_selected_store_desc_label.visible = false

	for idx: int in range(_selected_store.catalog.size()):
		var store_item: StoreItem = _selected_store.catalog[idx]
		if store_item == null or store_item.item_data == null:
			continue
		var row := _create_catalog_row(idx, store_item, is_open)
		_catalog_list.add_child(row)


func _create_catalog_row(catalog_idx: int, store_item: StoreItem, store_is_open: bool) -> Control:
	var qty: int = int(_cart_counts.get(catalog_idx, 0))

	var panel := PanelContainer.new()
	panel.layout_direction = Control.LAYOUT_DIRECTION_LOCALE
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", _build_item_row_stylebox(qty > 0))

	var margin := MarginContainer.new()
	margin.layout_direction = Control.LAYOUT_DIRECTION_LOCALE
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_theme_constant_override("margin_left", 10)
	margin.add_theme_constant_override("margin_right", 10)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_bottom", 8)

	var row_hbox := HBoxContainer.new()
	row_hbox.layout_direction = Control.LAYOUT_DIRECTION_LOCALE
	row_hbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row_hbox.add_theme_constant_override("separation", 10)

	if store_item.item_data.icon != null:
		var icon_rect := TextureRect.new()
		icon_rect.texture = store_item.item_data.icon
		icon_rect.custom_minimum_size = Vector2(32, 32)
		icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		row_hbox.add_child(icon_rect)

	var info_vbox := VBoxContainer.new()
	info_vbox.layout_direction = Control.LAYOUT_DIRECTION_LOCALE
	info_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_vbox.add_theme_constant_override("separation", 2)

	var item_name_label := _create_wrapped_label(store_item.item_data.get_localized_name(), 14, COLOR_TEXT_PRIMARY)
	item_name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var meta_hbox := HBoxContainer.new()
	meta_hbox.layout_direction = Control.LAYOUT_DIRECTION_LOCALE
	meta_hbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	meta_hbox.add_theme_constant_override("separation", 12)

	var price_label := _create_wrapped_label(_format_currency(store_item.price_brl), 13, COLOR_ACCENT_AMBER)
	var weight_text: String = tr("UI_WEIGHT_ADD").format({"weight": _format_number(store_item.weight_kg, 1)})
	var weight_label := _create_wrapped_label(weight_text, 12, COLOR_TEXT_MUTED)
	var queue_text: String = tr("UI_QUEUE_TIME").format({"mins": store_item.search_and_queue_time_minutes})
	var queue_label := _create_wrapped_label(queue_text, 12, COLOR_TEXT_MUTED)

	meta_hbox.add_child(price_label)
	meta_hbox.add_child(weight_label)
	meta_hbox.add_child(queue_label)

	info_vbox.add_child(item_name_label)
	info_vbox.add_child(meta_hbox)

	var controls_hbox := HBoxContainer.new()
	controls_hbox.layout_direction = Control.LAYOUT_DIRECTION_LOCALE
	controls_hbox.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	controls_hbox.add_theme_constant_override("separation", 6)

	var minus_btn := Button.new()
	minus_btn.text = "-"
	minus_btn.tooltip_text = tr("UI_CAR_REMOVE_ITEM")
	minus_btn.custom_minimum_size = Vector2(36, 36)
	minus_btn.disabled = (qty <= 0) or _is_transitioning
	minus_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	minus_btn.pressed.connect(_on_remove_item_pressed.bind(catalog_idx))

	var qty_label := _create_wrapped_label(str(qty), 14, COLOR_ACCENT_AMBER if qty > 0 else COLOR_TEXT_MUTED)
	qty_label.custom_minimum_size = Vector2(28, 0)
	qty_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	var add_check: Dictionary = _validate_add_item(store_item)
	var plus_btn := Button.new()
	plus_btn.text = "+"
	plus_btn.tooltip_text = tr("UI_CAR_ADD_ITEM")
	plus_btn.custom_minimum_size = Vector2(36, 36)
	plus_btn.disabled = _is_transitioning or (not store_is_open)
	if not bool(add_check.get("ok", false)):
		plus_btn.modulate = Color(1.0, 0.72, 0.72, 0.85)
	plus_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	plus_btn.pressed.connect(_on_add_item_pressed.bind(catalog_idx))

	controls_hbox.add_child(minus_btn)
	controls_hbox.add_child(qty_label)
	controls_hbox.add_child(plus_btn)

	row_hbox.add_child(info_vbox)
	row_hbox.add_child(controls_hbox)
	margin.add_child(row_hbox)
	panel.add_child(margin)
	return panel


func _update_cart_and_footer() -> void:
	var cart_items: Array[StoreItem] = _build_cart_items_array()

	if cart_items.is_empty():
		_cart_summary_items_label.text = tr("UI_CAR_CART_EMPTY")
		_cart_summary_items_label.add_theme_color_override("font_color", COLOR_TEXT_MUTED)
	else:
		var lines: PackedStringArray = PackedStringArray()
		if _selected_store != null:
			for idx: int in range(_selected_store.catalog.size()):
				var count: int = int(_cart_counts.get(idx, 0))
				if count <= 0:
					continue
				var entry: StoreItem = _selected_store.catalog[idx]
				if entry == null or entry.item_data == null:
					continue
				var line: String = "%dx %s (%s)" % [
					count,
					entry.item_data.get_localized_name(),
					_format_currency(entry.price_brl * float(count)),
				]
				lines.append(line)
		_cart_summary_items_label.text = "  •  ".join(lines)
		_cart_summary_items_label.add_theme_color_override("font_color", COLOR_TEXT_PRIMARY)

	var est_minutes: int = _calculate_expedition_minutes(cart_items)
	var est_cost: float = _calculate_cart_cost(cart_items)
	var est_weight: float = _calculate_cart_weight(cart_items)

	_estimated_time_label.text = tr("UI_CAR_ESTIMATED_TIME").format({"time": _format_duration(est_minutes)})
	_estimated_cost_label.text = tr("UI_CAR_ESTIMATED_COST").format({"value": _format_currency(est_cost)})
	_estimated_weight_label.text = tr("UI_CAR_ESTIMATED_WEIGHT").format({"value": _format_weight_kg(est_weight)})

	var balance: float = _get_current_balance()
	_estimated_cost_label.add_theme_color_override(
		"font_color",
		COLOR_ERROR if est_cost > balance + 0.001 else COLOR_ACCENT_AMBER
	)

	var projected_weight: float = _get_current_trunk_weight() + est_weight
	_estimated_weight_label.add_theme_color_override(
		"font_color",
		COLOR_ERROR if projected_weight > CarCargo.MAX_WEIGHT_KG + 0.001 else COLOR_TEXT_PRIMARY
	)

	var confirm_check: Dictionary = _validate_confirm_local()
	var can_confirm: bool = bool(confirm_check.get("ok", false)) and not _is_transitioning
	_confirm_button.disabled = not can_confirm
	_exit_button.disabled = _is_transitioning


func _on_store_selected(store: StoreData) -> void:
	if _is_transitioning or store == null:
		return
	if _selected_store != store:
		_selected_store = store
		_cart_counts.clear()
	if not _is_store_open(store):
		var reason: String = "DIALOG_CAR_ROADS_BLOCKED" if (TimeManager != null and not TimeManager.is_d0) else "DIALOG_STORE_CLOSED"
		_set_feedback(reason, true)
	else:
		_clear_feedback()
	if AudioManager != null:
		AudioManager.play_ui_sfx("ui_click")
	refresh_ui()


func _on_add_item_pressed(catalog_idx: int) -> void:
	if _is_transitioning or _selected_store == null:
		return
	if catalog_idx < 0 or catalog_idx >= _selected_store.catalog.size():
		return
	var store_item: StoreItem = _selected_store.catalog[catalog_idx]
	if store_item == null:
		return

	var check: Dictionary = _validate_add_item(store_item)
	if not bool(check.get("ok", false)):
		_set_feedback(String(check.get("reason_key", "DIALOG_STORE_CLOSED")), true)
		if AudioManager != null:
			AudioManager.play_ui_sfx("ui_error")
		_update_feedback_display()
		return

	_cart_counts[catalog_idx] = int(_cart_counts.get(catalog_idx, 0)) + 1
	_clear_feedback()
	if AudioManager != null:
		AudioManager.play_ui_sfx("ui_click")
	refresh_ui()


func _on_remove_item_pressed(catalog_idx: int) -> void:
	if _is_transitioning:
		return
	var current_qty: int = int(_cart_counts.get(catalog_idx, 0))
	if current_qty <= 0:
		return
	if current_qty == 1:
		_cart_counts.erase(catalog_idx)
	else:
		_cart_counts[catalog_idx] = current_qty - 1
	_clear_feedback()
	if AudioManager != null:
		AudioManager.play_ui_sfx("ui_click")
	refresh_ui()


func _on_confirm_pressed() -> void:
	if _is_transitioning or _selected_store == null:
		return

	var cart_items: Array[StoreItem] = _build_cart_items_array()
	var local_check: Dictionary = _validate_confirm_local()
	if not bool(local_check.get("ok", false)):
		_set_feedback(String(local_check.get("reason_key", "DIALOG_CART_EMPTY")), true)
		if AudioManager != null:
			AudioManager.play_ui_sfx("ui_error")
		_update_feedback_display()
		return

	if ShoppingManager != null and ShoppingManager.has_method("can_confirm_expedition"):
		var manager_check: Dictionary = ShoppingManager.can_confirm_expedition(_selected_store, cart_items)
		if not bool(manager_check.get("ok", false)):
			_set_feedback(String(manager_check.get("reason_key", "DIALOG_STORE_CLOSED")), true)
			if AudioManager != null:
				AudioManager.play_ui_sfx("ui_error")
			_update_feedback_display()
			return

	_run_expedition_transition(_selected_store, cart_items)


func _run_expedition_transition(store: StoreData, cart_items: Array[StoreItem]) -> void:
	_is_transitioning = true
	_clear_feedback()
	_confirm_button.disabled = true
	_exit_button.disabled = true

	var est_minutes: int = _calculate_expedition_minutes(cart_items)
	var total_transition_sec: float = transition_fade_sec * 2.0 + transition_hold_sec

	if UIManager != null:
		UIManager.play_expedition_transition(total_transition_sec)
	if AudioManager != null:
		AudioManager.play_sfx("car_drive")

	_transition_overlay.visible = true
	_transition_overlay.modulate.a = 0.0
	_transition_label.text = tr("UI_CAR_TRANSITION_TRAVELING").format({"store": store.get_localized_name()})

	if _transition_tween != null and _transition_tween.is_valid():
		_transition_tween.kill()

	_transition_tween = create_tween()
	_transition_tween.tween_property(_transition_overlay, "modulate:a", 1.0, transition_fade_sec)
	_transition_tween.tween_callback(_execute_expedition_commit.bind(store, cart_items, est_minutes))
	_transition_tween.tween_interval(transition_hold_sec)
	_transition_tween.tween_property(_transition_overlay, "modulate:a", 0.0, transition_fade_sec)
	_transition_tween.tween_callback(_finish_expedition_transition)


func _execute_expedition_commit(store: StoreData, cart_items: Array[StoreItem], est_minutes: int) -> void:
	var succeeded: bool = false
	if ShoppingManager != null and ShoppingManager.has_method("confirm_expedition"):
		succeeded = ShoppingManager.confirm_expedition(store, cart_items)

	_transition_label.text = tr("UI_CAR_TRANSITION_RETURNING")
	if succeeded:
		_cart_counts.clear()
		expedition_confirmed.emit(store.store_id, est_minutes)


func _finish_expedition_transition() -> void:
	_transition_overlay.visible = false
	_is_transitioning = false
	close_menu()


func _on_exit_pressed() -> void:
	close_menu()


func _on_time_minute_passed(_total_minutes: int) -> void:
	if visible and not _is_transitioning:
		refresh_ui()


func _on_day_phase_changed(_is_d0: bool) -> void:
	if visible and not _is_transitioning:
		refresh_ui()


func _on_economy_changed(_new_balance: float) -> void:
	if visible and not _is_transitioning:
		refresh_ui()


func _on_cargo_updated(_cargo: CarCargo) -> void:
	if visible and not _is_transitioning:
		refresh_ui()


func _on_purchase_rejected(reason_key: String) -> void:
	if not reason_key.is_empty():
		_set_feedback(reason_key, true)
		_update_feedback_display()


func _on_ui_open_requested() -> void:
	open_menu()


func _on_ui_all_menus_closed() -> void:
	if visible and not _is_transitioning:
		visible = false
		_cart_counts.clear()
		_clear_feedback()
		menu_closed.emit()


func _on_locale_changed(_new_locale: String) -> void:
	if is_node_ready():
		refresh_ui()


func _on_weather_changed(_weather_state: String) -> void:
	_sync_rain_shader_with_weather()


func _sync_rain_shader_with_weather() -> void:
	if EventManager == null:
		set_rain_intensity(RAIN_INTENSITY_CLEAR)
		return
	match EventManager.current_weather:
		EventManager.WEATHER_TORRENTIAL_RAIN:
			set_rain_intensity(RAIN_INTENSITY_TORRENTIAL)
		EventManager.WEATHER_WINDSTORM:
			set_rain_intensity(RAIN_INTENSITY_WINDSTORM)
		_:
			set_rain_intensity(RAIN_INTENSITY_CLEAR)


func _validate_add_item(store_item: StoreItem) -> Dictionary:
	if TimeManager != null and not TimeManager.is_d0:
		return {"ok": false, "reason_key": "DIALOG_CAR_ROADS_BLOCKED"}
	if _selected_store == null or not _is_store_open(_selected_store):
		return {"ok": false, "reason_key": "DIALOG_STORE_CLOSED"}

	var current_cart: Array[StoreItem] = _build_cart_items_array()
	var projected_cost: float = _calculate_cart_cost(current_cart) + store_item.price_brl
	if projected_cost > _get_current_balance() + 0.001:
		return {"ok": false, "reason_key": "DIALOG_NOT_ENOUGH_MONEY"}

	var projected_weight: float = _get_current_trunk_weight() + _calculate_cart_weight(current_cart) + store_item.weight_kg
	if projected_weight > CarCargo.MAX_WEIGHT_KG + 0.001:
		return {"ok": false, "reason_key": "DIALOG_TRUNK_FULL"}

	var projected_cart: Array[StoreItem] = current_cart.duplicate()
	projected_cart.append(store_item)
	var projected_minutes: int = _calculate_expedition_minutes(projected_cart)
	if _would_exceed_lockdown(projected_minutes):
		return {"ok": false, "reason_key": "DIALOG_EXPEDITION_TOO_LATE"}

	return {"ok": true, "reason_key": ""}


func _validate_confirm_local() -> Dictionary:
	if TimeManager != null and not TimeManager.is_d0:
		return {"ok": false, "reason_key": "DIALOG_CAR_ROADS_BLOCKED"}
	if _selected_store == null or not _is_store_open(_selected_store):
		return {"ok": false, "reason_key": "DIALOG_STORE_CLOSED"}

	var cart_items: Array[StoreItem] = _build_cart_items_array()
	if cart_items.is_empty():
		return {"ok": false, "reason_key": "DIALOG_CART_EMPTY"}

	var total_cost: float = _calculate_cart_cost(cart_items)
	if total_cost > _get_current_balance() + 0.001:
		return {"ok": false, "reason_key": "DIALOG_NOT_ENOUGH_MONEY"}

	var total_weight: float = _get_current_trunk_weight() + _calculate_cart_weight(cart_items)
	if total_weight > CarCargo.MAX_WEIGHT_KG + 0.001:
		return {"ok": false, "reason_key": "DIALOG_TRUNK_FULL"}

	var total_minutes: int = _calculate_expedition_minutes(cart_items)
	if _would_exceed_lockdown(total_minutes):
		return {"ok": false, "reason_key": "DIALOG_EXPEDITION_TOO_LATE"}

	return {"ok": true, "reason_key": ""}


func _would_exceed_lockdown(expedition_minutes: int) -> bool:
	if TimeManager == null:
		return false
	var lockdown_minute: float = float(TimeManager.CRISIS_TRIGGER_HOUR) * 60.0
	return TimeManager.elapsed_virtual_minutes + float(expedition_minutes) > lockdown_minute


func _is_store_open(store: StoreData) -> bool:
	if store == null:
		return false
	if TimeManager != null and not TimeManager.is_d0:
		return false
	if TimeManager != null:
		return store.is_open_at(TimeManager.get_current_hour_of_day(), TimeManager.get_current_minute_of_hour())
	return true


func _build_cart_items_array() -> Array[StoreItem]:
	var items: Array[StoreItem] = []
	if _selected_store == null:
		return items
	for idx: int in range(_selected_store.catalog.size()):
		var qty: int = int(_cart_counts.get(idx, 0))
		if qty <= 0:
			continue
		var entry: StoreItem = _selected_store.catalog[idx]
		if entry == null:
			continue
		for _i: int in range(qty):
			items.append(entry)
	return items


func _calculate_expedition_minutes(cart_items: Array[StoreItem]) -> int:
	if _selected_store == null:
		return 0
	if ShoppingManager != null:
		return ShoppingManager.calculate_expedition_minutes(_selected_store, cart_items)
	var total: int = _selected_store.travel_time_minutes
	for entry: StoreItem in cart_items:
		if entry != null:
			total += entry.search_and_queue_time_minutes
	return total


func _calculate_cart_cost(cart_items: Array[StoreItem] = []) -> float:
	var list: Array[StoreItem] = cart_items if not cart_items.is_empty() else _build_cart_items_array()
	if ShoppingManager != null:
		return ShoppingManager.calculate_cart_cost(list)
	var total: float = 0.0
	for entry: StoreItem in list:
		if entry != null:
			total += entry.price_brl
	return total


func _calculate_cart_weight(cart_items: Array[StoreItem] = []) -> float:
	var list: Array[StoreItem] = cart_items if not cart_items.is_empty() else _build_cart_items_array()
	if ShoppingManager != null:
		return ShoppingManager.calculate_cart_weight(list)
	var total: float = 0.0
	for entry: StoreItem in list:
		if entry != null:
			total += entry.weight_kg
	return total


func _get_current_balance() -> float:
	if ShoppingManager != null:
		return ShoppingManager.balance_brl
	return 0.0


func _get_current_trunk_weight() -> float:
	if ShoppingManager != null and ShoppingManager.car_cargo != null:
		return ShoppingManager.car_cargo.current_weight_kg
	return 0.0


func _get_store_desc_key(store: StoreData) -> String:
	if store == null or store.store_name_key.is_empty():
		return ""
	if store.store_name_key.ends_with("_NAME"):
		return store.store_name_key.substr(0, store.store_name_key.length() - 5) + "_DESC"
	return ""


func _set_feedback(reason_key: String, is_error: bool) -> void:
	_feedback_key = reason_key
	_feedback_is_error = is_error


func _clear_feedback() -> void:
	_feedback_key = ""


func _update_feedback_display() -> void:
	if _feedback_key.is_empty():
		_feedback_label.text = ""
		_feedback_label.visible = false
		return
	_feedback_label.text = tr(_feedback_key)
	_feedback_label.add_theme_color_override("font_color", COLOR_ERROR if _feedback_is_error else COLOR_WARNING)
	_feedback_label.visible = true


func _format_currency(amount_brl: float) -> String:
	if LocalizationManager != null:
		return LocalizationManager.format_currency(amount_brl)
	return tr("UI_CURRENCY_BRL").format({"value": _format_number(amount_brl, 2)})


func _format_weight_kg(weight_kg: float) -> String:
	if LocalizationManager != null:
		return LocalizationManager.format_weight_kg(weight_kg)
	return tr("UI_UNIT_KG").format({"value": _format_number(weight_kg, 1)})


func _format_duration(total_minutes: int) -> String:
	if LocalizationManager != null:
		return LocalizationManager.format_duration_minutes(total_minutes)
	return tr("UI_DURATION_M").format({"mins": maxi(0, total_minutes)})


func _format_time_hm(hour: int, minute: int) -> String:
	return "%02d:%02d" % [hour, minute]


func _format_number(value: float, decimals: int) -> String:
	var spec: String = "%%.%df" % decimals
	var text: String = spec % value
	var locale: String = LocalizationManager.get_locale() if LocalizationManager != null else TranslationServer.get_locale()
	if locale.begins_with("pt") or locale.begins_with("es"):
		text = text.replace(".", ",")
	return text


func _create_wrapped_label(label_text: String, font_size: int, font_color: Color) -> Label:
	var label := Label.new()
	label.layout_direction = Control.LAYOUT_DIRECTION_LOCALE
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.text = label_text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", font_color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _build_card_stylebox(is_selected: bool, is_open: bool) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.corner_radius_top_left = 4
	style.corner_radius_top_right = 4
	style.corner_radius_bottom_left = 4
	style.corner_radius_bottom_right = 4
	style.border_width_left = 3 if is_selected else 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	if is_selected:
		style.bg_color = Color(0.18, 0.21, 0.25, 0.96)
		style.border_color = COLOR_ACCENT_AMBER
	elif is_open:
		style.bg_color = Color(0.12, 0.14, 0.17, 0.92)
		style.border_color = Color(0.29, 0.33, 0.38, 0.9)
	else:
		style.bg_color = Color(0.10, 0.11, 0.13, 0.78)
		style.border_color = Color(0.32, 0.20, 0.20, 0.8)
	return style


func _build_item_row_stylebox(has_qty: bool) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.corner_radius_top_left = 4
	style.corner_radius_top_right = 4
	style.corner_radius_bottom_left = 4
	style.corner_radius_bottom_right = 4
	style.border_width_left = 2 if has_qty else 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	if has_qty:
		style.bg_color = Color(0.16, 0.19, 0.22, 0.95)
		style.border_color = Color(0.75, 0.62, 0.34, 0.9)
	else:
		style.bg_color = Color(0.11, 0.13, 0.16, 0.9)
		style.border_color = Color(0.24, 0.27, 0.31, 0.85)
	return style
