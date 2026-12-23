extends TestCase
## Юнит-тесты процедурного менеджера SFX AudioSfxManager (src/application/audio_sfx_manager.gd).
## Контракт: docs/architecture/stage4-pve-mvp-contract.md (§3), docs/gdd/stage4-pve-mvp.md (§5).

var _sfx: AudioSfxManager = null
var _config: BalanceConfig = null
var _catalog: DwarfPartCatalog = null
var _saved_web_autoplay: bool = false
var _saved_settings_override: String = ""
var _temp_save_stores: Array[CareerSaveStore] = []
var _temp_settings_stores: Array[SettingsStore] = []


func before_each() -> void:
	_saved_web_autoplay = AudioSfxManager.test_simulate_web_autoplay
	AudioSfxManager.test_simulate_web_autoplay = false
	_saved_settings_override = SettingsStore.test_settings_path_override
	_temp_save_stores.clear()
	_temp_settings_stores.clear()

	_sfx = AudioSfxManager.new()
	add_child_auto_free(_sfx)
	_config = BalanceConfig.new()
	_config.ruleset_version = "0.7-expansion"
	_catalog = DwarfPartCatalog.create_default_5x5x5_catalog(_config)


func after_each() -> void:
	AudioSfxManager.test_simulate_web_autoplay = _saved_web_autoplay
	SettingsStore.test_settings_path_override = _saved_settings_override
	for c_store: CareerSaveStore in _temp_save_stores:
		var _e1: Error = c_store.delete_save()
		var _e2: Error = c_store.delete_corrupt_backup()
	_temp_save_stores.clear()
	for s_store: SettingsStore in _temp_settings_stores:
		var _e3: Error = s_store.delete_settings()
	_temp_settings_stores.clear()


func _make_isolated_save_path(tag: String) -> String:
	var path: String = "user://test_audio_bgm/p%d_%s_career.json" % [OS.get_process_id(), tag]
	var store: CareerSaveStore = CareerSaveStore.new(path)
	var _e1: Error = store.delete_save()
	var _e2: Error = store.delete_corrupt_backup()
	_temp_save_stores.append(store)
	return path


func _make_isolated_settings_path(tag: String) -> String:
	var path: String = "user://test_audio_bgm/p%d_%s_settings.json" % [OS.get_process_id(), tag]
	var store: SettingsStore = SettingsStore.new(path)
	var _e1: Error = store.delete_settings()
	_temp_settings_stores.append(store)
	return path


func _make_stage2_duel_state(torso_a: StringName, torso_b: StringName) -> DuelState:
	var head: DwarfPartDefinition = _catalog.find_part(&"head_horned")
	var legs: DwarfPartDefinition = _catalog.find_part(&"legs_pegleg")
	var part_torso_a: DwarfPartDefinition = _catalog.find_part(torso_a)
	var part_torso_b: DwarfPartDefinition = _catalog.find_part(torso_b)
	var profile_a: DwarfProfile = DwarfGenerator.build_profile(
		head, part_torso_a, legs, _config, "Герой А", 1, "a_1"
	)
	var profile_b: DwarfProfile = DwarfGenerator.build_profile(
		head, part_torso_b, legs, _config, "Герой Б", 2, "b_1"
	)
	var fa: CombatantState = CombatResolver.create_fighter_from_profile(&"player", profile_a, _config)
	var fb: CombatantState = CombatResolver.create_fighter_from_profile(&"opponent", profile_b, _config)
	return CombatResolver.create_initial_state("sfx_priority_duel", fa, fb, _config)


func _resolve(state: DuelState, action_a: StringName, action_b: StringName) -> RoundResult:
	var cmd_a: ActionCommand = ActionCommand.new(state.duel_id, state.round_index, state.fighter_a.actor_id, action_a)
	var cmd_b: ActionCommand = ActionCommand.new(state.duel_id, state.round_index, state.fighter_b.actor_id, action_b)
	return CombatResolver.resolve_round(state, cmd_a, cmd_b, _config)


func _has_non_zero_pcm_sample(data: PackedByteArray) -> bool:
	var sample_count: int = data.size() / 2
	for i: int in range(sample_count):
		if data.decode_s16(i * 2) != 0:
			return true
	return false


