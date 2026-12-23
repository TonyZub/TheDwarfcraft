class_name Main
extends Control
## Корневая сцена-композитор и навигатор приложения
## (Core Lab v0.2 + Variation v0.3 + Career v0.4 + PvE MVP v0.5).
## Контракты:
##   - docs/architecture/stage2-variation-contract.md (§5)
##   - docs/architecture/stage3-career-contract.md (§5)
##   - docs/architecture/stage4-pve-mvp-contract.md (§4)

const DUEL_SCREEN_SCENE_PATH: String = "res://src/presentation/screens/duel_screen.tscn"
const BIRTH_SCREEN_SCENE_PATH: String = "res://src/presentation/screens/birth_screen.tscn"
const RETIREMENT_SCREEN_SCENE_PATH: String = "res://src/presentation/screens/retirement_screen.tscn"
const MAIN_MENU_SCENE_PATH: String = "res://src/presentation/screens/main_menu_screen.tscn"
const HALL_OF_ANCESTORS_SCENE_PATH: String = "res://src/presentation/screens/hall_of_ancestors_screen.tscn"
const RULES_OVERLAY_SCENE_PATH: String = "res://src/presentation/screens/rules_overlay.tscn"

const CORE_LAB_BALANCE_PATH: String = "res://content/balance/core_lab_balance.tres"
const VARIATION_BALANCE_PATH: String = "res://content/balance/variation_balance.tres"
const PART_CATALOG_PATH: String = "res://content/parts/dwarf_part_catalog.tres"
const BOT_PROFILE_PATHS: Array[String] = [
	"res://content/bots/bot_aggressor.tres",
	"res://content/bots/bot_defender.tres",
	"res://content/bots/bot_provoker.tres",
]

const PLAYER_ACTOR_ID: StringName = &"player"
const OPPONENT_ACTOR_ID: StringName = &"opponent"
const DEFAULT_PLAYER_NAME: String = "Торвальд"
const DEFAULT_OPPONENT_NAME: String = "Брин"
const MAX_REROLL_ATTEMPTS: int = 8
const SHOWCASE_DWARF_SEED: int = 42

enum AppMode {
	AUTO,
	CORE_LAB,
	VARIATION,
	CAREER,
}

enum ScreenState {
	FALLBACK,
	MAIN_MENU,
	BIRTH,
	DUEL,
	RETIREMENT,
	HALL_OF_ANCESTORS,
}

## Настройки для тестов (можно выставлять до add_child):
var forced_mode: AppMode = AppMode.AUTO
var persistence_enabled: bool = true
var save_path: String = ""
var settings_path: String = ""
var skip_main_menu: bool = false

@onready var _fallback_container: CenterContainer = $CenterContainer
@onready var _status_label: Label = %StatusLabel

var _controller: DuelController = null
var _sfx: AudioSfxManager = null
var _balance_config: BalanceConfig = null
var _part_catalog: DwarfPartCatalog = null
var _bot_profiles: Array[BotProfile] = []
var _current_player_profile: DwarfProfile = null
var _selected_bot_profile_id: StringName = &""
var _active_mode: AppMode = AppMode.CORE_LAB
var _screen_state: ScreenState = ScreenState.FALLBACK
var _rules_open: bool = false

var _duel_screen: Control = null
var _birth_screen: Control = null
var _retirement_screen: Control = null
var _main_menu_screen: Control = null
var _hall_screen: Control = null
var _rules_overlay: Control = null

var _save_store: CareerSaveStore = null
var _settings_store: SettingsStore = null
var _settings: SettingsStore.SettingsData = null
var _dynasty: DynastyState = null

var _match_counter: int = 0
var _ghost_match_counter: int = 0
var _is_ghost_duel_active: bool = false
var _active_ghost_challenge: GhostChallenge = null
var _pending_initial_ghost_result: GhostCodec.DecodeResult = null
var _seed_rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	_seed_rng.randomize()

	_settings_store = SettingsStore.new(settings_path)
	_settings = _settings_store.load_settings()
	var _init_locale: String = L10n.set_locale(_settings.locale)

	_sfx = AudioSfxManager.new()
	_sfx.name = "AudioSfxManager"
	add_child(_sfx)
	_sfx.set_enabled(_settings.sound_enabled)
	_sfx.set_volume_linear(_settings.sfx_volume)
	_sfx.set_music_enabled(_settings.music_enabled)
	_sfx.set_music_volume(_settings.music_volume)

	_controller = DuelController.new()
	_controller.name = "DuelController"
	add_child(_controller)

	# Подписываемся на duel_finished раньше DuelScreen, чтобы CareerState обновился до открытия FinishOverlay.
	var fin_err: Error = _controller.duel_finished.connect(_on_controller_duel_finished)
	if fin_err != OK:
		push_error("Main: failed to connect DuelController.duel_finished (error %d)" % fin_err)
	var lock_err: Error = _controller.player_action_locked.connect(_on_controller_player_action_locked)
	if lock_err != OK:
		push_error("Main: failed to connect DuelController.player_action_locked (error %d)" % lock_err)
	var res_err: Error = _controller.round_resolved.connect(_on_controller_round_resolved)
	if res_err != OK:
		push_error("Main: failed to connect DuelController.round_resolved (error %d)" % res_err)

	_part_catalog = _load_part_catalog()
	_bot_profiles = _load_bot_profiles()
	_active_mode = _resolve_app_mode()
	_balance_config = _load_balance_config(_active_mode != AppMode.CORE_LAB)

	var duel_mounted: bool = _try_mount_duel_screen()
	# Подписываемся на duel_started ПОСЛЕ DuelScreen, чтобы _duel_screen уже выбрал арену для BGM.
	var start_err: Error = _controller.duel_started.connect(_on_controller_duel_started)
	if start_err != OK:
		push_error("Main: failed to connect DuelController.duel_started (error %d)" % start_err)
	if _active_mode == AppMode.CAREER:
		_mount_career_screens()
		_mount_stage4_screens()
	_mount_rules_overlay()
	_sync_sound_ui_state()
	_sync_music_ui_state()
	_sync_locale_ui_state()

	if _active_mode == AppMode.CAREER:
		if forced_mode == AppMode.AUTO and not skip_main_menu and _main_menu_screen != null:
			_boot_main_menu_mode()
		else:
			_boot_career_mode()
	elif duel_mounted:
		_set_screen_state(ScreenState.DUEL)
		_sync_duel_screen_career_context()
		if _active_mode == AppMode.CORE_LAB:
			start_fixed_duel()
		else:
			start_new_duel()
	else:
		_set_screen_state(ScreenState.FALLBACK)


func get_duel_controller() -> DuelController:
	return _controller


func get_audio_sfx_manager() -> AudioSfxManager:
	return _sfx


func get_settings_store() -> SettingsStore:
	return _settings_store


