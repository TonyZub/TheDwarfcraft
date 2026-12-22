class_name DwarfGenerator
extends RefCounted
## Чистый детерминированный генератор дварфа из 3 модульных слотов (DEC-002, DEC-003, DEC-007).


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


static func generate_successor(
	catalog: DwarfPartCatalog,
	config: BalanceConfig,
	parent: DwarfProfile,
	inherited_slot: StringName,
	generation_seed: int,
	dwarf_id: String = ""
) -> DwarfProfile:
	if catalog == null or not catalog.is_complete() or parent == null:
		return null
	if not DwarfSlots.is_valid_slot(inherited_slot):
		return null

	var parent_raw_part: DwarfPartDefinition = parent.get_part_for_slot(inherited_slot)
	if parent_raw_part == null:
		return null
	var inherited_part: DwarfPartDefinition = catalog.find_part(parent_raw_part.part_id)
	if inherited_part == null or inherited_part.slot != inherited_slot:
		return null

	var cfg: BalanceConfig = config if config != null else BalanceConfig.new()
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = generation_seed

	# Обход в фиксированном порядке head -> torso -> legs (пропуская inherited_slot).
	var head: DwarfPartDefinition = inherited_part if inherited_slot == DwarfSlots.HEAD else _pick_fresh_part(
		catalog.heads,
		parent.head,
		rng
	)
	var torso: DwarfPartDefinition = inherited_part if inherited_slot == DwarfSlots.TORSO else _pick_fresh_part(
		catalog.torsos,
		parent.torso,
		rng
	)
	var legs: DwarfPartDefinition = inherited_part if inherited_slot == DwarfSlots.LEGS else _pick_fresh_part(
		catalog.legs,
		parent.legs,
		rng
	)
	if head == null or torso == null or legs == null:
		return null

	var excluded_first_name: String = _extract_first_word(parent.display_name)
	var display_name: String = _generate_name_excluding(head, torso, legs, catalog, rng, excluded_first_name)

	var resolved_id: String = dwarf_id
	if resolved_id.is_empty():
		resolved_id = "dwarf_%d_%s_%s_%s" % [
			generation_seed,
			String(head.part_id),
			String(torso.part_id),
			String(legs.part_id),
		]

	var successor: DwarfProfile = build_profile(head, torso, legs, cfg, display_name, generation_seed, resolved_id)
	successor.generation = maxi(1, parent.generation) + 1
	successor.inherited_slot = inherited_slot
	successor.inherited_part_id = inherited_part.part_id
	successor.parent_dwarf_id = parent.dwarf_id
	successor.parent_display_name = parent.display_name
	return successor


static func build_profile(
	head: DwarfPartDefinition,
	torso: DwarfPartDefinition,
	legs: DwarfPartDefinition,
	config: BalanceConfig,
	display_name: String,
	generation_seed: int = 0,
	dwarf_id: String = ""
) -> DwarfProfile:
	return DwarfProfile.from_parts(head, torso, legs, config, display_name, generation_seed, dwarf_id)


static func generate_name(
	head: DwarfPartDefinition,
	torso: DwarfPartDefinition,
	legs: DwarfPartDefinition,
	catalog: DwarfPartCatalog,
	rng: RandomNumberGenerator
) -> String:
	return _generate_name_excluding(head, torso, legs, catalog, rng, "")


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


static func _pick_fresh_part(
	pool: Array[DwarfPartDefinition],
	parent_part: DwarfPartDefinition,
	rng: RandomNumberGenerator
) -> DwarfPartDefinition:
	if pool.is_empty():
		return null
	var candidates: Array[DwarfPartDefinition] = []
	var parent_id: StringName = parent_part.part_id if parent_part != null else &""
	for part: DwarfPartDefinition in pool:
		if part != null and part.part_id != parent_id:
			candidates.append(part)
	if candidates.is_empty():
		candidates = pool
	return candidates[rng.randi_range(0, candidates.size() - 1)]


static func _generate_name_excluding(
	head: DwarfPartDefinition,
	torso: DwarfPartDefinition,
	legs: DwarfPartDefinition,
	catalog: DwarfPartCatalog,
	rng: RandomNumberGenerator,
	excluded_base_name: String
) -> String:
	var base_name: String = "Дварф"
	if catalog != null and not catalog.base_names.is_empty():
		var name_candidates: PackedStringArray = PackedStringArray()
		if not excluded_base_name.is_empty():
			for candidate: String in catalog.base_names:
				if candidate != excluded_base_name:
					name_candidates.append(candidate)
		if name_candidates.is_empty():
			name_candidates = catalog.base_names
		var name_idx: int = rng.randi_range(0, name_candidates.size() - 1) if rng != null else 0
		base_name = name_candidates[name_idx]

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


static func _extract_first_word(full_name: String) -> String:
	var trimmed: String = full_name.strip_edges()
	if trimmed.is_empty():
		return ""
	var parts: PackedStringArray = trimmed.split(" ", false)
	return parts[0] if not parts.is_empty() else ""
