extends TestCase
## Юнит-тесты Этапа 5A (Асинхронные дуэли с призраками друзей):
## DuelTransport / LocalBotTransport / асинхронный шов 5B, WebGhostLink (?ghost= / #ghost=),
## L10n.bot_name(&"ghost_bot") / ghost_error_text, режим GHOST_DUEL в Main (реванш, выход,
## ?ghost= автопревью без сохранения, 100% гарантия нетронутости CareerState и career_save.json).
## Контракт: docs/architecture/stage5a-ghost-duels-contract.md (§4–§5).


class MockAsyncTransport extends DuelTransport:
	var started_count: int = 0
	var requested_rounds: Array[int] = []
	var sent_player_actions: Array[StringName] = []
	var poll_ticks: int = 0
	var closed_count: int = 0

	func get_transport_id() -> StringName:
		return &"mock_async"

	func is_remote() -> bool:
		return true

	func get_opponent_strategy_id() -> StringName:
		return &"remote_friend"

	func get_opponent_display_name() -> String:
		return "Друг"

	func on_duel_started(
		_initial_state: DuelState,
		_config: BalanceConfig,
		_opponent_actor_id: StringName
	) -> void:
		started_count += 1

	func request_opponent_action(state: DuelState, _config: BalanceConfig) -> void:
		if state != null:
			requested_rounds.append(state.round_index)

	func send_player_action(command: ActionCommand) -> void:
		if command != null:
			sent_player_actions.append(command.action_id)

	func poll(_delta: float) -> void:
		poll_ticks += 1

	func close() -> void:
		closed_count += 1

	func deliver_opponent_action(round_index: int, action_id: StringName) -> void:
		opponent_action_ready.emit(round_index, action_id)


var _saved_url_override: String = ""
var _saved_settings_override: String = ""
var _saved_locale_override: String = ""
var _saved_setting_locale: String = ""
var _saved_server_locale: String = ""
var _temp_save_stores: Array[CareerSaveStore] = []
var _temp_settings_stores: Array[SettingsStore] = []


func before_each() -> void:
	_saved_url_override = WebGhostLink.test_url_override
	WebGhostLink.test_url_override = ""
	_saved_settings_override = SettingsStore.test_settings_path_override
	_saved_locale_override = L10n.test_system_locale_override
	_saved_setting_locale = L10n.get_setting_locale()
	_saved_server_locale = TranslationServer.get_locale()
	_temp_save_stores.clear()
	_temp_settings_stores.clear()


func after_each() -> void:
	WebGhostLink.test_url_override = _saved_url_override
	SettingsStore.test_settings_path_override = _saved_settings_override
	L10n.test_system_locale_override = _saved_locale_override
	var _r_loc: String = L10n.set_locale(_saved_setting_locale)
	if not _saved_server_locale.is_empty():
		TranslationServer.set_locale(_saved_server_locale)
	for c_store: CareerSaveStore in _temp_save_stores:
		var _e1: Error = c_store.delete_save()
		var _e2: Error = c_store.delete_corrupt_backup()
	_temp_save_stores.clear()
	for s_store: SettingsStore in _temp_settings_stores:
		var _e3: Error = s_store.delete_settings()
	_temp_settings_stores.clear()


func _make_save_path(tag: String) -> String:
	var path: String = "user://test_ghost_duel/p%d_%s_career.json" % [OS.get_process_id(), tag]
	var store: CareerSaveStore = CareerSaveStore.new(path)
	var _e1: Error = store.delete_save()
	var _e2: Error = store.delete_corrupt_backup()
	_temp_save_stores.append(store)
	return path


func _make_settings_path(tag: String) -> String:
	var path: String = "user://test_ghost_duel/p%d_%s_settings.json" % [OS.get_process_id(), tag]
	var store: SettingsStore = SettingsStore.new(path)
	var _e1: Error = store.delete_settings()
	_temp_settings_stores.append(store)
	return path


func _make_sample_challenge() -> GhostChallenge:
	var ch: GhostChallenge = GhostChallenge.new()
	ch.head_part_id = &"head_bucket"
	ch.torso_part_id = &"torso_blacksmith"
	ch.legs_part_id = &"legs_iron_boots"
	ch.generation = 4
	ch.wins = 3
	ch.losses = 1
	ch.draws = 0
	ch.outcome = GhostChallenge.OUTCOME_CHAMPION
	ch.title_id = CareerEvaluator.TITLE_CHAMPION_TORSO
	ch.display_name = "Торвальд Железный Кулак"
	ch.strike_pct = 55
	ch.guard_pct = 25
	ch.taunt_pct = 20
	ch.ability_pct = 50
	ch.block_skill_pct = 60
	ch.taunt_skill_pct = 45
	return ch