func get_balance_config() -> BalanceConfig:
	return _balance_config


func is_duel_screen_mounted() -> bool:
	return _duel_screen != null


func is_career_enabled() -> bool:
	return _active_mode == AppMode.CAREER and _part_catalog != null and _part_catalog.is_complete()


func is_variation_enabled() -> bool:
	return (
		(_active_mode == AppMode.VARIATION or _active_mode == AppMode.CAREER)
		and _part_catalog != null
		and _part_catalog.is_complete()
	)


func is_sound_enabled() -> bool:
	return _settings.sound_enabled if _settings != null else true


func is_music_enabled() -> bool:
	return _settings.music_enabled if _settings != null else SettingsStore.DEFAULT_MUSIC_ENABLED


func get_music_volume() -> float:
	return _settings.music_volume if _settings != null else SettingsStore.DEFAULT_MUSIC_VOLUME


func get_locale_setting() -> String:
	return _settings.locale if _settings != null else SettingsStore.DEFAULT_LOCALE


func get_active_locale() -> String:
	return L10n.get_active_locale()


func is_rules_overlay_open() -> bool:
	return _rules_open


func get_screen_state() -> ScreenState:
	return _screen_state


func get_part_catalog() -> DwarfPartCatalog:
	return _part_catalog


func get_current_player_profile() -> DwarfProfile:
	if is_career_enabled() and _dynasty != null and _dynasty.active_career != null and _dynasty.active_career.profile != null:
		return _dynasty.active_career.profile.clone()
	return _current_player_profile.clone() if _current_player_profile != null else null


func get_dynasty_state() -> DynastyState:
	return _dynasty.clone() if _dynasty != null else null


func get_active_career() -> CareerState:
	if _dynasty == null or _dynasty.active_career == null:
		return null
	return _dynasty.active_career.clone()


func get_save_store() -> CareerSaveStore:
	return _save_store


func is_ghost_duel_active() -> bool:
	return _is_ghost_duel_active


func get_active_ghost_challenge() -> GhostChallenge:
	return _active_ghost_challenge.clone() if _active_ghost_challenge != null else null


func get_pending_initial_ghost_result() -> GhostCodec.DecodeResult:
	return _pending_initial_ghost_result


func build_ghost_code_for_active_career() -> String:
	if _dynasty == null or _dynasty.active_career == null:
		return ""
	return GhostCodec.encode_from_career(_dynasty.active_career)


func build_ghost_code_for_ancestor(record: AncestorRecord) -> String:
	if record == null:
		return ""
	return GhostCodec.encode_from_ancestor(record)


func copy_ghost_challenge(code: String) -> String:
	var share_text: String = WebGhostLink.build_share_text(code)
	if share_text.is_empty():
		return ""
	if DisplayServer.get_name() != "headless" and not OS.has_feature("headless"):
		DisplayServer.clipboard_set(share_text)
	_play_ui_tap()
	return share_text


func parse_ghost_challenge(raw_input: String) -> GhostCodec.DecodeResult:
	var cfg: BalanceConfig = _get_variation_balance_config()
	return GhostCodec.decode(raw_input, _part_catalog, cfg)


func start_ghost_duel(challenge: GhostChallenge, bot_seed: int = -1) -> bool:
	close_rules_overlay()
	if challenge == null or _controller == null:
		return false
	if _part_catalog == null or not _part_catalog.is_complete():
		return false

	var ghost_cfg: BalanceConfig = _get_variation_balance_config()
	var opponent_profile: DwarfProfile = challenge.build_dwarf_profile(_part_catalog, ghost_cfg)
	if opponent_profile == null:
		return false

	var player_profile: DwarfProfile = _resolve_ghost_duel_player_profile(ghost_cfg)
	if player_profile == null:
		return false

	_is_ghost_duel_active = true
	_active_ghost_challenge = challenge.clone()
	_sync_duel_screen_career_context()
	_sync_duel_screen_ghost_context()

	var resolved_bot_seed: int = bot_seed if bot_seed >= 0 else _next_random_seed()
	var ghost_bot: GhostBotStrategy = GhostBotStrategy.new(_active_ghost_challenge)
	var transport: LocalBotTransport = LocalBotTransport.new(ghost_bot, resolved_bot_seed)

	_ghost_match_counter += 1
	var duel_id: String = "ghost_%d" % _ghost_match_counter

	_set_screen_state(ScreenState.DUEL if _duel_screen != null else ScreenState.FALLBACK)
	_controller.start_duel_from_profiles_with_transport(
		player_profile,
		opponent_profile,
		ghost_cfg,
		transport,
		duel_id
	)
	return true


func start_ghost_duel_from_input(raw_input: String, bot_seed: int = -1) -> GhostCodec.DecodeResult:
	var res: GhostCodec.DecodeResult = parse_ghost_challenge(raw_input)
	if res.ok and res.challenge != null:
		var _started: bool = start_ghost_duel(res.challenge, bot_seed)
	return res


func rematch_ghost_duel(bot_seed: int = -1) -> bool:
	if _active_ghost_challenge == null:
		return false
	return start_ghost_duel(_active_ghost_challenge, bot_seed)


func set_sound_enabled(enabled: bool) -> void:
	if _settings == null:
		_settings = SettingsStore.SettingsData.new()
	_settings.sound_enabled = enabled
	if _sfx != null:
		_sfx.set_enabled(enabled)
	if persistence_enabled:
		if _settings_store == null:
			_settings_store = SettingsStore.new(settings_path)
		var save_err: Error = _settings_store.save_settings(_settings)
		if save_err != OK:
			push_warning("Main: failed to save settings to '%s' (err=%d)" % [_settings_store.get_settings_path(), save_err])
	_sync_sound_ui_state()
	if enabled and _sfx != null:
		var _played: bool = _sfx.play_sfx(AudioSfxManager.SFX_UI_TAP)


func set_music_enabled(enabled: bool) -> void:
	if _settings == null:
		_settings = SettingsStore.SettingsData.new()
	_settings.music_enabled = enabled
	if _sfx != null:
		_sfx.set_music_enabled(enabled)
	if persistence_enabled:
		if _settings_store == null:
			_settings_store = SettingsStore.new(settings_path)
		var save_err: Error = _settings_store.save_settings(_settings)
		if save_err != OK:
			push_warning("Main: failed to save music setting to '%s' (err=%d)" % [_settings_store.get_settings_path(), save_err])
	_sync_music_ui_state()
	_play_ui_tap()


func set_music_volume(volume: float) -> void:
	if _settings == null:
		_settings = SettingsStore.SettingsData.new()
	var clamped: float = clampf(volume, 0.0, 1.0)
	_settings.music_volume = clamped
	if _sfx != null:
		_sfx.set_music_volume(clamped)
	if persistence_enabled:
		if _settings_store == null:
			_settings_store = SettingsStore.new(settings_path)
		var save_err: Error = _settings_store.save_settings(_settings)
		if save_err != OK:
			push_warning("Main: failed to save music volume to '%s' (err=%d)" % [_settings_store.get_settings_path(), save_err])


