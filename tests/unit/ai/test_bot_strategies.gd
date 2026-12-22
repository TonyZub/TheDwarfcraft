extends TestCase
## Юнит-тесты стратегий ботов (src/ai/) и детерминизма симулятора.

const DUEL_ID: String = "ai_test_duel"
const ACTOR_A: StringName = &"player"
const ACTOR_B: StringName = &"opponent"

var _config: BalanceConfig = null


func before_each() -> void:
	_config = BalanceConfig.new()


func _make_state(sp_a: int = 40, sp_b: int = 40) -> DuelState:
	var a: CombatantState = CombatResolver.create_fixed_fighter(ACTOR_A, "A", _config)
	var b: CombatantState = CombatResolver.create_fixed_fighter(ACTOR_B, "B", _config)
	a.stamina = sp_a
	b.stamina = sp_b
	return CombatResolver.create_initial_state(DUEL_ID, a, b, _config)


func _make_rng(seed_value: int) -> RandomNumberGenerator:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_value
	return rng


func test_random_bot_determinism_and_legal_actions_only() -> void:
	var bot: RandomBotStrategy = RandomBotStrategy.new()
	var state: DuelState = _make_state(40, 40)
	var rng1: RandomNumberGenerator = _make_rng(12345)
	var rng2: RandomNumberGenerator = _make_rng(12345)

	var seen_strike: bool = false
	var seen_guard: bool = false
	var seen_taunt: bool = false

	for _i: int in range(150):
		var a1: StringName = bot.choose_action(state, ACTOR_B, _config, rng1)
		var a2: StringName = bot.choose_action(state, ACTOR_B, _config, rng2)
		assert_eq(a1, a2, "RandomBot must be deterministic for identical seed")
		assert_true(CombatResolver.is_action_available(state, ACTOR_B, a1, _config), "Action must be legal")
		assert_ne(a1, CombatActions.PASS, "Bot must never return PASS")
		if a1 == CombatActions.STRIKE:
			seen_strike = true
		elif a1 == CombatActions.GUARD:
			seen_guard = true
		elif a1 == CombatActions.TAUNT:
			seen_taunt = true

	assert_true(seen_strike, "RandomBot must pick strike across 150 draws")
	assert_true(seen_guard, "RandomBot must pick guard across 150 draws")
	assert_true(seen_taunt, "RandomBot must pick taunt across 150 draws")


func test_random_bot_respects_low_stamina() -> void:
	var bot: RandomBotStrategy = RandomBotStrategy.new()
	var low_sp_state: DuelState = _make_state(40, 19)
	var rng: RandomNumberGenerator = _make_rng(777)

	for _i: int in range(100):
		var act: StringName = bot.choose_action(low_sp_state, ACTOR_B, _config, rng)
		assert_ne(act, CombatActions.STRIKE, "Bot must not choose STRIKE with 19 SP")
		assert_ne(act, CombatActions.PASS, "Bot must not choose PASS")
		assert_true(act == CombatActions.GUARD or act == CombatActions.TAUNT)


func test_fixed_action_bots_and_fallback() -> void:
	var strike_bot: FixedActionBotStrategy = FixedActionBotStrategy.always_strike(CombatActions.GUARD)
	var strike_taunt_bot: FixedActionBotStrategy = FixedActionBotStrategy.always_strike(CombatActions.TAUNT)
	var guard_bot: FixedActionBotStrategy = FixedActionBotStrategy.always_guard()
	var taunt_bot: FixedActionBotStrategy = FixedActionBotStrategy.always_taunt()
	var rng: RandomNumberGenerator = _make_rng(1)

	var full_sp: DuelState = _make_state(20, 20)
	assert_eq(strike_bot.choose_action(full_sp, ACTOR_A, _config, rng), CombatActions.STRIKE)
	assert_eq(guard_bot.choose_action(full_sp, ACTOR_A, _config, rng), CombatActions.GUARD)
	assert_eq(taunt_bot.choose_action(full_sp, ACTOR_A, _config, rng), CombatActions.TAUNT)

	var low_sp: DuelState = _make_state(15, 15)
	assert_eq(strike_bot.choose_action(low_sp, ACTOR_A, _config, rng), CombatActions.GUARD, "Fallback to GUARD")
	assert_eq(strike_taunt_bot.choose_action(low_sp, ACTOR_A, _config, rng), CombatActions.TAUNT, "Fallback to TAUNT")


