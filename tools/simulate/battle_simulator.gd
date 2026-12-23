class_name BattleSimulator
extends RefCounted
## Headless-симулятор дуэлей (Core Lab v0.2 + Stage 2 Variation v0.3 + Stage 5B 5x5x5 Expansion).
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


class BucketStats extends RefCounted:
	var category: String = ""
	var key: StringName = &""
	var label: String = ""
	var duels: int = 0
	var wins: int = 0
	var losses: int = 0
	var draws: int = 0
	var total_rounds: int = 0
	var strike_uses: int = 0
	var guard_uses: int = 0
	var taunt_uses: int = 0
	var ability_uses: int = 0
	var ability_duels_used: int = 0
	var ability_round1_uses: int = 0
	var low_sp_turns: int = 0

	func _init(p_category: String = "", p_key: StringName = &"", p_label: String = "") -> void:
		category = p_category
		key = p_key
		label = p_label if not p_label.is_empty() else String(p_key)

	func record_fighter_duel(
		won: bool,
		lost: bool,
		drew: bool,
		rounds: int,
		strikes: int,
		guards: int,
		taunts: int,
		abilities: int,
		used_ability_round1: bool,
		low_sp: int
	) -> void:
		duels += 1
		if won:
			wins += 1
		elif lost:
			losses += 1
		elif drew:
			draws += 1
		total_rounds += rounds
		strike_uses += strikes
		guard_uses += guards
		taunt_uses += taunts
		ability_uses += abilities
		if abilities > 0:
			ability_duels_used += 1
		if used_ability_round1:
			ability_round1_uses += 1
		low_sp_turns += low_sp

	func win_rate() -> float:
		return (100.0 * float(wins) / float(duels)) if duels > 0 else 0.0

	func loss_rate() -> float:
		return (100.0 * float(losses) / float(duels)) if duels > 0 else 0.0

	func draw_rate() -> float:
		return (100.0 * float(draws) / float(duels)) if duels > 0 else 0.0

	func avg_rounds() -> float:
		return (float(total_rounds) / float(duels)) if duels > 0 else 0.0

	func strike_pct() -> float:
		return (100.0 * float(strike_uses) / float(total_rounds)) if total_rounds > 0 else 0.0

	func guard_pct() -> float:
		return (100.0 * float(guard_uses) / float(total_rounds)) if total_rounds > 0 else 0.0

	func taunt_pct() -> float:
		return (100.0 * float(taunt_uses) / float(total_rounds)) if total_rounds > 0 else 0.0

	func ability_turn_pct() -> float:
		return (100.0 * float(ability_uses) / float(total_rounds)) if total_rounds > 0 else 0.0

	func ability_duel_pct() -> float:
		return (100.0 * float(ability_duels_used) / float(duels)) if duels > 0 else 0.0

	func ability_uses_per_duel() -> float:
		return (float(ability_uses) / float(duels)) if duels > 0 else 0.0

	func ability_round1_pct() -> float:
		return (100.0 * float(ability_round1_uses) / float(duels)) if duels > 0 else 0.0

	func low_sp_pct() -> float:
		return (100.0 * float(low_sp_turns) / float(total_rounds)) if total_rounds > 0 else 0.0

	func to_dict() -> Dictionary:
		return {
			"category": category,
			"key": String(key),
			"label": label,
			"duels": duels,
			"wins": wins,
			"losses": losses,
			"draws": draws,
			"win_rate_pct": snappedf(win_rate(), 0.01),
			"loss_rate_pct": snappedf(loss_rate(), 0.01),
			"draw_rate_pct": snappedf(draw_rate(), 0.01),
			"avg_rounds": snappedf(avg_rounds(), 0.01),
			"strike_pct": snappedf(strike_pct(), 0.01),
			"guard_pct": snappedf(guard_pct(), 0.01),
			"taunt_pct": snappedf(taunt_pct(), 0.01),
			"ability_turn_pct": snappedf(ability_turn_pct(), 0.01),
			"ability_duel_pct": snappedf(ability_duel_pct(), 0.01),
			"ability_uses_per_duel": snappedf(ability_uses_per_duel(), 0.02),
			"ability_round1_pct": snappedf(ability_round1_pct(), 0.01),
			"low_sp_pct": snappedf(low_sp_pct(), 0.01),
		}