func _drive_controller_to_finish(ctrl: DuelController) -> DuelState:
	var safety: int = 0
	while ctrl.get_phase() != DuelController.Phase.FINISHED and safety < 30:
		safety += 1
		assert_eq(ctrl.get_phase(), DuelController.Phase.SELECTING)
		var available: Array[StringName] = ctrl.get_available_player_actions()
		var pick: StringName = CombatActions.STRIKE if available.has(CombatActions.STRIKE) else CombatActions.TAUNT
		assert_true(ctrl.submit_player_action(pick))
		ctrl.notify_presentation_finished()
	assert_eq(ctrl.get_phase(), DuelController.Phase.FINISHED)
	return ctrl.get_state()


func _read_raw_file(path: String) -> String:
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	assert_not_null(file, "Must read file %s" % path)
	if file == null:
		return ""
	var text: String = file.get_as_text()
	file.close()
	return text


func test_duel_controller_supports_async_transport_seam_and_local_bot_transport() -> void:
	var cfg: BalanceConfig = BalanceConfig.new()
	var ctrl: DuelController = DuelController.new()
	add_child_auto_free(ctrl)

	var fa: CombatantState = CombatResolver.create_fixed_fighter(&"player", "P", cfg)
	var fb: CombatantState = CombatResolver.create_fixed_fighter(&"opponent", "O", cfg)
	var async_tr: MockAsyncTransport = MockAsyncTransport.new()

	ctrl.start_duel_with_transport(fa, fb, cfg, async_tr, "async_seam_1")
	assert_eq(ctrl.get_transport(), async_tr)
	assert_eq(async_tr.started_count, 1)
	assert_eq(async_tr.requested_rounds, [1], "Transport must be asked for round 1 opponent action")
	assert_eq(ctrl.get_bot_strategy_id(), &"remote_friend")
	assert_eq(ctrl.get_bot_display_name(), "Друг")

	# Игрок фиксирует ход раньше удалённого соперника — контроллер ждёт сигнал транспорта.
	assert_true(ctrl.submit_player_action(CombatActions.STRIKE))
	assert_eq(async_tr.sent_player_actions, [CombatActions.STRIKE])
	assert_eq(ctrl.get_phase(), DuelController.Phase.SELECTING, "Must wait for async opponent action before resolving")

	# step_time вызывает poll() на транспорте.
	ctrl.step_time(0.25)
	assert_eq(async_tr.poll_ticks, 1)

	# Неправильный номер раунда игнорируется, правильный немедленно резолвит раунд!
	async_tr.deliver_opponent_action(99, CombatActions.GUARD)
	assert_eq(ctrl.get_phase(), DuelController.Phase.SELECTING)
	async_tr.deliver_opponent_action(1, CombatActions.GUARD)
	assert_eq(ctrl.get_phase(), DuelController.Phase.PRESENTING, "Round must resolve once opponent action arrives")
	assert_eq(ctrl.get_state().fighter_a.hp, 67, "Strike vs Guard counter must resolve via CombatResolver")

	ctrl.reset_to_idle()
	assert_true(async_tr.closed_count >= 1, "reset_to_idle must close active transport")
	assert_null(ctrl.get_transport())

	# Проверка LocalBotTransport с GhostBotStrategy (детерминизм и имя).
	var ghost_bot: GhostBotStrategy = GhostBotStrategy.new(_make_sample_challenge())
	var local_tr: LocalBotTransport = LocalBotTransport.new(ghost_bot, 777)
	assert_false(local_tr.is_remote())
	assert_eq(local_tr.get_transport_id(), LocalBotTransport.TRANSPORT_ID)
	assert_eq(local_tr.get_opponent_strategy_id(), GhostBotStrategy.STRATEGY_ID)
	assert_eq(local_tr.get_opponent_display_name(), "Призрак")


