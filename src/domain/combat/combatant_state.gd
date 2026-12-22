class_name CombatantState
extends RefCounted
## Изменяемое в ходе дуэли состояние одного бойца.

var actor_id: StringName = &""
var display_name: String = ""
var stats: DwarfStats = null
var hp: int = 0
var stamina: int = 0


func _init(
	p_actor_id: StringName = &"",
	p_display_name: String = "",
	p_stats: DwarfStats = null,
	p_hp: int = 0,
	p_stamina: int = 0
) -> void:
	actor_id = p_actor_id
	display_name = p_display_name
	stats = p_stats if p_stats != null else DwarfStats.new()
	hp = p_hp
	stamina = p_stamina


func is_alive() -> bool:
	return hp > 0


func clone() -> CombatantState:
	var stats_copy: DwarfStats = stats.clone() if stats != null else DwarfStats.new()
	return CombatantState.new(actor_id, display_name, stats_copy, hp, stamina)
