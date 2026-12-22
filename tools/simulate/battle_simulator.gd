class_name BattleSimulator
extends RefCounted
## Headless-симулятор дуэлей Core Lab поверх единого CombatResolver.
## Используется скриптом tools/simulate/run_simulation.gd и юнит-тестами.


class MatchupMetrics extends RefCounted:
	var strategy_a_id: StringName = &""
	var strategy_b_id: StringName = &""
	var matches: int = 0
	var wins_a: int = 0
	var wins_b: int = 0
	var draws: int = 0
	var end_ko: int = 0
	var end_double_ko: int = 0
	var end_limit_hp: int = 0
	var end_limit_draw: int = 0
	var total_rounds: int = 0
	var min_rounds: int = 0
	var max_rounds: int = 0
	var rage_duels: int = 0
	var counter_hits: int = 0
	var low_sp_turns_a: int = 0
	var low_sp_turns_b: int = 0
	var strike_a: int = 0
	var guard_a: int = 0
	var taunt_a: int = 0
	var strike_b: int = 0
	var guard_b: int = 0
	var taunt_b: int = 0
	var round_lengths: PackedInt32Array = PackedInt32Array()
	var errors: int = 0

	func win_rate_a() -> float:
		return (100.0 * float(wins_a) / float(matches)) if matches > 0 else 0.0

	func win_rate_b() -> float:
		return (100.0 * float(wins_b) / float(matches)) if matches > 0 else 0.0

	func draw_rate() -> float:
		return (100.0 * float(draws) / float(matches)) if matches > 0 else 0.0

	func avg_rounds() -> float:
		return (float(total_rounds) / float(matches)) if matches > 0 else 0.0

	func percentile_rounds(p: float) -> int:
		if round_lengths.is_empty():
			return 0
		var sorted: PackedInt32Array = round_lengths.duplicate()
		sorted.sort()
		var idx: int = clampi(int(floor(p * float(sorted.size() - 1))), 0, sorted.size() - 1)
		return sorted[idx]

	func rage_rate() -> float:
		return (100.0 * float(rage_duels) / float(matches)) if matches > 0 else 0.0

	func limit_rate() -> float:
		return (100.0 * float(end_limit_hp + end_limit_draw) / float(matches)) if matches > 0 else 0.0

	func low_sp_rate_a() -> float:
		return (100.0 * float(low_sp_turns_a) / float(total_rounds)) if total_rounds > 0 else 0.0

	func low_sp_rate_b() -> float:
		return (100.0 * float(low_sp_turns_b) / float(total_rounds)) if total_rounds > 0 else 0.0

	func action_pct_a(action_id: StringName) -> float:
		if total_rounds <= 0:
			return 0.0
		match action_id:
			CombatActions.STRIKE:
				return 100.0 * float(strike_a) / float(total_rounds)
			CombatActions.GUARD:
				return 100.0 * float(guard_a) / float(total_rounds)
			CombatActions.TAUNT:
				return 100.0 * float(taunt_a) / float(total_rounds)
			_:
				return 0.0

	func to_dict() -> Dictionary:
		return {
			"strategy_a": String(strategy_a_id),
			"strategy_b": String(strategy_b_id),
			"matches": matches,
			"wins_a": wins_a,
			"wins_b": wins_b,
			"draws": draws,
			"win_rate_a_pct": snappedf(win_rate_a(), 0.01),
			"win_rate_b_pct": snappedf(win_rate_b(), 0.01),
			"draw_rate_pct": snappedf(draw_rate(), 0.01),
			"avg_rounds": snappedf(avg_rounds(), 0.01),
			"median_rounds": percentile_rounds(0.5),
			"p90_rounds": percentile_rounds(0.9),
			"min_rounds": min_rounds,
			"max_rounds": max_rounds,
			"end_ko": end_ko,
			"end_double_ko": end_double_ko,
			"end_limit_hp": end_limit_hp,
			"end_limit_draw": end_limit_draw,
			"rage_rate_pct": snappedf(rage_rate(), 0.01),
			"limit_rate_pct": snappedf(limit_rate(), 0.01),
			"counter_hits": counter_hits,
			"strike_a_pct": snappedf(action_pct_a(CombatActions.STRIKE), 0.01),
			"guard_a_pct": snappedf(action_pct_a(CombatActions.GUARD), 0.01),
			"taunt_a_pct": snappedf(action_pct_a(CombatActions.TAUNT), 0.01),
			"low_sp_a_pct": snappedf(low_sp_rate_a(), 0.01),
			"low_sp_b_pct": snappedf(low_sp_rate_b(), 0.01),
			"errors": errors,
		}


