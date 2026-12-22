class_name RoundHistoryEntry
extends RefCounted
## Запись о завершённом раунде в открытой истории дуэли.

var round_index: int = 0
var action_a: StringName = &""
var action_b: StringName = &""
var summary_code: StringName = &""


func _init(
	p_round_index: int = 0,
	p_action_a: StringName = &"",
	p_action_b: StringName = &"",
	p_summary_code: StringName = &""
) -> void:
	round_index = p_round_index
	action_a = p_action_a
	action_b = p_action_b
	summary_code = p_summary_code


func clone() -> RoundHistoryEntry:
	return RoundHistoryEntry.new(round_index, action_a, action_b, summary_code)
