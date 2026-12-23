class_name LocalBotTransport
extends DuelTransport
## Локальная реализация DuelTransport поверх любой BotStrategy
## (RandomBotStrategy, ProfileBotStrategy, GhostBotStrategy и тестовых ботов).
## Контракт: docs/architecture/stage5a-ghost-duels-contract.md (§4.1).

const TRANSPORT_ID: StringName = &"local_bot"

var _bot: BotStrategy = null
var _seed: int = 0
var _rng: RandomNumberGenerator = null
var _opponent_actor_id: StringName = DuelController.DEFAULT_OPPONENT_ACTOR_ID
var _closed: bool = false


func _init(p_bot: BotStrategy = null, p_bot_seed: int = 0) -> void:
	_bot = p_bot if p_bot != null else RandomBotStrategy.new()
	_seed = p_bot_seed
	_rng = RandomNumberGenerator.new()
	_rng.seed = _seed


func get_transport_id() -> StringName:
	return TRANSPORT_ID


func is_remote() -> bool:
	return false


func get_bot() -> BotStrategy:
	return _bot


func get_opponent_strategy_id() -> StringName:
	if _bot == null:
		return &""
	return _bot.get_strategy_id()


func get_opponent_display_name() -> String:
	if _bot == null:
		return ""
	if _bot is ProfileBotStrategy:
		var profile_bot: ProfileBotStrategy = _bot as ProfileBotStrategy
		var profile: BotProfile = profile_bot.get_profile()
		if profile != null and not profile.display_name.is_empty():
			return profile.display_name
	var strategy_id: StringName = _bot.get_strategy_id()
	if strategy_id == &"random":
		return "Случайный"
	if strategy_id == GhostBotStrategy.STRATEGY_ID:
		return "Призрак"
	return String(strategy_id)


func on_duel_started(
	_initial_state: DuelState,
	_config: BalanceConfig,
	opponent_actor_id: StringName
) -> void:
	_opponent_actor_id = opponent_actor_id
	_closed = false
	_rng = RandomNumberGenerator.new()
	_rng.seed = _seed


func request_opponent_action(state: DuelState, config: BalanceConfig) -> void:
	if _closed or state == null or config == null or _bot == null:
		return
	var chosen: StringName = _bot.choose_action(state.clone(), _opponent_actor_id, config, _rng)
	if not CombatResolver.is_action_available(state, _opponent_actor_id, chosen, config):
		var available: Array[StringName] = CombatResolver.get_available_actions(state, _opponent_actor_id, config)
		if not available.is_empty():
			push_warning(
				"LocalBotTransport: bot '%s' returned unavailable action '%s'; fallback to '%s'" % [
					String(_bot.get_strategy_id()),
					String(chosen),
					String(available[0]),
				]
			)
			chosen = available[0]
		else:
			chosen = CombatActions.PASS
	opponent_action_ready.emit(state.round_index, chosen)


func close() -> void:
	_closed = true
