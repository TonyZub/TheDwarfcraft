class_name ActionCommand
extends RefCounted
## Команда выбора действия одного бойца на конкретный раунд дуэли.

var duel_id: String = ""
var round_index: int = 0
var actor_id: StringName = &""
var action_id: StringName = &""


func _init(
	p_duel_id: String = "",
	p_round_index: int = 0,
	p_actor_id: StringName = &"",
	p_action_id: StringName = &""
) -> void:
	duel_id = p_duel_id
	round_index = p_round_index
	actor_id = p_actor_id
	action_id = p_action_id


func clone() -> ActionCommand:
	return ActionCommand.new(duel_id, round_index, actor_id, action_id)
