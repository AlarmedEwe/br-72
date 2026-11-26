class_name CommsSystem
extends Node
## Smartphone and battery-powered radio communications system.
##
## - Smartphone: loses cellular signal at D1 01:00 (H00 of isolation) and drains
##   to 0% battery by H18 of isolation.
## - Battery-Powered Radio: supports `OFF`, `CIVIL_DEFENSE`, and `MUSIC` stations,
##   consumes battery while active, recharges with AA batteries (`BATTERY_AA`),
##   transitions into inconsistent/disturbing broadcasts after H36 of isolation,
##   and routes audio/subtitles to `AudioManager` and stress cues via signals.

enum RadioStation {
	OFF,
	CIVIL_DEFENSE,
	MUSIC,
}

signal phone_state_changed(battery_percent: float, has_signal: bool)
signal radio_state_changed(station: RadioStation, battery_percent: float)
signal radio_message_received(message_key: String, is_disturbing: bool)

const PHONE_BATTERY_DEAD_ISOLATION_HOUR: float = 18.0
const RADIO_TRUNCATED_ISOLATION_HOUR: float = 36.0
const RADIO_BATTERY_DRAIN_PER_HOUR: float = 4.0
const BATTERY_AA_RECHARGE_PERCENT: float = 100.0
const BROADCAST_INTERVAL_HOURS: float = 4.0

## Stress modifier constants referenced by `StressModifiers`.
const MUSIC_STRESS_RELIEF_PER_HOUR: float = 5.0
const DISTURBING_BROADCAST_STRESS_DELTA: float = 10.0

const TRUNCATED_MESSAGE_KEYS: Array[String] = [
	"RADIO_TRUNCATED_H36",
	"RADIO_TRUNCATED_CONTRADICTION",
	"RADIO_TRUNCATED_CASUALTIES",
]

var phone_battery_percent: float = 100.0
var phone_has_signal: bool = true
var radio_battery_percent: float = 100.0
var current_station: RadioStation = RadioStation.OFF

var _isolation_hours_elapsed: float = 0.0
var _is_crisis_active: bool = false
var _last_processed_minute: int = -1
var _hours_since_last_broadcast: float = 0.0
var _truncated_message_index: int = 0


func _ready() -> void:
	_bind_autoloads()


## Resets phone and radio state to Day 0 defaults.
func reset_comms() -> void:
	phone_battery_percent = 100.0
	phone_has_signal = true
	radio_battery_percent = 100.0
	current_station = RadioStation.OFF
	_isolation_hours_elapsed = 0.0
	_is_crisis_active = false
	_hours_since_last_broadcast = 0.0
	_truncated_message_index = 0

	var time_mgr: Node = _get_autoload("TimeManager")
	_last_processed_minute = int(time_mgr.get("elapsed_virtual_minutes")) if time_mgr != null else -1

	_stop_radio_audio()
	phone_state_changed.emit(phone_battery_percent, phone_has_signal)
	radio_state_changed.emit(current_station, radio_battery_percent)


## Tunes the battery-powered radio to `station`.
## Returns false if attempting to tune a live station with an empty battery.
func tune_radio(station: RadioStation) -> bool:
	if station == RadioStation.OFF:
		current_station = RadioStation.OFF
		_stop_radio_audio()
		radio_state_changed.emit(current_station, radio_battery_percent)
		return true

	if radio_battery_percent <= 0.0:
		current_station = RadioStation.OFF
		_stop_radio_audio()
		radio_state_changed.emit(current_station, radio_battery_percent)
		return false

	current_station = station
	_hours_since_last_broadcast = 0.0
	radio_state_changed.emit(current_station, radio_battery_percent)
	_apply_station_audio(station)
	return true


## Recharges the radio battery using an AA battery pack.
## Returns false if the radio battery is already full (`>= 100.0%`).
func recharge_radio_with_battery() -> bool:
	if radio_battery_percent >= 100.0:
		return false
	radio_battery_percent = minf(100.0, radio_battery_percent + BATTERY_AA_RECHARGE_PERCENT)
	var audio_mgr: Node = _get_autoload("AudioManager")
	if audio_mgr != null and audio_mgr.has_method("play_sfx"):
		audio_mgr.call("play_sfx", "battery_insert")
	radio_state_changed.emit(current_station, radio_battery_percent)
	return true