func test_all_12_sfx_build_valid_16bit_pcm_wav_streams() -> void:
	assert_eq(AudioSfxManager.ALL_SFX_IDS.size(), 12, "Stage 5B defines exactly 12 procedural SFX IDs")
	assert_true(AudioSfxManager.ALL_SFX_IDS.has(AudioSfxManager.SFX_HEADBUTT))
	assert_true(AudioSfxManager.ALL_SFX_IDS.has(AudioSfxManager.SFX_ANCESTRAL_ROAST))

	for sfx_id: StringName in AudioSfxManager.ALL_SFX_IDS:
		var stream: AudioStreamWAV = _sfx.get_or_build_stream(sfx_id)
		assert_not_null(stream, "Stream must be synthesized for %s" % String(sfx_id))
		if stream == null:
			continue
		assert_eq(stream.format, AudioStreamWAV.FORMAT_16_BITS, "%s must use 16-bit PCM" % String(sfx_id))
		assert_eq(stream.mix_rate, AudioSfxManager.MIX_RATE, "%s must use 22050 Hz mix rate" % String(sfx_id))
		assert_false(stream.stereo, "%s must be mono" % String(sfx_id))
		assert_eq(stream.loop_mode, AudioStreamWAV.LOOP_DISABLED, "%s must not loop" % String(sfx_id))
		assert_true(stream.data.size() >= 200, "%s PCM buffer must not be trivially empty" % String(sfx_id))
		assert_eq(stream.data.size() % 2, 0, "%s PCM byte size must be even for 16-bit samples" % String(sfx_id))
		assert_true(_has_non_zero_pcm_sample(stream.data), "%s must contain audible non-zero waveform" % String(sfx_id))

		var cached: AudioStreamWAV = _sfx.get_or_build_stream(sfx_id)
		assert_eq(cached, stream, "%s stream must be cached between calls" % String(sfx_id))

	assert_null(_sfx.get_or_build_stream(&"unknown_sfx"), "Unknown sfx_id must return null")


func test_enable_disable_volume_unlock_and_play_sfx_in_headless() -> void:
	assert_true(_sfx.is_enabled(), "AudioSfxManager must be enabled by default")
	assert_approx_eq(_sfx.get_volume_linear(), 0.8, 0.0001)
	assert_false(_sfx.is_audio_unlocked(), "Audio unlock starts false until user gesture")

	assert_true(_sfx.play_sfx(AudioSfxManager.SFX_UI_TAP), "play_sfx must succeed in headless when enabled")
	assert_eq(_sfx.get_last_played_sfx(), AudioSfxManager.SFX_UI_TAP)
	assert_false(_sfx.play_sfx(&"nonexistent_sound"), "Unknown SFX must return false")

	_sfx.set_enabled(false)
	assert_false(_sfx.is_enabled())
	assert_false(_sfx.play_sfx(AudioSfxManager.SFX_STRIKE_HIT), "Disabled manager must reject play_sfx")
	assert_eq(_sfx.get_last_played_sfx(), AudioSfxManager.SFX_UI_TAP, "Rejected play_sfx must not overwrite last played")

	_sfx.set_volume_linear(2.5)
	assert_approx_eq(_sfx.get_volume_linear(), 1.0, 0.0001, "Volume must clamp to 1.0")
	_sfx.set_volume_linear(-0.5)
	assert_approx_eq(_sfx.get_volume_linear(), 0.0, 0.0001, "Volume must clamp to 0.0")

	var key_event: InputEventKey = InputEventKey.new()
	key_event.pressed = true
	key_event.echo = false
	key_event.keycode = KEY_SPACE
	_sfx._input(key_event)
	assert_true(_sfx.is_audio_unlocked(), "First key press must unlock Web audio gate")