func test_web_ghost_link_extracts_query_and_hash_and_builds_share_text() -> void:
	var code: String = GhostCodec.encode(_make_sample_challenge())
	assert_eq(code.length(), 32)

	# Без test_url_override в headless build_share_text возвращает чистый код, а read_initial_ghost_param — "".
	assert_eq(WebGhostLink.build_share_text(code), code)
	assert_eq(WebGhostLink.read_initial_ghost_param(), "")

	# Парсинг query, hash и URL-кодирования.
	assert_eq(
		WebGhostLink.extract_ghost_param_from_url("https://tonyzub.github.io/dwarfcraft/?ghost=%s" % code),
		code
	)
	assert_eq(
		WebGhostLink.extract_ghost_param_from_url("https://example.com/play?utm=tg&ghost=%s&lang=en#top" % code),
		code
	)
	assert_eq(
		WebGhostLink.extract_ghost_param_from_url("https://example.com/play#ghost=%s" % code),
		code
	)
	assert_eq(
		WebGhostLink.extract_ghost_param_from_url("https://example.com/play#/menu?ghost=%s&x=1" % code),
		code
	)
	assert_eq(
		WebGhostLink.extract_ghost_param_from_url("https://example.com/play?ghost=BROKEN_CODE"),
		"BROKEN_CODE"
	)
	assert_eq(
		WebGhostLink.extract_ghost_param_from_url("https://example.com/play?utm=tg"),
		""
	)

	# С test_url_override build_share_text формирует полную Web-ссылку и сбрасывает старые query/hash.
	WebGhostLink.test_url_override = "https://tonyzub.github.io/dwarfcraft/index.html?ghost=%s#frag" % code
	assert_eq(WebGhostLink.read_initial_ghost_param(), code)
	assert_eq(
		WebGhostLink.build_share_text(code),
		"https://tonyzub.github.io/dwarfcraft/index.html?ghost=%s" % code
	)


func test_l10n_ghost_bot_name_and_error_texts() -> void:
	var _r1: String = L10n.set_locale("ru")
	assert_eq(L10n.bot_name(GhostBotStrategy.STRATEGY_ID), "Призрак")
	assert_false(L10n.ghost_error_text(GhostCodec.ERR_BAD_CHECKSUM).is_empty())
	assert_false(L10n.ghost_error_text(GhostCodec.ERR_INVALID_FORMAT).begins_with("GHOST_ERR_"))

	var _r2: String = L10n.set_locale("en")
	assert_eq(L10n.bot_name(GhostBotStrategy.STRATEGY_ID), "Ghost")
	assert_false(L10n.ghost_error_text(GhostCodec.ERR_BAD_CHECKSUM).begins_with("GHOST_ERR_"))


func test_main_ghost_duel_does_not_touch_active_career_or_save_file_and_supports_rematch() -> void:
	var save_file: String = _make_save_path("career_untouched")
	var settings_file: String = _make_settings_path("career_untouched")
	var packed: PackedScene = ResourceLoader.load("res://src/main.tscn") as PackedScene
	assert_not_null(packed)
	if packed == null:
		return

	var main_node: Main = packed.instantiate() as Main
	main_node.forced_mode = Main.AppMode.CAREER
	main_node.save_path = save_file
	main_node.settings_path = settings_file
	main_node.persistence_enabled = true
	add_child_auto_free(main_node)

	# Играем 1 обычную карьерную дуэль, чтобы в career_save.json был реальный прогресс.
	main_node.enter_tavern(101, 201)
	var ctrl: DuelController = main_node.get_duel_controller()
	var _career_fin: DuelState = _drive_controller_to_finish(ctrl)

	var career_before: CareerState = main_node.get_active_career()
	var save_before_raw: String = _read_raw_file(save_file)
	assert_eq(career_before.stats.duels_played, 1)

	# Проверяем генерацию кода вызова из активной карьеры и копирование.
	var own_code: String = main_node.build_ghost_code_for_active_career()
	assert_true(own_code.begins_with(GhostCodec.CODE_PREFIX))
	assert_eq(main_node.copy_ghost_challenge(own_code), own_code)

	# Стартуем дуэль с призраком друга из полного сообщения мессенджера.
	var friend_challenge: GhostChallenge = _make_sample_challenge()
	var friend_code: String = GhostCodec.encode(friend_challenge)
	var decode_res: GhostCodec.DecodeResult = main_node.start_ghost_duel_from_input(
		"Побей моего чемпиона! https://example.com/?ghost=%s" % friend_code,
		4242
	)
	assert_true(decode_res.ok)
	assert_true(main_node.is_ghost_duel_active())
	assert_eq(main_node.get_screen_state(), Main.ScreenState.DUEL)
	assert_eq(ctrl.get_bot_strategy_id(), GhostBotStrategy.STRATEGY_ID)
	assert_eq(
		ctrl.get_state().fighter_a.profile.dwarf_id,
		career_before.profile.dwarf_id,
		"Ghost duel must use active career dwarf when dynasty exists"
	)
	assert_eq(ctrl.get_state().fighter_b.profile.torso.part_id, &"torso_blacksmith")

	# Доигрываем дуэль с призраком до конца.
	var _ghost_fin_1: DuelState = _drive_controller_to_finish(ctrl)
	assert_true(main_node.is_ghost_duel_active())

	# Реванш против того же призрака.
	assert_true(main_node.rematch_ghost_duel(4243))
	assert_eq(ctrl.get_phase(), DuelController.Phase.SELECTING)
	assert_eq(ctrl.get_state().round_index, 1)
	assert_eq(ctrl.get_state().fighter_b.profile.torso.part_id, &"torso_blacksmith")
	var _ghost_fin_2: DuelState = _drive_controller_to_finish(ctrl)

	# Выход в меню сбрасывает контекст призрака.
	main_node.open_main_menu()
	assert_false(main_node.is_ghost_duel_active())
	assert_null(main_node.get_active_ghost_challenge())

	# ГАРАНТИЯ: CareerState и career_save.json не изменились ни на байт!
	var career_after: CareerState = main_node.get_active_career()
	assert_eq(career_after.stats.duels_played, career_before.stats.duels_played)
	assert_eq(career_after.stats.wins, career_before.stats.wins)
	assert_eq(career_after.stats.losses, career_before.stats.losses)
	assert_eq(career_after.stats.draws, career_before.stats.draws)
	assert_eq(career_after.stats.total_rounds, career_before.stats.total_rounds)
	assert_eq(career_after.recorded_duel_ids, career_before.recorded_duel_ids)
	assert_eq(_read_raw_file(save_file), save_before_raw, "career_save.json must stay byte-for-byte untouched")


