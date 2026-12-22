extends TestCase
## Юнит-тесты генерации потомка (Фикстура 4, gen=3 без накопления, 0 BP) и сериализации to_dict/from_dict.

const ACTOR_A: StringName = &"player"
const ACTOR_B: StringName = &"opponent"

var _config: BalanceConfig = null
var _catalog: DwarfPartCatalog = null


func before_each() -> void:
	_config = BalanceConfig.new()
	_config.ruleset_version = "0.3-variation"
	_catalog = DwarfPartCatalog.create_default_stage2_catalog(_config)


func _make_finished_duel(duel_id: String, outcome: DuelState.Outcome, player_hp: int = 35) -> DuelState:
	var fa: CombatantState = CombatResolver.create_fixed_fighter(ACTOR_A, "A", _config)
	var fb: CombatantState = CombatResolver.create_fixed_fighter(ACTOR_B, "B", _config)
	var state: DuelState = CombatResolver.create_initial_state(duel_id, fa, fb, _config)
	state.finished = true
	state.outcome = outcome
	state.fighter_a.hp = player_hp
	if outcome == DuelState.Outcome.WINNER_A:
		state.fighter_b.hp = 0
		state.end_reason = DuelState.EndReason.KO
	elif outcome == DuelState.Outcome.WINNER_B:
		state.fighter_a.hp = 0
		state.end_reason = DuelState.EndReason.KO
	else:
		state.end_reason = DuelState.EndReason.DOUBLE_KO
	return state


func test_fixture_4_successor_freshness_horizontal_budget_and_no_accumulation_in_gen3() -> void:
	# Фикстура 4 (stage3-career.md §7):
	# Предок gen=1 (head_bucket, torso_brewer, legs_iron_boots, "Торвальд Ведроголовый"), наследуем torso.
	var gen1: DwarfProfile = DwarfGenerator.build_profile(
		_catalog.find_part(&"head_bucket"),
		_catalog.find_part(&"torso_brewer"),
		_catalog.find_part(&"legs_iron_boots"),
		_config,
		"Торвальд Ведроголовый",
		1001,
		"dwarf_gen1"
	)
	assert_eq(gen1.generation, 1)
	assert_false(gen1.has_inheritance())
	assert_null(gen1.get_inherited_part())

	# Проверяем детерминизм + все инварианты на 30 сидах для каждого из 3 слотов.
	for slot: StringName in DwarfSlots.ALL_SLOTS:
		var first_copy: DwarfProfile = DwarfGenerator.generate_successor(_catalog, _config, gen1, slot, 2026)
		var second_copy: DwarfProfile = DwarfGenerator.generate_successor(_catalog, _config, gen1, slot, 2026)
		assert_not_null(first_copy)
		assert_eq(first_copy.dwarf_id, second_copy.dwarf_id, "Successor generation must be deterministic")
		assert_eq(first_copy.display_name, second_copy.display_name)
		assert_eq(first_copy.head.part_id, second_copy.head.part_id)
		assert_eq(first_copy.torso.part_id, second_copy.torso.part_id)
		assert_eq(first_copy.legs.part_id, second_copy.legs.part_id)

		for s: int in range(1, 31):
			var child: DwarfProfile = DwarfGenerator.generate_successor(_catalog, _config, gen1, slot, 5000 + s * 13)
			assert_eq(child.generation, 2)
			assert_true(child.has_inheritance())
			assert_eq(child.inherited_slot, slot)
			assert_eq(child.inherited_part_id, gen1.get_part_for_slot(slot).part_id)
			assert_eq(child.get_inherited_part().part_id, child.inherited_part_id)
			assert_eq(child.parent_dwarf_id, "dwarf_gen1")
			assert_eq(child.parent_display_name, "Торвальд Ведроголовый")
			assert_false(child.display_name.begins_with("Торвальд "), "Base name must differ from parent")

			# Свежесть ровно 2 неунаследованных слотов и перенос ровно 1 выбранного.
			for check_slot: StringName in DwarfSlots.ALL_SLOTS:
				if check_slot == slot:
					assert_eq(child.get_part_for_slot(check_slot).part_id, gen1.get_part_for_slot(check_slot).part_id)
				else:
					assert_ne(child.get_part_for_slot(check_slot).part_id, gen1.get_part_for_slot(check_slot).part_id)

			# Горизонтальность (0 BP бюджет, без бонуса за generation=2).
			var expected_fresh: DwarfProfile = DwarfGenerator.build_profile(
				child.head, child.torso, child.legs, _config, child.display_name, child.generation_seed, child.dwarf_id
			)
			assert_eq(child.stats.max_hp, expected_fresh.stats.max_hp)
			assert_eq(child.stats.strength, expected_fresh.stats.strength)
			assert_eq(child.stats.charisma, expected_fresh.stats.charisma)
			assert_eq(child.stats.max_stamina, expected_fresh.stats.max_stamina)

	# Поколение gen=2 (унаследован torso) -> gen=3 (унаследован legs): никакого накопления наследия из gen=1!
	var gen2: DwarfProfile = DwarfGenerator.generate_successor(_catalog, _config, gen1, DwarfSlots.TORSO, 20261222)
	var gen3: DwarfProfile = DwarfGenerator.generate_successor(_catalog, _config, gen2, DwarfSlots.LEGS, 20261223)
	assert_not_null(gen3)
	assert_eq(gen3.generation, 3)
	assert_eq(gen3.inherited_slot, DwarfSlots.LEGS)
	assert_eq(gen3.inherited_part_id, gen2.legs.part_id)
	assert_eq(gen3.parent_dwarf_id, gen2.dwarf_id)
	assert_eq(gen3.parent_display_name, gen2.display_name)
	assert_ne(gen3.torso.part_id, gen2.torso.part_id, "Old torso from gen1/gen2 must NOT accumulate in gen3")
	assert_ne(gen3.head.part_id, gen2.head.part_id)
	assert_eq(gen3.legs.part_id, gen2.legs.part_id)


