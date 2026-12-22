extends TestCase
## Юнит-тесты слоя сохранений CareerSaveStore (src/persistence/career_save_store.gd).
## Контракт: docs/architecture/stage3-career-contract.md (§4, §7.2).
## Все тесты используют изолированные пути в user://test_career_save_store_* и чистят их в after_each().

const TEST_DIR: String = "user://test_career_save_store"

var _config: BalanceConfig = null
var _catalog: DwarfPartCatalog = null
var _created_stores: Array[CareerSaveStore] = []
var _saved_override: String = ""


func before_each() -> void:
	_saved_override = CareerSaveStore.test_save_path_override
	CareerSaveStore.test_save_path_override = ""
	_created_stores.clear()
	_config = BalanceConfig.new()
	_config.ruleset_version = "0.3-variation"
	_catalog = DwarfPartCatalog.create_default_stage2_catalog(_config)


func after_each() -> void:
	for store: CareerSaveStore in _created_stores:
		var _rm1: Error = store.delete_save()
		var _rm2: Error = store.delete_corrupt_backup()
	_created_stores.clear()
	CareerSaveStore.test_save_path_override = _saved_override


func _make_isolated_store(name_tag: String) -> CareerSaveStore:
	var path: String = "%s/p%d_%s.json" % [TEST_DIR, OS.get_process_id(), name_tag]
	var store: CareerSaveStore = CareerSaveStore.new(path)
	var _rm1: Error = store.delete_save()
	var _rm2: Error = store.delete_corrupt_backup()
	_created_stores.append(store)
	return store


func _write_raw(path: String, text: String) -> void:
	var _dir_err: Error = DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	assert_not_null(file, "Must be able to write test fixture at %s" % path)
	if file != null:
		file.store_string(text)
		file.close()


func _make_finished_duel_state(duel_id: String, outcome: DuelState.Outcome, player_hp: int) -> DuelState:
	var fa: CombatantState = CombatResolver.create_fixed_fighter(&"player", "P", _config)
	var fb: CombatantState = CombatResolver.create_fixed_fighter(&"opponent", "O", _config)
	fa.hp = player_hp
	fb.hp = 0 if outcome == DuelState.Outcome.WINNER_A else 30
	var st: DuelState = CombatResolver.create_initial_state(duel_id, fa, fb, _config)
	st.finished = true
	st.outcome = outcome
	st.end_reason = DuelState.EndReason.KO
	return st


func _build_multi_gen_dynasty() -> DynastyState:
	var dynasty: DynastyState = CareerService.start_new_dynasty(_catalog, _config, 1001)
	assert_not_null(dynasty)
	for idx: int in range(3):
		var duel_id: String = "g1_d%d" % (idx + 1)
		var final_st: DuelState = _make_finished_duel_state(duel_id, DuelState.Outcome.WINNER_A, 15 + idx * 5)
		var res: CareerRecordResult = CareerService.record_duel(dynasty.active_career, null, final_st, [], _config)
		assert_true(res.ok)
		dynasty.active_career = res.career
		dynasty.duel_counter += 1

	var gen2: DynastyState = CareerService.complete_retirement_and_create_successor(
		dynasty,
		DwarfSlots.TORSO,
		_catalog,
		_config,
		2002
	)
	assert_not_null(gen2)
	var d4: DuelState = _make_finished_duel_state("g2_d4", DuelState.Outcome.WINNER_B, 0)
	var r4: CareerRecordResult = CareerService.record_duel(gen2.active_career, null, d4, [], _config)
	assert_true(r4.ok)
	gen2.active_career = r4.career
	gen2.duel_counter += 1
	return gen2


func test_load_returns_not_found_when_file_missing() -> void:
	var store: CareerSaveStore = _make_isolated_store("missing_save")
	assert_false(store.has_save())

	var res: CareerSaveStore.LoadResult = store.load_dynasty(_catalog, _config)
	assert_eq(res.status, CareerSaveStore.LoadStatus.NOT_FOUND)
	assert_null(res.dynasty)
	assert_eq(res.backup_path, "")


