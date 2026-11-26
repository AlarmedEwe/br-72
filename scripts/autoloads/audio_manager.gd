extends Node
## Centralized audio playback, bus routing, weather ambience crossfading, and radio subtitles.
##
## Registered as Autoload singleton `AudioManager`.
## Supports resilient placeholder playback when final audio assets (`res://assets/audio/...`)
## are not yet imported, preserving game flow, timing, and localized subtitles without errors.

signal subtitle_emitted(subtitle_key: String, duration_sec: float)
signal subtitle_requested(i18n_key: String, duration: float)
signal ambience_changed(ambience_id: String, intensity: float)
signal radio_broadcast_started(broadcast_id: String, subtitle_key: String)
signal radio_broadcast_finished(broadcast_id: String)

const BUS_MASTER: StringName = &"Master"
const BUS_AMBIENCE: StringName = &"Ambience"
const BUS_SFX: StringName = &"SFX"
const BUS_RADIO: StringName = &"Radio"
const BUS_UI: StringName = &"UI"

const BUS_LAYOUT_PATH: String = "res://resources/audio/audio_bus_layout.tres"
const AUDIO_ROOT_DIR: String = "res://assets/audio"

const SFX_POOL_SIZE: int = 8
const UI_POOL_SIZE: int = 3
const SILENT_DB: float = -80.0
const MIN_LINEAR_VOLUME: float = 0.0001
const PLACEHOLDER_MIX_RATE: int = 8000

const RADIO_EFFECT_BANDPASS_INDEX: int = 0
const RADIO_EFFECT_DISTORTION_INDEX: int = 1

## Default localized subtitle keys for sirens, emergency SMS, and Civil Defense vignettes.
const DEFAULT_SUBTITLE_KEYS: Dictionary = {
	"siren_lockdown": "EVENT_LOCKDOWN_SMS",
	"siren_final_72h": "GAMEOVER_VICTORY_DEMO_TITLE",
	"sms_wake_up": "EVENT_SMS_WAKE_UP",
	"sms_emergency": "EVENT_LOCKDOWN_SMS",
	"radio_civil_defense_d0": "RADIO_CIVIL_DEFENSE_D0",
	"radio_lockdown_alert": "RADIO_LOCKDOWN_ALERT",
	"radio_truncated_h36": "RADIO_TRUNCATED_H36",
	"radio_music_soft": "RADIO_MUSIC_SOFT",
}

var current_ambience_id: String = ""
var current_ambience_intensity: float = 0.0
var weather_intensity: float = 0.0
var is_radio_static_active: bool = false
var radio_static_intensity: float = 0.0
var active_broadcast_id: String = ""

var _sfx_pool: Array[AudioStreamPlayer] = []
var _sfx_pool_cursor: int = 0
var _ui_pool: Array[AudioStreamPlayer] = []
var _ui_pool_cursor: int = 0

var _ambience_player_a: AudioStreamPlayer
var _ambience_player_b: AudioStreamPlayer
var _active_ambience_slot: int = 0
var _weather_player: AudioStreamPlayer
var _radio_voice_player: AudioStreamPlayer
var _radio_static_player: AudioStreamPlayer
var _alert_player: AudioStreamPlayer
var _radio_timer: Timer

var _ambience_tween: Tween
var _weather_tween: Tween
var _radio_static_tween: Tween

var _stream_cache: Dictionary = {}
var _silent_oneshot_stream: AudioStreamWAV
var _silent_loop_stream: AudioStreamWAV


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ensure_bus_layout()
	_create_placeholder_streams()
	_setup_players()
	_connect_global_signals()


## Plays a gameplay sound effect by canonical `sfx_id` on the `SFX` bus.
## If `sfx_id` corresponds to a known siren/SMS/alert, also emits its localized subtitle.
func play_sfx(sfx_id: String, volume_db: float = 0.0, pitch_scale: float = 1.0) -> void:
	if sfx_id.is_empty():
		return
	var player: AudioStreamPlayer = _acquire_pool_player(_sfx_pool, true)
	if player == null:
		return
	var stream: AudioStream = _resolve_stream(sfx_id, "sfx", false)
	player.stream = stream
	player.volume_db = volume_db
	player.pitch_scale = clampf(pitch_scale, 0.25, 4.0)
	player.play()

	if DEFAULT_SUBTITLE_KEYS.has(sfx_id):
		var subtitle_key: String = String(DEFAULT_SUBTITLE_KEYS[sfx_id])
		var duration_sec: float = maxf(3.5, stream.get_length())
		_emit_subtitle(subtitle_key, duration_sec)