class StrategySummary extends RefCounted:
	var strategy_id: StringName = &""
	var matches: int = 0
	var wins: int = 0
	var losses: int = 0
	var draws: int = 0
	var total_rounds: int = 0
	var strike_count: int = 0
	var guard_count: int = 0
	var taunt_count: int = 0
	var low_sp_turns: int = 0

	func win_rate() -> float:
		return (100.0 * float(wins) / float(matches)) if matches > 0 else 0.0

	func loss_rate() -> float:
		return (100.0 * float(losses) / float(matches)) if matches > 0 else 0.0

	func draw_rate() -> float:
		return (100.0 * float(draws) / float(matches)) if matches > 0 else 0.0

	func avg_rounds() -> float:
		return (float(total_rounds) / float(matches)) if matches > 0 else 0.0

	func strike_pct() -> float:
		return (100.0 * float(strike_count) / float(total_rounds)) if total_rounds > 0 else 0.0

	func guard_pct() -> float:
		return (100.0 * float(guard_count) / float(total_rounds)) if total_rounds > 0 else 0.0

	func taunt_pct() -> float:
		return (100.0 * float(taunt_count) / float(total_rounds)) if total_rounds > 0 else 0.0

	func low_sp_pct() -> float:
		return (100.0 * float(low_sp_turns) / float(total_rounds)) if total_rounds > 0 else 0.0


static func build_default_strategies() -> Array[BotStrategy]:
	return [
		RandomBotStrategy.new(),
		FixedActionBotStrategy.always_strike(CombatActions.GUARD),
		FixedActionBotStrategy.always_guard(),
		FixedActionBotStrategy.always_taunt(),
		CounterLastBotStrategy.new(),
		CounterFrequentBotStrategy.new(),
		StaminaAwareBotStrategy.new(),
	]


static func create_strategy_by_id(strategy_id: StringName) -> BotStrategy:
	match strategy_id:
		&"random":
			return RandomBotStrategy.new()
		&"always_strike":
			return FixedActionBotStrategy.always_strike(CombatActions.GUARD)
		&"always_strike_taunt":
			return FixedActionBotStrategy.new(CombatActions.STRIKE, CombatActions.TAUNT, &"always_strike_taunt")
		&"always_guard":
			return FixedActionBotStrategy.always_guard()
		&"always_taunt":
			return FixedActionBotStrategy.always_taunt()
		&"counter_last":
			return CounterLastBotStrategy.new()
		&"counter_frequent":
			return CounterFrequentBotStrategy.new()
		&"stamina_aware":
			return StaminaAwareBotStrategy.new()
		_:
			return null


static func simulate_matchup(
	bot_a: BotStrategy,
	bot_b: BotStrategy,
	config: BalanceConfig,
	matches_count: int,
	base_seed: int
) -> MatchupMetrics:
	var metrics: MatchupMetrics = MatchupMetrics.new()
	metrics.strategy_a_id = bot_a.get_strategy_id()
	metrics.strategy_b_id = bot_b.get_strategy_id()
	metrics.round_lengths.resize(matches_count)

	var strike_cost: int = CombatResolver.get_action_cost(CombatActions.STRIKE, config)
	var safety_cap: int = maxi(100, config.max_rounds + 5)
	var pair_rng: RandomNumberGenerator = RandomNumberGenerator.new()
	pair_rng.seed = base_seed
	var _warmup: int = pair_rng.randi() + pair_rng.randi()

	for m: int in range(matches_count):
		var rng_a: RandomNumberGenerator = _spawn_child_rng(pair_rng)
		var rng_b: RandomNumberGenerator = _spawn_child_rng(pair_rng)

		var fighter_a: CombatantState = CombatResolver.create_fixed_fighter(&"fighter_a", "A", config)
		var fighter_b: CombatantState = CombatResolver.create_fixed_fighter(&"fighter_b", "B", config)
		var duel_id: String = "sim_%s_vs_%s_%d" % [String(metrics.strategy_a_id), String(metrics.strategy_b_id), m]
		var state: DuelState = CombatResolver.create_initial_state(duel_id, fighter_a, fighter_b, config)

		var reached_rage: bool = false
		var rounds_played: int = 0
		var duel_error: bool = false

		while not state.finished and rounds_played < safety_cap:
			if config.rage_start_round > 0 and state.round_index >= config.rage_start_round:
				reached_rage = true
			if state.fighter_a.stamina < strike_cost:
				metrics.low_sp_turns_a += 1
			if state.fighter_b.stamina < strike_cost:
				metrics.low_sp_turns_b += 1

			var act_a: StringName = bot_a.choose_action(state, fighter_a.actor_id, config, rng_a)
			var act_b: StringName = bot_b.choose_action(state, fighter_b.actor_id, config, rng_b)
			var cmd_a: ActionCommand = ActionCommand.new(duel_id, state.round_index, fighter_a.actor_id, act_a)
			var cmd_b: ActionCommand = ActionCommand.new(duel_id, state.round_index, fighter_b.actor_id, act_b)
			var res: RoundResult = CombatResolver.resolve_round(state, cmd_a, cmd_b, config)

			if not res.ok or res.next_state == null:
				metrics.errors += 1
				duel_error = true
				break

			rounds_played += 1
			match act_a:
				CombatActions.STRIKE:
					metrics.strike_a += 1
				CombatActions.GUARD:
					metrics.guard_a += 1
				CombatActions.TAUNT:
					metrics.taunt_a += 1
			match act_b:
				CombatActions.STRIKE:
					metrics.strike_b += 1
				CombatActions.GUARD:
					metrics.guard_b += 1
				CombatActions.TAUNT:
					metrics.taunt_b += 1

			for ev: DuelEvent in res.events:
				if ev.type == DuelEvent.TYPE_DAMAGE_DEALT and ev.reason == DuelEvent.REASON_GUARD_COUNTER:
					metrics.counter_hits += 1

			state = res.next_state

		if duel_error or not state.finished:
			metrics.errors += 1
			metrics.round_lengths[m] = rounds_played
			continue

		metrics.matches += 1
		metrics.total_rounds += rounds_played
		metrics.round_lengths[m] = rounds_played
		if metrics.min_rounds == 0 or rounds_played < metrics.min_rounds:
			metrics.min_rounds = rounds_played
		if rounds_played > metrics.max_rounds:
			metrics.max_rounds = rounds_played
		if reached_rage:
			metrics.rage_duels += 1

		match state.outcome:
			DuelState.Outcome.WINNER_A:
				metrics.wins_a += 1
			DuelState.Outcome.WINNER_B:
				metrics.wins_b += 1
			DuelState.Outcome.DRAW:
				metrics.draws += 1

		match state.end_reason:
			DuelState.EndReason.KO:
				metrics.end_ko += 1
			DuelState.EndReason.DOUBLE_KO:
				metrics.end_double_ko += 1
			DuelState.EndReason.ROUND_LIMIT_HP_RATIO:
				metrics.end_limit_hp += 1
			DuelState.EndReason.ROUND_LIMIT_DRAW:
				metrics.end_limit_draw += 1

	return metrics