class VariationReport extends RefCounted:
	var total_duels: int = 0
	var errors: int = 0
	var wins_a: int = 0
	var wins_b: int = 0
	var draws: int = 0
	var end_ko: int = 0
	var end_double_ko: int = 0
	var end_limit_hp: int = 0
	var end_limit_draw: int = 0
	var rage_duels: int = 0
	var total_rounds: int = 0
	var round_lengths: PackedInt32Array = PackedInt32Array()
	var by_head: Array[BucketStats] = []
	var by_torso: Array[BucketStats] = []
	var by_legs: Array[BucketStats] = []
	var by_ability: Array[BucketStats] = []
	var by_passive: Array[BucketStats] = []
	var by_bot: Array[BucketStats] = []
	var by_build: Array[BucketStats] = []

	func avg_rounds() -> float:
		return (float(total_rounds) / float(total_duels)) if total_duels > 0 else 0.0

	func percentile_rounds(p: float) -> int:
		if round_lengths.is_empty():
			return 0
		var sorted: PackedInt32Array = round_lengths.duplicate()
		sorted.sort()
		var idx: int = clampi(int(floor(p * float(sorted.size() - 1))), 0, sorted.size() - 1)
		return sorted[idx]

	func draw_rate() -> float:
		return (100.0 * float(draws) / float(total_duels)) if total_duels > 0 else 0.0

	func rage_rate() -> float:
		return (100.0 * float(rage_duels) / float(total_duels)) if total_duels > 0 else 0.0

	func limit_rate() -> float:
		return (100.0 * float(end_limit_hp + end_limit_draw) / float(total_duels)) if total_duels > 0 else 0.0

	func side_a_win_rate() -> float:
		return (100.0 * float(wins_a) / float(total_duels)) if total_duels > 0 else 0.0

	func side_b_win_rate() -> float:
		return (100.0 * float(wins_b) / float(total_duels)) if total_duels > 0 else 0.0

	func all_buckets() -> Array[BucketStats]:
		var all: Array[BucketStats] = []
		all.append_array(by_head)
		all.append_array(by_torso)
		all.append_array(by_legs)
		all.append_array(by_ability)
		all.append_array(by_passive)
		all.append_array(by_bot)
		all.append_array(by_build)
		return all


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


