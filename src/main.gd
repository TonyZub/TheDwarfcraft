class_name Main
extends Control
## Корневая сцена-композитор приложения (Этап 1 Core Lab + Этап 2 Variation).
## Связывает DuelController, BalanceConfig, DwarfPartCatalog, ботов и DuelScreen из src/presentation/.
## При наличии content/parts/dwarf_part_catalog.tres работает в режиме Variation (v0.3-variation),
## иначе безопасно использует режим Core Lab (v0.2-core-lab).

const DUEL_SCREEN_SCENE_PATH: String = "res://src/presentation/screens/duel_screen.tscn"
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

@onready var _fallback_container: CenterContainer = $CenterContainer
@onready var _status_label: Label = %StatusLabel

var _controller: DuelController = null
var _balance_config: BalanceConfig = null
var _part_catalog: DwarfPartCatalog = null
var _bot_profiles: Array[BotProfile] = []
var _current_player_profile: DwarfProfile = null
var _selected_bot_profile_id: StringName = &""
var _force_core_lab_mode: bool = false
var _duel_screen: Control = null
var _match_counter: int = 0
var _seed_rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	_seed_rng.randomize()

	_controller = DuelController.new()
	_controller.name = "DuelController"
	add_child(_controller)

	_part_catalog = _load_part_catalog()
	_balance_config = _load_balance_config(is_variation_enabled())
	_bot_profiles = _load_bot_profiles()

	if _try_mount_duel_screen():
		start_new_duel()
	else:
		_update_fallback_status()


func get_duel_controller() -> DuelController:
	return _controller


func get_balance_config() -> BalanceConfig:
	return _balance_config


func is_duel_screen_mounted() -> bool:
	return _duel_screen != null


func is_variation_enabled() -> bool:
	return not _force_core_lab_mode and _part_catalog != null and _part_catalog.is_complete()


func set_core_lab_mode(enabled: bool = true) -> void:
	_force_core_lab_mode = enabled
	_balance_config = _load_balance_config(is_variation_enabled())
	if _controller != null and _duel_screen != null:
		if enabled:
			start_fixed_duel()
		else:
			start_new_duel()


func get_part_catalog() -> DwarfPartCatalog:
	return _part_catalog


func get_current_player_profile() -> DwarfProfile:
	return _current_player_profile.clone() if _current_player_profile != null else null


func configure_variation_runtime(
	catalog: DwarfPartCatalog,
	config: BalanceConfig = null,
	bot_profiles: Array[BotProfile] = []
) -> void:
	_force_core_lab_mode = false
	_part_catalog = catalog
	if config != null:
		_balance_config = config
	else:
		_balance_config = _load_balance_config(is_variation_enabled())
	if not bot_profiles.is_empty():
		_bot_profiles = bot_profiles.duplicate()
	elif _bot_profiles.is_empty():
		_bot_profiles = _make_default_bot_profiles()
	_current_player_profile = null


func select_bot_profile(profile_id: StringName) -> void:
	_selected_bot_profile_id = profile_id


func start_new_duel(bot_seed: int = -1, opponent_seed: int = -1) -> void:
	if _controller == null:
		return
	if _balance_config == null:
		_balance_config = _load_balance_config(is_variation_enabled())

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
	_controller.start_duel(player, opponent, _balance_config, bot, resolved_seed, duel_id)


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
	if not ResourceLoader.exists(DUEL_SCREEN_SCENE_PATH):
		return false

	var loaded: Resource = ResourceLoader.load(DUEL_SCREEN_SCENE_PATH)
	if not (loaded is PackedScene):
		push_error("Main: %s is not a PackedScene" % DUEL_SCREEN_SCENE_PATH)
		return false

	var packed: PackedScene = loaded as PackedScene
	if not packed.can_instantiate():
		push_error("Main: cannot instantiate %s" % DUEL_SCREEN_SCENE_PATH)
		return false

	var instance: Node = packed.instantiate()
	if not (instance is Control):
		push_error("Main: root of %s must inherit Control" % DUEL_SCREEN_SCENE_PATH)
		instance.free()
		return false

	var screen: Control = instance as Control
	screen.name = "DuelScreen"
	add_child(screen)
	_duel_screen = screen

	if _fallback_container != null:
		_fallback_container.visible = false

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

	return true


func _on_rematch_requested() -> void:
	start_new_duel()


func _on_new_dwarf_requested() -> void:
	reroll_player_and_start_duel()


func _update_fallback_status() -> void:
	if _status_label == null:
		return
	var viewport_size: Vector2 = get_viewport_rect().size
	var mode_label: String = "Variation (v0.3)" if is_variation_enabled() else "Core Lab (v0.2)"
	_status_label.text = "%s Ready (Fallback)\nGodot %s | GL Compatibility\nViewport: %dx%d\nWaiting for duel_screen.tscn" % [
		mode_label,
		Engine.get_version_info().get("string", "4.8"),
		int(viewport_size.x),
		int(viewport_size.y),
	]