func test_save_and_load_roundtrip_preserves_dynasty_and_rebuilds_stats() -> void:
	var store: CareerSaveStore = _make_isolated_store("roundtrip")
	var original: DynastyState = _build_multi_gen_dynasty()

	var save_err: Error = store.save_dynasty(original)
	assert_eq(save_err, OK, "save_dynasty must return OK")
	assert_true(store.has_save(), "Save file must exist after save_dynasty")
	assert_false(FileAccess.file_exists(store.get_save_path() + ".tmp"), "Temp file must be cleaned up")

	var load_res: CareerSaveStore.LoadResult = store.load_dynasty(_catalog, _config)
	assert_eq(load_res.status, CareerSaveStore.LoadStatus.OK)
	assert_not_null(load_res.dynasty)
	if load_res.dynasty == null:
		return

	var loaded: DynastyState = load_res.dynasty
	assert_eq(loaded.schema_version, CareerSaveStore.SCHEMA_VERSION)
	assert_eq(loaded.ruleset_version, CareerService.CAREER_RULESET_VERSION)
	assert_eq(loaded.duel_counter, original.duel_counter)
	assert_eq(loaded.next_seed, original.next_seed)
	assert_eq(loaded.ancestors.size(), 1)
	assert_eq(loaded.ancestors[0].passed_slot, DwarfSlots.TORSO)
	assert_eq(loaded.ancestors[0].wins, 3)

	var lc: CareerState = loaded.active_career
	assert_not_null(lc)
	assert_eq(lc.career_id, original.active_career.career_id)
	assert_eq(lc.outcome, CareerState.Outcome.ACTIVE)
	assert_eq(lc.stats.losses, 1)
	assert_eq(lc.stats.duels_played, 1)
	assert_eq(lc.recorded_duel_ids, original.active_career.recorded_duel_ids)
	assert_eq(lc.profile.generation, 2)
	assert_eq(lc.profile.inherited_slot, DwarfSlots.TORSO)
	assert_eq(lc.profile.inherited_part_id, original.active_career.profile.inherited_part_id)
	assert_eq(lc.profile.stats.max_hp, original.active_career.profile.stats.max_hp)
	assert_eq(lc.profile.stats.strength, original.active_career.profile.stats.strength)
	assert_eq(lc.profile.ability_id, original.active_career.profile.ability_id)
	assert_eq(lc.profile.passive_ids, original.active_career.profile.passive_ids)


func test_save_overwrites_existing_file_cleanly() -> void:
	var store: CareerSaveStore = _make_isolated_store("overwrite")
	var d1: DynastyState = CareerService.start_new_dynasty(_catalog, _config, 10)
	assert_eq(store.save_dynasty(d1), OK)

	var d2: DynastyState = _build_multi_gen_dynasty()
	assert_eq(store.save_dynasty(d2), OK, "Second save must overwrite existing file cleanly")

	var loaded: CareerSaveStore.LoadResult = store.load_dynasty(_catalog, _config)
	assert_eq(loaded.status, CareerSaveStore.LoadStatus.OK)
	assert_eq(loaded.dynasty.active_career.profile.generation, 2)
	assert_eq(loaded.dynasty.ancestors.size(), 1)


func test_corrupt_json_creates_backup_and_returns_error() -> void:
	var store: CareerSaveStore = _make_isolated_store("corrupt_json")
	var broken: String = "{not valid json!!!"
	_write_raw(store.get_save_path(), broken)

	var res: CareerSaveStore.LoadResult = store.load_dynasty(_catalog, _config)
	assert_eq(res.status, CareerSaveStore.LoadStatus.CORRUPT_JSON)
	assert_null(res.dynasty)
	assert_eq(res.backup_path, store.get_corrupt_backup_path())
	assert_true(FileAccess.file_exists(res.backup_path), "Corrupt backup file must be created")

	var backup_file: FileAccess = FileAccess.open(res.backup_path, FileAccess.READ)
	assert_not_null(backup_file)
	if backup_file != null:
		assert_eq(backup_file.get_as_text(), broken, "Backup must preserve original raw content")
		backup_file.close()


