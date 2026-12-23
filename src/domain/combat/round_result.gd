class_name RoundResult
extends RefCounted
## Итог вызова CombatResolver.resolve_round().

const ERR_NONE: StringName = &""
const ERR_DUEL_FINISHED: StringName = &"duel_finished"
const ERR_INVALID_DUEL_ID: StringName = &"invalid_duel_id"
const ERR_ROUND_MISMATCH: StringName = &"round_mismatch"
const ERR_INVALID_ACTOR: StringName = &"invalid_actor"
const ERR_INVALID_ACTION: StringName = &"invalid_action"
const ERR_INSUFFICIENT_STAMINA: StringName = &"insufficient_stamina"
const ERR_INSUFFICIENT_HP: StringName = &"insufficient_hp"
const ERR_ABILITY_NOT_OWNED: StringName = &"ability_not_owned"
const ERR_NO_ABILITY_CHARGES: StringName = &"no_ability_charges"
const ERR_ABILITY_ON_COOLDOWN: StringName = &"ability_on_cooldown"

var ok: bool = false
var error_code: StringName = ERR_NONE
var resolved_round_index: int = 0
var action_a: ActionCommand = null
var action_b: ActionCommand = null
var next_state: DuelState = null
var events: Array[DuelEvent] = []
var duel_finished: bool = false
var outcome: DuelState.Outcome = DuelState.Outcome.NONE
var end_reason: DuelState.EndReason = DuelState.EndReason.NONE


static func make_error(
	p_error_code: StringName,
	p_round_index: int = 0,
	p_action_a: ActionCommand = null,
	p_action_b: ActionCommand = null
) -> RoundResult:
	var result: RoundResult = RoundResult.new()
	result.ok = false
	result.error_code = p_error_code
	result.resolved_round_index = p_round_index
	result.action_a = p_action_a.clone() if p_action_a != null else null
	result.action_b = p_action_b.clone() if p_action_b != null else null
	result.next_state = null
	result.events = []
	result.duel_finished = false
	result.outcome = DuelState.Outcome.NONE
	result.end_reason = DuelState.EndReason.NONE
	return result