func test_full_dynasty_multi_generation_flow_and_invalid_retirement_rejection() -> void:
	var dynasty: DynastyState = CareerService.start_new_dynasty(_catalog, _config, 1001)
	assert_not_null(dynasty)
	assert_eq(dynasty.schema_version, 1)
	assert_eq(dynasty.ruleset_version, CareerService.CAREER_RULESET_VERSION)
	assert_eq(dynasty.active_career.get_generation(), 1)
	assert_eq(dynasty.ancestors.size(), 0)

	# Нельзя завершить пенсию для ACTIVE карьеры.
	assert_null(CareerService.complete_retirement_and_create_successor(dynasty, DwarfSlots.TORSO, _catalog, _config, 2001))

	# Завершаем gen=1 с 3 победами -> CHAMPION.
	var empty_rounds: Array[RoundResult] = []
	for i: int in range(3):
		var res: CareerRecordResult = CareerService.record_duel(
			dynasty.active_career, null, _make_finished_duel("g1_d%d" % i, DuelState.Outcome.WINNER_A, 40), empty_rounds, _config
		)
		assert_true(res.ok)
		dynasty.active_career = res.career
	assert_true(dynasty.active_career.is_finished())

	# Невалидный слот отклоняется.
	assert_null(CareerService.complete_retirement_and_create_successor(dynasty, &"wings", _catalog, _config, 2001))

	var gen1_id: String = dynasty.active_career.profile.dwarf_id
	var gen1_torso_id: StringName = dynasty.active_career.profile.torso.part_id

	# Переходим к gen=2 (передаём torso), входной dynasty не мутируется.
	var dynasty_g2: DynastyState = CareerService.complete_retirement_and_create_successor(
		dynasty, DwarfSlots.TORSO, _catalog, _config, 2002
	)
	assert_not_null(dynasty_g2)
	assert_eq(dynasty.ancestors.size(), 0, "Input dynasty must not be mutated")
	assert_eq(dynasty_g2.ancestors.size(), 1)
	assert_eq(dynasty_g2.ancestors[0].dwarf_id, gen1_id)
	assert_eq(dynasty_g2.ancestors[0].passed_slot, DwarfSlots.TORSO)
	assert_eq(dynasty_g2.ancestors[0].passed_part_id, gen1_torso_id)
	assert_eq(dynasty_g2.ancestors[0].outcome, &"champion")
	assert_eq(dynasty_g2.active_career.get_generation(), 2)
	assert_false(dynasty_g2.active_career.is_finished())
	assert_eq(dynasty_g2.active_career.profile.torso.part_id, gen1_torso_id)

	# Завершаем gen=2 с 3 поражениями -> RETIRED -> переходим к gen=3 (передаём head).
	for i: int in range(3):
		dynasty_g2.active_career = CareerService.record_duel(
			dynasty_g2.active_career, null, _make_finished_duel("g2_d%d" % i, DuelState.Outcome.WINNER_B, 0), empty_rounds, _config
		).career
	var dynasty_g3: DynastyState = CareerService.complete_retirement_and_create_successor(
		dynasty_g2, DwarfSlots.HEAD, _catalog, _config, 3003
	)
	assert_not_null(dynasty_g3)
	assert_eq(dynasty_g3.ancestors.size(), 2)
	assert_eq(dynasty_g3.ancestors[1].outcome, &"retired")
	assert_eq(dynasty_g3.active_career.get_generation(), 3)
	assert_eq(dynasty_g3.active_career.profile.inherited_slot, DwarfSlots.HEAD)


