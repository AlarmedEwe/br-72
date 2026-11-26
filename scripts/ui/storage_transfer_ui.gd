class_name StorageTransferUI
extends Control
## Diegetic storage transfer overlay connecting EXCLUSIVELY:
##   Player Hybrid Inventory (4 Pocket Slots + 1 Active Hands Slot)
##     <--->
##   ONE open container at a time (`car_trunk` OR `fridge` OR `pantry`).
##
## CRITICAL ARCHITECTURAL RULE (GDD 3.3 / 6.2):
## Direct transfer between containers (e.g., `car_trunk` <-> `fridge`/`pantry`)
## is strictly forbidden. Every item must be physically taken into the player's
## pockets or hands slot before being carried to another container.

signal item_taken_from_container(container_id: String, item: ItemData, to_hands: bool)
signal item_stored_in_container(container_id: String, item: ItemData, from_hands: bool)
signal transfer_rejected(reason_key: String)
signal storage_closed(container_id: String)

const MAX_POCKET_SLOTS: int = 4
const MAX_HANDS_SLOTS: int = 1
const ALLOWED_CONTAINER_IDS: Array[String] = ["car_trunk", "fridge", "pantry"]
const DEFAULT_FALLBACK_ITEM_WEIGHT_KG: float = 2.0

@onready var _dim_backdrop: ColorRect = $DimBackdrop
@onready var _title_label: Label = $CenterContainer/MainPanel/MarginContainer/RootVBox/HeaderRow/TitleLabel
@onready var _close_button: Button = $CenterContainer/MainPanel/MarginContainer/RootVBox/HeaderRow/CloseButton

@onready var _fridge_info_panel: PanelContainer = $CenterContainer/MainPanel/MarginContainer/RootVBox/FridgeColdPanel
@onready var _fridge_cold_label: Label = $CenterContainer/MainPanel/MarginContainer/RootVBox/FridgeColdPanel/MarginContainer/HBoxContainer/FridgeColdLabel
@onready var _fridge_cold_bar: ProgressBar = $CenterContainer/MainPanel/MarginContainer/RootVBox/FridgeColdPanel/MarginContainer/HBoxContainer/FridgeColdBar
@onready var _fridge_critical_label: Label = $CenterContainer/MainPanel/MarginContainer/RootVBox/FridgeColdPanel/MarginContainer/HBoxContainer/FridgeCriticalLabel

@onready var _trunk_info_panel: PanelContainer = $CenterContainer/MainPanel/MarginContainer/RootVBox/TrunkInfoPanel
@onready var _trunk_capacity_label: Label = $CenterContainer/MainPanel/MarginContainer/RootVBox/TrunkInfoPanel/MarginContainer/TrunkCapacityLabel

@onready var _hands_header_label: Label = $CenterContainer/MainPanel/MarginContainer/RootVBox/ColumnsHBox/PlayerColumn/PlayerMargin/PlayerVBox/HandsHeaderRow/HandsHeaderLabel
@onready var _hands_count_label: Label = $CenterContainer/MainPanel/MarginContainer/RootVBox/ColumnsHBox/PlayerColumn/PlayerMargin/PlayerVBox/HandsHeaderRow/HandsCountLabel
@onready var _hands_slot_container: VBoxContainer = $CenterContainer/MainPanel/MarginContainer/RootVBox/ColumnsHBox/PlayerColumn/PlayerMargin/PlayerVBox/HandsSlotContainer

@onready var _pockets_header_label: Label = $CenterContainer/MainPanel/MarginContainer/RootVBox/ColumnsHBox/PlayerColumn/PlayerMargin/PlayerVBox/PocketsHeaderRow/PocketsHeaderLabel
@onready var _pockets_count_label: Label = $CenterContainer/MainPanel/MarginContainer/RootVBox/ColumnsHBox/PlayerColumn/PlayerMargin/PlayerVBox/PocketsHeaderRow/PocketsCountLabel
@onready var _pockets_list: VBoxContainer = $CenterContainer/MainPanel/MarginContainer/RootVBox/ColumnsHBox/PlayerColumn/PlayerMargin/PlayerVBox/PocketsScroll/PocketsList