func test_resolve_round_sfx_priority_anti_mash() -> void:
	# 1a. Каменная стойка (блок) имеет высший приоритет даже против Метательного топора.
	var st_stone_vs_axe: DuelState = _make_stage2_duel_state(&"torso_bouncer", &"torso_blacksmith")
	var r_stone_axe: RoundResult = _resolve(st_stone_vs_axe, CombatActions.STONE_STANCE, CombatActions.THROWING_AXE)
	assert_true(r_stone_axe.ok)
	assert_eq(AudioSfxManager.resolve_round_sfx_id(r_stone_axe), AudioSfxManager.SFX_STONE_STANCE)

	# 1b. Встречные Метательные топоры -> strike_clash.
	var st_axe_clash: DuelState = _make_stage2_duel_state(&"torso_blacksmith", &"torso_blacksmith")
	var r_axe_clash: RoundResult = _resolve(st_axe_clash, CombatActions.THROWING_AXE, CombatActions.THROWING_AXE)
	assert_true(r_axe_clash.ok)
	assert_eq(AudioSfxManager.resolve_round_sfx_id(r_axe_clash), AudioSfxManager.SFX_STRIKE_CLASH)

	# 1c. Метательный топор пробивает Защиту и сбивает Глоток эля -> throwing_axe.
	var st_axe_guard: DuelState = _make_stage2_duel_state(&"torso_blacksmith", &"torso_brewer")
	var r_axe_guard: RoundResult = _resolve(st_axe_guard, CombatActions.THROWING_AXE, CombatActions.GUARD)
	assert_true(r_axe_guard.ok)
	assert_eq(AudioSfxManager.resolve_round_sfx_id(r_axe_guard), AudioSfxManager.SFX_THROWING_AXE)

	var st_axe_ale: DuelState = _make_stage2_duel_state(&"torso_blacksmith", &"torso_brewer")
	st_axe_ale.fighter_b.hp -= 10
	var r_axe_ale: RoundResult = _resolve(st_axe_ale, CombatActions.THROWING_AXE, CombatActions.ALE_GULP)
	assert_true(r_axe_ale.ok)
	assert_eq(AudioSfxManager.resolve_round_sfx_id(r_axe_ale), AudioSfxManager.SFX_THROWING_AXE)

	# 1d. Успешный Глоток эля -> ale_gulp.
	var st_ale: DuelState = _make_stage2_duel_state(&"torso_brewer", &"torso_bouncer")
	st_ale.fighter_a.hp -= 15
	var r_ale: RoundResult = _resolve(st_ale, CombatActions.ALE_GULP, CombatActions.GUARD)
	assert_true(r_ale.ok)
	assert_eq(AudioSfxManager.resolve_round_sfx_id(r_ale), AudioSfxManager.SFX_ALE_GULP)

	# 1e. Каменная стойка вхолостую против Защиты -> stone_stance.
	var st_stone_wasted: DuelState = _make_stage2_duel_state(&"torso_bouncer", &"torso_brewer")
	var r_stone_wasted: RoundResult = _resolve(st_stone_wasted, CombatActions.STONE_STANCE, CombatActions.GUARD)
	assert_true(r_stone_wasted.ok)
	assert_eq(AudioSfxManager.resolve_round_sfx_id(r_stone_wasted), AudioSfxManager.SFX_STONE_STANCE)

	# 2. Защита против Удара -> guard_block.
	var st_guard: DuelState = _make_stage2_duel_state(&"torso_blacksmith", &"torso_bouncer")
	var r_guard: RoundResult = _resolve(st_guard, CombatActions.STRIKE, CombatActions.GUARD)
	assert_true(r_guard.ok)
	assert_eq(AudioSfxManager.resolve_round_sfx_id(r_guard), AudioSfxManager.SFX_GUARD_BLOCK)

	# 3. Удар против Удара -> strike_clash.
	var st_clash: DuelState = _make_stage2_duel_state(&"torso_blacksmith", &"torso_bouncer")
	var r_clash: RoundResult = _resolve(st_clash, CombatActions.STRIKE, CombatActions.STRIKE)
	assert_true(r_clash.ok)
	assert_eq(AudioSfxManager.resolve_round_sfx_id(r_clash), AudioSfxManager.SFX_STRIKE_CLASH)

	# 4. Удар против Насмешки -> strike_hit.
	var st_hit: DuelState = _make_stage2_duel_state(&"torso_blacksmith", &"torso_bouncer")
	var r_hit: RoundResult = _resolve(st_hit, CombatActions.STRIKE, CombatActions.TAUNT)
	assert_true(r_hit.ok)
	assert_eq(AudioSfxManager.resolve_round_sfx_id(r_hit), AudioSfxManager.SFX_STRIKE_HIT)

	# 5. Насмешка против Защиты -> taunt_hit.
	var st_taunt: DuelState = _make_stage2_duel_state(&"torso_blacksmith", &"torso_bouncer")
	var r_taunt: RoundResult = _resolve(st_taunt, CombatActions.TAUNT, CombatActions.GUARD)
	assert_true(r_taunt.ok)
	assert_eq(AudioSfxManager.resolve_round_sfx_id(r_taunt), AudioSfxManager.SFX_TAUNT_HIT)

	# 6. Пустой раунд (Защита против Защиты) и null -> тишина (&"").
	var st_empty: DuelState = _make_stage2_duel_state(&"torso_blacksmith", &"torso_bouncer")
	var r_empty: RoundResult = _resolve(st_empty, CombatActions.GUARD, CombatActions.GUARD)
	assert_true(r_empty.ok)
	assert_eq(AudioSfxManager.resolve_round_sfx_id(r_empty), &"")
	assert_eq(AudioSfxManager.resolve_round_sfx_id(null), &"")

	# Проверка проигрывания через play_for_round_result.
	assert_eq(_sfx.play_for_round_result(r_hit), AudioSfxManager.SFX_STRIKE_HIT)
	assert_eq(_sfx.get_last_played_sfx(), AudioSfxManager.SFX_STRIKE_HIT)


