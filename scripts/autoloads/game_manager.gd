extends Node
## Global match state machine and session lifecycle controller.
##
## Registered as Autoload singleton `GameManager`.
## Manages canonical game phases (`PHASE_D0_SHOPPING`, `PHASE_72H_SURVIVAL`, `GAME_OVER`,
## `VICTORY_DEMO`), global pause synchronized with `SceneTree.paused`, localized Game Over
## cause tracking, and clean session resets across all autoloads and systems.

enum GamePhase {
	PHASE_D0_SHOPPING,
	PHASE_72H_SURVIVAL,
	GAME_OVER,
	VICTORY_DEMO,
}

signal phase_changed(new_phase: GamePhase)
signal game_paused_changed(is_paused: bool)
signal game_over_triggered(cause_key: String)
signal victory_triggered()
signal session_reset()

var current_phase: GamePhase = GamePhase.PHASE_D0_SHOPPING
var is_game_over: bool = false
var is_victory: bool = false
var is_paused: bool = false
var game_over_cause_key: String = ""

## Synchronized alias for `game_over_cause_key` (localized i18n key such as `GAMEOVER_THIRST`).
var game_over_reason_key: String:
	get:
		return game_over_cause_key
	set(value):
		game_over_cause_key = value


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	call_deferred("_connect_autoload_signals")


## Resets the session state back to Day 0 (07:00) and notifies all listeners.
func start_new_game() -> void:
	reset_session()


## Alias for `start_new_game()`.
func start_new_session() -> void:
	start_new_game()


## Resets all session flags, unpauses the SceneTree, restores `PHASE_D0_SHOPPING`,
## and emits `session_reset` and `phase_changed`.
func reset_session() -> void:
	var was_paused: bool = is_paused

	current_phase = GamePhase.PHASE_D0_SHOPPING
	is_game_over = false
	is_victory = false
	is_paused = false
	game_over_cause_key = ""

	if get_tree() != null:
		get_tree().paused = false

	if was_paused:
		game_paused_changed.emit(false)

	session_reset.emit()
	phase_changed.emit(current_phase)


## Transitions the game to `new_phase` and emits `phase_changed`.
func set_phase(new_phase: GamePhase) -> void:
	if current_phase == new_phase:
		return
	current_phase = new_phase
	phase_changed.emit(current_phase)


## Sets the global pause state and synchronizes `get_tree().paused`.
func set_paused(paused: bool) -> void:
	if paused and (is_game_over or is_victory):
		return
	var changed: bool = is_paused != paused
	is_paused = paused
	if get_tree() != null:
		get_tree().paused = is_paused
	if changed:
		game_paused_changed.emit(is_paused)


## Toggles the global pause state.
func toggle_pause() -> void:
	set_paused(not is_paused)


## Ends the run in Game Over with a localized cause key (e.g. `GAMEOVER_THIRST`).
func trigger_game_over(cause_key: String) -> void:
	if is_game_over or is_victory:
		return
	var was_paused: bool = is_paused
	is_game_over = true
	is_paused = false
	game_over_cause_key = cause_key if not cause_key.is_empty() else "GAMEOVER_TITLE"

	if get_tree() != null:
		get_tree().paused = false
	if was_paused:
		game_paused_changed.emit(false)

	set_phase(GamePhase.GAME_OVER)
	game_over_triggered.emit(game_over_cause_key)


## Ends the run in Victory upon completing the 72 hours of isolation (D4 01:00).
func trigger_victory() -> void:
	if is_game_over or is_victory:
		return
	var was_paused: bool = is_paused
	is_victory = true
	is_paused = false

	if get_tree() != null:
		get_tree().paused = false
	if was_paused:
		game_paused_changed.emit(false)

	set_phase(GamePhase.VICTORY_DEMO)
	victory_triggered.emit()


## Returns the localized text for the recorded Game Over cause key.
func get_localized_game_over_cause() -> String:
	if game_over_cause_key.is_empty():
		return ""
	return tr(game_over_cause_key)


## Returns true while the simulation should advance (not paused, not game over, not victory).
func is_simulation_active() -> bool:
	return not is_paused and not is_game_over and not is_victory


func _connect_autoload_signals() -> void:
	var time_mgr: Node = get_node_or_null("/root/TimeManager")
	if time_mgr != null and time_mgr.has_signal("crisis_started"):
		if not time_mgr.is_connected("crisis_started", _on_crisis_started):
			time_mgr.connect("crisis_started", _on_crisis_started)


func _on_crisis_started() -> void:
	if is_game_over or is_victory:
		return
	set_phase(GamePhase.PHASE_72H_SURVIVAL)