func set_locale(locale_code: String) -> String:
	if _settings == null:
		_settings = SettingsStore.SettingsData.new()
	var normalized: String = L10n.normalize_setting_locale(locale_code)
	_settings.locale = normalized
	var active: String = L10n.set_locale(normalized)
	if persistence_enabled:
		if _settings_store == null:
			_settings_store = SettingsStore.new(settings_path)
		var save_err: Error = _settings_store.save_settings(_settings)
		if save_err != OK:
			push_warning("Main: failed to save locale setting to '%s' (err=%d)" % [_settings_store.get_settings_path(), save_err])
	_sync_locale_ui_state()
	return active


func toggle_locale() -> String:
	var next_locale: String = L10n.LOCALE_EN if get_active_locale() == L10n.LOCALE_RU else L10n.LOCALE_RU
	return set_locale(next_locale)


func set_core_lab_mode(enabled: bool = true) -> void:
	close_rules_overlay()
	_clear_ghost_duel_context()
	if enabled:
		forced_mode = AppMode.CORE_LAB
		_active_mode = AppMode.CORE_LAB
		_balance_config = _load_balance_config(false)
		_sync_duel_screen_career_context()
		if _duel_screen != null:
			_set_screen_state(ScreenState.DUEL)
		if _controller != null and _duel_screen != null:
			start_fixed_duel()
	else:
		forced_mode = AppMode.AUTO
		_active_mode = _resolve_app_mode()
		_balance_config = _load_balance_config(_active_mode != AppMode.CORE_LAB)
		if _active_mode == AppMode.CAREER:
			_mount_career_screens()
			_mount_stage4_screens()
			_mount_rules_overlay()
			if not skip_main_menu and _main_menu_screen != null:
				_boot_main_menu_mode()
			else:
				_boot_career_mode()
		elif _controller != null and _duel_screen != null:
			_set_screen_state(ScreenState.DUEL)
			_sync_duel_screen_career_context()
			start_new_duel()


func set_variation_mode(enabled: bool = true) -> void:
	close_rules_overlay()
	_clear_ghost_duel_context()
	if enabled:
		forced_mode = AppMode.VARIATION
		_active_mode = AppMode.VARIATION if (_part_catalog != null and _part_catalog.is_complete()) else AppMode.CORE_LAB
		_balance_config = _load_balance_config(_active_mode != AppMode.CORE_LAB)
		_sync_duel_screen_career_context()
		if _duel_screen != null:
			_set_screen_state(ScreenState.DUEL)
		if _controller != null and _duel_screen != null:
			start_new_duel()
	else:
		set_core_lab_mode(false)


func configure_variation_runtime(
	catalog: DwarfPartCatalog,
	config: BalanceConfig = null,
	bot_profiles: Array[BotProfile] = []
) -> void:
	close_rules_overlay()
	_clear_ghost_duel_context()
	forced_mode = AppMode.VARIATION
	_part_catalog = catalog
	_active_mode = AppMode.VARIATION if (_part_catalog != null and _part_catalog.is_complete()) else AppMode.CORE_LAB
	if config != null:
		_balance_config = config
	else:
		_balance_config = _load_balance_config(_active_mode != AppMode.CORE_LAB)
	if not bot_profiles.is_empty():
		_bot_profiles = bot_profiles.duplicate()
	elif _bot_profiles.is_empty():
		_bot_profiles = _make_default_bot_profiles()
	_current_player_profile = null
	_sync_duel_screen_career_context()
	if _duel_screen != null:
		_set_screen_state(ScreenState.DUEL)


func select_bot_profile(profile_id: StringName) -> void:
	_selected_bot_profile_id = profile_id


func open_main_menu() -> void:
	close_rules_overlay()
	_clear_ghost_duel_context()
	if _controller != null:
		var phase: DuelController.Phase = _controller.get_phase()
		if phase != DuelController.Phase.IDLE and phase != DuelController.Phase.FINISHED:
			_controller.reset_to_idle()
	_set_screen_state(ScreenState.MAIN_MENU)
	if _main_menu_screen != null and _main_menu_screen.has_method(&"show_menu"):
		var dynasty_copy: DynastyState = _dynasty.clone() if _dynasty != null else null
		var showcase: DwarfProfile = _get_showcase_profile()
		var _res: Variant = _main_menu_screen.call(&"show_menu", dynasty_copy, showcase, is_sound_enabled())
	_sync_music_ui_state()


func continue_dynasty() -> void:
	_play_ui_tap()
	if _dynasty == null or _dynasty.active_career == null:
		start_new_dynasty()
		return
	if _dynasty.active_career.is_finished():
		open_retirement_screen()
	elif _dynasty.active_career.stats.duels_played == 0:
		_show_birth_screen()
	else:
		_start_career_duel()


func open_hall_of_ancestors() -> void:
	close_rules_overlay()
	_play_ui_tap()
	var ancestors_copy: Array[AncestorRecord] = []
	if _dynasty != null:
		for rec: AncestorRecord in _dynasty.ancestors:
			if rec != null:
				ancestors_copy.append(rec.clone())
	_set_screen_state(ScreenState.HALL_OF_ANCESTORS)
	if _hall_screen != null and _hall_screen.has_method(&"show_hall"):
		var _res: Variant = _hall_screen.call(&"show_hall", ancestors_copy, _part_catalog, _balance_config)


func open_rules_overlay() -> void:
	if _rules_open:
		return
	_rules_open = true
	_play_ui_tap()
	if _controller != null:
		_controller.set_paused(true)
	if _rules_overlay != null:
		if _rules_overlay.has_method(&"open_overlay"):
			var _res: Variant = _rules_overlay.call(&"open_overlay")
		else:
			_rules_overlay.visible = true


func close_rules_overlay() -> void:
	if not _rules_open:
		return
	_rules_open = false
	if _controller != null:
		_controller.set_paused(false)
	if _rules_overlay != null:
		if _rules_overlay.has_method(&"close_overlay"):
			var _res: Variant = _rules_overlay.call(&"close_overlay")
		else:
			_rules_overlay.visible = false


func start_new_dynasty(initial_seed: int = -1) -> void:
	close_rules_overlay()
	_clear_ghost_duel_context()
	if _part_catalog == null or not _part_catalog.is_complete():
		push_error("Main.start_new_dynasty: complete DwarfPartCatalog is required")
		return
	if _balance_config == null:
		_balance_config = _load_balance_config(true)
	if _save_store == null and persistence_enabled:
		_save_store = CareerSaveStore.new(save_path)

	var resolved_seed: int = initial_seed if initial_seed >= 0 else _next_random_seed()
	var fresh: DynastyState = CareerService.start_new_dynasty(_part_catalog, _balance_config, resolved_seed)
	if fresh == null or fresh.active_career == null:
		push_error("Main.start_new_dynasty: CareerService.start_new_dynasty returned null")
		return

	_dynasty = fresh
	_match_counter = _dynasty.duel_counter
	_current_player_profile = _dynasty.active_career.profile.clone()
	_persist_dynasty()
	_show_birth_screen()