func test_resolve_duel_outcome_sfx_for_win_loss_and_draw() -> void:
	assert_eq(AudioSfxManager.resolve_duel_outcome_sfx_id(DuelState.Outcome.WINNER_A), AudioSfxManager.SFX_VICTORY)
	assert_eq(AudioSfxManager.resolve_duel_outcome_sfx_id(DuelState.Outcome.WINNER_B), AudioSfxManager.SFX_DEFEAT)
	assert_eq(AudioSfxManager.resolve_duel_outcome_sfx_id(DuelState.Outcome.DRAW), &"")
	assert_eq(AudioSfxManager.resolve_duel_outcome_sfx_id(DuelState.Outcome.NONE), &"")

	assert_eq(_sfx.play_for_duel_outcome(DuelState.Outcome.WINNER_A), AudioSfxManager.SFX_VICTORY)
	assert_eq(_sfx.get_last_played_sfx(), AudioSfxManager.SFX_VICTORY)
	assert_eq(_sfx.play_for_duel_outcome(DuelState.Outcome.WINNER_B), AudioSfxManager.SFX_DEFEAT)
	assert_eq(_sfx.get_last_played_sfx(), AudioSfxManager.SFX_DEFEAT)


func test_stage5b_headbutt_and_ancestral_roast_sfx_anti_mash_priority() -> void:
	# 1. Headbutt перебивает Strike, прерывает Taunt/Axe/Ale/Roast и сталкивается с Headbutt -> SFX_HEADBUTT.
	var st_hb_strike: DuelState = _make_stage2_duel_state(&"torso_berserker", &"torso_blacksmith")
	var r_hb_strike: RoundResult = _resolve(st_hb_strike, CombatActions.HEADBUTT, CombatActions.STRIKE)
	assert_true(r_hb_strike.ok)
	assert_eq(AudioSfxManager.resolve_round_sfx_id(r_hb_strike), AudioSfxManager.SFX_HEADBUTT)

	var st_hb_roast: DuelState = _make_stage2_duel_state(&"torso_berserker", &"torso_skald")
	var r_hb_roast: RoundResult = _resolve(st_hb_roast, CombatActions.HEADBUTT, CombatActions.ANCESTRAL_ROAST)
	assert_true(r_hb_roast.ok)
	assert_eq(AudioSfxManager.resolve_round_sfx_id(r_hb_roast), AudioSfxManager.SFX_HEADBUTT)

	var st_hb_clash: DuelState = _make_stage2_duel_state(&"torso_berserker", &"torso_berserker")
	var r_hb_clash: RoundResult = _resolve(st_hb_clash, CombatActions.HEADBUTT, CombatActions.HEADBUTT)
	assert_true(r_hb_clash.ok)
	assert_eq(AudioSfxManager.resolve_round_sfx_id(r_hb_clash), AudioSfxManager.SFX_HEADBUTT)

	# 2. Headbutt против Guard -> SFX_GUARD_BLOCK; против Stone Stance -> SFX_STONE_STANCE.
	var st_hb_guard: DuelState = _make_stage2_duel_state(&"torso_berserker", &"torso_bouncer")
	var r_hb_guard: RoundResult = _resolve(st_hb_guard, CombatActions.HEADBUTT, CombatActions.GUARD)
	assert_true(r_hb_guard.ok)
	assert_eq(AudioSfxManager.resolve_round_sfx_id(r_hb_guard), AudioSfxManager.SFX_GUARD_BLOCK)

	var st_hb_stone: DuelState = _make_stage2_duel_state(&"torso_berserker", &"torso_bouncer")
	var r_hb_stone: RoundResult = _resolve(st_hb_stone, CombatActions.HEADBUTT, CombatActions.STONE_STANCE)
	assert_true(r_hb_stone.ok)
	assert_eq(AudioSfxManager.resolve_round_sfx_id(r_hb_stone), AudioSfxManager.SFX_STONE_STANCE)

	# 3. Ancestral Roast пробивает Stone Stance, Guard, перекрикивает Taunt и в clash -> SFX_ANCESTRAL_ROAST.
	var st_roast_stone: DuelState = _make_stage2_duel_state(&"torso_skald", &"torso_bouncer")
	var r_roast_stone: RoundResult = _resolve(st_roast_stone, CombatActions.ANCESTRAL_ROAST, CombatActions.STONE_STANCE)
	assert_true(r_roast_stone.ok)
	assert_eq(AudioSfxManager.resolve_round_sfx_id(r_roast_stone), AudioSfxManager.SFX_ANCESTRAL_ROAST)

	var st_roast_guard: DuelState = _make_stage2_duel_state(&"torso_skald", &"torso_blacksmith")
	var r_roast_guard: RoundResult = _resolve(st_roast_guard, CombatActions.ANCESTRAL_ROAST, CombatActions.GUARD)
	assert_true(r_roast_guard.ok)
	assert_eq(AudioSfxManager.resolve_round_sfx_id(r_roast_guard), AudioSfxManager.SFX_ANCESTRAL_ROAST)

	var st_roast_clash: DuelState = _make_stage2_duel_state(&"torso_skald", &"torso_skald")
	var r_roast_clash: RoundResult = _resolve(st_roast_clash, CombatActions.ANCESTRAL_ROAST, CombatActions.ANCESTRAL_ROAST)
	assert_true(r_roast_clash.ok)
	assert_eq(AudioSfxManager.resolve_round_sfx_id(r_roast_clash), AudioSfxManager.SFX_ANCESTRAL_ROAST)

	# 4. Ancestral Roast прерывается Strike/Axe и игнорируется Ale Gulp.
	var st_roast_strike: DuelState = _make_stage2_duel_state(&"torso_skald", &"torso_blacksmith")
	var r_roast_strike: RoundResult = _resolve(st_roast_strike, CombatActions.ANCESTRAL_ROAST, CombatActions.STRIKE)
	assert_true(r_roast_strike.ok)
	assert_eq(AudioSfxManager.resolve_round_sfx_id(r_roast_strike), AudioSfxManager.SFX_STRIKE_HIT)

	var st_roast_axe: DuelState = _make_stage2_duel_state(&"torso_skald", &"torso_blacksmith")
	var r_roast_axe: RoundResult = _resolve(st_roast_axe, CombatActions.ANCESTRAL_ROAST, CombatActions.THROWING_AXE)
	assert_true(r_roast_axe.ok)
	assert_eq(AudioSfxManager.resolve_round_sfx_id(r_roast_axe), AudioSfxManager.SFX_THROWING_AXE)

	var st_roast_ale: DuelState = _make_stage2_duel_state(&"torso_skald", &"torso_brewer")
	st_roast_ale.fighter_b.hp -= 10
	var r_roast_ale: RoundResult = _resolve(st_roast_ale, CombatActions.ANCESTRAL_ROAST, CombatActions.ALE_GULP)
	assert_true(r_roast_ale.ok)
	assert_eq(AudioSfxManager.resolve_round_sfx_id(r_roast_ale), AudioSfxManager.SFX_ALE_GULP)

	# Проверяем проигрывание новых звуков в headless.
	assert_eq(_sfx.play_for_round_result(r_hb_strike), AudioSfxManager.SFX_HEADBUTT)
	assert_eq(_sfx.get_last_played_sfx(), AudioSfxManager.SFX_HEADBUTT)
	assert_eq(_sfx.play_for_round_result(r_roast_stone), AudioSfxManager.SFX_ANCESTRAL_ROAST)
	assert_eq(_sfx.get_last_played_sfx(), AudioSfxManager.SFX_ANCESTRAL_ROAST)