@onready var _container_header_label: Label = $CenterContainer/MainPanel/MarginContainer/RootVBox/ColumnsHBox/ContainerColumn/ContainerMargin/ContainerVBox/ContainerHeaderLabel
@onready var _container_list: VBoxContainer = $CenterContainer/MainPanel/MarginContainer/RootVBox/ColumnsHBox/ContainerColumn/ContainerMargin/ContainerVBox/ContainerScroll/ContainerList

@onready var _feedback_label: Label = $CenterContainer/MainPanel/MarginContainer/RootVBox/FeedbackLabel

var _is_open: bool = false
var _active_container_id: String = ""
var _container_title_key: String = ""
var _container_items: Array[ItemData] = []
var _metadata: Dictionary = {}

## Standalone fallback state when no external player inventory node is bound.
var _local_pockets: Array[ItemData] = []
var _local_hands_item: ItemData = null

## Optional bound game systems (set via `bind_systems()`).
var _player_inventory: Node = null
var _fridge_system: FridgeSystem = null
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
		close_storage(true)


## Binds external gameplay systems so transfers synchronize directly with runtime state.
func bind_systems(player_inventory: Node, fridge_system: FridgeSystem = null) -> void:
	_player_inventory = player_inventory
	if _fridge_system != null and _fridge_system.residual_cold_changed.is_connected(_on_fridge_cold_changed):
		_fridge_system.residual_cold_changed.disconnect(_on_fridge_cold_changed)
	_fridge_system = fridge_system
	if _fridge_system != null and not _fridge_system.residual_cold_changed.is_connected(_on_fridge_cold_changed):
		_fridge_system.residual_cold_changed.connect(_on_fridge_cold_changed)
	if _is_open:
		_refresh_all()


## Sets standalone player inventory state (useful for isolated tests or preview scenes).
func set_player_inventory_state(pockets: Array, hands_item: ItemData = null) -> void:
	_local_pockets.clear()
	for entry: Variant in pockets:
		if entry is ItemData and _local_pockets.size() < MAX_POCKET_SLOTS:
			_local_pockets.append(entry as ItemData)
	_local_hands_item = hands_item
	if _is_open:
		_refresh_all()


## Opens the storage transfer interface for a SINGLE allowed container (`car_trunk`, `fridge`, or `pantry`).
func open_storage(container_id: String, container_title_key: String, container_items: Array, metadata: Dictionary = {}) -> bool:
	if not ALLOWED_CONTAINER_IDS.has(container_id):
		push_warning("StorageTransferUI: Rejected unsupported container_id '%s'." % container_id)
		return false

	_active_container_id = container_id
	_container_title_key = container_title_key if not container_title_key.is_empty() else _default_title_key_for(container_id)
	_metadata = metadata.duplicate()
	_feedback_key = ""

	_container_items.clear()
	for item_variant: Variant in container_items:
		if item_variant is ItemData:
			_container_items.append(item_variant as ItemData)

	_is_open = true
	visible = true
	_refresh_all()
	_play_ui_sfx("ui_open")
	return true


## Closes the storage transfer overlay and optionally notifies `UIManager`.
func close_storage(notify_ui_manager: bool = true) -> void:
	if not _is_open and not visible:
		return

	var closed_id: String = _active_container_id
	_is_open = false
	visible = false
	_active_container_id = ""
	_feedback_key = ""
	storage_closed.emit(closed_id)

	if notify_ui_manager:
		var ui_mgr: Node = _get_autoload("UIManager")
		if ui_mgr != null and String(ui_mgr.get("active_overlay")) == "storage_transfer":
			ui_mgr.call("close_active_menu")


## Returns the single currently open container ID (`""` when closed).
func get_active_container_id() -> String:
	return _active_container_id


## Returns a copy of items currently displayed in the open container.
func get_open_container_items() -> Array[ItemData]:
	return _container_items.duplicate()