func enter_tavern(bot_seed: int = -1, opponent_seed: int = -1) -> void:
	close_rules_overlay()
	_clear_ghost_duel_context()
	if not is_career_enabled():
		start_new_duel(bot_seed, opponent_seed)
		return
	if _dynasty == null or _dynasty.active_career == null:
		start_new_dynasty()
	if _dynasty == null or _dynasty.active_career == null:
		return
	if _dynasty.active_career.is_finished():
		open_retirement_screen()
		return
	_start_career_duel(bot_seed, opponent_seed)


func open_retirement_screen() -> void:
	close_rules_overlay()
	_clear_ghost_duel_context()
	if not is_career_enabled() or _dynasty == null or _dynasty.active_career == null:
		return
	CareerService.refresh_summary(_dynasty.active_career)
	_set_screen_state(ScreenState.RETIREMENT)
	if _retirement_screen != null and _retirement_screen.has_method(&"show_retirement"):
		var _res: Variant = _retirement_screen.call(&"show_retirement", _dynasty.active_career.clone(), _balance_config)


func confirm_inheritance(inherited_slot: StringName, successor_seed: int = -1) -> bool:
	close_rules_overlay()
	if not is_career_enabled() or _dynasty == null or _dynasty.active_career == null:
		return false
	if not _dynasty.active_career.is_finished():
		return false

	var resolved_seed: int = successor_seed if successor_seed >= 0 else _consume_dynasty_seed()
	var next_dynasty: DynastyState = CareerService.complete_retirement_and_create_successor(
		_dynasty,
		inherited_slot,
		_part_catalog,
		_balance_config,
		resolved_seed
	)
	if next_dynasty == null or next_dynasty.active_career == null:
		return false

	_dynasty = next_dynasty
	_match_counter = maxi(_match_counter, _dynasty.duel_counter)
	_current_player_profile = _dynasty.active_career.profile.clone()
	_persist_dynasty()
	_show_birth_screen()
	return true


func start_new_duel(bot_seed: int = -1, opponent_seed: int = -1) -> void:
	close_rules_overlay()
	_clear_ghost_duel_context()
	if _controller == null:
		return
	if _balance_config == null:
		_balance_config = _load_balance_config(is_variation_enabled())

	if is_career_enabled():
		enter_tavern(bot_seed, opponent_seed)
		return

	if not is_variation_enabled():
		start_fixed_duel(bot_seed)
		return

	if _current_player_profile == null:
		_current_player_profile = DwarfGenerator.generate(
			_part_catalog,
			_balance_config,
			_next_random_seed()
		)

	var resolved_opp_seed: int = opponent_seed if opponent_seed >= 0 else _next_random_seed()
	var resolved_bot_seed: int = bot_seed if bot_seed >= 0 else _next_random_seed()
	var opponent_profile: DwarfProfile = DwarfGenerator.generate(
		_part_catalog,
		_balance_config,
		resolved_opp_seed
	)
	var bot: BotStrategy = _create_variation_bot(resolved_bot_seed)

	_match_counter += 1
	var duel_id: String = "variation_%d" % _match_counter
	_sync_duel_screen_career_context()
	if _duel_screen != null:
		_set_screen_state(ScreenState.DUEL)
	_controller.start_duel_from_profiles(
		_current_player_profile,
		opponent_profile,
		_balance_config,
		bot,
		resolved_bot_seed,
		duel_id
	)


func reroll_player_and_start_duel(
	player_seed: int = -1,
	opponent_seed: int = -1,
	bot_seed: int = -1
) -> void:
	if _controller == null:
		return
	if _balance_config == null:
		_balance_config = _load_balance_config(is_variation_enabled())

	if is_career_enabled():
		start_new_dynasty(player_seed)
		return

	if not is_variation_enabled():
		start_fixed_duel(bot_seed)
		return

	if player_seed >= 0:
		_current_player_profile = DwarfGenerator.generate(_part_catalog, _balance_config, player_seed)
	else:
		_current_player_profile = _generate_distinct_player_profile(_current_player_profile)

	start_new_duel(bot_seed, opponent_seed)


func start_fixed_duel(bot_seed: int = -1) -> void:
	close_rules_overlay()
	_clear_ghost_duel_context()
	if _controller == null:
		return
	_balance_config = _load_balance_config(false)

	_match_counter += 1
	var duel_id: String = "core_lab_%d" % _match_counter
	var resolved_seed: int = bot_seed if bot_seed >= 0 else _next_random_seed()

	var player: CombatantState = CombatResolver.create_fixed_fighter(
		PLAYER_ACTOR_ID,
		DEFAULT_PLAYER_NAME,
		_balance_config
	)
	var opponent: CombatantState = CombatResolver.create_fixed_fighter(
		OPPONENT_ACTOR_ID,
		DEFAULT_OPPONENT_NAME,
		_balance_config
	)
	var bot: BotStrategy = RandomBotStrategy.new()
	_sync_duel_screen_career_context()
	if _duel_screen != null:
		_set_screen_state(ScreenState.DUEL)
	_controller.start_duel(player, opponent, _balance_config, bot, resolved_seed, duel_id)


func _resolve_app_mode() -> AppMode:
	var has_catalog: bool = _part_catalog != null and _part_catalog.is_complete()
	match forced_mode:
		AppMode.CORE_LAB:
			return AppMode.CORE_LAB
		AppMode.VARIATION:
			return AppMode.VARIATION if has_catalog else AppMode.CORE_LAB
		AppMode.CAREER:
			return AppMode.CAREER if has_catalog else AppMode.CORE_LAB
		_:
			if not has_catalog:
				return AppMode.CORE_LAB
			if _has_career_screens():
				return AppMode.CAREER
			return AppMode.VARIATION


func _has_career_screens() -> bool:
	return ResourceLoader.exists(BIRTH_SCREEN_SCENE_PATH) and ResourceLoader.exists(RETIREMENT_SCREEN_SCENE_PATH)


func _load_existing_dynasty() -> DynastyState:
	_save_store = CareerSaveStore.new(save_path)
	if not persistence_enabled or not _save_store.has_save():
		return null
	var load_res: CareerSaveStore.LoadResult = _save_store.load_dynasty(_part_catalog, _balance_config)
	if load_res.status == CareerSaveStore.LoadStatus.OK and load_res.dynasty != null:
		return load_res.dynasty
	if load_res.status != CareerSaveStore.LoadStatus.NOT_FOUND:
		push_warning(
			"Main: failed to load career save (%s), backup='%s'; starting fresh dynasty" % [
				load_res.error_message,
				load_res.backup_path,
			]
		)
	return null


