class_name Main
extends Control
## Корневая сцена-композитор и навигатор приложения (Core Lab v0.2 + Variation v0.3 + Career v0.4).
## Контракты: docs/architecture/stage2-variation-contract.md (§5), docs/architecture/stage3-career-contract.md (§5).
## Авто-режим:
##   - CAREER: когда присутствуют dwarf_part_catalog.tres, birth_screen.tscn и retirement_screen.tscn;
##   - VARIATION: когда присутствует dwarf_part_catalog.tres (без карьерных экранов);
##   - CORE_LAB: безопасный fallback на фиксированных бойцов.

const DUEL_SCREEN_SCENE_PATH: String = "res://src/presentation/screens/duel_screen.tscn"
const BIRTH_SCREEN_SCENE_PATH: String = "res://src/presentation/screens/birth_screen.tscn"
const RETIREMENT_SCREEN_SCENE_PATH: String = "res://src/presentation/screens/retirement_screen.tscn"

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

enum AppMode {
	AUTO,
	CORE_LAB,
	VARIATION,
	CAREER,
}

enum ScreenState {
	FALLBACK,
	BIRTH,
	DUEL,
	RETIREMENT,
}

## Настройки для тестов (можно выставлять до add_child):
var forced_mode: AppMode = AppMode.AUTO
var persistence_enabled: bool = true
var save_path: String = ""

@onready var _fallback_container: CenterContainer = $CenterContainer
@onready var _status_label: Label = %StatusLabel

var _controller: DuelController = null
var _balance_config: BalanceConfig = null
var _part_catalog: DwarfPartCatalog = null
var _bot_profiles: Array[BotProfile] = []
var _current_player_profile: DwarfProfile = null
var _selected_bot_profile_id: StringName = &""
var _active_mode: AppMode = AppMode.CORE_LAB
var _screen_state: ScreenState = ScreenState.FALLBACK

var _duel_screen: Control = null
var _birth_screen: Control = null
var _retirement_screen: Control = null

var _save_store: CareerSaveStore = null
var _dynasty: DynastyState = null

var _match_counter: int = 0
var _seed_rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	_seed_rng.randomize()

	_controller = DuelController.new()
	_controller.name = "DuelController"
	add_child(_controller)

	# Подписываемся на duel_finished раньше DuelScreen, чтобы CareerState обновился до открытия FinishOverlay.
	var fin_err: Error = _controller.duel_finished.connect(_on_controller_duel_finished)
	if fin_err != OK:
		push_error("Main: failed to connect DuelController.duel_finished (error %d)" % fin_err)

	_part_catalog = _load_part_catalog()
	_bot_profiles = _load_bot_profiles()
	_active_mode = _resolve_app_mode()
	_balance_config = _load_balance_config(_active_mode != AppMode.CORE_LAB)

	var duel_mounted: bool = _try_mount_duel_screen()
	if _active_mode == AppMode.CAREER:
		_mount_career_screens()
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


func set_core_lab_mode(enabled: bool = true) -> void:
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
			_boot_career_mode()
		elif _controller != null and _duel_screen != null:
			_set_screen_state(ScreenState.DUEL)
			_sync_duel_screen_career_context()
			start_new_duel()


func set_variation_mode(enabled: bool = true) -> void:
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


func start_new_dynasty(initial_seed: int = -1) -> void:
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
	if not is_career_enabled() or _dynasty == null or _dynasty.active_career == null:
		return
	CareerService.refresh_summary(_dynasty.active_career)
	_set_screen_state(ScreenState.RETIREMENT)
	if _retirement_screen != null and _retirement_screen.has_method(&"show_retirement"):
		var _res: Variant = _retirement_screen.call(&"show_retirement", _dynasty.active_career.clone(), _balance_config)


func confirm_inheritance(inherited_slot: StringName, successor_seed: int = -1) -> bool:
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


func _boot_career_mode() -> void:
	_save_store = CareerSaveStore.new(save_path)
	var loaded_dynasty: DynastyState = null

	if persistence_enabled and _save_store.has_save():
		var load_res: CareerSaveStore.LoadResult = _save_store.load_dynasty(_part_catalog, _balance_config)
		if load_res.status == CareerSaveStore.LoadStatus.OK and load_res.dynasty != null:
			loaded_dynasty = load_res.dynasty
		elif load_res.status != CareerSaveStore.LoadStatus.NOT_FOUND:
			push_warning(
				"Main: failed to load career save (%s), backup='%s'; starting fresh dynasty" % [
					load_res.error_message,
					load_res.backup_path,
				]
			)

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


