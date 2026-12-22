class_name CareerState
extends RefCounted
## Состояние карьеры текущего активного (или ожидающего выбора наследия) дварфа.

enum Outcome {
	ACTIVE,
	CHAMPION,
	RETIRED,
}

var career_id: String = ""
var outcome: Outcome = Outcome.ACTIVE
var profile: DwarfProfile = null
var stats: CareerStats = null
var recorded_duel_ids: Array[String] = []

# Вычисляемые итоги (пересчитываются при переходе в CHAMPION/RETIRED и при from_dict)
var recommended_slot: StringName = &""
var recommended_reason_code: StringName = &""
var title_id: StringName = &""
var career_title: String = ""
var career_epitaph: String = ""
var favorite_action: StringName = &""


func _init() -> void:
	stats = CareerStats.new()


func is_finished() -> bool:
	return outcome != Outcome.ACTIVE


func is_champion() -> bool:
	return outcome == Outcome.CHAMPION


func has_recorded_duel(duel_id: String) -> bool:
	return not duel_id.is_empty() and recorded_duel_ids.has(duel_id)


func get_generation() -> int:
	return profile.generation if profile != null else 1


static func outcome_to_string(p_outcome: Outcome) -> String:
	match p_outcome:
		Outcome.CHAMPION:
			return "champion"
		Outcome.RETIRED:
			return "retired"
		_:
			return "active"


static func outcome_from_string(raw: String) -> Outcome:
	match raw:
		"champion":
			return Outcome.CHAMPION
		"retired":
			return Outcome.RETIRED
		_:
			return Outcome.ACTIVE


static func is_valid_outcome_string(raw: String) -> bool:
	return raw == "active" or raw == "champion" or raw == "retired"


func refresh_computed_summary() -> void:
	if stats == null:
		stats = CareerStats.new()
	favorite_action = CareerEvaluator.compute_favorite_action(stats)
	recommended_slot = CareerEvaluator.compute_recommended_slot(stats)
	recommended_reason_code = CareerEvaluator.compute_recommended_reason_code(stats, recommended_slot)
	if is_finished():
		var title_info: Dictionary = CareerEvaluator.evaluate_title_by_flags(
			true,
			is_champion(),
			stats,
			recommended_slot
		)
		title_id = title_info.get("title_id", &"") as StringName
		career_title = str(title_info.get("career_title", ""))
		career_epitaph = str(title_info.get("career_epitaph", ""))
	else:
		title_id = &""
		career_title = ""
		career_epitaph = ""


func clone() -> CareerState:
	var copy: CareerState = CareerState.new()
	copy.career_id = career_id
	copy.outcome = outcome
	copy.profile = profile.clone() if profile != null else null
	copy.stats = stats.clone() if stats != null else CareerStats.new()
	copy.recorded_duel_ids = recorded_duel_ids.duplicate()
	copy.recommended_slot = recommended_slot
	copy.recommended_reason_code = recommended_reason_code
	copy.title_id = title_id
	copy.career_title = career_title
	copy.career_epitaph = career_epitaph
	copy.favorite_action = favorite_action
	return copy


func to_dict() -> Dictionary:
	var ids_copy: Array[String] = recorded_duel_ids.duplicate()
	return {
		"career_id": career_id,
		"outcome": outcome_to_string(outcome),
		"profile": profile.to_dict() if profile != null else {},
		"stats": stats.to_dict() if stats != null else CareerStats.new().to_dict(),
		"recorded_duel_ids": ids_copy,
	}


static func from_dict(
	data: Dictionary,
	catalog: DwarfPartCatalog,
	config: BalanceConfig
) -> CareerState:
	if data.is_empty() or catalog == null:
		return null

	var career_id_raw: Variant = data.get("career_id", "")
	var outcome_raw: Variant = data.get("outcome", "")
	var profile_raw: Variant = data.get("profile", null)
	var stats_raw: Variant = data.get("stats", null)
	var ids_raw: Variant = data.get("recorded_duel_ids", [])

	if not (career_id_raw is String) or not (outcome_raw is String):
		return null
	if not is_valid_outcome_string(outcome_raw as String):
		return null
	if not (profile_raw is Dictionary) or not (stats_raw is Dictionary) or not (ids_raw is Array):
		return null

	var loaded_profile: DwarfProfile = DwarfProfile.from_dict(profile_raw as Dictionary, catalog, config)
	if loaded_profile == null:
		return null

	var loaded_stats: CareerStats = CareerStats.from_dict(stats_raw as Dictionary)
	if loaded_stats == null:
		return null

	var loaded_ids: Array[String] = []
	for item: Variant in (ids_raw as Array):
		if not (item is String):
			return null
		loaded_ids.append(item as String)

	var state: CareerState = CareerState.new()
	state.career_id = career_id_raw as String
	state.outcome = outcome_from_string(outcome_raw as String)
	state.profile = loaded_profile
	state.stats = loaded_stats
	state.recorded_duel_ids = loaded_ids

	if state.is_finished():
		state.refresh_computed_summary()
	return state