func test_main_web_ghost_link_boots_preview_without_save_and_guest_duel_creates_no_save() -> void:
	var save_file: String = _make_save_path("web_link_no_save")
	var settings_file: String = _make_settings_path("web_link_no_save")
	var friend_code: String = GhostCodec.encode(_make_sample_challenge())
	WebGhostLink.test_url_override = "https://tonyzub.github.io/dwarfcraft/?ghost=%s" % friend_code

	var packed: PackedScene = ResourceLoader.load("res://src/main.tscn") as PackedScene
	assert_not_null(packed)
	if packed == null:
		return

	var main_node: Main = packed.instantiate() as Main
	main_node.forced_mode = Main.AppMode.AUTO
	main_node.save_path = save_file
	main_node.settings_path = settings_file
	main_node.persistence_enabled = true
	add_child_auto_free(main_node)

	assert_eq(main_node.get_screen_state(), Main.ScreenState.MAIN_MENU)
	assert_false(FileAccess.file_exists(save_file), "Booting from ?ghost= link must NOT create career_save.json")

	var pending: GhostCodec.DecodeResult = main_node.get_pending_initial_ghost_result()
	assert_not_null(pending, "Main must decode initial ?ghost= URL parameter")
	if pending == null:
		return
	assert_true(pending.ok)
	assert_eq(pending.challenge.torso_part_id, &"torso_blacksmith")

	# Гость без сохранения запускает и завершает дуэль с призраком -> career_save.json по-прежнему не создаётся!
	assert_true(main_node.start_ghost_duel(pending.challenge, 999))
	assert_true(main_node.is_ghost_duel_active())
	var _fin: DuelState = _drive_controller_to_finish(main_node.get_duel_controller())
	assert_false(FileAccess.file_exists(save_file), "Guest ghost duel must NEVER create career_save.json")

	# Битый ?ghost= в URL безопасно фиксирует ошибку без краша.
	WebGhostLink.test_url_override = "https://tonyzub.github.io/dwarfcraft/?ghost=INVALID_LINK"
	var bad_main: Main = packed.instantiate() as Main
	bad_main.forced_mode = Main.AppMode.AUTO
	bad_main.save_path = save_file
	bad_main.settings_path = settings_file
	bad_main.persistence_enabled = true
	add_child_auto_free(bad_main)
	var bad_pending: GhostCodec.DecodeResult = bad_main.get_pending_initial_ghost_result()
	assert_not_null(bad_pending)
	if bad_pending != null:
		assert_false(bad_pending.ok)
		assert_eq(bad_pending.error_code, GhostCodec.ERR_INVALID_FORMAT)
