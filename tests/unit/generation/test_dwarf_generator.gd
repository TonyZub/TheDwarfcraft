extends TestCase
## Юнит-тесты генерации дварфов Этапа 2 (3x3x3 = 27 сборок, 0 BP бюджет, экстремумы, детерминизм, 96 имён).

var _config: BalanceConfig = null
var _catalog: DwarfPartCatalog = null


func before_each() -> void:
	_config = BalanceConfig.new()
	_config.ruleset_version = "0.3-variation"
	_catalog = DwarfPartCatalog.create_default_stage2_catalog(_config)


func test_catalog_completeness_slots_and_zero_bp_budget() -> void:
	assert_true(_catalog.is_complete(), "Default Stage 2 catalog must be complete")
	assert_eq(_catalog.heads.size(), 3)
	assert_eq(_catalog.torsos.size(), 3)
	assert_eq(_catalog.legs.size(), 3)
	assert_eq(_catalog.base_names.size(), 16)

	assert_eq(_catalog.get_parts_for_slot(DwarfSlots.HEAD).size(), 3)
	assert_eq(_catalog.get_parts_for_slot(DwarfSlots.TORSO).size(), 3)
	assert_eq(_catalog.get_parts_for_slot(DwarfSlots.LEGS).size(), 3)
	assert_eq(_catalog.get_parts_for_slot(&"invalid").size(), 0)
	assert_not_null(_catalog.find_part(&"torso_blacksmith"))
	assert_null(_catalog.find_part(&"unknown_part"))

	# Инвариант бюджета 0 BP (§1.2 stage2-parts-catalog.md):
	# 1 BP = 4 HP = 2 STR = 2 CHA = +10 max_SP (штраф -5 max_SP = -1 BP).
	var all_parts: Array[DwarfPartDefinition] = []
	all_parts.append_array(_catalog.heads)
	all_parts.append_array(_catalog.torsos)
	all_parts.append_array(_catalog.legs)

	for part: DwarfPartDefinition in all_parts:
		assert_true(part.is_valid(), "Part %s must be valid" % String(part.part_id))
		assert_eq(part.nicknames.size(), 2, "Each part has 2 nicknames")
		var sp_bp: int = 0
		if part.stamina_delta > 0:
			sp_bp = int(round(float(part.stamina_delta) / 10.0))
		elif part.stamina_delta < 0:
			sp_bp = int(round(float(part.stamina_delta) / 5.0))
		var net_bp: int = (
			int(round(float(part.hp_delta) / 4.0))
			+ int(round(float(part.strength_delta) / 2.0))
			+ int(round(float(part.charisma_delta) / 2.0))
			+ sp_bp
		)
		assert_eq(net_bp, 0, "Part %s must have 0 BP net budget" % String(part.part_id))


func test_all_27_combinations_extremes_and_no_round1_block_sp_waste() -> void:
	var combos: Array[DwarfProfile] = DwarfGenerator.generate_all_combinations(_catalog, _config)
	assert_eq(combos.size(), 27, "3x3x3 catalog must yield exactly 27 builds")

	var min_hp: int = 9999
	var max_hp: int = -1
	var min_str: int = 9999
	var max_str: int = -1
	var min_cha: int = 9999
	var max_cha: int = -1
	var min_sp: int = 9999
	var max_sp: int = -1
	var seen_ids: Dictionary[String, bool] = {}

	for prof: DwarfProfile in combos:
		assert_false(seen_ids.has(prof.dwarf_id), "Each of 27 builds must have unique ID")
		seen_ids[prof.dwarf_id] = true
		assert_not_null(prof.ability, "Every build must have 1 active ability from torso")
		assert_ne(prof.ability_id, &"")
		assert_eq(prof.passive_ids.size(), 2, "Every build must have 2 passives (head + legs)")
		assert_eq(prof.get_passive_parts().size(), 2)
		assert_eq(prof.ruleset_version, "0.3-variation")

		min_hp = mini(min_hp, prof.stats.max_hp)
		max_hp = maxi(max_hp, prof.stats.max_hp)
		min_str = mini(min_str, prof.stats.strength)
		max_str = maxi(max_str, prof.stats.strength)
		min_cha = mini(min_cha, prof.stats.charisma)
		max_cha = maxi(max_cha, prof.stats.charisma)
		min_sp = mini(min_sp, prof.stats.max_stamina)
		max_sp = maxi(max_sp, prof.stats.max_stamina)

		# Инвариант §1.3: бонус блока в 1-м раунде НИ У ОДНОЙ сборки не сгорает в кап!
		var fighter: CombatantState = CombatResolver.create_fighter_from_profile(&"test", prof, _config)
		var round1_block_gain: int = _config.base_stamina_regen + _config.guard_block_stamina_bonus
		if fighter.has_passive(CombatPassives.STEADY_PEG):
			round1_block_gain += _config.get_passive_value(CombatPassives.STEADY_PEG)
		assert_true(
			fighter.stamina + round1_block_gain <= fighter.stats.max_stamina,
			"Round 1 block SP must not overflow cap for %s (%d + %d <= %d)" % [
				prof.dwarf_id, fighter.stamina, round1_block_gain, fighter.stats.max_stamina
			]
		)

	assert_eq(min_hp, 63)
	assert_eq(max_hp, 87)
	assert_eq(min_str, 18)
	assert_eq(max_str, 22)
	assert_eq(min_cha, 13)
	assert_eq(max_cha, 17)
	assert_eq(min_sp, 55)
	assert_eq(max_sp, 80)