## Returns true once confinement has passed H36 (inconsistent/truncated Civil Defense broadcasts).
func is_radio_truncated_phase() -> bool:
	var time_mgr: Node = _get_autoload("TimeManager")
	if time_mgr != null and time_mgr.has_method("get_isolation_hours_elapsed"):
		var live_hours: float = float(time_mgr.call("get_isolation_hours_elapsed"))
		if live_hours >= RADIO_TRUNCATED_ISOLATION_HOUR:
			return true
	var event_mgr: Node = _get_autoload("EventManager")
	if event_mgr != null and event_mgr.has_method("has_event_triggered"):
		if bool(event_mgr.call("has_event_triggered", "D2_1600_TRUNCATED_RADIO")):
			return true
	return _isolation_hours_elapsed >= RADIO_TRUNCATED_ISOLATION_HOUR


## Returns true if the radio is actively playing soothing music (`-5%/h` stress relief).
func is_playing_music() -> bool:
	return current_station == RadioStation.MUSIC and radio_battery_percent > 0.0


## Advances smartphone and radio simulation by `virtual_hours`.
## When `isolation_hours_override >= 0.0`, updates the internal isolation clock directly
## (useful for deterministic unit tests).
func advance_virtual_hours(virtual_hours: float, isolation_hours_override: float = -1.0) -> void:
	if isolation_hours_override >= 0.0:
		_isolation_hours_elapsed = isolation_hours_override
		if _isolation_hours_elapsed > 0.0:
			_is_crisis_active = true
	elif _is_crisis_active and virtual_hours > 0.0:
		_isolation_hours_elapsed += virtual_hours

	_update_phone_state()

	if virtual_hours > 0.0:
		_update_radio_state(virtual_hours)


## Triggers a scheduled Civil Defense broadcast immediately if the radio is tuned to `CIVIL_DEFENSE`.
func emit_civil_defense_broadcast(message_key: String, is_disturbing: bool = false) -> void:
	if current_station != RadioStation.CIVIL_DEFENSE or radio_battery_percent <= 0.0:
		return
	var audio_mgr: Node = _get_autoload("AudioManager")
	if audio_mgr != null and audio_mgr.has_method("play_radio_broadcast"):
		audio_mgr.call("play_radio_broadcast", message_key.to_lower(), message_key, 5.0)
	radio_message_received.emit(message_key, is_disturbing)


func _update_phone_state() -> void:
	var prev_battery: float = phone_battery_percent
	var prev_signal: bool = phone_has_signal

	if _is_crisis_active:
		phone_has_signal = false
		var drain_ratio: float = clampf(_isolation_hours_elapsed / PHONE_BATTERY_DEAD_ISOLATION_HOUR, 0.0, 1.0)
		phone_battery_percent = maxf(0.0, (1.0 - drain_ratio) * 100.0)
	else:
		phone_has_signal = true

	if prev_signal != phone_has_signal or not is_equal_approx(prev_battery, phone_battery_percent):
		phone_state_changed.emit(phone_battery_percent, phone_has_signal)


func _update_radio_state(virtual_hours: float) -> void:
	if current_station == RadioStation.OFF:
		return

	var prev_battery: float = radio_battery_percent
	radio_battery_percent = maxf(0.0, radio_battery_percent - (RADIO_BATTERY_DRAIN_PER_HOUR * virtual_hours))

	if radio_battery_percent <= 0.0:
		current_station = RadioStation.OFF
		_stop_radio_audio()
		radio_state_changed.emit(current_station, radio_battery_percent)
		return

	if not is_equal_approx(prev_battery, radio_battery_percent):
		radio_state_changed.emit(current_station, radio_battery_percent)

	if current_station == RadioStation.CIVIL_DEFENSE:
		_hours_since_last_broadcast += virtual_hours
		if _hours_since_last_broadcast >= BROADCAST_INTERVAL_HOURS:
			_hours_since_last_broadcast = fmod(_hours_since_last_broadcast, BROADCAST_INTERVAL_HOURS)
			_emit_periodic_civil_defense_message()


func _emit_periodic_civil_defense_message() -> void:
	if is_radio_truncated_phase():
		var key: String = TRUNCATED_MESSAGE_KEYS[_truncated_message_index % TRUNCATED_MESSAGE_KEYS.size()]
		_truncated_message_index += 1
		var audio_mgr: Node = _get_autoload("AudioManager")
		if audio_mgr != null and audio_mgr.has_method("set_radio_static"):
			audio_mgr.call("set_radio_static", true, 0.7)
		emit_civil_defense_broadcast(key, true)
	elif _is_crisis_active:
		emit_civil_defense_broadcast("RADIO_LOCKDOWN_ALERT", false)
	else:
		emit_civil_defense_broadcast("RADIO_CIVIL_DEFENSE_D0", false)