## Plays a UI feedback sound by canonical `sfx_id` on the `UI` bus.
func play_ui_sfx(sfx_id: String, volume_db: float = 0.0) -> void:
	if sfx_id.is_empty():
		return
	var player: AudioStreamPlayer = _acquire_pool_player(_ui_pool, false)
	if player == null:
		return
	player.stream = _resolve_stream(sfx_id, "ui", false)
	player.volume_db = volume_db
	player.pitch_scale = 1.0
	player.play()


## Plays a high-priority alert (Civil Defense siren, emergency SMS, or alarm) on a dedicated channel
## and emits its localized subtitle key.
func play_alert(alert_id: String, subtitle_key: String = "", duration_sec: float = 4.5, volume_db: float = 0.0) -> void:
	if alert_id.is_empty():
		return
	var stream: AudioStream = _resolve_stream(alert_id, "alerts", false)
	if _alert_player != null:
		_alert_player.stop()
		_alert_player.stream = stream
		_alert_player.volume_db = volume_db
		_alert_player.pitch_scale = 1.0
		_alert_player.play()

	var resolved_key: String = subtitle_key
	if resolved_key.is_empty() and DEFAULT_SUBTITLE_KEYS.has(alert_id):
		resolved_key = String(DEFAULT_SUBTITLE_KEYS[alert_id])
	if not resolved_key.is_empty():
		_emit_subtitle(resolved_key, maxf(0.5, duration_sec))


## Crossfades the environmental ambience loop (`ambience_id`) to the given `intensity` (0.0..1.0).
func set_ambience(ambience_id: String, intensity: float = 1.0, fade_sec: float = 1.5) -> void:
	var clamped_intensity: float = clampf(intensity, 0.0, 1.0)
	if ambience_id.is_empty() or clamped_intensity <= 0.001:
		stop_ambience(fade_sec)
		return

	var target_db: float = _intensity_to_db(clamped_intensity)
	var current_player: AudioStreamPlayer = _get_active_ambience_player()
	var next_player: AudioStreamPlayer = _get_inactive_ambience_player()

	var is_same_track: bool = (ambience_id == current_ambience_id) and current_player != null and current_player.playing
	current_ambience_id = ambience_id
	current_ambience_intensity = clamped_intensity

	_kill_tween(_ambience_tween)
	if is_same_track:
		if is_inside_tree() and fade_sec > 0.0:
			_ambience_tween = create_tween()
			_ambience_tween.tween_property(current_player, "volume_db", target_db, fade_sec)
		else:
			current_player.volume_db = target_db
	elif next_player != null:
		next_player.stream = _resolve_stream(ambience_id, "ambience", true)
		next_player.volume_db = SILENT_DB if (is_inside_tree() and fade_sec > 0.0) else target_db
		next_player.play()

		if is_inside_tree() and fade_sec > 0.0:
			_ambience_tween = create_tween().set_parallel(true)
			_ambience_tween.tween_property(next_player, "volume_db", target_db, fade_sec)
			if current_player != null and current_player.playing:
				_ambience_tween.tween_property(current_player, "volume_db", SILENT_DB, fade_sec)
				_ambience_tween.chain().tween_callback(current_player.stop)
		else:
			if current_player != null and current_player.playing:
				current_player.stop()

		_active_ambience_slot = 1 - _active_ambience_slot

	ambience_changed.emit(current_ambience_id, current_ambience_intensity)


## Fades out and stops the active environmental ambience loop.
func stop_ambience(fade_sec: float = 1.0) -> void:
	current_ambience_id = ""
	current_ambience_intensity = 0.0
	_kill_tween(_ambience_tween)

	if is_inside_tree() and fade_sec > 0.0:
		_ambience_tween = create_tween().set_parallel(true)
		var any_playing: bool = false
		for player: AudioStreamPlayer in [_ambience_player_a, _ambience_player_b]:
			if player != null and player.playing:
				any_playing = true
				_ambience_tween.tween_property(player, "volume_db", SILENT_DB, fade_sec)
		if any_playing:
			_ambience_tween.chain().tween_callback(_stop_both_ambience_players)
	else:
		_stop_both_ambience_players()

	ambience_changed.emit("", 0.0)