func test_json_round_trip_active_and_finished_career_plus_stats_rebuild() -> void:
	# 1. Создаём династию gen=2 с 1 предком и активной карьерой (с заполненной статистикой).
	var d1: DynastyState = CareerService.start_new_dynasty(_catalog, _config, 7001)
	var empty_rounds: Array[RoundResult] = []
	for i: int in range(3):
		d1.active_career = CareerService.record_duel(
			d1.active_career, null, _make_finished_duel("rt_g1_%d" % i, DuelState.Outcome.WINNER_A, 25), empty_rounds, _config
		).career
	var d2: DynastyState = CareerService.complete_retirement_and_create_successor(d1, DwarfSlots.HEAD, _catalog, _config, 7002)
	d2.duel_counter = 5
	d2.active_career.stats.strike_uses = 6
	d2.active_career.stats.guard_uses = 4
	d2.active_career.stats.taunt_uses = 5
	d2.active_career.stats.ability_uses = 2
	d2.active_career.stats.successful_blocks = 3
	d2.active_career.stats.successful_taunts = 2
	d2.active_career.stats.hp_restored = 16
	d2.active_career = CareerService.record_duel(
		d2.active_career, null, _make_finished_duel("rt_g2_1", DuelState.Outcome.WINNER_A, 17), empty_rounds, _config
	).career

	# Прогоняем через реальный JSON.stringify -> JSON.parse_string (все int становятся float!).
	var raw_json: String = JSON.stringify(d2.to_dict(), "\t")
	var parsed: Variant = JSON.parse_string(raw_json)
	assert_true(parsed is Dictionary)

	var restored: DynastyState = DynastyState.from_dict(parsed as Dictionary, _catalog, _config)
	assert_not_null(restored)
	assert_eq(restored.schema_version, 1)
	assert_eq(restored.ruleset_version, CareerService.CAREER_RULESET_VERSION)
	assert_eq(restored.next_seed, d2.next_seed)
	assert_eq(restored.duel_counter, 5)
	assert_eq(restored.ancestors.size(), 1)
	assert_eq(restored.ancestors[0].dwarf_id, d2.ancestors[0].dwarf_id)
	assert_eq(restored.ancestors[0].passed_slot, DwarfSlots.HEAD)
	assert_eq(restored.active_career.career_id, d2.active_career.career_id)
	assert_eq(restored.active_career.outcome, CareerState.Outcome.ACTIVE)
	assert_eq(restored.active_career.profile.generation, 2)
	assert_eq(restored.active_career.profile.inherited_slot, DwarfSlots.HEAD)
	assert_eq(restored.active_career.profile.parent_display_name, d2.active_career.profile.parent_display_name)
	assert_eq(restored.active_career.stats.wins, 1)
	assert_eq(restored.active_career.stats.min_win_hp, 17)
	assert_eq(restored.active_career.stats.hp_restored, 16)
	assert_true(restored.active_career.has_recorded_duel("rt_g2_1"))

	# 2. Завершённая карьера (CHAMPION) при from_dict автоматически пересчитывает титул и recommended_slot.
	d2.active_career = CareerService.record_duel(
		d2.active_career, null, _make_finished_duel("rt_g2_2", DuelState.Outcome.WINNER_A, 8), empty_rounds, _config
	).career
	d2.active_career = CareerService.record_duel(
		d2.active_career, null, _make_finished_duel("rt_g2_3", DuelState.Outcome.WINNER_A, 22), empty_rounds, _config
	).career
	assert_true(d2.active_career.is_finished())
	var finished_parsed: Variant = JSON.parse_string(JSON.stringify(d2.to_dict()))
	var restored_fin: DynastyState = DynastyState.from_dict(finished_parsed as Dictionary, _catalog, _config)
	assert_not_null(restored_fin)
	assert_eq(restored_fin.active_career.outcome, CareerState.Outcome.CHAMPION)
	assert_eq(restored_fin.active_career.title_id, d2.active_career.title_id)
	assert_eq(restored_fin.active_career.career_title, d2.active_career.career_title)
	assert_eq(restored_fin.active_career.recommended_slot, d2.active_career.recommended_slot)
	assert_eq(restored_fin.active_career.favorite_action, d2.active_career.favorite_action)

	# 3. Пересборка статов при изменении BalanceConfig (§6 stage3-career.md).
	var patched_cfg: BalanceConfig = BalanceConfig.new()
	patched_cfg.fixed_max_hp = 90
	var restored_patched: DynastyState = DynastyState.from_dict(finished_parsed as Dictionary, _catalog, patched_cfg)
	assert_not_null(restored_patched)
	assert_eq(
		restored_patched.active_career.profile.stats.max_hp,
		restored_fin.active_career.profile.stats.max_hp + 15,
		"Stats must rebuild from BalanceConfig on load"
	)