func test_bgm_registry_silent_fallback_no_restart_and_arena_mapping() -> void:
	# 1. Явный реестр из 3 BGM-треков без DirAccess по res://.
	assert_eq(AudioSfxManager.ALL_BGM_IDS.size(), 3, "Must define exactly 3 BGM tracks")
	assert_eq(AudioSfxManager.BGM_TRACK_PATHS.size(), 3)
	for track_id: StringName in AudioSfxManager.ALL_BGM_IDS:
		assert_true(AudioSfxManager.BGM_TRACK_PATHS.has(track_id))
		var path: String = str(AudioSfxManager.BGM_TRACK_PATHS[track_id])
		assert_true(path.begins_with("res://assets/audio/music/"), "BGM path must be under res://assets/audio/music/")
		assert_true(path.ends_with(".ogg"), "BGM path must use .ogg format")

	# 2. Маппинг 4 арен на 2 боевых трека (Tavern/Brewery -> tavern, Courtyard/Bridge -> stone).
	assert_eq(
		AudioSfxManager.resolve_duel_music_track("res://assets/arenas/tavern_arena.png"),
		AudioSfxManager.BGM_BRAWL_TAVERN
	)
	assert_eq(
		AudioSfxManager.resolve_duel_music_track("res://assets/arenas/brewery_arena.png"),
		AudioSfxManager.BGM_BRAWL_TAVERN
	)
	assert_eq(
		AudioSfxManager.resolve_duel_music_track("res://assets/arenas/courtyard_arena.png"),
		AudioSfxManager.BGM_BRAWL_STONE
	)
	assert_eq(
		AudioSfxManager.resolve_duel_music_track("res://assets/arenas/mountain_bridge_arena.png"),
		AudioSfxManager.BGM_BRAWL_STONE
	)
	assert_eq(
		AudioSfxManager.resolve_duel_music_track(""),
		AudioSfxManager.BGM_BRAWL_TAVERN,
		"Empty/fallback arena path must resolve safely to BGM_BRAWL_TAVERN"
	)

	# 3. Безопасный silent fallback без ошибок, даже если .ogg ещё нет на диске, и запрет перезапуска петли.
	assert_true(_sfx.is_music_enabled(), "Music must be enabled by default")
	assert_approx_eq(_sfx.get_music_volume(), SettingsStore.DEFAULT_MUSIC_VOLUME, 0.0001)
	assert_eq(_sfx.get_current_music_track(), &"")
	assert_eq(_sfx.get_music_start_count(), 0)

	assert_true(_sfx.play_music(AudioSfxManager.BGM_MENU))
	assert_eq(_sfx.get_current_music_track(), AudioSfxManager.BGM_MENU)
	assert_eq(_sfx.get_music_start_count(), 1)

	# Повторный вызов того же трека НЕ перезапускает петлю.
	assert_true(_sfx.play_music(AudioSfxManager.BGM_MENU))
	assert_eq(_sfx.get_current_music_track(), AudioSfxManager.BGM_MENU)
	assert_eq(_sfx.get_music_start_count(), 1, "Re-requesting active BGM track must NOT restart loop")

	# Переключение между треками увеличивает счётчик запусков.
	assert_true(_sfx.play_music(AudioSfxManager.BGM_BRAWL_TAVERN))
	assert_eq(_sfx.get_current_music_track(), AudioSfxManager.BGM_BRAWL_TAVERN)
	assert_eq(_sfx.get_music_start_count(), 2)

	assert_true(_sfx.play_music(AudioSfxManager.BGM_BRAWL_STONE))
	assert_eq(_sfx.get_current_music_track(), AudioSfxManager.BGM_BRAWL_STONE)
	assert_eq(_sfx.get_music_start_count(), 3)

	# Неизвестный ID отклоняется без сброса текущего трека.
	assert_false(_sfx.play_music(&"bgm_unknown"))
	assert_eq(_sfx.get_current_music_track(), AudioSfxManager.BGM_BRAWL_STONE)

	_sfx.stop_music()
	assert_eq(_sfx.get_current_music_track(), &"")
	assert_eq(_sfx.get_pending_music_track(), &"")


