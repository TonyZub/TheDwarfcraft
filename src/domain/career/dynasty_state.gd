class_name DynastyState
extends RefCounted
## Корневой снимок состояния династии (соответствует user://career_save.json, schema_version = 1).

var schema_version: int = 1
var ruleset_version: String = "0.4-career"
var next_seed: int = 1
var duel_counter: int = 0
var active_career: CareerState = null
var ancestors: Array[AncestorRecord] = []


func clone() -> DynastyState:
	var copy: DynastyState = DynastyState.new()
	copy.schema_version = schema_version
	copy.ruleset_version = ruleset_version
	copy.next_seed = next_seed
	copy.duel_counter = duel_counter
	copy.active_career = active_career.clone() if active_career != null else null
	var ancestors_copy: Array[AncestorRecord] = []
	for rec: AncestorRecord in ancestors:
		if rec != null:
			ancestors_copy.append(rec.clone())
	copy.ancestors = ancestors_copy
	return copy


func to_dict() -> Dictionary:
	var serialized_ancestors: Array[Dictionary] = []
	for rec: AncestorRecord in ancestors:
		if rec != null:
			serialized_ancestors.append(rec.to_dict())
	return {
		"schema_version": schema_version,
		"ruleset_version": ruleset_version,
		"next_seed": next_seed,
		"duel_counter": duel_counter,
		"active_career": active_career.to_dict() if active_career != null else {},
		"ancestors": serialized_ancestors,
	}


static func from_dict(
	data: Dictionary,
	catalog: DwarfPartCatalog,
	config: BalanceConfig
) -> DynastyState:
	if data.is_empty() or catalog == null:
		return null

	var schema_raw: Variant = data.get("schema_version", null)
	var ruleset_raw: Variant = data.get("ruleset_version", "")
	var next_seed_raw: Variant = data.get("next_seed", 1)
	var duel_counter_raw: Variant = data.get("duel_counter", 0)
	var career_raw: Variant = data.get("active_career", null)
	var ancestors_raw: Variant = data.get("ancestors", [])

	if not _is_number(schema_raw) or not _is_number(next_seed_raw) or not _is_number(duel_counter_raw):
		return null
	if not (ruleset_raw is String):
		return null
	if not (career_raw is Dictionary) or not (ancestors_raw is Array):
		return null

	var loaded_career: CareerState = CareerState.from_dict(career_raw as Dictionary, catalog, config)
	if loaded_career == null:
		return null

	var loaded_ancestors: Array[AncestorRecord] = []
	for item: Variant in (ancestors_raw as Array):
		if not (item is Dictionary):
			return null
		var rec: AncestorRecord = AncestorRecord.from_dict(item as Dictionary)
		if rec == null:
			return null
		loaded_ancestors.append(rec)

	var state: DynastyState = DynastyState.new()
	state.schema_version = int(schema_raw)
	state.ruleset_version = ruleset_raw as String
	state.next_seed = int(next_seed_raw)
	state.duel_counter = maxi(0, int(duel_counter_raw))
	state.active_career = loaded_career
	state.ancestors = loaded_ancestors
	return state


static func _is_number(value: Variant) -> bool:
	var t: int = typeof(value)
	return t == TYPE_INT or t == TYPE_FLOAT