func _apply_station_audio(station: RadioStation) -> void:
	var audio_mgr: Node = _get_autoload("AudioManager")
	if audio_mgr == null:
		return

	match station:
		RadioStation.CIVIL_DEFENSE:
			var static_intensity: float = 0.65 if is_radio_truncated_phase() else 0.2
			if audio_mgr.has_method("set_radio_static"):
				audio_mgr.call("set_radio_static", true, static_intensity)
			_emit_periodic_civil_defense_message()
		RadioStation.MUSIC:
			if audio_mgr.has_method("set_radio_static"):
				audio_mgr.call("set_radio_static", true, 0.1)
			if audio_mgr.has_method("play_radio_broadcast"):
				audio_mgr.call("play_radio_broadcast", "radio_music", "RADIO_MUSIC_SOFT", 5.0)
		RadioStation.OFF:
			_stop_radio_audio()


func _stop_radio_audio() -> void:
	var audio_mgr: Node = _get_autoload("AudioManager")
	if audio_mgr == null:
		return
	if audio_mgr.has_method("set_radio_static"):
		audio_mgr.call("set_radio_static", false, 0.0)
	if audio_mgr.has_method("stop_radio"):
		audio_mgr.call("stop_radio")


func _bind_autoloads() -> void:
	var time_mgr: Node = _get_autoload("TimeManager")
	if time_mgr != null:
		_last_processed_minute = int(time_mgr.get("elapsed_virtual_minutes"))
		_is_crisis_active = not bool(time_mgr.get("is_d0"))
		if time_mgr.has_method("get_isolation_hours_elapsed"):
			_isolation_hours_elapsed = float(time_mgr.call("get_isolation_hours_elapsed"))
		if time_mgr.has_signal("minute_passed") and not time_mgr.is_connected("minute_passed", _on_minute_passed):
			time_mgr.connect("minute_passed", _on_minute_passed)
		if time_mgr.has_signal("crisis_started") and not time_mgr.is_connected("crisis_started", _on_crisis_started):
			time_mgr.connect("crisis_started", _on_crisis_started)

	var event_mgr: Node = _get_autoload("EventManager")
	if event_mgr != null and event_mgr.has_signal("event_triggered"):
		if not event_mgr.is_connected("event_triggered", _on_event_triggered):
			event_mgr.connect("event_triggered", _on_event_triggered)

	var game_mgr: Node = _get_autoload("GameManager")
	if game_mgr != null and game_mgr.has_signal("session_reset"):
		if not game_mgr.is_connected("session_reset", reset_comms):
			game_mgr.connect("session_reset", reset_comms)


func _on_crisis_started() -> void:
	_is_crisis_active = true
	_update_phone_state()
	if current_station == RadioStation.CIVIL_DEFENSE and radio_battery_percent > 0.0:
		emit_civil_defense_broadcast("RADIO_LOCKDOWN_ALERT", false)


func _on_event_triggered(event_id: String, _payload: Dictionary) -> void:
	match event_id:
		"D1_0100_CRISIS_LOCKDOWN":
			_on_crisis_started()
		"D2_1600_TRUNCATED_RADIO":
			if current_station == RadioStation.CIVIL_DEFENSE and radio_battery_percent > 0.0:
				var audio_mgr: Node = _get_autoload("AudioManager")
				if audio_mgr != null and audio_mgr.has_method("set_radio_static"):
					audio_mgr.call("set_radio_static", true, 0.7)
				emit_civil_defense_broadcast("RADIO_TRUNCATED_H36", true)


func _on_minute_passed(total_minutes: int) -> void:
	if _last_processed_minute < 0:
		_last_processed_minute = total_minutes
		return
	var delta_minutes: int = total_minutes - _last_processed_minute
	if delta_minutes <= 0:
		return
	_last_processed_minute = total_minutes

	var iso_override: float = -1.0
	var time_mgr: Node = _get_autoload("TimeManager")
	if time_mgr != null and time_mgr.has_method("get_isolation_hours_elapsed"):
		iso_override = float(time_mgr.call("get_isolation_hours_elapsed"))
		if not bool(time_mgr.get("is_d0")):
			_is_crisis_active = true

	advance_virtual_hours(float(delta_minutes) / 60.0, iso_override)


func _get_autoload(autoload_name: String) -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/" + autoload_name)
