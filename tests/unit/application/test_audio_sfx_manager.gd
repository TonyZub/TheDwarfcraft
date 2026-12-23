extends TestCase
## Юнит-тесты процедурного менеджера SFX AudioSfxManager (src/application/audio_sfx_manager.gd).
## Контракт: docs/architecture/stage4-pve-mvp-contract.md (§3), docs/gdd/stage4-pve-mvp.md (§5).

var _sfx: AudioSfxManager = null
var _config: BalanceConfig = null
var _catalog: DwarfPartCatalog = null


func before_each() -> void:
	_sfx = AudioSfxManager.new()
	add_child_auto_free(_sfx)
	_config = BalanceConfig.new()
	_config.ruleset_version = "0.7-expansion"
	_catalog = DwarfPartCatalog.create_default_5x5x5_catalog(_config)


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
