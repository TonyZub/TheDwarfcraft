class_name DuelEvent
extends RefCounted
## Машиночитаемое событие разрешения раунда для Presentation, тестов и логов.

const TYPE_ACTION_REVEALED: StringName = &"action_revealed"
const TYPE_STAMINA_SPENT: StringName = &"stamina_spent"
const TYPE_ABILITY_USED: StringName = &"ability_used"
const TYPE_ACTION_INTERRUPTED: StringName = &"action_interrupted"
const TYPE_ATTACK_BLOCKED: StringName = &"attack_blocked"
const TYPE_DAMAGE_DEALT: StringName = &"damage_dealt"
const TYPE_HP_RESTORED: StringName = &"hp_restored"
const TYPE_STAMINA_RESTORED: StringName = &"stamina_restored"
const TYPE_STATUS_APPLIED: StringName = &"status_applied"
const TYPE_TIMEOUT_PASS: StringName = &"timeout_pass"
const TYPE_DUEL_ENDED: StringName = &"duel_ended"

const DAMAGE_NONE: StringName = &""
const DAMAGE_PHYSICAL: StringName = &"physical"
const DAMAGE_MENTAL: StringName = &"mental"

# Базовые коды причин (Core Lab)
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

# Активные способности (Stage 2)
const REASON_THROWING_AXE_HIT: StringName = &"throwing_axe_hit"
const REASON_THROWING_AXE_PIERCES_GUARD: StringName = &"throwing_axe_pierces_guard"
const REASON_THROWING_AXE_INTERRUPTS_TAUNT: StringName = &"throwing_axe_interrupts_taunt"
const REASON_THROWING_AXE_INTERRUPTS_ALE: StringName = &"throwing_axe_interrupts_ale"
const REASON_THROWING_AXE_CLASH: StringName = &"throwing_axe_clash"
const REASON_STRIKE_INTERRUPTS_AXE: StringName = &"strike_interrupts_axe"

const REASON_ALE_GULP_HEAL: StringName = &"ale_gulp_heal"
const REASON_ALE_GULP_SP: StringName = &"ale_gulp_sp"
const REASON_ALE_IGNORES_TAUNT: StringName = &"ale_ignores_taunt"
const REASON_STRIKE_INTERRUPTS_ALE: StringName = &"strike_interrupts_ale"

const REASON_STONE_STANCE_BLOCKS_STRIKE: StringName = &"stone_stance_blocks_strike"
const REASON_STONE_STANCE_BLOCKS_TAUNT: StringName = &"stone_stance_blocks_taunt"
const REASON_STONE_STANCE_BLOCKS_AXE: StringName = &"stone_stance_blocks_axe"
const REASON_STONE_STANCE_WASTED: StringName = &"stone_stance_wasted"

# Пассивы (Stage 2)
const REASON_PASSIVE_THICK_SKULL: StringName = &"passive_thick_skull"
const REASON_PASSIVE_RAM_CLASH: StringName = &"passive_ram_clash"
const REASON_PASSIVE_IRON_STANCE: StringName = &"passive_iron_stance"
const REASON_PASSIVE_HECKLER_SP: StringName = &"passive_heckler_sp"
const REASON_PASSIVE_STEADY_PEG: StringName = &"passive_steady_peg"
const REASON_PASSIVE_SECOND_WIND: StringName = &"passive_second_wind"

# Активные способности (Stage 5B: headbutt, ancestral_roast)
const REASON_HEADBUTT_SELF_COST: StringName = &"headbutt_self_cost"
const REASON_HEADBUTT_HIT: StringName = &"headbutt_hit"
const REASON_HEADBUTT_OVERPOWERS_STRIKE: StringName = &"headbutt_overpowers_strike"
const REASON_HEADBUTT_INTERRUPTS_TAUNT: StringName = &"headbutt_interrupts_taunt"
const REASON_HEADBUTT_INTERRUPTS_AXE: StringName = &"headbutt_interrupts_axe"
const REASON_HEADBUTT_INTERRUPTS_ALE: StringName = &"headbutt_interrupts_ale"
const REASON_HEADBUTT_INTERRUPTS_ROAST: StringName = &"headbutt_interrupts_roast"
const REASON_HEADBUTT_CLASH: StringName = &"headbutt_clash"
const REASON_GUARD_BLOCKS_HEADBUTT: StringName = &"guard_blocks_headbutt"
const REASON_STONE_STANCE_BLOCKS_HEADBUTT: StringName = &"stone_stance_blocks_headbutt"

const REASON_ROAST_HIT: StringName = &"roast_hit"
const REASON_ROAST_PIERCES_GUARD: StringName = &"roast_pierces_guard"
const REASON_ROAST_PIERCES_STONE_STANCE: StringName = &"roast_pierces_stone_stance"
const REASON_ROAST_INTERRUPTS_TAUNT: StringName = &"roast_interrupts_taunt"
const REASON_ROAST_CLASH: StringName = &"roast_clash"
const REASON_ANCESTRAL_ROAST_DRAIN: StringName = &"ancestral_roast_drain"
const REASON_STRIKE_INTERRUPTS_ROAST: StringName = &"strike_interrupts_roast"
const REASON_THROWING_AXE_INTERRUPTS_ROAST: StringName = &"throwing_axe_interrupts_roast"
const REASON_ALE_IGNORES_ROAST: StringName = &"ale_ignores_roast"

# Пассивы (Stage 5B)
const REASON_PASSIVE_CANDLE_FOCUS: StringName = &"passive_candle_focus"
const REASON_PASSIVE_ROYAL_BOAST: StringName = &"passive_royal_boast"
const REASON_PASSIVE_OPENING_LUNGE: StringName = &"passive_opening_lunge"
const REASON_PASSIVE_GRIT_GUARD: StringName = &"passive_grit_guard"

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