static func build_stage2_bots() -> Array[BotStrategy]:
	return [
		ProfileBotStrategy.create_aggressor(),
		ProfileBotStrategy.create_defender(),
		ProfileBotStrategy.create_provoker(),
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
		&"bot_aggressor":
			return ProfileBotStrategy.create_aggressor()
		&"bot_defender":
			return ProfileBotStrategy.create_defender()
		&"bot_provoker":
			return ProfileBotStrategy.create_provoker()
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


## Прогон полной симметричной решётки Этапа 2: все 27 сборок x все 27 сборок x боты A x боты B.
## При 3 ботах и repeats_per_cell = 2 даёт 27*27*3*3*2 = 13 122 дуэли без перекоса выборки.
static func run_variation_simulation(
	catalog: DwarfPartCatalog,
	bots: Array[BotStrategy],
	config: BalanceConfig,
	repeats_per_cell: int,
	master_seed: int
) -> VariationReport:
	var report: VariationReport = VariationReport.new()
	if catalog == null or not catalog.is_complete() or bots.is_empty():
		report.errors += 1
		return report

	var cfg: BalanceConfig = config if config != null else BalanceConfig.new()
	var builds: Array[DwarfProfile] = DwarfGenerator.generate_all_combinations(catalog, cfg)
	if builds.is_empty():
		report.errors += 1
		return report

	var head_map: Dictionary[StringName, BucketStats] = {}
	for part: DwarfPartDefinition in catalog.heads:
		var bs: BucketStats = BucketStats.new("part_head", part.part_id, part.display_name)
		head_map[part.part_id] = bs
		report.by_head.append(bs)

	var torso_map: Dictionary[StringName, BucketStats] = {}
	for part: DwarfPartDefinition in catalog.torsos:
		var bs: BucketStats = BucketStats.new("part_torso", part.part_id, part.display_name)
		torso_map[part.part_id] = bs
		report.by_torso.append(bs)

	var legs_map: Dictionary[StringName, BucketStats] = {}
	for part: DwarfPartDefinition in catalog.legs:
		var bs: BucketStats = BucketStats.new("part_legs", part.part_id, part.display_name)
		legs_map[part.part_id] = bs
		report.by_legs.append(bs)

	var present_abilities: Dictionary[StringName, bool] = {}
	for part: DwarfPartDefinition in catalog.torsos:
		var part_ab_id: StringName = part.get_ability_id()
		if part_ab_id != &"":
			present_abilities[part_ab_id] = true
	var ability_map: Dictionary[StringName, BucketStats] = {}
	for ab_id: StringName in CombatActions.SELECTABLE_ABILITIES:
		if present_abilities.has(ab_id):
			var ab_def: AbilityDefinition = cfg.get_ability_definition(ab_id)
			var ab_label: String = ab_def.display_name if ab_def != null else String(ab_id)
			var bs: BucketStats = BucketStats.new("ability", ab_id, ab_label)
			ability_map[ab_id] = bs
			report.by_ability.append(bs)

	var present_passives: Dictionary[StringName, bool] = {}
	for part: DwarfPartDefinition in catalog.heads:
		if part.passive_id != &"":
			present_passives[part.passive_id] = true
	for part: DwarfPartDefinition in catalog.legs:
		if part.passive_id != &"":
			present_passives[part.passive_id] = true
	var passive_map: Dictionary[StringName, BucketStats] = {}
	for p_id: StringName in CombatPassives.ALL_PASSIVES:
		if present_passives.has(p_id):
			var bs: BucketStats = BucketStats.new("passive", p_id, String(p_id))
			passive_map[p_id] = bs
			report.by_passive.append(bs)

	var bot_map: Dictionary[StringName, BucketStats] = {}
	for bot: BotStrategy in bots:
		var bid: StringName = bot.get_strategy_id()
		if not bot_map.has(bid):
			var bs: BucketStats = BucketStats.new("bot", bid, String(bid))
			bot_map[bid] = bs
			report.by_bot.append(bs)

	var build_map: Dictionary[StringName, BucketStats] = {}
	for prof: DwarfProfile in builds:
		var bkey: StringName = StringName(prof.dwarf_id)
		var blabel: String = "%s+%s+%s" % [
			String(prof.head.part_id).trim_prefix("head_"),
			String(prof.torso.part_id).trim_prefix("torso_"),
			String(prof.legs.part_id).trim_prefix("legs_"),
		]
		var bs: BucketStats = BucketStats.new("build", bkey, blabel)
		build_map[bkey] = bs
		report.by_build.append(bs)

	var reps: int = maxi(1, repeats_per_cell)
	var planned_total: int = builds.size() * builds.size() * bots.size() * bots.size() * reps
	report.round_lengths.resize(planned_total)

	var strike_cost: int = CombatResolver.get_action_cost(CombatActions.STRIKE, cfg)
	var safety_cap: int = maxi(100, cfg.max_rounds + 5)
	var master_rng: RandomNumberGenerator = RandomNumberGenerator.new()
	master_rng.seed = master_seed
	var _warmup: int = master_rng.randi() + master_rng.randi()

	var duel_idx: int = 0
	for prof_a: DwarfProfile in builds:
		for prof_b: DwarfProfile in builds:
			for bot_a: BotStrategy in bots:
				for bot_b: BotStrategy in bots:
					for _r: int in range(reps):
						var rng_a: RandomNumberGenerator = _spawn_child_rng(master_rng)
						var rng_b: RandomNumberGenerator = _spawn_child_rng(master_rng)

						var fa: CombatantState = CombatResolver.create_fighter_from_profile(&"fighter_a", prof_a, cfg)
						var fb: CombatantState = CombatResolver.create_fighter_from_profile(&"fighter_b", prof_b, cfg)
						var duel_id: String = "var_%d" % duel_idx
						var state: DuelState = CombatResolver.create_initial_state(duel_id, fa, fb, cfg)

						var reached_rage: bool = false
						var rounds_played: int = 0
						var duel_error: bool = false

						var strikes_a: int = 0
						var guards_a: int = 0
						var taunts_a: int = 0
						var abilities_a: int = 0
						var ability_r1_a: bool = false
						var low_sp_a: int = 0

						var strikes_b: int = 0
						var guards_b: int = 0
						var taunts_b: int = 0
						var abilities_b: int = 0
						var ability_r1_b: bool = false
						var low_sp_b: int = 0

						while not state.finished and rounds_played < safety_cap:
							var cur_round: int = state.round_index
							if cfg.rage_start_round > 0 and cur_round >= cfg.rage_start_round:
								reached_rage = true
							if state.fighter_a.stamina < strike_cost:
								low_sp_a += 1
							if state.fighter_b.stamina < strike_cost:
								low_sp_b += 1

							var act_a: StringName = bot_a.choose_action(state, fa.actor_id, cfg, rng_a)
							var act_b: StringName = bot_b.choose_action(state, fb.actor_id, cfg, rng_b)
							var cmd_a: ActionCommand = ActionCommand.new(duel_id, cur_round, fa.actor_id, act_a)
							var cmd_b: ActionCommand = ActionCommand.new(duel_id, cur_round, fb.actor_id, act_b)
							var res: RoundResult = CombatResolver.resolve_round(state, cmd_a, cmd_b, cfg)

							if not res.ok or res.next_state == null:
								report.errors += 1
								duel_error = true
								break

							rounds_played += 1
							match act_a:
								CombatActions.STRIKE:
									strikes_a += 1
								CombatActions.GUARD:
									guards_a += 1
								CombatActions.TAUNT:
									taunts_a += 1
								_:
									if CombatActions.is_ability_action(act_a):
										abilities_a += 1
										if cur_round == 1:
											ability_r1_a = true
							match act_b:
								CombatActions.STRIKE:
									strikes_b += 1
								CombatActions.GUARD:
									guards_b += 1
								CombatActions.TAUNT:
									taunts_b += 1
								_:
									if CombatActions.is_ability_action(act_b):
										abilities_b += 1
										if cur_round == 1:
											ability_r1_b = true

							state = res.next_state

						if duel_error or not state.finished:
							report.errors += 1
							report.round_lengths[duel_idx] = rounds_played
							duel_idx += 1
							continue

						report.total_duels += 1
						report.total_rounds += rounds_played
						report.round_lengths[duel_idx] = rounds_played
						duel_idx += 1
						if reached_rage:
							report.rage_duels += 1

						var a_won: bool = state.outcome == DuelState.Outcome.WINNER_A
						var b_won: bool = state.outcome == DuelState.Outcome.WINNER_B
						var is_draw: bool = state.outcome == DuelState.Outcome.DRAW
						if a_won:
							report.wins_a += 1
						elif b_won:
							report.wins_b += 1
						else:
							report.draws += 1

						match state.end_reason:
							DuelState.EndReason.KO:
								report.end_ko += 1
							DuelState.EndReason.DOUBLE_KO:
								report.end_double_ko += 1
							DuelState.EndReason.ROUND_LIMIT_HP_RATIO:
								report.end_limit_hp += 1
							DuelState.EndReason.ROUND_LIMIT_DRAW:
								report.end_limit_draw += 1

						_record_variation_side(
							prof_a, bot_a.get_strategy_id(),
							a_won, b_won, is_draw,
							rounds_played, strikes_a, guards_a, taunts_a, abilities_a, ability_r1_a, low_sp_a,
							head_map, torso_map, legs_map, ability_map, passive_map, bot_map, build_map
						)
						_record_variation_side(
							prof_b, bot_b.get_strategy_id(),
							b_won, a_won, is_draw,
							rounds_played, strikes_b, guards_b, taunts_b, abilities_b, ability_r1_b, low_sp_b,
							head_map, torso_map, legs_map, ability_map, passive_map, bot_map, build_map
						)

	report.by_build.sort_custom(func(x: BucketStats, y: BucketStats) -> bool:
		return x.win_rate() > y.win_rate()
	)
	return report


## Стратифицированный симметричный прогон расширенного каталога (5x5x5 = 125 сборок x 3 бота).
## Каждая сборка играет ровно `duels_per_build` дуэлей на стороне A и ровно `duels_per_build` на стороне B
## против равномерно перемешанных оппонентов и циклически сбалансированных пар ботов (B x B).
static func run_expansion_simulation(
	catalog: DwarfPartCatalog,
	bots: Array[BotStrategy],
	config: BalanceConfig,
	duels_per_build: int,
	master_seed: int
) -> VariationReport:
	var report: VariationReport = VariationReport.new()
	if catalog == null or not catalog.is_complete() or bots.is_empty():
		report.errors += 1
		return report

	var cfg: BalanceConfig = config if config != null else BalanceConfig.new()
	var builds: Array[DwarfProfile] = DwarfGenerator.generate_all_combinations(catalog, cfg)
	if builds.is_empty():
		report.errors += 1
		return report

	var head_map: Dictionary[StringName, BucketStats] = {}
	for part: DwarfPartDefinition in catalog.heads:
		var bs: BucketStats = BucketStats.new("part_head", part.part_id, part.display_name)
		head_map[part.part_id] = bs
		report.by_head.append(bs)

	var torso_map: Dictionary[StringName, BucketStats] = {}
	for part: DwarfPartDefinition in catalog.torsos:
		var bs: BucketStats = BucketStats.new("part_torso", part.part_id, part.display_name)
		torso_map[part.part_id] = bs
		report.by_torso.append(bs)

	var legs_map: Dictionary[StringName, BucketStats] = {}
	for part: DwarfPartDefinition in catalog.legs:
		var bs: BucketStats = BucketStats.new("part_legs", part.part_id, part.display_name)
		legs_map[part.part_id] = bs
		report.by_legs.append(bs)

	var present_abilities: Dictionary[StringName, bool] = {}
	for part: DwarfPartDefinition in catalog.torsos:
		var part_ab_id: StringName = part.get_ability_id()
		if part_ab_id != &"":
			present_abilities[part_ab_id] = true
	var ability_map: Dictionary[StringName, BucketStats] = {}
	for ab_id: StringName in CombatActions.SELECTABLE_ABILITIES:
		if present_abilities.has(ab_id):
			var ab_def: AbilityDefinition = cfg.get_ability_definition(ab_id)
			var ab_label: String = ab_def.display_name if ab_def != null else String(ab_id)
			var bs: BucketStats = BucketStats.new("ability", ab_id, ab_label)
			ability_map[ab_id] = bs
			report.by_ability.append(bs)

	var present_passives: Dictionary[StringName, bool] = {}
	for part: DwarfPartDefinition in catalog.heads:
		if part.passive_id != &"":
			present_passives[part.passive_id] = true
	for part: DwarfPartDefinition in catalog.legs:
		if part.passive_id != &"":
			present_passives[part.passive_id] = true
	var passive_map: Dictionary[StringName, BucketStats] = {}
	for p_id: StringName in CombatPassives.ALL_PASSIVES:
		if present_passives.has(p_id):
			var bs: BucketStats = BucketStats.new("passive", p_id, String(p_id))
			passive_map[p_id] = bs
			report.by_passive.append(bs)

	var bot_map: Dictionary[StringName, BucketStats] = {}
	for bot: BotStrategy in bots:
		var bid: StringName = bot.get_strategy_id()
		if not bot_map.has(bid):
			var bs: BucketStats = BucketStats.new("bot", bid, String(bid))
			bot_map[bid] = bs
			report.by_bot.append(bs)

	var build_map: Dictionary[StringName, BucketStats] = {}
	for prof: DwarfProfile in builds:
		var bkey: StringName = StringName(prof.dwarf_id)
		var blabel: String = "%s+%s+%s" % [
			String(prof.head.part_id).trim_prefix("head_"),
			String(prof.torso.part_id).trim_prefix("torso_"),
			String(prof.legs.part_id).trim_prefix("legs_"),
		]
		var bs: BucketStats = BucketStats.new("build", bkey, blabel)
		build_map[bkey] = bs
		report.by_build.append(bs)

	var rounds_per_build: int = maxi(1, duels_per_build)
	var build_count: int = builds.size()
	var bot_count: int = bots.size()
	var bot_pairs_count: int = bot_count * bot_count
	var planned_total: int = build_count * rounds_per_build
	report.round_lengths.resize(planned_total)

	var strike_cost: int = CombatResolver.get_action_cost(CombatActions.STRIKE, cfg)
	var safety_cap: int = maxi(100, cfg.max_rounds + 5)
	var master_rng: RandomNumberGenerator = RandomNumberGenerator.new()
	master_rng.seed = master_seed
	var _warmup: int = master_rng.randi() + master_rng.randi()

	var opp_perm: PackedInt32Array = PackedInt32Array()
	opp_perm.resize(build_count)
	for idx: int in range(build_count):
		opp_perm[idx] = idx

	var duel_idx: int = 0
	for d: int in range(rounds_per_build):
		# Перетасовка Фишера-Йетса гарантирует, что каждая сборка выступит ровно 1 раз на стороне A
		# и ровно 1 раз на стороне B в каждом слое `d`.
		for k: int in range(build_count - 1, 0, -1):
			var swap_idx: int = master_rng.randi_range(0, k)
			var tmp: int = opp_perm[k]
			opp_perm[k] = opp_perm[swap_idx]
			opp_perm[swap_idx] = tmp

		for i: int in range(build_count):
			var prof_a: DwarfProfile = builds[i]
			var prof_b: DwarfProfile = builds[opp_perm[i]]
			var pair_idx: int = (d + i) % bot_pairs_count
			var bot_a: BotStrategy = bots[int(pair_idx / bot_count)]
			var bot_b: BotStrategy = bots[pair_idx % bot_count]

			var rng_a: RandomNumberGenerator = _spawn_child_rng(master_rng)
			var rng_b: RandomNumberGenerator = _spawn_child_rng(master_rng)

			var fa: CombatantState = CombatResolver.create_fighter_from_profile(&"fighter_a", prof_a, cfg)
			var fb: CombatantState = CombatResolver.create_fighter_from_profile(&"fighter_b", prof_b, cfg)
			var duel_id: String = "exp_%d" % duel_idx
			var state: DuelState = CombatResolver.create_initial_state(duel_id, fa, fb, cfg)

			var reached_rage: bool = false
			var rounds_played: int = 0
			var duel_error: bool = false

			var strikes_a: int = 0
			var guards_a: int = 0
			var taunts_a: int = 0
			var abilities_a: int = 0
			var ability_r1_a: bool = false
			var low_sp_a: int = 0

			var strikes_b: int = 0
			var guards_b: int = 0
			var taunts_b: int = 0
			var abilities_b: int = 0
			var ability_r1_b: bool = false
			var low_sp_b: int = 0

			while not state.finished and rounds_played < safety_cap:
				var cur_round: int = state.round_index
				if cfg.rage_start_round > 0 and cur_round >= cfg.rage_start_round:
					reached_rage = true
				if state.fighter_a.stamina < strike_cost:
					low_sp_a += 1
				if state.fighter_b.stamina < strike_cost:
					low_sp_b += 1

				var act_a: StringName = bot_a.choose_action(state, fa.actor_id, cfg, rng_a)
				var act_b: StringName = bot_b.choose_action(state, fb.actor_id, cfg, rng_b)
				var cmd_a: ActionCommand = ActionCommand.new(duel_id, cur_round, fa.actor_id, act_a)
				var cmd_b: ActionCommand = ActionCommand.new(duel_id, cur_round, fb.actor_id, act_b)
				var res: RoundResult = CombatResolver.resolve_round(state, cmd_a, cmd_b, cfg)

				if not res.ok or res.next_state == null:
					report.errors += 1
					duel_error = true
					break

				rounds_played += 1
				match act_a:
					CombatActions.STRIKE:
						strikes_a += 1
					CombatActions.GUARD:
						guards_a += 1
					CombatActions.TAUNT:
						taunts_a += 1
					_:
						if CombatActions.is_ability_action(act_a):
							abilities_a += 1
							if cur_round == 1:
								ability_r1_a = true
				match act_b:
					CombatActions.STRIKE:
						strikes_b += 1
					CombatActions.GUARD:
						guards_b += 1
					CombatActions.TAUNT:
						taunts_b += 1
					_:
						if CombatActions.is_ability_action(act_b):
							abilities_b += 1
							if cur_round == 1:
								ability_r1_b = true

				state = res.next_state

			if duel_error or not state.finished:
				report.errors += 1
				report.round_lengths[duel_idx] = rounds_played
				duel_idx += 1
				continue

			report.total_duels += 1
			report.total_rounds += rounds_played
			report.round_lengths[duel_idx] = rounds_played
			duel_idx += 1
			if reached_rage:
				report.rage_duels += 1

			var a_won: bool = state.outcome == DuelState.Outcome.WINNER_A
			var b_won: bool = state.outcome == DuelState.Outcome.WINNER_B
			var is_draw: bool = state.outcome == DuelState.Outcome.DRAW
			if a_won:
				report.wins_a += 1
			elif b_won:
				report.wins_b += 1
			else:
				report.draws += 1

			match state.end_reason:
				DuelState.EndReason.KO:
					report.end_ko += 1
				DuelState.EndReason.DOUBLE_KO:
					report.end_double_ko += 1
				DuelState.EndReason.ROUND_LIMIT_HP_RATIO:
					report.end_limit_hp += 1
				DuelState.EndReason.ROUND_LIMIT_DRAW:
					report.end_limit_draw += 1

			_record_variation_side(
				prof_a, bot_a.get_strategy_id(),
				a_won, b_won, is_draw,
				rounds_played, strikes_a, guards_a, taunts_a, abilities_a, ability_r1_a, low_sp_a,
				head_map, torso_map, legs_map, ability_map, passive_map, bot_map, build_map
			)
			_record_variation_side(
				prof_b, bot_b.get_strategy_id(),
				b_won, a_won, is_draw,
				rounds_played, strikes_b, guards_b, taunts_b, abilities_b, ability_r1_b, low_sp_b,
				head_map, torso_map, legs_map, ability_map, passive_map, bot_map, build_map
			)

	report.by_build.sort_custom(func(x: BucketStats, y: BucketStats) -> bool:
		return x.win_rate() > y.win_rate()
	)
	return report


static func _record_variation_side(
	prof: DwarfProfile,
	bot_id: StringName,
	won: bool,
	lost: bool,
	drew: bool,
	rounds: int,
	strikes: int,
	guards: int,
	taunts: int,
	abilities: int,
	ability_r1: bool,
	low_sp: int,
	head_map: Dictionary[StringName, BucketStats],
	torso_map: Dictionary[StringName, BucketStats],
	legs_map: Dictionary[StringName, BucketStats],
	ability_map: Dictionary[StringName, BucketStats],
	passive_map: Dictionary[StringName, BucketStats],
	bot_map: Dictionary[StringName, BucketStats],
	build_map: Dictionary[StringName, BucketStats]
) -> void:
	if prof.head != null and head_map.has(prof.head.part_id):
		head_map[prof.head.part_id].record_fighter_duel(won, lost, drew, rounds, strikes, guards, taunts, abilities, ability_r1, low_sp)
	if prof.torso != null and torso_map.has(prof.torso.part_id):
		torso_map[prof.torso.part_id].record_fighter_duel(won, lost, drew, rounds, strikes, guards, taunts, abilities, ability_r1, low_sp)
	if prof.legs != null and legs_map.has(prof.legs.part_id):
		legs_map[prof.legs.part_id].record_fighter_duel(won, lost, drew, rounds, strikes, guards, taunts, abilities, ability_r1, low_sp)
	if prof.ability_id != &"" and ability_map.has(prof.ability_id):
		ability_map[prof.ability_id].record_fighter_duel(won, lost, drew, rounds, strikes, guards, taunts, abilities, ability_r1, low_sp)
	for p_id: StringName in prof.passive_ids:
		if passive_map.has(p_id):
			passive_map[p_id].record_fighter_duel(won, lost, drew, rounds, strikes, guards, taunts, abilities, ability_r1, low_sp)
	if bot_map.has(bot_id):
		bot_map[bot_id].record_fighter_duel(won, lost, drew, rounds, strikes, guards, taunts, abilities, ability_r1, low_sp)
	var bkey: StringName = StringName(prof.dwarf_id)
	if build_map.has(bkey):
		build_map[bkey].record_fighter_duel(won, lost, drew, rounds, strikes, guards, taunts, abilities, ability_r1, low_sp)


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