func _boot_main_menu_mode() -> void:
	var loaded_dynasty: DynastyState = _load_existing_dynasty()
	_dynasty = loaded_dynasty
	if _dynasty != null:
		_match_counter = maxi(_match_counter, _dynasty.duel_counter)
		if _dynasty.active_career != null and _dynasty.active_career.profile != null:
			_current_player_profile = _dynasty.active_career.profile.clone()
	open_main_menu()
	_check_initial_web_ghost_link()


func _check_initial_web_ghost_link() -> void:
	_pending_initial_ghost_result = null
	var initial_param: String = WebGhostLink.read_initial_ghost_param()
	if initial_param.is_empty():
		return
	var res: GhostCodec.DecodeResult = parse_ghost_challenge(initial_param)
	_pending_initial_ghost_result = res
	if _main_menu_screen != null and _main_menu_screen.has_method(&"open_ghost_dialog"):
		var preview: GhostChallenge = res.challenge.clone() if (res.ok and res.challenge != null) else null
		var _opened: Variant = _main_menu_screen.call(&"open_ghost_dialog", initial_param, preview, res.error_code)


func _boot_career_mode() -> void:
	var loaded_dynasty: DynastyState = _load_existing_dynasty()
	if loaded_dynasty == null:
		start_new_dynasty()
		return

	_dynasty = loaded_dynasty
	_match_counter = maxi(_match_counter, _dynasty.duel_counter)
	if _dynasty.active_career != null and _dynasty.active_career.profile != null:
		_current_player_profile = _dynasty.active_career.profile.clone()

	if _dynasty.active_career.is_finished():
		open_retirement_screen()
	elif _dynasty.active_career.stats.duels_played == 0:
		_show_birth_screen()
	else:
		_start_career_duel()


func _start_career_duel(bot_seed: int = -1, opponent_seed: int = -1) -> void:
	if _controller == null or _dynasty == null or _dynasty.active_career == null:
		return
	var career: CareerState = _dynasty.active_career
	if career.is_finished():
		open_retirement_screen()
		return

	_current_player_profile = career.profile.clone()
	var resolved_opp_seed: int = opponent_seed if opponent_seed >= 0 else _consume_dynasty_seed()
	var resolved_bot_seed: int = bot_seed if bot_seed >= 0 else _consume_dynasty_seed()
	var opponent_profile: DwarfProfile = DwarfGenerator.generate(
		_part_catalog,
		_balance_config,
		resolved_opp_seed
	)
	var bot: BotStrategy = _create_variation_bot(resolved_bot_seed)

	_dynasty.duel_counter += 1
	_match_counter = _dynasty.duel_counter
	var duel_id: String = "career_g%d_d%d" % [career.get_generation(), _dynasty.duel_counter]

	_sync_duel_screen_career_context()
	_set_screen_state(ScreenState.DUEL if _duel_screen != null else ScreenState.FALLBACK)
	_controller.start_duel_from_profiles(
		_current_player_profile,
		opponent_profile,
		_balance_config,
		bot,
		resolved_bot_seed,
		duel_id
	)


func _show_birth_screen() -> void:
	if _dynasty == null or _dynasty.active_career == null:
		return
	_set_screen_state(ScreenState.BIRTH)
	if _birth_screen != null and _birth_screen.has_method(&"show_hero"):
		var _res: Variant = _birth_screen.call(&"show_hero", _dynasty.active_career.clone(), _balance_config)


func _get_showcase_profile() -> DwarfProfile:
	if _dynasty != null and _dynasty.active_career != null and _dynasty.active_career.profile != null:
		return _dynasty.active_career.profile.clone()
	if _part_catalog != null and _part_catalog.is_complete():
		return DwarfGenerator.generate(_part_catalog, _balance_config, SHOWCASE_DWARF_SEED, "showcase_dwarf")
	return null


func _on_controller_duel_started(_state: DuelState, _config: BalanceConfig) -> void:
	_play_music_for_current_duel_arena()


func _on_controller_player_action_locked(_action_id: StringName) -> void:
	_play_ui_tap()


func _on_controller_round_resolved(result: RoundResult) -> void:
	if _sfx != null:
		var _played_id: StringName = _sfx.play_for_round_result(result)


func _on_controller_duel_finished(
	final_state: DuelState,
	outcome: DuelState.Outcome,
	_end_reason: DuelState.EndReason
) -> void:
	if _sfx != null:
		var _outcome_sfx: StringName = _sfx.play_for_duel_outcome(outcome)

	# Инвариант Этапа 5A: дуэль с призраком никогда не меняет CareerState и career_save.json.
	if _is_ghost_duel_active:
		return

	if not is_career_enabled() or _dynasty == null or _dynasty.active_career == null:
		return
	if final_state == null:
		return

	var rec_res: CareerRecordResult = CareerService.record_duel(
		_dynasty.active_career,
		_controller.get_initial_state(),
		final_state,
		_controller.get_round_results(),
		_balance_config
	)
	if not rec_res.ok or rec_res.career == null:
		if rec_res.error_code != CareerRecordResult.ERR_DUPLICATE_DUEL_ID:
			push_warning("Main: CareerService.record_duel rejected '%s' (%s)" % [final_state.duel_id, String(rec_res.error_code)])
		return

	_dynasty.active_career = rec_res.career
	_dynasty.duel_counter = maxi(_dynasty.duel_counter, _match_counter)
	_persist_dynasty()
	_sync_duel_screen_career_context()


func _persist_dynasty() -> void:
	if not persistence_enabled or _dynasty == null:
		return
	if _save_store == null:
		_save_store = CareerSaveStore.new(save_path)
	var save_err: Error = _save_store.save_dynasty(_dynasty)
	if save_err != OK:
		push_error("Main: failed to persist dynasty to '%s' (err=%d)" % [_save_store.get_save_path(), save_err])


func _consume_dynasty_seed() -> int:
	if _dynasty == null:
		return _next_random_seed()
	var s: int = maxi(1, _dynasty.next_seed)
	_dynasty.next_seed = (s + 1) & 0x7FFFFFFF
	if _dynasty.next_seed <= 0:
		_dynasty.next_seed = 1
	return s


