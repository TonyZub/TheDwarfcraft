class_name DwarfGenerator
extends RefCounted
## Чистый детерминированный генератор дварфа из 3 модульных слотов (DEC-002, v0.3-variation).


static func generate(
	catalog: DwarfPartCatalog,
	config: BalanceConfig,
	generation_seed: int,
	dwarf_id: String = ""
) -> DwarfProfile:
	if catalog == null or not catalog.is_complete():
		return null
	var cfg: BalanceConfig = config if config != null else BalanceConfig.new()
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = generation_seed

	var head: DwarfPartDefinition = catalog.heads[rng.randi_range(0, catalog.heads.size() - 1)]
	var torso: DwarfPartDefinition = catalog.torsos[rng.randi_range(0, catalog.torsos.size() - 1)]
	var legs: DwarfPartDefinition = catalog.legs[rng.randi_range(0, catalog.legs.size() - 1)]
	var name_str: String = generate_name(head, torso, legs, catalog, rng)

	var resolved_id: String = dwarf_id
	if resolved_id.is_empty():
		resolved_id = "dwarf_%d_%s_%s_%s" % [
			generation_seed,
			String(head.part_id),
			String(torso.part_id),
			String(legs.part_id),
		]
	return build_profile(head, torso, legs, cfg, name_str, generation_seed, resolved_id)


static func build_profile(
	head: DwarfPartDefinition,
	torso: DwarfPartDefinition,
	legs: DwarfPartDefinition,
	config: BalanceConfig,
	display_name: String,
	generation_seed: int = 0,
	dwarf_id: String = ""
) -> DwarfProfile:
	var cfg: BalanceConfig = config if config != null else BalanceConfig.new()
	var hp_delta: int = _delta_hp(head) + _delta_hp(torso) + _delta_hp(legs)
	var str_delta: int = _delta_str(head) + _delta_str(torso) + _delta_str(legs)
	var cha_delta: int = _delta_cha(head) + _delta_cha(torso) + _delta_cha(legs)
	var sp_delta: int = _delta_sp(head) + _delta_sp(torso) + _delta_sp(legs)

	var max_hp: int = maxi(1, cfg.fixed_max_hp + hp_delta)
	var strength: int = maxi(1, cfg.fixed_strength + str_delta)
	var charisma: int = maxi(1, cfg.fixed_charisma + cha_delta)
	var max_stamina: int = maxi(0, cfg.fixed_max_stamina + sp_delta)

	var profile: DwarfProfile = DwarfProfile.new()
	profile.dwarf_id = dwarf_id if not dwarf_id.is_empty() else _make_combo_id(head, torso, legs, generation_seed)
	profile.display_name = display_name
	profile.head = head
	profile.torso = torso
	profile.legs = legs
	profile.stats = DwarfStats.new(max_hp, strength, max_stamina, charisma)

	if torso != null and torso.ability != null:
		profile.ability = torso.ability
		profile.ability_id = torso.ability.ability_id
	else:
		profile.ability = null
		profile.ability_id = &""

	var passives: Array[StringName] = []
	if head != null and head.passive_id != &"":
		passives.append(head.passive_id)
	if legs != null and legs.passive_id != &"" and not passives.has(legs.passive_id):
		passives.append(legs.passive_id)
	profile.passive_ids = passives

	profile.generation_seed = generation_seed
	profile.ruleset_version = cfg.ruleset_version
	return profile


static func generate_name(
	head: DwarfPartDefinition,
	torso: DwarfPartDefinition,
	legs: DwarfPartDefinition,
	catalog: DwarfPartCatalog,
	rng: RandomNumberGenerator
) -> String:
	var base_name: String = "Дварф"
	if catalog != null and not catalog.base_names.is_empty():
		var name_idx: int = rng.randi_range(0, catalog.base_names.size() - 1) if rng != null else 0
		base_name = catalog.base_names[name_idx]

	var nick_parts: Array[DwarfPartDefinition] = [torso, head, legs]
	var slot_idx: int = rng.randi_range(0, 2) if rng != null else 0
	var chosen_part: DwarfPartDefinition = nick_parts[slot_idx]
	if chosen_part == null or chosen_part.nicknames.is_empty():
		return base_name
	var nick_idx: int = rng.randi_range(0, chosen_part.nicknames.size() - 1) if rng != null else 0
	var nickname: String = chosen_part.nicknames[nick_idx]
	if nickname.is_empty():
		return base_name
	return "%s %s" % [base_name, nickname]


static func generate_all_combinations(
	catalog: DwarfPartCatalog,
	config: BalanceConfig
) -> Array[DwarfProfile]:
	var profiles: Array[DwarfProfile] = []
	if catalog == null or not catalog.is_complete():
		return profiles
	var cfg: BalanceConfig = config if config != null else BalanceConfig.new()
	var combo_idx: int = 0
	for head: DwarfPartDefinition in catalog.heads:
		for torso: DwarfPartDefinition in catalog.torsos:
			for legs: DwarfPartDefinition in catalog.legs:
				var base_name: String = "Дварф"
				if not catalog.base_names.is_empty():
					base_name = catalog.base_names[combo_idx % catalog.base_names.size()]
				var nick: String = torso.nicknames[0] if not torso.nicknames.is_empty() else ""
				var display: String = ("%s %s" % [base_name, nick]).strip_edges()
				var combo_id: String = "%s__%s__%s" % [String(head.part_id), String(torso.part_id), String(legs.part_id)]
				profiles.append(build_profile(head, torso, legs, cfg, display, combo_idx + 1, combo_id))
				combo_idx += 1
	return profiles


static func _delta_hp(part: DwarfPartDefinition) -> int:
	return part.hp_delta if part != null else 0


static func _delta_str(part: DwarfPartDefinition) -> int:
	return part.strength_delta if part != null else 0


static func _delta_cha(part: DwarfPartDefinition) -> int:
	return part.charisma_delta if part != null else 0


static func _delta_sp(part: DwarfPartDefinition) -> int:
	return part.stamina_delta if part != null else 0


static func _make_combo_id(
	head: DwarfPartDefinition,
	torso: DwarfPartDefinition,
	legs: DwarfPartDefinition,
	generation_seed: int
) -> String:
	var h: String = String(head.part_id) if head != null else "none"
	var t: String = String(torso.part_id) if torso != null else "none"
	var l: String = String(legs.part_id) if legs != null else "none"
	return "dwarf_%d_%s_%s_%s" % [generation_seed, h, t, l]
