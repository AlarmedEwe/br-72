extends Node
## Global match state machine and session lifecycle controller.
##
## Registered as Autoload singleton `GameManager`.
## Full business logic is implemented in Stage 2 (Trilha 2A / T2A.2).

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


## Resets the session state back to Day 0 (07:00) and notifies listeners.
func start_new_game() -> void:
	current_phase = GamePhase.PHASE_D0_SHOPPING
	is_game_over = false
	is_victory = false
	is_paused = false
	game_over_cause_key = ""
	session_reset.emit()
	phase_changed.emit(current_phase)


## Transitions the game to `new_phase` and emits `phase_changed`.
func set_phase(new_phase: GamePhase) -> void:
	if current_phase == new_phase:
		return
	current_phase = new_phase
	phase_changed.emit(current_phase)


## Sets the global pause state.
func set_paused(paused: bool) -> void:
	if is_paused == paused:
		return
	is_paused = paused
	game_paused_changed.emit(is_paused)


## Toggles the global pause state.
func toggle_pause() -> void:
	set_paused(not is_paused)


## Ends the run in Game Over with a localized cause key (e.g. `GAMEOVER_THIRST`).
func trigger_game_over(cause_key: String) -> void:
	if is_game_over or is_victory:
		return
	is_game_over = true
	game_over_cause_key = cause_key
	set_phase(GamePhase.GAME_OVER)
	game_over_triggered.emit(cause_key)


## Ends the run in Victory upon completing the 72 hours of isolation (D4 01:00).
func trigger_victory() -> void:
	if is_game_over or is_victory:
		return
	is_victory = true
	set_phase(GamePhase.VICTORY_DEMO)
	victory_triggered.emit()


## Returns true while the simulation should advance (not paused, not game over, not victory).
func is_simulation_active() -> bool:
	return not is_paused and not is_game_over and not is_victory
