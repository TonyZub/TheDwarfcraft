class_name AncestorRecord
extends RefCounted
## Хронологическая запись завершившего карьеру предка династии (stage3-career.md §6.1).

var dwarf_id: String = ""
var display_name: String = ""
var generation: int = 1
var head_part_id: StringName = &""
var torso_part_id: StringName = &""
var legs_part_id: StringName = &""
var inherited_slot: StringName = &""
var inherited_part_id: StringName = &""
var parent_display_name: String = ""
var passed_slot: StringName = &""
var passed_part_id: StringName = &""
var outcome: StringName = &""
var wins: int = 0
var losses: int = 0
var draws: int = 0
var total_rounds: int = 0
var recommended_slot: StringName = &""
var title_id: StringName = &""
var career_title: String = ""
var career_epitaph: String = ""
var favorite_action: StringName = &""


func clone() -> AncestorRecord:
	var copy: AncestorRecord = AncestorRecord.new()
	copy.dwarf_id = dwarf_id
	copy.display_name = display_name
	copy.generation = generation
	copy.head_part_id = head_part_id
	copy.torso_part_id = torso_part_id
	copy.legs_part_id = legs_part_id
	copy.inherited_slot = inherited_slot
	copy.inherited_part_id = inherited_part_id
	copy.parent_display_name = parent_display_name
	copy.passed_slot = passed_slot
	copy.passed_part_id = passed_part_id
	copy.outcome = outcome
	copy.wins = wins
	copy.losses = losses
	copy.draws = draws
	copy.total_rounds = total_rounds
	copy.recommended_slot = recommended_slot
	copy.title_id = title_id
	copy.career_title = career_title
	copy.career_epitaph = career_epitaph
	copy.favorite_action = favorite_action
	return copy


func to_dict() -> Dictionary:
	return {
		"dwarf_id": dwarf_id,
		"display_name": display_name,
		"generation": generation,
		"head_part_id": String(head_part_id),
		"torso_part_id": String(torso_part_id),
		"legs_part_id": String(legs_part_id),
		"inherited_slot": String(inherited_slot),
		"inherited_part_id": String(inherited_part_id),
		"parent_display_name": parent_display_name,
		"passed_slot": String(passed_slot),
		"passed_part_id": String(passed_part_id),
		"outcome": String(outcome),
		"wins": wins,
		"losses": losses,
		"draws": draws,
		"total_rounds": total_rounds,
		"recommended_slot": String(recommended_slot),
		"title_id": String(title_id),
		"career_title": career_title,
		"career_epitaph": career_epitaph,
		"favorite_action": String(favorite_action),
	}


static func from_dict(data: Dictionary) -> AncestorRecord:
	if data.is_empty():
		return null

	var rec: AncestorRecord = AncestorRecord.new()
	var str_keys: Array[String] = [
		"dwarf_id", "display_name", "head_part_id", "torso_part_id", "legs_part_id",
		"inherited_slot", "inherited_part_id", "parent_display_name",
		"passed_slot", "passed_part_id", "outcome", "recommended_slot",
		"title_id", "career_title", "career_epitaph", "favorite_action",
	]
	for k: String in str_keys:
		if data.has(k) and not (data[k] is String):
			return null

	var num_keys: Array[String] = ["generation", "wins", "losses", "draws", "total_rounds"]
	for k: String in num_keys:
		if data.has(k) and not _is_number(data[k]):
			return null

	rec.dwarf_id = str(data.get("dwarf_id", ""))
	rec.display_name = str(data.get("display_name", ""))
	rec.generation = int(data.get("generation", 1))
	if rec.generation < 1:
		return null
	rec.head_part_id = StringName(str(data.get("head_part_id", "")))
	rec.torso_part_id = StringName(str(data.get("torso_part_id", "")))
	rec.legs_part_id = StringName(str(data.get("legs_part_id", "")))
	rec.inherited_slot = StringName(str(data.get("inherited_slot", "")))
	rec.inherited_part_id = StringName(str(data.get("inherited_part_id", "")))
	rec.parent_display_name = str(data.get("parent_display_name", ""))
	rec.passed_slot = StringName(str(data.get("passed_slot", "")))
	rec.passed_part_id = StringName(str(data.get("passed_part_id", "")))
	rec.outcome = StringName(str(data.get("outcome", "")))
	rec.wins = maxi(0, int(data.get("wins", 0)))
	rec.losses = maxi(0, int(data.get("losses", 0)))
	rec.draws = maxi(0, int(data.get("draws", 0)))
	rec.total_rounds = maxi(0, int(data.get("total_rounds", 0)))
	rec.recommended_slot = StringName(str(data.get("recommended_slot", "")))
	rec.title_id = StringName(str(data.get("title_id", "")))
	rec.career_title = str(data.get("career_title", ""))
	rec.career_epitaph = str(data.get("career_epitaph", ""))
	rec.favorite_action = StringName(str(data.get("favorite_action", "")))
	return rec


static func _is_number(value: Variant) -> bool:
	var t: int = typeof(value)
	return t == TYPE_INT or t == TYPE_FLOAT