## Transfers one item from the SINGLE open container into the player's hybrid inventory.
## Heavy items (`is_heavy == true`) go strictly into the Hands slot; regular items go into Pockets (4 max).
func take_item_from_container(item: ItemData) -> bool:
	if not _is_open or item == null:
		return false
	var idx: int = _container_items.find(item)
	if idx == -1:
		return false

	var to_hands: bool = item.is_heavy
	if to_hands:
		if _get_player_hands_item() != null:
			_set_feedback("DIALOG_HANDS_OCCUPIED")
			transfer_rejected.emit("DIALOG_HANDS_OCCUPIED")
			return false
	else:
		if _get_player_pockets().size() >= MAX_POCKET_SLOTS:
			_set_feedback("DIALOG_POCKETS_FULL")
			transfer_rejected.emit("DIALOG_POCKETS_FULL")
			return false

	if not _remove_item_from_active_container_backend(item):
		return false

	if not _add_item_to_player(item, to_hands):
		return false

	_container_items.remove_at(idx)
	_feedback_key = ""
	_play_ui_sfx("ui_click")
	item_taken_from_container.emit(_active_container_id, item, to_hands)
	_refresh_all()
	return true


## Transfers one item from the player's hybrid inventory (Hands or Pockets) into the SINGLE open container.
func store_item_in_container(item: ItemData, from_hands: bool) -> bool:
	if not _is_open or item == null:
		return false

	if from_hands:
		if _get_player_hands_item() != item:
			return false
	else:
		if not _get_player_pockets().has(item):
			return false

	if _active_container_id == "car_trunk":
		var shop_mgr: Node = _get_autoload("ShoppingManager")
		if shop_mgr != null:
			var cargo: CarCargo = shop_mgr.get("car_cargo") as CarCargo
			var weight_kg: float = _estimate_item_weight(item)
			if cargo != null and not cargo.can_add(weight_kg):
				_set_feedback("DIALOG_TRUNK_FULL")
				transfer_rejected.emit("DIALOG_TRUNK_FULL")
				return false

	if not _remove_item_from_player(item, from_hands):
		return false

	if not _add_item_to_active_container_backend(item):
		_add_item_to_player(item, from_hands)
		return false

	_container_items.append(item)
	_feedback_key = ""
	_play_ui_sfx("ui_click")
	item_stored_in_container.emit(_active_container_id, item, from_hands)
	_refresh_all()
	return true


func _refresh_all() -> void:
	_apply_static_texts()
	_refresh_header_and_context()
	_refresh_player_hands()
	_refresh_player_pockets()
	_refresh_container_items()
	_refresh_feedback()


func _apply_static_texts() -> void:
	if _close_button != null:
		_close_button.text = tr("UI_STORAGE_CLOSE")
		_close_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if _hands_header_label != null:
		_hands_header_label.text = tr("UI_INVENTORY_HANDS")
		_hands_header_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if _pockets_header_label != null:
		_pockets_header_label.text = tr("UI_INVENTORY_POCKETS")
		_pockets_header_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if _fridge_critical_label != null:
		_fridge_critical_label.text = tr("UI_STATUS_CRITICAL")
		_fridge_critical_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func _refresh_header_and_context() -> void:
	var container_name: String = tr(_container_title_key) if not _container_title_key.is_empty() else ""
	if _title_label != null:
		_title_label.text = tr("UI_STORAGE_TITLE").format({"container": container_name})
	if _container_header_label != null:
		_container_header_label.text = container_name

	var is_fridge: bool = (_active_container_id == "fridge")
	if _fridge_info_panel != null:
		_fridge_info_panel.visible = is_fridge
	if is_fridge:
		var cold_percent: float = _resolve_fridge_cold_percent()
		if _fridge_cold_label != null:
			_fridge_cold_label.text = tr("UI_STATUS_FRIDGE_COLD").format({"value": int(round(cold_percent))})
		if _fridge_cold_bar != null:
			_fridge_cold_bar.value = clampf(cold_percent, 0.0, 100.0)
			if cold_percent < FridgeSystem.SPOILAGE_THRESHOLD:
				_fridge_cold_bar.modulate = Color(0.95, 0.32, 0.25, 1.0)
			elif cold_percent < 50.0:
				_fridge_cold_bar.modulate = Color(0.95, 0.72, 0.25, 1.0)
			else:
				_fridge_cold_bar.modulate = Color(0.45, 0.82, 0.96, 1.0)
		if _fridge_critical_label != null:
			_fridge_critical_label.visible = cold_percent < FridgeSystem.SPOILAGE_THRESHOLD

	var is_trunk: bool = (_active_container_id == "car_trunk")
	if _trunk_info_panel != null:
		_trunk_info_panel.visible = is_trunk
	if is_trunk and _trunk_capacity_label != null:
		var current_kg: float = _resolve_trunk_weight_kg()
		var max_kg: float = float(_metadata.get("max_weight_kg", CarCargo.MAX_WEIGHT_KG))
		_trunk_capacity_label.text = tr("UI_CAR_TRUNK_CAPACITY").format({
			"weight": _format_decimal_for_locale(current_kg),
			"max_weight": _format_decimal_for_locale(max_kg),
		})