func test_from_dict_rejects_corrupt_or_inconsistent_payloads() -> void:
	var dynasty: DynastyState = CareerService.start_new_dynasty(_catalog, _config, 99)
	var valid_dict: Dictionary = dynasty.to_dict()

	# Неизвестный part_id
	var bad_part: Dictionary = valid_dict.duplicate(true)
	(bad_part["active_career"]["profile"] as Dictionary)["head_part_id"] = "head_nonexistent"
	assert_null(DynastyState.from_dict(bad_part, _catalog, _config))

	# Невалидный inherited_slot
	var bad_slot: Dictionary = valid_dict.duplicate(true)
	(bad_slot["active_career"]["profile"] as Dictionary)["inherited_slot"] = "wings"
	(bad_slot["active_career"]["profile"] as Dictionary)["inherited_part_id"] = "head_bucket"
	assert_null(DynastyState.from_dict(bad_slot, _catalog, _config))

	# Рассинхрон inherited_slot и inherited_part_id
	var bad_inh_mismatch: Dictionary = valid_dict.duplicate(true)
	var prof_dict: Dictionary = bad_inh_mismatch["active_career"]["profile"] as Dictionary
	prof_dict["inherited_slot"] = "head"
	prof_dict["inherited_part_id"] = "torso_brewer"
	assert_null(DynastyState.from_dict(bad_inh_mismatch, _catalog, _config))

	# Невалидный outcome
	var bad_outcome: Dictionary = valid_dict.duplicate(true)
	(bad_outcome["active_career"] as Dictionary)["outcome"] = "godmode"
	assert_null(DynastyState.from_dict(bad_outcome, _catalog, _config))

	# Строка вместо числа в stats
	var bad_stats: Dictionary = valid_dict.duplicate(true)
	(bad_stats["active_career"]["stats"] as Dictionary)["wins"] = "three"
	assert_null(DynastyState.from_dict(bad_stats, _catalog, _config))

	# Отсутствующий active_career
	var no_career: Dictionary = valid_dict.duplicate(true)
	no_career.erase("active_career")
	assert_null(DynastyState.from_dict(no_career, _catalog, _config))

	# Некорректный ancestors
	var bad_anc: Dictionary = valid_dict.duplicate(true)
	bad_anc["ancestors"] = ["not_a_dict"]
	assert_null(DynastyState.from_dict(bad_anc, _catalog, _config))