static func run_tournament(
	strategies: Array[BotStrategy],
	config: BalanceConfig,
	matches_per_pair: int,
	master_seed: int
) -> Array[MatchupMetrics]:
	var results: Array[MatchupMetrics] = []
	var pair_index: int = 0
	for bot_a: BotStrategy in strategies:
		for bot_b: BotStrategy in strategies:
			var pair_seed: int = _derive_seed(master_seed, pair_index, 97)
			var m: MatchupMetrics = simulate_matchup(bot_a, bot_b, config, matches_per_pair, pair_seed)
			results.append(m)
			pair_index += 1
	return results


static func summarize_strategies(
	strategies: Array[BotStrategy],
	matchups: Array[MatchupMetrics]
) -> Array[StrategySummary]:
	var by_id: Dictionary[StringName, StrategySummary] = {}
	var ordered: Array[StrategySummary] = []
	for bot: BotStrategy in strategies:
		var sid: StringName = bot.get_strategy_id()
		if not by_id.has(sid):
			var summary: StrategySummary = StrategySummary.new()
			summary.strategy_id = sid
			by_id[sid] = summary
			ordered.append(summary)

	for m: MatchupMetrics in matchups:
		if by_id.has(m.strategy_a_id):
			var sa: StrategySummary = by_id[m.strategy_a_id]
			sa.matches += m.matches
			sa.wins += m.wins_a
			sa.losses += m.wins_b
			sa.draws += m.draws
			sa.total_rounds += m.total_rounds
			sa.strike_count += m.strike_a
			sa.guard_count += m.guard_a
			sa.taunt_count += m.taunt_a
			sa.low_sp_turns += m.low_sp_turns_a
		if by_id.has(m.strategy_b_id):
			var sb: StrategySummary = by_id[m.strategy_b_id]
			sb.matches += m.matches
			sb.wins += m.wins_b
			sb.losses += m.wins_a
			sb.draws += m.draws
			sb.total_rounds += m.total_rounds
			sb.strike_count += m.strike_b
			sb.guard_count += m.guard_b
			sb.taunt_count += m.taunt_b
			sb.low_sp_turns += m.low_sp_turns_b

	return ordered


static func _spawn_child_rng(parent_rng: RandomNumberGenerator) -> RandomNumberGenerator:
	var child: RandomNumberGenerator = RandomNumberGenerator.new()
	var hi: int = parent_rng.randi()
	var lo: int = parent_rng.randi()
	child.seed = (hi << 32) ^ lo
	# Прогреваем 3 шага PCG32, чтобы исключить корреляцию первых вызовов randi_range.
	var _w: int = child.randi() + child.randi() + child.randi()
	return child


static func _derive_seed(base_seed: int, index: int, salt: int) -> int:
	# Детерминированный 64-битный seed для пары стратегий (без линейной корреляции A/B).
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = base_seed ^ ((index + 1) * 0x9E3779B9) ^ (salt * 0x85EBCA6B)
	var hi: int = rng.randi()
	var lo: int = rng.randi()
	return (hi << 32) ^ lo
