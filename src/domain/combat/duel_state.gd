class_name DuelState
extends RefCounted
## Полный публичный снимок состояния дуэли.
## Никогда не содержит скрытый выбор текущего раунда.

enum Outcome {
	NONE,
	WINNER_A,
	WINNER_B,
	DRAW,
}

enum EndReason {
	NONE,
	KO,
	DOUBLE_KO,
	ROUND_LIMIT_HP_RATIO,
	ROUND_LIMIT_DRAW,
}

var duel_id: String = ""
var round_index: int = 1
var fighter_a: CombatantState = null
var fighter_b: CombatantState = null
var finished: bool = false
var outcome: Outcome = Outcome.NONE
var end_reason: EndReason = EndReason.NONE
var ruleset_version: String = ""
var rage_bonus_damage: int = 0
var history: Array[RoundHistoryEntry] = []


func get_fighter(actor_id: StringName) -> CombatantState:
	if fighter_a != null and fighter_a.actor_id == actor_id:
		return fighter_a
	if fighter_b != null and fighter_b.actor_id == actor_id:
		return fighter_b
	return null


func get_opponent(actor_id: StringName) -> CombatantState:
	if fighter_a != null and fighter_a.actor_id == actor_id:
		return fighter_b
	if fighter_b != null and fighter_b.actor_id == actor_id:
		return fighter_a
	return null


func clone() -> DuelState:
	var copy: DuelState = DuelState.new()
	copy.duel_id = duel_id
	copy.round_index = round_index
	copy.fighter_a = fighter_a.clone() if fighter_a != null else null
	copy.fighter_b = fighter_b.clone() if fighter_b != null else null
	copy.finished = finished
	copy.outcome = outcome
	copy.end_reason = end_reason
	copy.ruleset_version = ruleset_version
	copy.rage_bonus_damage = rage_bonus_damage
	var history_copy: Array[RoundHistoryEntry] = []
	for entry: RoundHistoryEntry in history:
		history_copy.append(entry.clone())
	copy.history = history_copy
	return copy