func test_generator_determinism_coverage_and_names() -> void:
	var p1: DwarfProfile = DwarfGenerator.generate(_catalog, _config, 20261222)
	var p2: DwarfProfile = DwarfGenerator.generate(_catalog, _config, 20261222)
	assert_not_null(p1)
	assert_not_null(p2)
	assert_eq(p1.dwarf_id, p2.dwarf_id)
	assert_eq(p1.display_name, p2.display_name)
	assert_eq(p1.head.part_id, p2.head.part_id)
	assert_eq(p1.torso.part_id, p2.torso.part_id)
	assert_eq(p1.legs.part_id, p2.legs.part_id)
	assert_eq(p1.stats.max_hp, p2.stats.max_hp)
	assert_eq(p1.stats.strength, p2.stats.strength)
	assert_eq(p1.stats.charisma, p2.stats.charisma)
	assert_eq(p1.stats.max_stamina, p2.stats.max_stamina)
	assert_eq(p1.ability_id, p2.ability_id)

	# Проверяем clone и get_part_for_slot
	var cloned: DwarfProfile = p1.clone()
	cloned.stats.max_hp = 999
	assert_ne(p1.stats.max_hp, 999, "DwarfProfile.clone() must deep-copy stats")
	assert_eq(p1.get_part_for_slot(DwarfSlots.HEAD).part_id, p1.head.part_id)
	assert_eq(p1.get_part_for_slot(DwarfSlots.TORSO).part_id, p1.torso.part_id)
	assert_eq(p1.get_part_for_slot(DwarfSlots.LEGS).part_id, p1.legs.part_id)
	assert_null(p1.get_part_for_slot(&"invalid"))

	# Покрытие частей и валидность имён на 120 сидах
	var seen_heads: Dictionary[StringName, bool] = {}
	var seen_torsos: Dictionary[StringName, bool] = {}
	var seen_legs: Dictionary[StringName, bool] = {}
	var seen_names: Dictionary[String, bool] = {}

	for s: int in range(1, 121):
		var prof: DwarfProfile = DwarfGenerator.generate(_catalog, _config, s * 17)
		seen_heads[prof.head.part_id] = true
		seen_torsos[prof.torso.part_id] = true
		seen_legs[prof.legs.part_id] = true
		seen_names[prof.display_name] = true
		assert_true(prof.display_name.contains(" "), "Generated name must be '<Name> <Nickname>'")
		assert_true(prof.display_name.length() <= 28, "Name must fit portrait HUD")

	assert_eq(seen_heads.size(), 3, "All 3 heads appear across seeds")
	assert_eq(seen_torsos.size(), 3, "All 3 torsos appear across seeds")
	assert_eq(seen_legs.size(), 3, "All 3 legs appear across seeds")
	assert_true(seen_names.size() >= 40, "Name pool produces wide variety out of 96 combinations")


func test_incomplete_catalog_returns_null_safely() -> void:
	var empty_catalog: DwarfPartCatalog = DwarfPartCatalog.new()
	assert_false(empty_catalog.is_complete())
	assert_null(DwarfGenerator.generate(empty_catalog, _config, 1))
	assert_eq(DwarfGenerator.generate_all_combinations(empty_catalog, _config).size(), 0)


