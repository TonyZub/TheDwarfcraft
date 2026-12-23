class_name BotProfile
extends Resource
## Read-only конфигурация профиля поведения бота (Stage 2 + Stage 5B 5x5x5).

const TRIGGER_NONE: StringName = &""
const TRIGGER_MY_STRIKE_BLOCKED: StringName = &"my_strike_blocked"
const TRIGGER_MY_GUARD_TAUNTED: StringName = &"my_guard_taunted"
const TRIGGER_MY_TAUNT_INTERRUPTED: StringName = &"my_taunt_interrupted"

@export var profile_id: StringName = &""
@export var display_name: String = ""

@export_group("Base Action Weights [strike, guard, taunt]")
@export var weights_both_can_strike: PackedInt32Array = PackedInt32Array([34, 33, 33])
@export var weights_opp_low_sp: PackedInt32Array = PackedInt32Array([40, 0, 60])
@export var weights_self_low_sp: PackedInt32Array = PackedInt32Array([0, 40, 60])

@export_group("One-Round Adaptation")
@export var adapt_trigger: StringName = TRIGGER_NONE
@export var adapt_weights: PackedInt32Array = PackedInt32Array([34, 33, 33])

@export_group("Throwing Axe Weights")
@export var axe_high_weight: int = 45
@export var axe_mid_weight: int = 30
@export var axe_base_weight: int = 15

@export_group("Ale Gulp Weights")
@export var ale_safe_weight: int = 55
@export var ale_need_weight: int = 35
@export var ale_base_weight: int = 10

@export_group("Stone Stance Weights")
@export var stone_critical_weight: int = 40
@export var stone_low_sp_weight: int = 25
@export var stone_base_weight: int = 10

@export_group("Headbutt Weights")
@export var headbutt_high_weight: int = 40
@export var headbutt_mid_weight: int = 25
@export var headbutt_base_weight: int = 10

@export_group("Ancestral Roast Weights")
@export var roast_high_weight: int = 45
@export var roast_mid_weight: int = 30
@export var roast_base_weight: int = 15


static func make_aggressor() -> BotProfile:
	var p: BotProfile = BotProfile.new()
	p.profile_id = &"bot_aggressor"
	p.display_name = "Агрессор"
	p.weights_both_can_strike = PackedInt32Array([55, 20, 25])
	p.weights_opp_low_sp = PackedInt32Array([60, 0, 40])
	p.weights_self_low_sp = PackedInt32Array([0, 45, 55])
	p.adapt_trigger = TRIGGER_MY_STRIKE_BLOCKED
	p.adapt_weights = PackedInt32Array([30, 20, 50])
	p.axe_high_weight = 60
	p.axe_mid_weight = 35
	p.axe_base_weight = 15
	p.ale_safe_weight = 50
	p.ale_need_weight = 35
	p.ale_base_weight = 10
	p.stone_critical_weight = 35
	p.stone_low_sp_weight = 25
	p.stone_base_weight = 10
	p.headbutt_high_weight = 65
	p.headbutt_mid_weight = 40
	p.headbutt_base_weight = 10
	p.roast_high_weight = 45
	p.roast_mid_weight = 30
	p.roast_base_weight = 15
	return p


static func make_defender() -> BotProfile:
	var p: BotProfile = BotProfile.new()
	p.profile_id = &"bot_defender"
	p.display_name = "Защитник"
	p.weights_both_can_strike = PackedInt32Array([25, 50, 25])
	p.weights_opp_low_sp = PackedInt32Array([40, 10, 50])
	p.weights_self_low_sp = PackedInt32Array([0, 60, 40])
	p.adapt_trigger = TRIGGER_MY_GUARD_TAUNTED
	p.adapt_weights = PackedInt32Array([50, 20, 30])
	p.axe_high_weight = 35
	p.axe_mid_weight = 20
	p.axe_base_weight = 15
	p.ale_safe_weight = 65
	p.ale_need_weight = 45
	p.ale_base_weight = 10
	p.stone_critical_weight = 60
	p.stone_low_sp_weight = 35
	p.stone_base_weight = 10
	p.headbutt_high_weight = 30
	p.headbutt_mid_weight = 20
	p.headbutt_base_weight = 10
	p.roast_high_weight = 40
	p.roast_mid_weight = 25
	p.roast_base_weight = 15
	return p


static func make_provoker() -> BotProfile:
	var p: BotProfile = BotProfile.new()
	p.profile_id = &"bot_provoker"
	p.display_name = "Провокатор"
	p.weights_both_can_strike = PackedInt32Array([25, 20, 55])
	p.weights_opp_low_sp = PackedInt32Array([25, 0, 75])
	p.weights_self_low_sp = PackedInt32Array([0, 30, 70])
	p.adapt_trigger = TRIGGER_MY_TAUNT_INTERRUPTED
	p.adapt_weights = PackedInt32Array([20, 55, 25])
	p.axe_high_weight = 45
	p.axe_mid_weight = 30
	p.axe_base_weight = 15
	p.ale_safe_weight = 55
	p.ale_need_weight = 35
	p.ale_base_weight = 10
	p.stone_critical_weight = 40
	p.stone_low_sp_weight = 25
	p.stone_base_weight = 10
	p.headbutt_high_weight = 40
	p.headbutt_mid_weight = 25
	p.headbutt_base_weight = 10
	p.roast_high_weight = 65
	p.roast_mid_weight = 40
	p.roast_base_weight = 15
	return p