func _set_screen_state(next_state: ScreenState) -> void:
	_screen_state = next_state
	var show_menu: bool = next_state == ScreenState.MAIN_MENU and _main_menu_screen != null
	var show_birth: bool = next_state == ScreenState.BIRTH and _birth_screen != null
	var show_duel: bool = next_state == ScreenState.DUEL and _duel_screen != null
	var show_retirement: bool = next_state == ScreenState.RETIREMENT and _retirement_screen != null
	var show_hall: bool = next_state == ScreenState.HALL_OF_ANCESTORS and _hall_screen != null

	if _main_menu_screen != null:
		_main_menu_screen.visible = show_menu
	if _birth_screen != null:
		_birth_screen.visible = show_birth
	if _duel_screen != null:
		_duel_screen.visible = show_duel
	if _retirement_screen != null:
		_retirement_screen.visible = show_retirement
	if _hall_screen != null:
		_hall_screen.visible = show_hall

	var show_fallback: bool = not (show_menu or show_birth or show_duel or show_retirement or show_hall)
	if _fallback_container != null:
		_fallback_container.visible = show_fallback
	if show_fallback:
		_update_fallback_status()

	if _sfx != null and next_state in [
		ScreenState.MAIN_MENU,
		ScreenState.BIRTH,
		ScreenState.HALL_OF_ANCESTORS,
		ScreenState.RETIREMENT,
	]:
		var _bgm_ok: bool = _sfx.play_music(AudioSfxManager.BGM_MENU)


func _play_music_for_current_duel_arena() -> void:
	if _sfx == null:
		return
	var arena_path: String = ""
	if _duel_screen != null and _duel_screen.has_method(&"get_current_arena_path"):
		arena_path = str(_duel_screen.call(&"get_current_arena_path"))
	var track_id: StringName = AudioSfxManager.resolve_duel_music_track(arena_path)
	var _bgm_ok: bool = _sfx.play_music(track_id)


func _sync_duel_screen_career_context() -> void:
	if _duel_screen == null or not _duel_screen.has_method(&"set_career_context"):
		return
	var context: CareerState = null
	if not _is_ghost_duel_active and is_career_enabled() and _dynasty != null and _dynasty.active_career != null:
		context = _dynasty.active_career.clone()
	var _res: Variant = _duel_screen.call(&"set_career_context", context)


func _sync_duel_screen_ghost_context() -> void:
	if _duel_screen == null or not _duel_screen.has_method(&"set_ghost_context"):
		return
	var ghost_copy: GhostChallenge = _active_ghost_challenge.clone() if (_is_ghost_duel_active and _active_ghost_challenge != null) else null
	var _res: Variant = _duel_screen.call(&"set_ghost_context", ghost_copy)


func _clear_ghost_duel_context() -> void:
	var was_active: bool = _is_ghost_duel_active or _active_ghost_challenge != null
	_is_ghost_duel_active = false
	_active_ghost_challenge = null
	if was_active:
		_sync_duel_screen_ghost_context()
		_sync_duel_screen_career_context()


func _get_variation_balance_config() -> BalanceConfig:
	if _balance_config != null and _balance_config.ruleset_version != "0.2-core-lab":
		return _balance_config
	return _load_balance_config(true)


func _resolve_ghost_duel_player_profile(ghost_cfg: BalanceConfig) -> DwarfProfile:
	if _dynasty != null and _dynasty.active_career != null and _dynasty.active_career.profile != null:
		return _dynasty.active_career.profile.clone()
	if _current_player_profile != null:
		return _current_player_profile.clone()
	if _part_catalog != null and _part_catalog.is_complete():
		return DwarfGenerator.generate(_part_catalog, ghost_cfg, SHOWCASE_DWARF_SEED, "guest_ghost_challenger")
	return null


func _sync_sound_ui_state() -> void:
	var enabled: bool = is_sound_enabled()
	if _main_menu_screen != null and _main_menu_screen.has_method(&"set_sound_enabled"):
		var _r1: Variant = _main_menu_screen.call(&"set_sound_enabled", enabled)
	if _duel_screen != null and _duel_screen.has_method(&"set_sound_enabled"):
		var _r2: Variant = _duel_screen.call(&"set_sound_enabled", enabled)


func _sync_music_ui_state() -> void:
	var enabled: bool = is_music_enabled()
	if _main_menu_screen != null and _main_menu_screen.has_method(&"set_music_enabled"):
		var _r1: Variant = _main_menu_screen.call(&"set_music_enabled", enabled)
	if _duel_screen != null and _duel_screen.has_method(&"set_music_enabled"):
		var _r2: Variant = _duel_screen.call(&"set_music_enabled", enabled)


func _sync_locale_ui_state() -> void:
	var active_locale: String = get_active_locale()
	var screens: Array[Control] = [
		_main_menu_screen,
		_birth_screen,
		_duel_screen,
		_retirement_screen,
		_hall_screen,
		_rules_overlay,
	]
	for screen: Control in screens:
		if screen == null:
			continue
		if screen.has_method(&"set_locale"):
			var _r1: Variant = screen.call(&"set_locale", active_locale)
		elif screen.has_method(&"refresh_localization"):
			var _r2: Variant = screen.call(&"refresh_localization")
	if _screen_state == ScreenState.FALLBACK:
		_update_fallback_status()


func _play_ui_tap() -> void:
	if _sfx != null:
		var _played: bool = _sfx.play_sfx(AudioSfxManager.SFX_UI_TAP)


func _load_part_catalog() -> DwarfPartCatalog:
	if not ResourceLoader.exists(PART_CATALOG_PATH):
		return null
	var loaded: Resource = ResourceLoader.load(PART_CATALOG_PATH)
	if loaded is DwarfPartCatalog:
		var catalog: DwarfPartCatalog = loaded as DwarfPartCatalog
		if catalog.is_complete():
			return catalog
		push_warning("Main: %s is incomplete; falling back to Core Lab mode" % PART_CATALOG_PATH)
		return null
	push_warning("Main: %s is not a DwarfPartCatalog; falling back to Core Lab mode" % PART_CATALOG_PATH)
	return null


func _load_balance_config(prefer_variation: bool) -> BalanceConfig:
	if prefer_variation and ResourceLoader.exists(VARIATION_BALANCE_PATH):
		var var_loaded: Resource = ResourceLoader.load(VARIATION_BALANCE_PATH)
		if var_loaded is BalanceConfig:
			return var_loaded as BalanceConfig
		push_warning("Main: %s is not a BalanceConfig; trying fallback" % VARIATION_BALANCE_PATH)

	if ResourceLoader.exists(CORE_LAB_BALANCE_PATH):
		var core_loaded: Resource = ResourceLoader.load(CORE_LAB_BALANCE_PATH)
		if core_loaded is BalanceConfig:
			return core_loaded as BalanceConfig
		push_warning("Main: %s is not a BalanceConfig; using code defaults" % CORE_LAB_BALANCE_PATH)
	return BalanceConfig.new()


func _load_bot_profiles() -> Array[BotProfile]:
	var loaded_profiles: Array[BotProfile] = []
	for path: String in BOT_PROFILE_PATHS:
		if not ResourceLoader.exists(path):
			continue
		var res: Resource = ResourceLoader.load(path)
		if res is BotProfile:
			loaded_profiles.append(res as BotProfile)
		else:
			push_warning("Main: %s is not a BotProfile; skipping" % path)

	if loaded_profiles.is_empty():
		return _make_default_bot_profiles()
	return loaded_profiles