func test_bgm_web_autoplay_pending_track_unlock_and_mute_toggle() -> void:
	AudioSfxManager.test_simulate_web_autoplay = true

	# Регистрируем in-memory AudioStream (синтезированный WAV) для проверки кэша без .ogg на диске.
	var mock_stream: AudioStreamWAV = _sfx.get_or_build_stream(AudioSfxManager.SFX_UI_TAP)
	assert_not_null(mock_stream)
	_sfx.register_music_stream(AudioSfxManager.BGM_MENU, mock_stream)
	assert_true(_sfx.has_music_asset(AudioSfxManager.BGM_MENU))
	assert_eq(_sfx.get_or_load_music_stream(AudioSfxManager.BGM_MENU), mock_stream)

	# До первого пользовательского ввода в Web музыка откладывается в pending и не стартует.
	assert_false(_sfx.is_audio_unlocked())
	assert_false(_sfx.play_music(AudioSfxManager.BGM_MENU))
	assert_eq(_sfx.get_current_music_track(), AudioSfxManager.BGM_MENU)
	assert_eq(_sfx.get_pending_music_track(), AudioSfxManager.BGM_MENU)
	assert_eq(_sfx.get_music_start_count(), 0, "BGM must wait for Web Autoplay unlock before starting")

	# Первый ввод (unlock_audio) автоматически запускает отложенный трек.
	_sfx.unlock_audio()
	assert_true(_sfx.is_audio_unlocked())
	assert_eq(_sfx.get_pending_music_track(), &"")
	assert_eq(_sfx.get_music_start_count(), 1, "unlock_audio must start pending BGM track")

	# Выключение музыки глушит её (не трогая SFX), повторное включение возобновляет текущий трек.
	_sfx.set_music_enabled(false)
	assert_false(_sfx.is_music_enabled())
	assert_true(_sfx.is_enabled(), "Disabling music must NOT disable SFX")
	assert_false(_sfx.play_music(AudioSfxManager.BGM_BRAWL_TAVERN))
	assert_eq(_sfx.get_current_music_track(), AudioSfxManager.BGM_BRAWL_TAVERN)
	assert_eq(_sfx.get_music_start_count(), 1, "Muted music must record active track without starting playback")

	_sfx.set_music_enabled(true)
	assert_true(_sfx.is_music_enabled())
	assert_eq(_sfx.get_music_start_count(), 2, "Re-enabling music must resume current track")

	# Зажим громкости музыки в [0.0, 1.0].
	_sfx.set_music_volume(2.0)
	assert_approx_eq(_sfx.get_music_volume(), 1.0, 0.0001)
	_sfx.set_music_volume(-0.5)
	assert_approx_eq(_sfx.get_music_volume(), 0.0, 0.0001)