func _refresh_player_hands() -> void:
	if _hands_slot_container == null:
		return
	_clear_children(_hands_slot_container)

	var hands_item: ItemData = _get_player_hands_item()
	var occupied: int = 1 if hands_item != null else 0
	if _hands_count_label != null:
		_hands_count_label.text = tr("UI_INVENTORY_SLOT_COUNT").format({"current": occupied, "max": MAX_HANDS_SLOTS})

	if hands_item == null:
		_hands_slot_container.add_child(_create_empty_label("UI_INVENTORY_HANDS_EMPTY"))
		return

	_hands_slot_container.add_child(_create_item_row(hands_item, "UI_STORAGE_STORE", func() -> void:
		store_item_in_container(hands_item, true)
	))


func _refresh_player_pockets() -> void:
	if _pockets_list == null:
		return
	_clear_children(_pockets_list)

	var pockets: Array[ItemData] = _get_player_pockets()
	if _pockets_count_label != null:
		_pockets_count_label.text = tr("UI_INVENTORY_SLOT_COUNT").format({"current": pockets.size(), "max": MAX_POCKET_SLOTS})

	for slot_idx: int in range(MAX_POCKET_SLOTS):
		if slot_idx < pockets.size() and pockets[slot_idx] != null:
			var item: ItemData = pockets[slot_idx]
			_pockets_list.add_child(_create_item_row(item, "UI_STORAGE_STORE", func() -> void:
				store_item_in_container(item, false)
			))
		else:
			_pockets_list.add_child(_create_empty_label("UI_INVENTORY_EMPTY"))


func _refresh_container_items() -> void:
	if _container_list == null:
		return
	_clear_children(_container_list)

	if _container_items.is_empty():
		_container_list.add_child(_create_empty_label("UI_STORAGE_EMPTY"))
		return

	for item: ItemData in _container_items:
		if item == null:
			continue
		var target_item: ItemData = item
		_container_list.add_child(_create_item_row(target_item, "UI_STORAGE_TAKE", func() -> void:
			take_item_from_container(target_item)
		))


func _refresh_feedback() -> void:
	if _feedback_label == null:
		return
	_feedback_label.visible = not _feedback_key.is_empty()
	_feedback_label.text = tr(_feedback_key) if not _feedback_key.is_empty() else ""


func _create_item_row(item: ItemData, action_key: String, on_pressed: Callable) -> PanelContainer:
	var row_panel := PanelContainer.new()
	row_panel.layout_direction = Control.LAYOUT_DIRECTION_LOCALE
	row_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var margin := MarginContainer.new()
	margin.layout_direction = Control.LAYOUT_DIRECTION_LOCALE
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_bottom", 8)
	row_panel.add_child(margin)

	var hbox := HBoxContainer.new()
	hbox.layout_direction = Control.LAYOUT_DIRECTION_LOCALE
	hbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hbox.add_theme_constant_override("separation", 12)
	margin.add_child(hbox)

	var info_vbox := VBoxContainer.new()
	info_vbox.layout_direction = Control.LAYOUT_DIRECTION_LOCALE
	info_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_vbox.add_theme_constant_override("separation", 2)
	hbox.add_child(info_vbox)

	var name_label := Label.new()
	name_label.layout_direction = Control.LAYOUT_DIRECTION_LOCALE
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.text = item.get_localized_name()
	info_vbox.add_child(name_label)

	if item.is_heavy:
		var heavy_label := Label.new()
		heavy_label.layout_direction = Control.LAYOUT_DIRECTION_LOCALE
		heavy_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		heavy_label.add_theme_color_override("font_color", Color(0.95, 0.72, 0.35, 1.0))
		heavy_label.add_theme_font_size_override("font_size", 13)
		heavy_label.text = tr("UI_STATUS_HEAVY_LOAD")
		info_vbox.add_child(heavy_label)

	var action_btn := Button.new()
	action_btn.layout_direction = Control.LAYOUT_DIRECTION_LOCALE
	action_btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	action_btn.custom_minimum_size = Vector2(124.0, 38.0)
	action_btn.text = tr(action_key)
	action_btn.pressed.connect(on_pressed)
	hbox.add_child(action_btn)

	return row_panel