func _make_default_bot_profiles() -> Array[BotProfile]:
	return [
		BotProfile.make_aggressor(),
		BotProfile.make_defender(),
		BotProfile.make_provoker(),
	]


func _create_variation_bot(bot_seed: int) -> BotStrategy:
	if _bot_profiles.is_empty():
		_bot_profiles = _make_default_bot_profiles()

	if _selected_bot_profile_id != &"":
		for profile: BotProfile in _bot_profiles:
			if profile != null and profile.profile_id == _selected_bot_profile_id:
				return ProfileBotStrategy.new(profile)
		push_warning("Main: bot profile '%s' not found; choosing from pool" % String(_selected_bot_profile_id))

	var pick_rng: RandomNumberGenerator = RandomNumberGenerator.new()
	pick_rng.seed = bot_seed
	var idx: int = pick_rng.randi_range(0, _bot_profiles.size() - 1)
	return ProfileBotStrategy.new(_bot_profiles[idx])


func _generate_distinct_player_profile(previous: DwarfProfile) -> DwarfProfile:
	var candidate: DwarfProfile = null
	for _attempt: int in range(MAX_REROLL_ATTEMPTS):
		candidate = DwarfGenerator.generate(_part_catalog, _balance_config, _next_random_seed())
		if previous == null or candidate == null:
			return candidate
		if not _has_same_parts(previous, candidate):
			return candidate
	return candidate


func _has_same_parts(a: DwarfProfile, b: DwarfProfile) -> bool:
	if a == null or b == null:
		return false
	var head_same: bool = (a.head != null and b.head != null and a.head.part_id == b.head.part_id)
	var torso_same: bool = (a.torso != null and b.torso != null and a.torso.part_id == b.torso.part_id)
	var legs_same: bool = (a.legs != null and b.legs != null and a.legs.part_id == b.legs.part_id)
	return head_same and torso_same and legs_same


func _next_random_seed() -> int:
	return _seed_rng.randi() & 0x7FFFFFFF


func _try_mount_duel_screen() -> bool:
	if _duel_screen != null:
		return true
	var screen: Control = _instantiate_control_scene(DUEL_SCREEN_SCENE_PATH, "DuelScreen")
	if screen == null:
		return false
	_duel_screen = screen

	if screen.has_method(&"bind_controller"):
		var _bind_result: Variant = screen.call(&"bind_controller", _controller)
	else:
		push_error("Main: DuelScreen is missing required method bind_controller(controller)")

	_connect_if_signal(screen, &"rematch_requested", _on_rematch_requested, true)
	_connect_if_signal(screen, &"ghost_rematch_requested", _on_ghost_rematch_requested, false)
	_connect_if_signal(screen, &"new_dwarf_requested", _on_new_dwarf_requested, false)
	_connect_if_signal(screen, &"retirement_requested", _on_retirement_requested, false)
	_connect_if_signal(screen, &"rules_requested", _on_rules_requested, false)
	_connect_if_signal(screen, &"menu_requested", _on_menu_requested, false)
	_connect_if_signal(screen, &"sound_toggled", _on_sound_toggled, false)
	_connect_if_signal(screen, &"music_toggled", _on_music_toggled, false)
	_connect_if_signal(screen, &"locale_toggled", _on_locale_toggled, false)
	_connect_if_signal(screen, &"locale_selected", _on_locale_selected, false)

	return true


func _mount_career_screens() -> void:
	if _birth_screen == null and ResourceLoader.exists(BIRTH_SCREEN_SCENE_PATH):
		var birth: Control = _instantiate_control_scene(BIRTH_SCREEN_SCENE_PATH, "BirthScreen")
		if birth != null:
			birth.visible = false
			_birth_screen = birth
			_connect_if_signal(birth, &"enter_tavern_requested", _on_enter_tavern_requested, false)
			_connect_if_signal(birth, &"menu_requested", _on_menu_requested, false)
			_connect_if_signal(birth, &"rules_requested", _on_rules_requested, false)
			_connect_if_signal(birth, &"locale_toggled", _on_locale_toggled, false)

	if _retirement_screen == null and ResourceLoader.exists(RETIREMENT_SCREEN_SCENE_PATH):
		var retirement: Control = _instantiate_control_scene(RETIREMENT_SCREEN_SCENE_PATH, "RetirementScreen")
		if retirement != null:
			retirement.visible = false
			_retirement_screen = retirement
			_connect_if_signal(retirement, &"inheritance_confirmed", _on_inheritance_confirmed, false)
			_connect_if_signal(retirement, &"menu_requested", _on_menu_requested, false)
			_connect_if_signal(retirement, &"locale_toggled", _on_locale_toggled, false)
			_connect_if_signal(retirement, &"share_ghost_requested", _on_share_ghost_requested, false)
			_connect_if_signal(retirement, &"ghost_challenge_copy_requested", _on_ghost_challenge_copy_requested, false)


func _mount_stage4_screens() -> void:
	if _main_menu_screen == null and ResourceLoader.exists(MAIN_MENU_SCENE_PATH):
		var menu: Control = _instantiate_control_scene(MAIN_MENU_SCENE_PATH, "MainMenuScreen")
		if menu != null:
			menu.visible = false
			_main_menu_screen = menu
			if menu.has_method(&"set_ghost_catalog"):
				var _cat_res: Variant = menu.call(&"set_ghost_catalog", _part_catalog, _get_variation_balance_config())
			_connect_if_signal(menu, &"continue_requested", _on_continue_requested, false)
			_connect_if_signal(menu, &"new_dynasty_requested", _on_new_dynasty_requested, false)
			_connect_if_signal(menu, &"hall_requested", _on_hall_requested, false)
			_connect_if_signal(menu, &"rules_requested", _on_rules_requested, false)
			_connect_if_signal(menu, &"sound_toggled", _on_sound_toggled, false)
			_connect_if_signal(menu, &"music_toggled", _on_music_toggled, false)
			_connect_if_signal(menu, &"locale_toggled", _on_locale_toggled, false)
			_connect_if_signal(menu, &"locale_selected", _on_locale_selected, false)
			_connect_if_signal(menu, &"ghost_duel_requested", _on_ghost_duel_requested, false)

	if _hall_screen == null and ResourceLoader.exists(HALL_OF_ANCESTORS_SCENE_PATH):
		var hall: Control = _instantiate_control_scene(HALL_OF_ANCESTORS_SCENE_PATH, "HallOfAncestorsScreen")
		if hall != null:
			hall.visible = false
			_hall_screen = hall
			_connect_if_signal(hall, &"back_requested", _on_menu_requested, false)
			_connect_if_signal(hall, &"locale_toggled", _on_locale_toggled, false)
			_connect_if_signal(hall, &"share_ancestor_ghost_requested", _on_share_ancestor_ghost_requested, false)
			_connect_if_signal(hall, &"ghost_challenge_copy_requested", _on_ghost_challenge_copy_requested, false)