func test_main_bgm_screen_transitions_arena_switch_and_music_persistence() -> void:
	var save_file: String = _make_isolated_save_path("bgm_main")
	var settings_file: String = _make_isolated_settings_path("bgm_main")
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

	var sfx: AudioSfxManager = main_node.get_audio_sfx_manager()
	assert_not_null(sfx)
	if sfx == null:
		return

	# 1. На главном меню играет BGM_MENU.
	assert_eq(main_node.get_screen_state(), Main.ScreenState.MAIN_MENU)
	assert_eq(sfx.get_current_music_track(), AudioSfxManager.BGM_MENU)
	var menu_starts: int = sfx.get_music_start_count()
	assert_eq(menu_starts, 1)

	# 2. Переходы MAIN_MENU -> BIRTH -> HALL_OF_ANCESTORS не перезапускают BGM_MENU.
	main_node.start_new_dynasty(555)
	assert_eq(main_node.get_screen_state(), Main.ScreenState.BIRTH)
	assert_eq(sfx.get_current_music_track(), AudioSfxManager.BGM_MENU)
	assert_eq(sfx.get_music_start_count(), menu_starts, "BIRTH must keep BGM_MENU without restart")

	main_node.open_hall_of_ancestors()
	assert_eq(main_node.get_screen_state(), Main.ScreenState.HALL_OF_ANCESTORS)
	assert_eq(sfx.get_current_music_track(), AudioSfxManager.BGM_MENU)
	assert_eq(sfx.get_music_start_count(), menu_starts, "HALL_OF_ANCESTORS must keep BGM_MENU without restart")

	# 3. Вход в дуэль переключает BGM в соответствии с выбранной ареной DuelScreen (Tavern vs Stone).
	var duel_screen: Node = main_node.get_node_or_null("DuelScreen")
	assert_not_null(duel_screen)
	var saw_tavern: bool = false
	var saw_stone: bool = false
	for idx: int in range(4):
		main_node.enter_tavern(101 + idx, 201 + idx)
		assert_eq(main_node.get_screen_state(), Main.ScreenState.DUEL)
		var arena_path: String = str(duel_screen.call(&"get_current_arena_path")) if duel_screen != null else ""
		var expected_track: StringName = AudioSfxManager.resolve_duel_music_track(arena_path)
		assert_eq(
			sfx.get_current_music_track(),
			expected_track,
			"Duel BGM must match arena '%s'" % arena_path
		)
		if expected_track == AudioSfxManager.BGM_BRAWL_TAVERN:
			saw_tavern = true
		elif expected_track == AudioSfxManager.BGM_BRAWL_STONE:
			saw_stone = true
	assert_true(saw_tavern, "4-arena rotation must trigger BGM_BRAWL_TAVERN at least once")
	assert_true(saw_stone, "4-arena rotation must trigger BGM_BRAWL_STONE at least once")

	# 4. Возврат в меню возвращает BGM_MENU.
	main_node.open_main_menu()
	assert_eq(main_node.get_screen_state(), Main.ScreenState.MAIN_MENU)
	assert_eq(sfx.get_current_music_track(), AudioSfxManager.BGM_MENU)

	# 5. Настройки музыки сохраняются в settings.json, не затрагивают SFX и переживают сброс династии и рестарт.
	main_node.set_music_enabled(false)
	main_node.set_music_volume(0.25)
	assert_false(main_node.is_music_enabled())
	assert_approx_eq(main_node.get_music_volume(), 0.25, 0.0001)
	assert_true(main_node.is_sound_enabled(), "Toggling music must not affect SFX setting")
	assert_false(sfx.is_music_enabled())
	assert_approx_eq(sfx.get_music_volume(), 0.25, 0.0001)
	assert_true(FileAccess.file_exists(settings_file))

	main_node.start_new_dynasty(777)
	assert_false(main_node.is_music_enabled(), "New dynasty must not reset music_enabled")
	assert_approx_eq(main_node.get_music_volume(), 0.25, 0.0001, "New dynasty must not reset music_volume")

	var restarted: Main = packed.instantiate() as Main
	restarted.forced_mode = Main.AppMode.AUTO
	restarted.save_path = save_file
	restarted.settings_path = settings_file
	restarted.persistence_enabled = true
	add_child_auto_free(restarted)

	assert_false(restarted.is_music_enabled(), "Restarted Main must restore music_enabled=false")
	assert_approx_eq(restarted.get_music_volume(), 0.25, 0.0001, "Restarted Main must restore music_volume=0.25")
	assert_true(restarted.is_sound_enabled(), "Restarted Main must preserve independent sound_enabled=true")
	var restarted_sfx: AudioSfxManager = restarted.get_audio_sfx_manager()
	assert_not_null(restarted_sfx)
	if restarted_sfx != null:
		assert_false(restarted_sfx.is_music_enabled())
		assert_approx_eq(restarted_sfx.get_music_volume(), 0.25, 0.0001)