func test_unsupported_schema_version_creates_backup_and_returns_error() -> void:
	var store: CareerSaveStore = _make_isolated_store("bad_schema")
	var d: DynastyState = CareerService.start_new_dynasty(_catalog, _config, 55)
	var raw_dict: Dictionary = d.to_dict()
	raw_dict["schema_version"] = 99
	_write_raw(store.get_save_path(), JSON.stringify(raw_dict))

	var res: CareerSaveStore.LoadResult = store.load_dynasty(_catalog, _config)
	assert_eq(res.status, CareerSaveStore.LoadStatus.UNSUPPORTED_SCHEMA)
	assert_null(res.dynasty)
	assert_true(FileAccess.file_exists(res.backup_path), "Backup must be saved for unsupported schema")


func test_unknown_part_id_creates_backup_and_returns_invalid_data() -> void:
	var store: CareerSaveStore = _make_isolated_store("unknown_part")
	var d: DynastyState = CareerService.start_new_dynasty(_catalog, _config, 77)
	var raw_dict: Dictionary = d.to_dict()
	var active_dict: Dictionary = raw_dict["active_career"] as Dictionary
	var prof_dict: Dictionary = active_dict["profile"] as Dictionary
	prof_dict["head_part_id"] = "head_removed_in_patch"
	_write_raw(store.get_save_path(), JSON.stringify(raw_dict))

	var res: CareerSaveStore.LoadResult = store.load_dynasty(_catalog, _config)
	assert_eq(res.status, CareerSaveStore.LoadStatus.INVALID_DATA)
	assert_null(res.dynasty)
	assert_true(FileAccess.file_exists(res.backup_path), "Backup must be saved when part_id is unknown")


func test_override_priority_and_rejects_non_user_paths() -> void:
	var pid: int = OS.get_process_id()
	var override_path: String = "%s/p%d_override_test.json" % [TEST_DIR, pid]
	CareerSaveStore.test_save_path_override = override_path

	var default_store: CareerSaveStore = CareerSaveStore.new()
	_created_stores.append(default_store)
	assert_eq(default_store.get_save_path(), override_path, "test_save_path_override must shadow DEFAULT_SAVE_PATH")

	var explicit_path: String = "%s/p%d_explicit_test.json" % [TEST_DIR, pid]
	var explicit_store: CareerSaveStore = CareerSaveStore.new(explicit_path)
	_created_stores.append(explicit_store)
	assert_eq(explicit_store.get_save_path(), explicit_path, "Explicit path must win over override")

	var d: DynastyState = CareerService.start_new_dynasty(_catalog, _config, 88)
	var bad_store: CareerSaveStore = CareerSaveStore.new("res://must_not_write.json")
	assert_eq(bad_store.save_dynasty(d), ERR_INVALID_PARAMETER, "Non-user:// path must be rejected")
	var bad_load: CareerSaveStore.LoadResult = bad_store.load_dynasty(_catalog, _config)
	assert_eq(bad_load.status, CareerSaveStore.LoadStatus.IO_ERROR)


func test_finished_career_persists_and_restores_computed_summary() -> void:
	var store: CareerSaveStore = _make_isolated_store("finished_career")
	var dynasty: DynastyState = CareerService.start_new_dynasty(_catalog, _config, 303)
	for i: int in range(3):
		var st: DuelState = _make_finished_duel_state("fin_%d" % i, DuelState.Outcome.WINNER_A, 8)
		var rec: CareerRecordResult = CareerService.record_duel(dynasty.active_career, null, st, [], _config)
		assert_true(rec.ok)
		dynasty.active_career = rec.career

	assert_true(dynasty.active_career.is_finished())
	assert_eq(store.save_dynasty(dynasty), OK)

	var load_res: CareerSaveStore.LoadResult = store.load_dynasty(_catalog, _config)
	assert_eq(load_res.status, CareerSaveStore.LoadStatus.OK)
	var restored: CareerState = load_res.dynasty.active_career
	assert_true(restored.is_finished())
	assert_eq(restored.outcome, CareerState.Outcome.CHAMPION)
	assert_eq(restored.title_id, CareerService.TITLE_UNDEFEATED_CHAMPION)
	assert_ne(restored.career_title, "")
	assert_ne(restored.recommended_slot, &"")
