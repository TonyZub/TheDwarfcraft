class_name DwarfProfile
extends RefCounted
## Иммутабельный снимок собранного дварфа (3 части: head, torso, legs + метаданные династии).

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

# Метаданные династии Этапа 3 (DEC-003, DEC-007; безопасные дефолты для основателя и Этапа 2)
var generation: int = 1
var inherited_slot: StringName = &""
var inherited_part_id: StringName = &""
var parent_dwarf_id: String = ""
var parent_display_name: String = ""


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


func has_inheritance() -> bool:
	return inherited_slot != &"" and inherited_part_id != &""


func get_inherited_part() -> DwarfPartDefinition:
	if not has_inheritance():
		return null
	return get_part_for_slot(inherited_slot)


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
	copy.generation = generation
	copy.inherited_slot = inherited_slot
	copy.inherited_part_id = inherited_part_id
	copy.parent_dwarf_id = parent_dwarf_id
	copy.parent_display_name = parent_display_name
	return copy


func to_dict() -> Dictionary:
	return {
		"dwarf_id": dwarf_id,
		"display_name": display_name,
		"head_part_id": String(head.part_id) if head != null else "",
		"torso_part_id": String(torso.part_id) if torso != null else "",
		"legs_part_id": String(legs.part_id) if legs != null else "",
		"generation": generation,
		"inherited_slot": String(inherited_slot),
		"inherited_part_id": String(inherited_part_id),
		"parent_dwarf_id": parent_dwarf_id,
		"parent_display_name": parent_display_name,
		"generation_seed": generation_seed,
		"ruleset_version": ruleset_version,
	}


static func from_parts(
	p_head: DwarfPartDefinition,
	p_torso: DwarfPartDefinition,
	p_legs: DwarfPartDefinition,
	config: BalanceConfig,
	p_display_name: String,
	p_generation_seed: int = 0,
	p_dwarf_id: String = ""
) -> DwarfProfile:
	var cfg: BalanceConfig = config if config != null else BalanceConfig.new()
	var hp_delta: int = _delta_hp(p_head) + _delta_hp(p_torso) + _delta_hp(p_legs)
	var str_delta: int = _delta_str(p_head) + _delta_str(p_torso) + _delta_str(p_legs)
	var cha_delta: int = _delta_cha(p_head) + _delta_cha(p_torso) + _delta_cha(p_legs)
	var sp_delta: int = _delta_sp(p_head) + _delta_sp(p_torso) + _delta_sp(p_legs)

	var max_hp: int = maxi(1, cfg.fixed_max_hp + hp_delta)
	var strength: int = maxi(1, cfg.fixed_strength + str_delta)
	var charisma: int = maxi(1, cfg.fixed_charisma + cha_delta)
	var max_stamina: int = maxi(0, cfg.fixed_max_stamina + sp_delta)

	var profile: DwarfProfile = DwarfProfile.new()
	profile.dwarf_id = p_dwarf_id if not p_dwarf_id.is_empty() else _make_combo_id(p_head, p_torso, p_legs, p_generation_seed)
	profile.display_name = p_display_name
	profile.head = p_head
	profile.torso = p_torso
	profile.legs = p_legs
	profile.stats = DwarfStats.new(max_hp, strength, max_stamina, charisma)

	if p_torso != null and p_torso.ability != null:
		profile.ability = p_torso.ability
		profile.ability_id = p_torso.ability.ability_id
	else:
		profile.ability = null
		profile.ability_id = &""

	var passives: Array[StringName] = []
	if p_head != null and p_head.passive_id != &"":
		passives.append(p_head.passive_id)
	if p_legs != null and p_legs.passive_id != &"" and not passives.has(p_legs.passive_id):
		passives.append(p_legs.passive_id)
	profile.passive_ids = passives

	profile.generation_seed = p_generation_seed
	profile.ruleset_version = cfg.ruleset_version
	profile.generation = 1
	profile.inherited_slot = &""
	profile.inherited_part_id = &""
	profile.parent_dwarf_id = ""
	profile.parent_display_name = ""
	return profile