func _mount_rules_overlay() -> void:
	if _rules_overlay == null and ResourceLoader.exists(RULES_OVERLAY_SCENE_PATH):
		var overlay: Control = _instantiate_control_scene(RULES_OVERLAY_SCENE_PATH, "RulesOverlay")
		if overlay != null:
			overlay.visible = false
			_rules_overlay = overlay
			_connect_if_signal(overlay, &"closed", _on_rules_overlay_closed, false)
	if _rules_overlay != null:
		move_child(_rules_overlay, get_child_count() - 1)


func _connect_if_signal(node: Node, sig_name: StringName, handler: Callable, warn_if_missing: bool) -> void:
	if node == null:
		return
	if node.has_signal(sig_name):
		var err: Error = node.connect(sig_name, handler)
		if err != OK:
			push_error("Main: failed to connect %s.%s (error %d)" % [node.name, String(sig_name), err])
	elif warn_if_missing:
		push_warning("Main: %s does not declare signal %s" % [node.name, String(sig_name)])


func _instantiate_control_scene(scene_path: String, node_name: String) -> Control:
	if not ResourceLoader.exists(scene_path):
		return null

	var loaded: Resource = ResourceLoader.load(scene_path)
	if not (loaded is PackedScene):
		push_error("Main: %s is not a PackedScene" % scene_path)
		return null

	var packed: PackedScene = loaded as PackedScene
	if not packed.can_instantiate():
		push_error("Main: cannot instantiate %s" % scene_path)
		return null

	var instance: Node = packed.instantiate()
	if not (instance is Control):
		push_error("Main: root of %s must inherit Control" % scene_path)
		instance.free()
		return null

	var control: Control = instance as Control
	control.name = node_name
	add_child(control)
	return control


func _on_continue_requested() -> void:
	continue_dynasty()


func _on_new_dynasty_requested() -> void:
	_play_ui_tap()
	start_new_dynasty()


func _on_hall_requested() -> void:
	open_hall_of_ancestors()


func _on_menu_requested() -> void:
	_play_ui_tap()
	open_main_menu()


func _on_rules_requested() -> void:
	open_rules_overlay()


func _on_rules_overlay_closed() -> void:
	_rules_open = false
	if _controller != null:
		_controller.set_paused(false)
	_play_ui_tap()


func _on_sound_toggled(enabled: bool) -> void:
	set_sound_enabled(enabled)


func _on_music_toggled(enabled: bool) -> void:
	set_music_enabled(enabled)


func _on_locale_toggled() -> void:
	_play_ui_tap()
	var _active: String = toggle_locale()


func _on_locale_selected(locale_code: String) -> void:
	_play_ui_tap()
	var _active: String = set_locale(locale_code)


func _on_enter_tavern_requested() -> void:
	_play_ui_tap()
	enter_tavern()


func _on_rematch_requested() -> void:
	_play_ui_tap()
	if _is_ghost_duel_active:
		var _ok: bool = rematch_ghost_duel()
		return
	start_new_duel()


func _on_ghost_rematch_requested() -> void:
	_play_ui_tap()
	var _ok: bool = rematch_ghost_duel()


func _on_ghost_duel_requested(payload: Variant) -> void:
	_play_ui_tap()
	if payload is GhostChallenge:
		var _ok: bool = start_ghost_duel(payload as GhostChallenge)
	elif payload is String:
		var _res: GhostCodec.DecodeResult = start_ghost_duel_from_input(payload as String)


func _on_share_ghost_requested() -> void:
	var code: String = build_ghost_code_for_active_career()
	if code.is_empty():
		return
	var _copied: String = copy_ghost_challenge(code)
	if _retirement_screen != null and _retirement_screen.has_method(&"show_copy_toast"):
		var _t: Variant = _retirement_screen.call(&"show_copy_toast")


func _on_share_ancestor_ghost_requested(record: AncestorRecord) -> void:
	var code: String = build_ghost_code_for_ancestor(record)
	if code.is_empty():
		return
	var _copied: String = copy_ghost_challenge(code)
	if _hall_screen != null and _hall_screen.has_method(&"show_copy_toast"):
		var _t: Variant = _hall_screen.call(&"show_copy_toast")


func _on_ghost_challenge_copy_requested(payload: Variant = null) -> void:
	var code: String = ""
	if payload is String:
		code = payload as String
	elif payload is AncestorRecord:
		code = build_ghost_code_for_ancestor(payload as AncestorRecord)
	elif payload is CareerState:
		code = GhostCodec.encode_from_career(payload as CareerState)
	else:
		code = build_ghost_code_for_active_career()
	if code.is_empty():
		return
	var _copied: String = copy_ghost_challenge(code)
	if _screen_state == ScreenState.RETIREMENT and _retirement_screen != null and _retirement_screen.has_method(&"show_copy_toast"):
		var _t1: Variant = _retirement_screen.call(&"show_copy_toast")
	elif _screen_state == ScreenState.HALL_OF_ANCESTORS and _hall_screen != null and _hall_screen.has_method(&"show_copy_toast"):
		var _t2: Variant = _hall_screen.call(&"show_copy_toast")


func _on_new_dwarf_requested() -> void:
	_play_ui_tap()
	reroll_player_and_start_duel()


func _on_retirement_requested() -> void:
	_play_ui_tap()
	open_retirement_screen()


func _on_inheritance_confirmed(inherited_slot: StringName) -> void:
	_play_ui_tap()
	var _ok: bool = confirm_inheritance(inherited_slot)


func _update_fallback_status() -> void:
	if _status_label == null:
		return
	var viewport_size: Vector2 = get_viewport_rect().size
	var mode_label: String = "Core Lab (v0.2)"
	if _active_mode == AppMode.CAREER:
		mode_label = "PvE MVP (v0.5) — %s" % _screen_state_name(_screen_state)
	elif _active_mode == AppMode.VARIATION:
		mode_label = "Variation (v0.3)"
	_status_label.text = "%s Ready (Fallback)\nGodot %s | GL Compatibility\nViewport: %dx%d" % [
		mode_label,
		Engine.get_version_info().get("string", "4.8"),
		int(viewport_size.x),
		int(viewport_size.y),
	]


func _screen_state_name(state: ScreenState) -> String:
	match state:
		ScreenState.MAIN_MENU:
			return "MAIN_MENU"
		ScreenState.BIRTH:
			return "BIRTH"
		ScreenState.DUEL:
			return "DUEL"
		ScreenState.RETIREMENT:
			return "RETIREMENT"
		ScreenState.HALL_OF_ANCESTORS:
			return "HALL_OF_ANCESTORS"
		_:
			return "FALLBACK"