## Smoothly transitions the weather ambience layer (wind/rain intensity from 0.0 to 1.0).
func set_weather_intensity(level: float, fade_sec: float = 1.5) -> void:
	var clamped_level: float = clampf(level, 0.0, 1.0)
	weather_intensity = clamped_level

	if _weather_player == null:
		return

	_kill_tween(_weather_tween)
	if clamped_level <= 0.001:
		if is_inside_tree() and fade_sec > 0.0 and _weather_player.playing:
			_weather_tween = create_tween()
			_weather_tween.tween_property(_weather_player, "volume_db", SILENT_DB, fade_sec)
			_weather_tween.tween_callback(_weather_player.stop)
		else:
			_weather_player.stop()
			_weather_player.volume_db = SILENT_DB
		return

	var weather_track: String = "torrential_rain" if clamped_level >= 0.6 else "windstorm"
	var target_db: float = _intensity_to_db(clamped_level)
	var desired_stream: AudioStream = _resolve_stream(weather_track, "ambience", true)

	if _weather_player.stream != desired_stream or not _weather_player.playing:
		_weather_player.stream = desired_stream
		if not _weather_player.playing:
			_weather_player.volume_db = SILENT_DB if (is_inside_tree() and fade_sec > 0.0) else target_db
			_weather_player.play()

	if is_inside_tree() and fade_sec > 0.0:
		_weather_tween = create_tween()
		_weather_tween.tween_property(_weather_player, "volume_db", target_db, fade_sec)
	else:
		_weather_player.volume_db = target_db


## Plays a radio broadcast or Civil Defense alert on the `Radio` bus and emits its localized subtitle key.
func play_radio_broadcast(broadcast_id: String, subtitle_key: String, duration_sec: float = 5.0) -> void:
	if not active_broadcast_id.is_empty():
		var previous_id: String = active_broadcast_id
		active_broadcast_id = ""
		if _radio_timer != null:
			_radio_timer.stop()
		radio_broadcast_finished.emit(previous_id)

	active_broadcast_id = broadcast_id
	var resolved_subtitle: String = subtitle_key
	if resolved_subtitle.is_empty() and DEFAULT_SUBTITLE_KEYS.has(broadcast_id):
		resolved_subtitle = String(DEFAULT_SUBTITLE_KEYS[broadcast_id])

	var effective_duration: float = maxf(0.5, duration_sec)
	var is_real_file: bool = _has_audio_file(broadcast_id, "radio")
	var stream: AudioStream = _resolve_stream(broadcast_id, "radio", not is_real_file)

	if is_real_file and stream.get_length() > effective_duration:
		effective_duration = stream.get_length()

	if _radio_voice_player != null:
		_radio_voice_player.stop()
		_radio_voice_player.stream = stream
		_radio_voice_player.volume_db = 0.0
		_radio_voice_player.play()

	radio_broadcast_started.emit(broadcast_id, resolved_subtitle)

	if not resolved_subtitle.is_empty():
		_emit_subtitle(resolved_subtitle, effective_duration)

	if _radio_timer != null and is_inside_tree():
		_radio_timer.start(effective_duration)


## Toggles background radio static noise on the `Radio` bus.
func set_radio_static(active: bool, intensity: float = 0.5) -> void:
	is_radio_static_active = active
	radio_static_intensity = clampf(intensity, 0.0, 1.0) if active else 0.0

	if _radio_static_player == null:
		return

	_kill_tween(_radio_static_tween)
	if not active or radio_static_intensity <= 0.001:
		if is_inside_tree() and _radio_static_player.playing:
			_radio_static_tween = create_tween()
			_radio_static_tween.tween_property(_radio_static_player, "volume_db", SILENT_DB, 0.35)
			_radio_static_tween.tween_callback(_radio_static_player.stop)
		else:
			_radio_static_player.stop()
			_radio_static_player.volume_db = SILENT_DB
		return

	var target_db: float = _intensity_to_db(radio_static_intensity * 0.65)
	if _radio_static_player.stream == null:
		_radio_static_player.stream = _resolve_stream("radio_static", "radio", true)
	if not _radio_static_player.playing:
		_radio_static_player.volume_db = SILENT_DB if is_inside_tree() else target_db
		_radio_static_player.play()

	if is_inside_tree():
		_radio_static_tween = create_tween()
		_radio_static_tween.tween_property(_radio_static_player, "volume_db", target_db, 0.35)
	else:
		_radio_static_player.volume_db = target_db