func _on_controller_duel_finished(
	final_state: DuelState,
	_outcome: DuelState.Outcome,
	_end_reason: DuelState.EndReason
) -> void:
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
	var show_birth: bool = next_state == ScreenState.BIRTH and _birth_screen != null
	var show_duel: bool = next_state == ScreenState.DUEL and _duel_screen != null
	var show_retirement: bool = next_state == ScreenState.RETIREMENT and _retirement_screen != null

	if _birth_screen != null:
		_birth_screen.visible = show_birth
	if _duel_screen != null:
		_duel_screen.visible = show_duel
	if _retirement_screen != null:
		_retirement_screen.visible = show_retirement

	var show_fallback: bool = not (show_birth or show_duel or show_retirement)
	if _fallback_container != null:
		_fallback_container.visible = show_fallback
	if show_fallback:
		_update_fallback_status()


func _sync_duel_screen_career_context() -> void:
	if _duel_screen == null or not _duel_screen.has_method(&"set_career_context"):
		return
	var context: CareerState = null
	if is_career_enabled() and _dynasty != null and _dynasty.active_career != null:
		context = _dynasty.active_career.clone()
	var _res: Variant = _duel_screen.call(&"set_career_context", context)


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

	if screen.has_signal(&"rematch_requested"):
		var err: Error = screen.connect(&"rematch_requested", _on_rematch_requested)
		if err != OK:
			push_error("Main: failed to connect rematch_requested (error %d)" % err)
	else:
		push_warning("Main: DuelScreen does not declare signal rematch_requested")

	if screen.has_signal(&"new_dwarf_requested"):
		var reroll_err: Error = screen.connect(&"new_dwarf_requested", _on_new_dwarf_requested)
		if reroll_err != OK:
			push_error("Main: failed to connect new_dwarf_requested (error %d)" % reroll_err)

	if screen.has_signal(&"retirement_requested"):
		var ret_err: Error = screen.connect(&"retirement_requested", _on_retirement_requested)
		if ret_err != OK:
			push_error("Main: failed to connect retirement_requested (error %d)" % ret_err)

	return true


func _mount_career_screens() -> void:
	if _birth_screen == null and ResourceLoader.exists(BIRTH_SCREEN_SCENE_PATH):
		var birth: Control = _instantiate_control_scene(BIRTH_SCREEN_SCENE_PATH, "BirthScreen")
		if birth != null:
			birth.visible = false
			_birth_screen = birth
			if birth.has_signal(&"enter_tavern_requested"):
				var err: Error = birth.connect(&"enter_tavern_requested", _on_enter_tavern_requested)
				if err != OK:
					push_error("Main: failed to connect enter_tavern_requested (error %d)" % err)

	if _retirement_screen == null and ResourceLoader.exists(RETIREMENT_SCREEN_SCENE_PATH):
		var retirement: Control = _instantiate_control_scene(RETIREMENT_SCREEN_SCENE_PATH, "RetirementScreen")
		if retirement != null:
			retirement.visible = false
			_retirement_screen = retirement
			if retirement.has_signal(&"inheritance_confirmed"):
				var err: Error = retirement.connect(&"inheritance_confirmed", _on_inheritance_confirmed)
				if err != OK:
					push_error("Main: failed to connect inheritance_confirmed (error %d)" % err)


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


func _on_enter_tavern_requested() -> void:
	enter_tavern()


func _on_rematch_requested() -> void:
	start_new_duel()


func _on_new_dwarf_requested() -> void:
	reroll_player_and_start_duel()


func _on_retirement_requested() -> void:
	open_retirement_screen()


func _on_inheritance_confirmed(inherited_slot: StringName) -> void:
	var _ok: bool = confirm_inheritance(inherited_slot)


func _update_fallback_status() -> void:
	if _status_label == null:
		return
	var viewport_size: Vector2 = get_viewport_rect().size
	var mode_label: String = "Core Lab (v0.2)"
	if _active_mode == AppMode.CAREER:
		mode_label = "Career (v0.4) — %s" % _screen_state_name(_screen_state)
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
		ScreenState.BIRTH:
			return "BIRTH"
		ScreenState.DUEL:
			return "DUEL"
		ScreenState.RETIREMENT:
			return "RETIREMENT"
		_:
			return "FALLBACK"
