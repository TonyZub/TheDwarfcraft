class_name Main
extends Control
## Корневая сцена-композитор приложения (Этап 0/1: Core Lab).
## Связывает DuelController, BalanceConfig, бота и DuelScreen из src/presentation/.
## Пока res://src/presentation/screens/duel_screen.tscn отсутствует, отображает безопасную заглушку.

const DUEL_SCREEN_SCENE_PATH: String = "res://src/presentation/screens/duel_screen.tscn"
const CORE_LAB_BALANCE_PATH: String = "res://content/balance/core_lab_balance.tres"

const PLAYER_ACTOR_ID: StringName = &"player"
const OPPONENT_ACTOR_ID: StringName = &"opponent"
const DEFAULT_PLAYER_NAME: String = "Торвальд"
const DEFAULT_OPPONENT_NAME: String = "Брин"

@onready var _fallback_container: CenterContainer = $CenterContainer
@onready var _status_label: Label = %StatusLabel

var _controller: DuelController = null
var _balance_config: BalanceConfig = null
var _duel_screen: Control = null
var _match_counter: int = 0
var _seed_rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	_seed_rng.randomize()

	_controller = DuelController.new()
	_controller.name = "DuelController"
	add_child(_controller)

	_balance_config = _load_balance_config()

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


func start_new_duel(bot_seed: int = -1) -> void:
	if _controller == null:
		return
	if _balance_config == null:
		_balance_config = _load_balance_config()

	_match_counter += 1
	var duel_id: String = "core_lab_%d" % _match_counter
	var resolved_seed: int = bot_seed if bot_seed >= 0 else _seed_rng.randi()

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


func _load_balance_config() -> BalanceConfig:
	if ResourceLoader.exists(CORE_LAB_BALANCE_PATH):
		var loaded: Resource = ResourceLoader.load(CORE_LAB_BALANCE_PATH)
		if loaded is BalanceConfig:
			return loaded as BalanceConfig
		push_warning("Main: %s is not a BalanceConfig; using code defaults" % CORE_LAB_BALANCE_PATH)
	return BalanceConfig.new()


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

	return true


func _on_rematch_requested() -> void:
	start_new_duel()


func _update_fallback_status() -> void:
	if _status_label == null:
		return
	var viewport_size: Vector2 = get_viewport_rect().size
	_status_label.text = "Core Lab Ready (Fallback)\nGodot %s | GL Compatibility\nViewport: %dx%d\nWaiting for duel_screen.tscn" % [
		Engine.get_version_info().get("string", "4.8"),
		int(viewport_size.x),
		int(viewport_size.y),
	]