func test_5x5x5_catalog_125_builds_zero_bp_extremes_and_no_round1_block_sp_overflow() -> void:
	var cfg5: BalanceConfig = BalanceConfig.new()
	cfg5.ruleset_version = "0.7-expansion"
	var cat5: DwarfPartCatalog = DwarfPartCatalog.create_default_5x5x5_catalog(cfg5)
	assert_true(cat5.is_complete())
	assert_eq(cat5.heads.size(), 5)
	assert_eq(cat5.torsos.size(), 5)
	assert_eq(cat5.legs.size(), 5)

	# Все 15 частей соблюдают бюджет 0 BP и имеют 2 прозвища
	var all_parts: Array[DwarfPartDefinition] = []
	all_parts.append_array(cat5.heads)
	all_parts.append_array(cat5.torsos)
	all_parts.append_array(cat5.legs)
	assert_eq(all_parts.size(), 15)

	for part: DwarfPartDefinition in all_parts:
		assert_true(part.is_valid(), "Part %s must be valid" % String(part.part_id))
		assert_eq(part.nicknames.size(), 2, "Part %s must have 2 nicknames" % String(part.part_id))
		var sp_bp: int = 0
		if part.stamina_delta > 0:
			sp_bp = int(round(float(part.stamina_delta) / 10.0))
		elif part.stamina_delta < 0:
			sp_bp = int(round(float(part.stamina_delta) / 5.0))
		var net_bp: int = (
			int(round(float(part.hp_delta) / 4.0))
			+ int(round(float(part.strength_delta) / 2.0))
			+ int(round(float(part.charisma_delta) / 2.0))
			+ sp_bp
		)
		assert_eq(net_bp, 0, "Part %s must have 0 BP net budget" % String(part.part_id))

	var combos: Array[DwarfProfile] = DwarfGenerator.generate_all_combinations(cat5, cfg5)
	assert_eq(combos.size(), 125, "5x5x5 catalog must yield exactly 125 builds")

	var min_hp: int = 9999
	var max_hp: int = -1
	var min_str: int = 9999
	var max_str: int = -1
	var min_cha: int = 9999
	var max_cha: int = -1
	var min_sp: int = 9999
	var max_sp: int = -1
	var seen_ids: Dictionary[String, bool] = {}

	for prof: DwarfProfile in combos:
		assert_false(seen_ids.has(prof.dwarf_id), "Every build of 125 must have unique ID")
		seen_ids[prof.dwarf_id] = true
		assert_not_null(prof.ability, "Every build must resolve its active ability")
		assert_eq(prof.passive_ids.size(), 2, "Every build must have 2 passives")

		min_hp = mini(min_hp, prof.stats.max_hp)
		max_hp = maxi(max_hp, prof.stats.max_hp)
		min_str = mini(min_str, prof.stats.strength)
		max_str = maxi(max_str, prof.stats.strength)
		min_cha = mini(min_cha, prof.stats.charisma)
		max_cha = maxi(max_cha, prof.stats.charisma)
		min_sp = mini(min_sp, prof.stats.max_stamina)
		max_sp = maxi(max_sp, prof.stats.max_stamina)

		var fighter: CombatantState = CombatResolver.create_fighter_from_profile(&"test", prof, cfg5)
		var round1_block_gain: int = cfg5.base_stamina_regen + cfg5.guard_block_stamina_bonus
		if fighter.has_passive(CombatPassives.STEADY_PEG):
			round1_block_gain += cfg5.get_passive_value(CombatPassives.STEADY_PEG)
		assert_true(
			fighter.stamina + round1_block_gain <= fighter.stats.max_stamina,
			"Round 1 block SP must not overflow cap for %s" % prof.dwarf_id
		)

	# Точные экстремумы из docs/gdd/stage5b-content-expansion.md §1.4
	assert_eq(min_hp, 63)
	assert_eq(max_hp, 87)
	assert_eq(min_str, 18)
	assert_eq(max_str, 24)
	assert_eq(min_cha, 11)
	assert_eq(max_cha, 19)
	assert_eq(min_sp, 55)
	assert_eq(max_sp, 90)

	# Генератор покрывает все 5x5x5 частей на выборке сидов
	var seen_h: Dictionary[StringName, bool] = {}
	var seen_t: Dictionary[StringName, bool] = {}
	var seen_l: Dictionary[StringName, bool] = {}
	for s: int in range(1, 301):
		var p: DwarfProfile = DwarfGenerator.generate(cat5, cfg5, s * 29)
		seen_h[p.head.part_id] = true
		seen_t[p.torso.part_id] = true
		seen_l[p.legs.part_id] = true
	assert_eq(seen_h.size(), 5)
	assert_eq(seen_t.size(), 5)
	assert_eq(seen_l.size(), 5)
