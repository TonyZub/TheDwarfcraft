class_name DwarfProfile
extends RefCounted
## Иммутабельный снимок собранного дварфа (3 части: head, torso, legs).

var dwarf_id: String = ""
var display_name: String = ""
var head: DwarfPartDefinition = null
var torso: DwarfPartDefinition = null
var legs: DwarfPartDefinition = null
var stats: DwarfStats = null
var ability: AbilityDefinition = null
var ability_id: StringName = &""
var passive_ids: Array[StringName] = []
var generation_seed: int = 0
var ruleset_version: String = ""


func get_part_for_slot(slot: StringName) -> DwarfPartDefinition:
	match slot:
		DwarfSlots.HEAD:
			return head
		DwarfSlots.TORSO:
			return torso
		DwarfSlots.LEGS:
			return legs
		_:
			return null


func has_passive(passive_id: StringName) -> bool:
	return passive_id != &"" and passive_ids.has(passive_id)


func get_passive_parts() -> Array[DwarfPartDefinition]:
	var parts: Array[DwarfPartDefinition] = []
	if head != null and head.passive_id != &"":
		parts.append(head)
	if legs != null and legs.passive_id != &"":
		parts.append(legs)
	return parts


func clone() -> DwarfProfile:
	var copy: DwarfProfile = DwarfProfile.new()
	copy.dwarf_id = dwarf_id
	copy.display_name = display_name
	copy.head = head
	copy.torso = torso
	copy.legs = legs
	copy.stats = stats.clone() if stats != null else DwarfStats.new()
	copy.ability = ability
	copy.ability_id = ability_id
	copy.passive_ids = passive_ids.duplicate()
	copy.generation_seed = generation_seed
	copy.ruleset_version = ruleset_version
	return copy
