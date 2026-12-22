class_name CombatActions
extends RefCounted
## Идентификаторы действий боевой системы (Core Lab v0.2-core-lab).

const STRIKE: StringName = &"strike"
const GUARD: StringName = &"guard"
const TAUNT: StringName = &"taunt"
const PASS: StringName = &"pass"

const SELECTABLE_BASE: Array[StringName] = [STRIKE, GUARD, TAUNT]


static func is_selectable(action_id: StringName) -> bool:
	return action_id == STRIKE or action_id == GUARD or action_id == TAUNT


static func is_valid_command_action(action_id: StringName) -> bool:
	return is_selectable(action_id) or action_id == PASS
