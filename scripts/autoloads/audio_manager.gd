extends Node
## Centralized audio playback, bus routing, weather ambience crossfading, and radio subtitles.
##
## Registered as Autoload singleton `AudioManager`.
## Full audio playback and bus layout are implemented in Stage 2 (Trilha 2F / T2F.1).

signal subtitle_emitted(subtitle_key: String, duration_sec: float)
signal ambience_changed(ambience_id: String, intensity: float)
signal radio_broadcast_started(broadcast_id: String, subtitle_key: String)
signal radio_broadcast_finished(broadcast_id: String)

const BUS_MASTER: StringName = &"Master"
const BUS_AMBIENCE: StringName = &"Ambience"
const BUS_SFX: StringName = &"SFX"
const BUS_RADIO: StringName = &"Radio"
const BUS_UI: StringName = &"UI"


## Plays a gameplay sound effect by canonical `sfx_id` on the `SFX` bus.
func play_sfx(_sfx_id: String, _volume_db: float = 0.0, _pitch_scale: float = 1.0) -> void:
	pass


## Plays a UI feedback sound by canonical `sfx_id` on the `UI` bus.
func play_ui_sfx(_sfx_id: String, _volume_db: float = 0.0) -> void:
	pass


## Crossfades the environmental ambience loop (`ambience_id`) to the given `intensity` (0.0..1.0).
func set_ambience(ambience_id: String, intensity: float = 1.0, _fade_sec: float = 1.5) -> void:
	ambience_changed.emit(ambience_id, clampf(intensity, 0.0, 1.0))


## Fades out and stops the active environmental ambience loop.
func stop_ambience(_fade_sec: float = 1.0) -> void:
	ambience_changed.emit("", 0.0)


## Plays a radio broadcast or Civil Defense alert and emits its localized subtitle key.
func play_radio_broadcast(broadcast_id: String, subtitle_key: String, duration_sec: float = 5.0) -> void:
	radio_broadcast_started.emit(broadcast_id, subtitle_key)
	if not subtitle_key.is_empty():
		subtitle_emitted.emit(subtitle_key, duration_sec)
		UIManager.show_subtitle(subtitle_key, duration_sec)


## Toggles background radio static noise on the `Radio` bus.
func set_radio_static(_active: bool, _intensity: float = 0.5) -> void:
	pass


## Stops all active radio audio and static.
func stop_radio() -> void:
	pass


## Sets a bus volume using a linear scale (0.0..1.0).
func set_bus_volume_linear(bus_name: StringName, linear_volume: float) -> void:
	var bus_idx: int = AudioServer.get_bus_index(bus_name)
	if bus_idx == -1:
		return
	AudioServer.set_bus_volume_db(bus_idx, linear_to_db(clampf(linear_volume, 0.0001, 1.0)))


## Returns a bus volume on a linear scale (0.0..1.0).
func get_bus_volume_linear(bus_name: StringName) -> float:
	var bus_idx: int = AudioServer.get_bus_index(bus_name)
	if bus_idx == -1:
		return 1.0
	return db_to_linear(AudioServer.get_bus_volume_db(bus_idx))