## Stops all active radio audio and static.
func stop_radio() -> void:
	if _radio_timer != null:
		_radio_timer.stop()
	if _radio_voice_player != null:
		_radio_voice_player.stop()
	set_radio_static(false, 0.0)

	if not active_broadcast_id.is_empty():
		var finished_id: String = active_broadcast_id
		active_broadcast_id = ""
		radio_broadcast_finished.emit(finished_id)


## Enables or disables the bandpass + distortion effects on the `Radio` bus.
func set_radio_filter_enabled(enabled: bool) -> void:
	var bus_idx: int = AudioServer.get_bus_index(BUS_RADIO)
	if bus_idx == -1:
		return
	var effect_count: int = AudioServer.get_bus_effect_count(bus_idx)
	for effect_idx: int in range(effect_count):
		AudioServer.set_bus_effect_enabled(bus_idx, effect_idx, enabled)


## Adjusts the `Radio` bus bandpass cutoff frequency and distortion drive in real time.
func configure_radio_voice_filter(cutoff_hz: float = 1600.0, distortion_drive: float = 0.18) -> void:
	var bus_idx: int = AudioServer.get_bus_index(BUS_RADIO)
	if bus_idx == -1:
		return
	var effect_count: int = AudioServer.get_bus_effect_count(bus_idx)
	if RADIO_EFFECT_BANDPASS_INDEX < effect_count:
		var bandpass := AudioServer.get_bus_effect(bus_idx, RADIO_EFFECT_BANDPASS_INDEX) as AudioEffectBandPassFilter
		if bandpass != null:
			bandpass.cutoff_hz = clampf(cutoff_hz, 300.0, 6000.0)
	if RADIO_EFFECT_DISTORTION_INDEX < effect_count:
		var distortion := AudioServer.get_bus_effect(bus_idx, RADIO_EFFECT_DISTORTION_INDEX) as AudioEffectDistortion
		if distortion != null:
			distortion.drive = clampf(distortion_drive, 0.0, 1.0)


## Sets a bus volume using a linear scale (0.0..1.0).
func set_bus_volume_linear(bus_name: StringName, linear_volume: float) -> void:
	var bus_idx: int = AudioServer.get_bus_index(bus_name)
	if bus_idx == -1:
		return
	var clamped: float = clampf(linear_volume, 0.0, 1.0)
	if clamped <= MIN_LINEAR_VOLUME:
		AudioServer.set_bus_volume_db(bus_idx, SILENT_DB)
	else:
		AudioServer.set_bus_volume_db(bus_idx, linear_to_db(clamped))


## Returns a bus volume on a linear scale (0.0..1.0).
func get_bus_volume_linear(bus_name: StringName) -> float:
	var bus_idx: int = AudioServer.get_bus_index(bus_name)
	if bus_idx == -1:
		return 1.0
	if AudioServer.is_bus_mute(bus_idx):
		return 0.0
	var volume_db: float = AudioServer.get_bus_volume_db(bus_idx)
	if volume_db <= SILENT_DB + 0.1:
		return 0.0
	return clampf(db_to_linear(volume_db), 0.0, 1.0)


## Mutes or unmutes a named audio bus.
func set_bus_muted(bus_name: StringName, muted: bool) -> void:
	var bus_idx: int = AudioServer.get_bus_index(bus_name)
	if bus_idx == -1:
		return
	AudioServer.set_bus_mute(bus_idx, muted)


## Returns true if the named audio bus is currently muted.
func is_bus_muted(bus_name: StringName) -> bool:
	var bus_idx: int = AudioServer.get_bus_index(bus_name)
	if bus_idx == -1:
		return false
	return AudioServer.is_bus_mute(bus_idx)