func _create_empty_label(translation_key: String) -> Label:
	var lbl := Label.new()
	lbl.layout_direction = Control.LAYOUT_DIRECTION_LOCALE
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.add_theme_color_override("font_color", Color(0.65, 0.67, 0.7, 0.85))
	lbl.text = tr(translation_key)
	return lbl


func _get_player_pockets() -> Array[ItemData]:
	var result: Array[ItemData] = []
	if _player_inventory != null:
		var raw_pockets: Variant = null
		if _player_inventory.has_method("get_pockets"):
			raw_pockets = _player_inventory.call("get_pockets")
		elif _player_inventory.get("pockets") != null:
			raw_pockets = _player_inventory.get("pockets")
		if raw_pockets is Array:
			for entry: Variant in raw_pockets:
				if entry is ItemData:
					result.append(entry as ItemData)
			return result
	return _local_pockets.duplicate()


func _get_player_hands_item() -> ItemData:
	if _player_inventory != null:
		if _player_inventory.has_method("get_hands_item"):
			return _player_inventory.call("get_hands_item") as ItemData
		if _player_inventory.get("hands_item") is ItemData:
			return _player_inventory.get("hands_item") as ItemData
		if _player_inventory.get("hands_slot") is ItemData:
			return _player_inventory.get("hands_slot") as ItemData
		return null
	return _local_hands_item


func _add_item_to_player(item: ItemData, to_hands: bool) -> bool:
	if _player_inventory != null:
		if to_hands:
			if _player_inventory.has_method("set_hands_item"):
				return bool(_player_inventory.call("set_hands_item", item))
			if _player_inventory.has_method("add_item"):
				return bool(_player_inventory.call("add_item", item))
		else:
			if _player_inventory.has_method("add_to_pockets"):
				return bool(_player_inventory.call("add_to_pockets", item))
			if _player_inventory.has_method("add_item"):
				return bool(_player_inventory.call("add_item", item))
		return false

	if to_hands:
		if _local_hands_item != null:
			return false
		_local_hands_item = item
		return true

	if _local_pockets.size() >= MAX_POCKET_SLOTS:
		return false
	_local_pockets.append(item)
	return true


func _remove_item_from_player(item: ItemData, from_hands: bool) -> bool:
	if _player_inventory != null:
		if from_hands:
			if _player_inventory.has_method("clear_hands_item"):
				_player_inventory.call("clear_hands_item")
				return true
			if _player_inventory.has_method("remove_hands_item"):
				return bool(_player_inventory.call("remove_hands_item"))
			if _player_inventory.has_method("remove_item"):
				return bool(_player_inventory.call("remove_item", item))
		else:
			if _player_inventory.has_method("remove_from_pockets"):
				return bool(_player_inventory.call("remove_from_pockets", item))
			if _player_inventory.has_method("remove_item"):
				return bool(_player_inventory.call("remove_item", item))
		return false

	if from_hands:
		if _local_hands_item != item:
			return false
		_local_hands_item = null
		return true

	var idx: int = _local_pockets.find(item)
	if idx == -1:
		return false
	_local_pockets.remove_at(idx)
	return true


func _remove_item_from_active_container_backend(item: ItemData) -> bool:
	match _active_container_id:
		"car_trunk":
			var shop_mgr: Node = _get_autoload("ShoppingManager")
			if shop_mgr != null and shop_mgr.has_method("take_item_from_trunk"):
				var cargo: CarCargo = shop_mgr.get("car_cargo") as CarCargo
				if cargo != null and cargo.stored_items.has(item):
					return bool(shop_mgr.call("take_item_from_trunk", item))
			return true
		"fridge":
			if _fridge_system != null and _fridge_system.stored_items.has(item):
				return _fridge_system.remove_item(item)
			return true
		"pantry":
			return true
		_:
			return false


func _add_item_to_active_container_backend(item: ItemData) -> bool:
	match _active_container_id:
		"car_trunk":
			var shop_mgr: Node = _get_autoload("ShoppingManager")
			if shop_mgr != null:
				var cargo: CarCargo = shop_mgr.get("car_cargo") as CarCargo
				if cargo != null:
					return cargo.add_item(item, _estimate_item_weight(item))
			return true
		"fridge":
			if _fridge_system != null:
				return _fridge_system.add_item(item)
			return true
		"pantry":
			return true
		_:
			return false