func test_counter_last_bot_counters_opponent_for_both_sides() -> void:
	var bot: CounterLastBotStrategy = CounterLastBotStrategy.new()
	var rng: RandomNumberGenerator = _make_rng(42)

	# Пустая история -> допустимое действие.
	var s0: DuelState = _make_state(40, 40)
	var act0: StringName = bot.choose_action(s0, ACTOR_B, _config, rng)
	assert_true(CombatResolver.is_action_available(s0, ACTOR_B, act0, _config))

	# Соперник A сыграл STRIKE -> B отвечает GUARD.
	var s_strike: DuelState = _make_state(40, 40)
	s_strike.history.append(RoundHistoryEntry.new(1, CombatActions.STRIKE, CombatActions.GUARD, &"guard_counter"))
	assert_eq(bot.choose_action(s_strike, ACTOR_B, _config, rng), CombatActions.GUARD)
	# С позиции A: соперник B сыграл GUARD -> A отвечает TAUNT.
	assert_eq(bot.choose_action(s_strike, ACTOR_A, _config, rng), CombatActions.TAUNT)

	# Соперник A сыграл TAUNT -> B отвечает STRIKE (при SP >= 20), либо TAUNT (при SP < 20).
	var s_taunt: DuelState = _make_state(40, 40)
	s_taunt.history.append(RoundHistoryEntry.new(1, CombatActions.TAUNT, CombatActions.GUARD, &"taunt_hit"))
	assert_eq(bot.choose_action(s_taunt, ACTOR_B, _config, rng), CombatActions.STRIKE)
	s_taunt.fighter_b.stamina = 10
	assert_eq(bot.choose_action(s_taunt, ACTOR_B, _config, rng), CombatActions.TAUNT)


func test_counter_frequent_bot_punishes_most_common_opponent_move() -> void:
	var bot: CounterFrequentBotStrategy = CounterFrequentBotStrategy.new()
	var rng: RandomNumberGenerator = _make_rng(99)
	var state: DuelState = _make_state(40, 40)
	state.history.append(RoundHistoryEntry.new(1, CombatActions.GUARD, CombatActions.TAUNT, &"taunt_hit"))
	state.history.append(RoundHistoryEntry.new(2, CombatActions.STRIKE, CombatActions.GUARD, &"guard_counter"))
	state.history.append(RoundHistoryEntry.new(3, CombatActions.GUARD, CombatActions.STRIKE, &"guard_counter"))

	# A сыграл GUARD 2 раза, STRIKE 1 раз -> B должен наказать GUARD через TAUNT.
	assert_eq(bot.choose_action(state, ACTOR_B, _config, rng), CombatActions.TAUNT)


func test_stamina_aware_bot_never_guards_when_opponent_cannot_strike() -> void:
	var bot: StaminaAwareBotStrategy = StaminaAwareBotStrategy.new()
	var state: DuelState = _make_state(15, 40) # A не может бить (15 < 20)
	var rng: RandomNumberGenerator = _make_rng(555)

	for _i: int in range(100):
		var act: StringName = bot.choose_action(state, ACTOR_B, _config, rng)
		assert_ne(act, CombatActions.GUARD, "Should not guard when opponent has SP < strike_cost")
		assert_true(CombatResolver.is_action_available(state, ACTOR_B, act, _config))

	# Когда у самого бота мало SP, он никогда не пытается выбрать STRIKE.
	var own_low: DuelState = _make_state(40, 10)
	for _i: int in range(100):
		var act2: StringName = bot.choose_action(own_low, ACTOR_B, _config, rng)
		assert_ne(act2, CombatActions.STRIKE)
		assert_true(CombatResolver.is_action_available(own_low, ACTOR_B, act2, _config))


func test_simulator_reproducibility_and_zero_errors_for_all_default_bots() -> void:
	var strategies: Array[BotStrategy] = BattleSimulator.build_default_strategies()
	var run1: Array[BattleSimulator.MatchupMetrics] = BattleSimulator.run_tournament(strategies, _config, 5, 2026)
	var run2: Array[BattleSimulator.MatchupMetrics] = BattleSimulator.run_tournament(strategies, _config, 5, 2026)

	assert_eq(run1.size(), strategies.size() * strategies.size())
	assert_eq(run1.size(), run2.size())
	for i: int in range(run1.size()):
		assert_eq(run1[i].errors, 0, "No resolver/bot errors allowed")
		assert_eq(run1[i].matches, 5)
		assert_eq(run1[i].wins_a, run2[i].wins_a, "Tournament must be 100% deterministic")
		assert_eq(run1[i].wins_b, run2[i].wins_b)
		assert_eq(run1[i].draws, run2[i].draws)
		assert_eq(run1[i].total_rounds, run2[i].total_rounds)