## Returns true if a real imported audio asset exists on disk for the given `audio_id`.
func has_real_audio(audio_id: String, category: String = "sfx") -> bool:
	return _has_audio_file(audio_id, category)


func _ensure_bus_layout() -> void:
	if AudioServer.get_bus_index(BUS_AMBIENCE) != -1 \
			and AudioServer.get_bus_index(BUS_SFX) != -1 \
			and AudioServer.get_bus_index(BUS_RADIO) != -1 \
			and AudioServer.get_bus_index(BUS_UI) != -1:
		return

	if ResourceLoader.exists(BUS_LAYOUT_PATH):
		var layout := ResourceLoader.load(BUS_LAYOUT_PATH) as AudioBusLayout
		if layout != null:
			AudioServer.set_bus_layout(layout)
			return

	for bus_name: StringName in [BUS_AMBIENCE, BUS_SFX, BUS_RADIO, BUS_UI]:
		if AudioServer.get_bus_index(bus_name) == -1:
			var idx: int = AudioServer.bus_count
			AudioServer.add_bus(idx)
			AudioServer.set_bus_name(idx, bus_name)
			AudioServer.set_bus_send(idx, BUS_MASTER)


func _create_placeholder_streams() -> void:
	_silent_oneshot_stream = _build_silent_wav(0.25, false)
	_silent_loop_stream = _build_silent_wav(1.0, true)


func _build_silent_wav(duration_sec: float, loop: bool) -> AudioStreamWAV:
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_8_BITS
	stream.mix_rate = PLACEHOLDER_MIX_RATE
	stream.stereo = false
	var sample_count: int = maxi(1, int(round(clampf(duration_sec, 0.05, 5.0) * float(PLACEHOLDER_MIX_RATE))))
	var data := PackedByteArray()
	data.resize(sample_count)
	data.fill(0)
	stream.data = data
	if loop:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_begin = 0
		stream.loop_end = sample_count
	return stream


func _setup_players() -> void:
	for i: int in range(SFX_POOL_SIZE):
		var p := _create_player("SfxPlayer_%d" % i, BUS_SFX)
		_sfx_pool.append(p)

	for i: int in range(UI_POOL_SIZE):
		var p := _create_player("UiPlayer_%d" % i, BUS_UI)
		_ui_pool.append(p)

	_ambience_player_a = _create_player("AmbiencePlayerA", BUS_AMBIENCE)
	_ambience_player_b = _create_player("AmbiencePlayerB", BUS_AMBIENCE)
	_weather_player = _create_player("WeatherOverlayPlayer", BUS_AMBIENCE)
	_radio_voice_player = _create_player("RadioVoicePlayer", BUS_RADIO)
	_radio_static_player = _create_player("RadioStaticPlayer", BUS_RADIO)
	_alert_player = _create_player("AlertPlayer", BUS_SFX)

	_radio_timer = Timer.new()
	_radio_timer.name = "RadioDurationTimer"
	_radio_timer.one_shot = true
	_radio_timer.timeout.connect(_on_radio_timer_timeout)
	add_child(_radio_timer)


func _create_player(node_name: String, bus_name: StringName) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.name = node_name
	player.bus = bus_name
	add_child(player)
	return player


func _connect_global_signals() -> void:
	var event_mgr: Node = get_node_or_null("/root/EventManager")
	if event_mgr != null and event_mgr.has_signal("weather_changed"):
		if not event_mgr.is_connected("weather_changed", _on_weather_changed):
			event_mgr.connect("weather_changed", _on_weather_changed)

	var game_mgr: Node = get_node_or_null("/root/GameManager")
	if game_mgr != null and game_mgr.has_signal("session_reset"):
		if not game_mgr.is_connected("session_reset", _on_session_reset):
			game_mgr.connect("session_reset", _on_session_reset)


func _on_weather_changed(weather_state: String) -> void:
	match weather_state:
		"clear":
			set_weather_intensity(0.0, 2.0)
		"windstorm":
			set_weather_intensity(0.55, 2.5)
		"torrential_rain":
			set_weather_intensity(1.0, 2.5)
		_:
			set_weather_intensity(0.0, 1.5)


