class_name DuelEvent
extends RefCounted
## Машиночитаемое событие разрешения раунда для Presentation, тестов и логов.

const TYPE_ACTION_REVEALED: StringName = &"action_revealed"
const TYPE_STAMINA_SPENT: StringName = &"stamina_spent"
const TYPE_ACTION_INTERRUPTED: StringName = &"action_interrupted"
const TYPE_ATTACK_BLOCKED: StringName = &"attack_blocked"
const TYPE_DAMAGE_DEALT: StringName = &"damage_dealt"
const TYPE_STAMINA_RESTORED: StringName = &"stamina_restored"
const TYPE_STATUS_APPLIED: StringName = &"status_applied"
const TYPE_TIMEOUT_PASS: StringName = &"timeout_pass"
const TYPE_DUEL_ENDED: StringName = &"duel_ended"

const DAMAGE_NONE: StringName = &""
const DAMAGE_PHYSICAL: StringName = &"physical"
const DAMAGE_MENTAL: StringName = &"mental"

const REASON_STRIKE_HIT: StringName = &"strike_hit"
const REASON_STRIKE_INTERRUPTS_TAUNT: StringName = &"strike_interrupts_taunt"
const REASON_STRIKE_CLASH: StringName = &"strike_clash"
const REASON_TAUNT_HIT: StringName = &"taunt_hit"
const REASON_TAUNT_CLASH: StringName = &"taunt_clash"
const REASON_GUARD_BLOCKS_STRIKE: StringName = &"guard_blocks_strike"
const REASON_GUARD_COUNTER: StringName = &"guard_counter"
const REASON_GUARD_BONUS: StringName = &"guard_bonus"
const REASON_BASE_REGEN: StringName = &"base_regen"
const REASON_RAGE: StringName = &"rage"
const REASON_TIMEOUT: StringName = &"timeout"
const REASON_KO: StringName = &"ko"
const REASON_DOUBLE_KO: StringName = &"double_ko"
const REASON_ROUND_LIMIT_HP_RATIO: StringName = &"round_limit_hp_ratio"
const REASON_ROUND_LIMIT_DRAW: StringName = &"round_limit_draw"

var type: StringName = &""
var actor_id: StringName = &""
var target_id: StringName = &""
var value: int = 0
var damage_type: StringName = DAMAGE_NONE
var reason: StringName = &""


func _init(
	p_type: StringName = &"",
	p_actor_id: StringName = &"",
	p_target_id: StringName = &"",
	p_value: int = 0,
	p_damage_type: StringName = DAMAGE_NONE,
	p_reason: StringName = &""
) -> void:
	type = p_type
	actor_id = p_actor_id
	target_id = p_target_id
	value = p_value
	damage_type = p_damage_type
	reason = p_reason
