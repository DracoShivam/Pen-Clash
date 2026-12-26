extends Node
## Autoload "Events": the game's signal bus. Gameplay emits, presentation listens.
## Nothing in game/core may call into feel, UI or audio directly - emit here instead.
## On network clients these are re-emitted from host messages, so listeners work unchanged.

# --- Match flow -----------------------------------------------------------------
signal match_started(match_controller: MatchController)
signal round_started(round_index: int)
signal turn_started(player_index: int, turn_number: int)
## Live aim while a player drags (for previews, spectators, HUD).
signal aim_changed(player_index: int, yaw: float, power01: float, spin: float)
signal pen_launched(player_index: int, power01: float)
signal pen_repositioned(player_index: int, position: Vector3)
## All pens stopped; the shot is over.
signal resolve_finished()
## Somebody got a point. In some game modes this happens many times per round.
signal score_changed(scores: PackedInt32Array)
## winner_index is -1 for a draw (both pens out).
signal round_ended(winner_index: int, scores: PackedInt32Array)
signal match_ended(winner_index: int, scores: PackedInt32Array)
signal sudden_death_started()

# --- Physics moments ------------------------------------------------------------
signal impact(info: ImpactInfo)
## Pen centre crossed the edge: it is going over.
signal pen_ring_out(player_index: int, position: Vector3)
signal pen_fell(player_index: int)
## A pen went over the edge during the protected opening turn(s): no knockout, it was
## put back on the table at `position` (see MatchRules.no_knockout_turns).
signal pen_rescued(player_index: int, position: Vector3)

## A knocked-out pen came back at its spawn because the game mode plays on (GameMode).
signal pen_respawned(player_index: int, position: Vector3)

# --- UI / meta ------------------------------------------------------------------
## kind: &"click", &"confirm", &"back", &"error", &"tick"
signal ui_sound(kind: StringName)
signal coins_changed(total: int)
signal item_unlocked(item_id: StringName)
## Any module may report analytics; a provider can be plugged in later.
signal analytics_event(event_name: StringName, props: Dictionary)
## Tuning values were changed live (tuning panel / remote config).
signal tuning_changed()