static func from_dict(
	data: Dictionary,
	catalog: DwarfPartCatalog,
	config: BalanceConfig
) -> DwarfProfile:
	if catalog == null or data.is_empty():
		return null

	var head_id_raw: Variant = data.get("head_part_id", "")
	var torso_id_raw: Variant = data.get("torso_part_id", "")
	var legs_id_raw: Variant = data.get("legs_part_id", "")
	if not (head_id_raw is String) or not (torso_id_raw is String) or not (legs_id_raw is String):
		return null

	var head_part: DwarfPartDefinition = catalog.find_part(StringName(head_id_raw))
	var torso_part: DwarfPartDefinition = catalog.find_part(StringName(torso_id_raw))
	var legs_part: DwarfPartDefinition = catalog.find_part(StringName(legs_id_raw))
	if head_part == null or torso_part == null or legs_part == null:
		return null
	if head_part.slot != DwarfSlots.HEAD or torso_part.slot != DwarfSlots.TORSO or legs_part.slot != DwarfSlots.LEGS:
		return null

	var inh_slot_raw: Variant = data.get("inherited_slot", "")
	var inh_part_raw: Variant = data.get("inherited_part_id", "")
	if not (inh_slot_raw is String) or not (inh_part_raw is String):
		return null
	var inh_slot: StringName = StringName(inh_slot_raw)
	var inh_part_id: StringName = StringName(inh_part_raw)
	if inh_slot != &"":
		if not DwarfSlots.is_valid_slot(inh_slot):
			return null
		if inh_part_id == &"":
			return null
		var expected_part: DwarfPartDefinition = null
		match inh_slot:
			DwarfSlots.HEAD:
				expected_part = head_part
			DwarfSlots.TORSO:
				expected_part = torso_part
			DwarfSlots.LEGS:
				expected_part = legs_part
		if expected_part == null or expected_part.part_id != inh_part_id:
			return null
	elif inh_part_id != &"":
		return null

	var dwarf_id_raw: Variant = data.get("dwarf_id", "")
	var display_name_raw: Variant = data.get("display_name", "")
	var parent_id_raw: Variant = data.get("parent_dwarf_id", "")
	var parent_name_raw: Variant = data.get("parent_display_name", "")
	var ruleset_raw: Variant = data.get("ruleset_version", "")
	if not (dwarf_id_raw is String) or not (display_name_raw is String):
		return null
	if not (parent_id_raw is String) or not (parent_name_raw is String) or not (ruleset_raw is String):
		return null

	var gen_raw: Variant = data.get("generation", 1)
	var seed_raw: Variant = data.get("generation_seed", 0)
	if not _is_number(gen_raw) or not _is_number(seed_raw):
		return null
	var gen_val: int = int(gen_raw)
	if gen_val < 1:
		return null

	var profile: DwarfProfile = from_parts(
		head_part,
		torso_part,
		legs_part,
		config,
		display_name_raw as String,
		int(seed_raw),
		dwarf_id_raw as String
	)
	profile.generation = gen_val
	profile.inherited_slot = inh_slot
	profile.inherited_part_id = inh_part_id
	profile.parent_dwarf_id = parent_id_raw as String
	profile.parent_display_name = parent_name_raw as String
	if not (ruleset_raw as String).is_empty():
		profile.ruleset_version = ruleset_raw as String
	return profile


static func _is_number(value: Variant) -> bool:
	var t: int = typeof(value)
	return t == TYPE_INT or t == TYPE_FLOAT


static func _delta_hp(part: DwarfPartDefinition) -> int:
	return part.hp_delta if part != null else 0


static func _delta_str(part: DwarfPartDefinition) -> int:
	return part.strength_delta if part != null else 0


static func _delta_cha(part: DwarfPartDefinition) -> int:
	return part.charisma_delta if part != null else 0


static func _delta_sp(part: DwarfPartDefinition) -> int:
	return part.stamina_delta if part != null else 0


static func _make_combo_id(
	p_head: DwarfPartDefinition,
	p_torso: DwarfPartDefinition,
	p_legs: DwarfPartDefinition,
	p_generation_seed: int
) -> String:
	var h: String = String(p_head.part_id) if p_head != null else "none"
	var t: String = String(p_torso.part_id) if p_torso != null else "none"
	var l: String = String(p_legs.part_id) if p_legs != null else "none"
	return "dwarf_%d_%s_%s_%s" % [p_generation_seed, h, t, l]
