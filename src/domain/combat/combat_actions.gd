class_name CombatActions
extends RefCounted
## Идентификаторы действий боевой системы (Core Lab + Stage 2 + Stage 5B 5x5x5).

const STRIKE: StringName = &"strike"
const GUARD: StringName = &"guard"
const TAUNT: StringName = &"taunt"
const PASS: StringName = &"pass"

const THROWING_AXE: StringName = &"throwing_axe"
const ALE_GULP: StringName = &"ale_gulp"
const STONE_STANCE: StringName = &"stone_stance"
const HEADBUTT: StringName = &"headbutt"
const ANCESTRAL_ROAST: StringName = &"ancestral_roast"

const SELECTABLE_BASE: Array[StringName] = [STRIKE, GUARD, TAUNT]
const SELECTABLE_ABILITIES: Array[StringName] = [
	THROWING_AXE,
	ALE_GULP,
	STONE_STANCE,
	HEADBUTT,
	ANCESTRAL_ROAST,
]


static func is_base_action(action_id: StringName) -> bool:
	return action_id == STRIKE or action_id == GUARD or action_id == TAUNT


static func is_ability_action(action_id: StringName) -> bool:
	return (
		action_id == THROWING_AXE
		or action_id == ALE_GULP
		or action_id == STONE_STANCE
		or action_id == HEADBUTT
		or action_id == ANCESTRAL_ROAST
	)


static func is_selectable(action_id: StringName) -> bool:
	return is_base_action(action_id) or is_ability_action(action_id)


static func is_valid_command_action(action_id: StringName) -> bool:
	return is_selectable(action_id) or action_id == PASS
