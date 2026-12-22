class_name CombatantState
extends RefCounted
## Изменяемое в ходе дуэли состояние одного бойца (Core Lab + Stage 2 Variation).

var actor_id: StringName = &""
var display_name: String = ""
var stats: DwarfStats = null
var hp: int = 0
var stamina: int = 0
var ability_id: StringName = &""
var ability_max_charges: int = 0
var ability_charges: int = 0
var next_available_round: int = 1
var passive_ids: Array[StringName] = []
var profile: DwarfProfile = null


func _init(
	p_actor_id: StringName = &"",
	p_display_name: String = "",
	p_stats: DwarfStats = null,
	p_hp: int = 0,
	p_stamina: int = 0,
	p_ability_id: StringName = &"",
	p_ability_max_charges: int = 0,
	p_ability_charges: int = 0,
	p_next_available_round: int = 1,
	p_passive_ids: Array[StringName] = [],
	p_profile: DwarfProfile = null
) -> void:
	actor_id = p_actor_id
	display_name = p_display_name
	stats = p_stats if p_stats != null else DwarfStats.new()
	hp = p_hp
	stamina = p_stamina
	ability_id = p_ability_id
	ability_max_charges = p_ability_max_charges
	ability_charges = p_ability_charges
	next_available_round = maxi(1, p_next_available_round)
	passive_ids = p_passive_ids.duplicate()
	profile = p_profile


func is_alive() -> bool:
	return hp > 0


func has_ability() -> bool:
	return ability_id != &""


func has_passive(passive_id: StringName) -> bool:
	return passive_id != &"" and passive_ids.has(passive_id)


func get_cooldown_remaining(current_round: int) -> int:
	return maxi(0, next_available_round - current_round)


func clone() -> CombatantState:
	var stats_copy: DwarfStats = stats.clone() if stats != null else DwarfStats.new()
	var profile_copy: DwarfProfile = profile.clone() if profile != null else null
	return CombatantState.new(
		actor_id,
		display_name,
		stats_copy,
		hp,
		stamina,
		ability_id,
		ability_max_charges,
		ability_charges,
		next_available_round,
		passive_ids.duplicate(),
		profile_copy
	)