func _on_session_reset() -> void:
	stop_radio()
	stop_ambience(0.2)
	set_weather_intensity(0.0, 0.2)
	if _alert_player != null:
		_alert_player.stop()


func _on_radio_timer_timeout() -> void:
	if _radio_voice_player != null and _radio_voice_player.playing:
		_radio_voice_player.stop()
	if not active_broadcast_id.is_empty():
		var finished_id: String = active_broadcast_id
		active_broadcast_id = ""
		radio_broadcast_finished.emit(finished_id)


func _emit_subtitle(i18n_key: String, duration_sec: float) -> void:
	if i18n_key.is_empty():
		return
	var clamped_duration: float = maxf(0.5, duration_sec)
	subtitle_emitted.emit(i18n_key, clamped_duration)
	subtitle_requested.emit(i18n_key, clamped_duration)
	var ui_mgr: Node = get_node_or_null("/root/UIManager")
	if ui_mgr != null and ui_mgr.has_method("show_subtitle"):
		ui_mgr.call("show_subtitle", i18n_key, clamped_duration)


func _acquire_pool_player(pool: Array[AudioStreamPlayer], is_sfx: bool) -> AudioStreamPlayer:
	if pool.is_empty():
		return null
	for player: AudioStreamPlayer in pool:
		if not player.playing:
			return player
	if is_sfx:
		var chosen: AudioStreamPlayer = pool[_sfx_pool_cursor % pool.size()]
		_sfx_pool_cursor = (_sfx_pool_cursor + 1) % pool.size()
		chosen.stop()
		return chosen
	var chosen_ui: AudioStreamPlayer = pool[_ui_pool_cursor % pool.size()]
	_ui_pool_cursor = (_ui_pool_cursor + 1) % pool.size()
	chosen_ui.stop()
	return chosen_ui


func _get_active_ambience_player() -> AudioStreamPlayer:
	return _ambience_player_a if _active_ambience_slot == 0 else _ambience_player_b


func _get_inactive_ambience_player() -> AudioStreamPlayer:
	return _ambience_player_b if _active_ambience_slot == 0 else _ambience_player_a


func _stop_both_ambience_players() -> void:
	if _ambience_player_a != null:
		_ambience_player_a.stop()
		_ambience_player_a.volume_db = SILENT_DB
	if _ambience_player_b != null:
		_ambience_player_b.stop()
		_ambience_player_b.volume_db = SILENT_DB


func _resolve_stream(audio_id: String, category: String, loop_placeholder: bool) -> AudioStream:
	var cache_key: String = "%s:%s" % [category, audio_id]
	if _stream_cache.has(cache_key):
		return _stream_cache[cache_key] as AudioStream

	var resolved_path: String = _find_audio_path(audio_id, category)
	if not resolved_path.is_empty():
		var loaded := ResourceLoader.load(resolved_path) as AudioStream
		if loaded != null:
			_stream_cache[cache_key] = loaded
			return loaded

	return _silent_loop_stream if loop_placeholder else _silent_oneshot_stream


func _has_audio_file(audio_id: String, category: String) -> bool:
	return not _find_audio_path(audio_id, category).is_empty()


func _find_audio_path(audio_id: String, category: String) -> String:
	if audio_id.begins_with("res://"):
		return audio_id if ResourceLoader.exists(audio_id) else ""

	var candidates: PackedStringArray = PackedStringArray([
		"%s/%s/%s.ogg" % [AUDIO_ROOT_DIR, category, audio_id],
		"%s/%s/%s.wav" % [AUDIO_ROOT_DIR, category, audio_id],
		"%s/%s.ogg" % [AUDIO_ROOT_DIR, audio_id],
		"%s/%s.wav" % [AUDIO_ROOT_DIR, audio_id],
	])
	for path: String in candidates:
		if ResourceLoader.exists(path):
			return path
	return ""


func _intensity_to_db(intensity: float) -> float:
	var clamped: float = clampf(intensity, 0.0, 1.0)
	if clamped <= MIN_LINEAR_VOLUME:
		return SILENT_DB
	return linear_to_db(clamped)


func _kill_tween(tween: Tween) -> void:
	if tween != null and tween.is_valid():
		tween.kill()