func _resolve_fridge_cold_percent() -> float:
	if _fridge_system != null:
		return _fridge_system.residual_cold
	return float(_metadata.get("residual_cold", 100.0))


func _resolve_trunk_weight_kg() -> float:
	var shop_mgr: Node = _get_autoload("ShoppingManager")
	if shop_mgr != null:
		var cargo: CarCargo = shop_mgr.get("car_cargo") as CarCargo
		if cargo != null:
			return cargo.current_weight_kg
	return float(_metadata.get("current_weight_kg", 0.0))


func _estimate_item_weight(item: ItemData) -> float:
	if item == null:
		return DEFAULT_FALLBACK_ITEM_WEIGHT_KG
	match item.special_tag:
		"GAS_CYLINDER":
			return 28.0
		"CONTAINER_GALLON_20L":
			return 21.0
		"CONTAINER_BUCKET":
			return 3.0
		_:
			return 10.0 if item.is_heavy else DEFAULT_FALLBACK_ITEM_WEIGHT_KG


func _default_title_key_for(container_id: String) -> String:
	match container_id:
		"car_trunk":
			return "UI_CONTAINER_CAR_TRUNK"
		"fridge":
			return "UI_CONTAINER_FRIDGE"
		"pantry":
			return "UI_CONTAINER_PANTRY"
		_:
			return "UI_CONTAINER_PANTRY"


func _set_feedback(translation_key: String) -> void:
	_feedback_key = translation_key
	_refresh_feedback()
	_play_ui_sfx("ui_error")


func _format_decimal_for_locale(value: float) -> String:
	var formatted: String = "%.1f" % value
	var locale: String = TranslationServer.get_locale()
	if locale.begins_with("pt") or locale.begins_with("es"):
		formatted = formatted.replace(".", ",")
	return formatted


func _clear_children(node: Node) -> void:
	for child: Node in node.get_children():
		child.queue_free()


func _connect_signals() -> void:
	if _close_button != null:
		_close_button.pressed.connect(_on_close_button_pressed)
	if _dim_backdrop != null:
		_dim_backdrop.gui_input.connect(_on_backdrop_gui_input)

	var ui_mgr: Node = _get_autoload("UIManager")
	if ui_mgr != null:
		if ui_mgr.has_signal("storage_transfer_requested") and not ui_mgr.is_connected("storage_transfer_requested", _on_storage_transfer_requested):
			ui_mgr.connect("storage_transfer_requested", _on_storage_transfer_requested)
		if ui_mgr.has_signal("all_menus_closed") and not ui_mgr.is_connected("all_menus_closed", _on_all_menus_closed):
			ui_mgr.connect("all_menus_closed", _on_all_menus_closed)
		if ui_mgr.has_signal("active_overlay_changed") and not ui_mgr.is_connected("active_overlay_changed", _on_active_overlay_changed):
			ui_mgr.connect("active_overlay_changed", _on_active_overlay_changed)

	var loc_mgr: Node = _get_autoload("LocalizationManager")
	if loc_mgr != null and loc_mgr.has_signal("locale_changed"):
		if not loc_mgr.is_connected("locale_changed", _on_locale_changed):
			loc_mgr.connect("locale_changed", _on_locale_changed)


func _on_storage_transfer_requested(container_id: String, container_title_key: String, container_items: Array, metadata: Dictionary) -> void:
	open_storage(container_id, container_title_key, container_items, metadata)


func _on_fridge_cold_changed(_cold_percent: float) -> void:
	if _is_open and _active_container_id == "fridge":
		_refresh_header_and_context()


func _on_close_button_pressed() -> void:
	_play_ui_sfx("ui_close")
	close_storage(true)


func _on_backdrop_gui_input(event: InputEvent) -> void:
	if not _is_open:
		return
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_RIGHT:
			get_viewport().set_input_as_handled()
			close_storage(true)


func _on_all_menus_closed() -> void:
	close_storage(false)


func _on_active_overlay_changed(overlay_name: String) -> void:
	if _is_open and overlay_name != "storage_transfer":
		close_storage(false)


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
