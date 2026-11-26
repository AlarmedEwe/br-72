extends Node
## Hi-DPI UI coordination singleton (decoupled from the 640x360 3D SubViewport).
##
## Registered as Autoload singleton `UIManager`.
## Full overlay management is implemented in Stage 3 (Trilha 3C / T3C.1).

signal dialog_requested(localized_text: String)
signal subtitle_requested(subtitle_key: String, duration_sec: float)
signal notification_requested(title_key: String, body_key: String, urgency: String)
signal car_expedition_menu_requested()
signal storage_transfer_requested(container_id: String, container_title_key: String, container_items: Array, metadata: Dictionary)
signal radial_menu_requested(screen_pos: Vector2, actions: Array[Dictionary])
signal radio_tuner_requested()
signal document_viewer_requested(title_key: String, body_key: String)
signal expedition_transition_requested(duration_sec: float)
signal active_overlay_changed(overlay_name: String)
signal all_menus_closed()

var active_overlay: String = ""


## Displays a localized diegetic dialog message to the player.
func show_dialog(localized_text: String) -> void:
	dialog_requested.emit(localized_text)


## Displays a localized subtitle line for audio/radio/Civil Defense alerts.
func show_subtitle(subtitle_key: String, duration_sec: float = 4.0) -> void:
	subtitle_requested.emit(subtitle_key, duration_sec)


## Displays a localized HUD notification (e.g., SMS alert, store closing warning).
func show_notification(title_key: String, body_key: String, urgency: String = "normal") -> void:
	notification_requested.emit(title_key, body_key, urgency)


## Opens the Day 0 diegetic Car Expedition Menu.
func open_car_expedition_menu() -> void:
	active_overlay = "car_expedition"
	active_overlay_changed.emit(active_overlay)
	car_expedition_menu_requested.emit()


## Opens the Storage Transfer UI between the player's hybrid inventory and one open container.
func open_storage_transfer(container_id: String, container_title_key: String, container_items: Array, metadata: Dictionary = {}) -> void:
	active_overlay = "storage_transfer"
	active_overlay_changed.emit(active_overlay)
	storage_transfer_requested.emit(container_id, container_title_key, container_items, metadata)


## Opens the contextual Radial Menu at `screen_pos` with localized action descriptors.
## Each action dictionary uses: `{"id": String, "label_key": String, "enabled": bool, "callback": Callable}`.
func open_radial_menu(screen_pos: Vector2, actions: Array[Dictionary]) -> void:
	active_overlay = "radial_menu"
	active_overlay_changed.emit(active_overlay)
	radial_menu_requested.emit(screen_pos, actions)


## Opens the Radio Tuner UI.
func open_radio_tuner() -> void:
	active_overlay = "radio_tuner"
	active_overlay_changed.emit(active_overlay)
	radio_tuner_requested.emit()


## Opens the Diegetic Document Viewer (supports vertical TTB layout for CJK when required).
func open_document_viewer(title_key: String, body_key: String) -> void:
	active_overlay = "document_viewer"
	active_overlay_changed.emit(active_overlay)
	document_viewer_requested.emit(title_key, body_key)


## Plays the dark screen fade transition during a Day 0 car expedition.
func play_expedition_transition(duration_sec: float = 1.5) -> void:
	expedition_transition_requested.emit(duration_sec)


## Closes the currently active UI menu/overlay (typically triggered by RMB / `cancel_close`).
func close_active_menu() -> void:
	if active_overlay.is_empty():
		return
	active_overlay = ""
	active_overlay_changed.emit(active_overlay)
	all_menus_closed.emit()


## Returns true if a modal or contextual overlay is currently open.
func is_any_menu_open() -> bool:
	return not active_overlay.is_empty()
