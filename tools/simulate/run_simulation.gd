extends SceneTree
## Headless-симулятор баланса Core Lab (GDD §10.2, DEC-005).
## Запуск из корня проекта:
##   godot --headless --path . --script res://tools/simulate/run_simulation.gd
## Опциональные аргументы после `--`:
##   --matches=300
##   --seed=20261222
##   --config=res://content/balance/core_lab_balance.tres
##   --strategies=random,always_strike,always_guard,always_taunt,counter_last,counter_frequent,stamina_aware
##   --out-dir=reports
##   --no-files

const DEFAULT_CONFIG_PATH: String = "res://content/balance/core_lab_balance.tres"
const DEFAULT_MATCHES_PER_PAIR: int = 300
const DEFAULT_SEED: int = 20261222
const DEFAULT_OUT_DIR: String = "reports"


func _initialize() -> void:
	var matches_per_pair: int = DEFAULT_MATCHES_PER_PAIR
	var master_seed: int = DEFAULT_SEED
	var config_path: String = ""
	var strategies_arg: String = ""
	var out_dir: String = DEFAULT_OUT_DIR
	var write_files: bool = true

	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--matches="):
			matches_per_pair = maxi(1, int(arg.trim_prefix("--matches=")))
		elif arg.begins_with("--seed="):
			master_seed = int(arg.trim_prefix("--seed="))
		elif arg.begins_with("--config="):
			config_path = arg.trim_prefix("--config=")
		elif arg.begins_with("--strategies="):
			strategies_arg = arg.trim_prefix("--strategies=")
		elif arg.begins_with("--out-dir="):
			out_dir = arg.trim_prefix("--out-dir=")
		elif arg == "--no-files":
			write_files = false

	var config: BalanceConfig = _load_config(config_path)
	if config == null:
		printerr("ERROR: failed to load BalanceConfig from %s" % config_path)
		quit(1)
		return

	var strategies: Array[BotStrategy] = _resolve_strategies(strategies_arg)
	if strategies.is_empty():
		printerr("ERROR: no valid strategies selected")
		quit(1)
		return

	var t0_ms: int = Time.get_ticks_msec()
	var matchups: Array[BattleSimulator.MatchupMetrics] = BattleSimulator.run_tournament(
		strategies,
		config,
		matches_per_pair,
		master_seed
	)
	var elapsed_ms: int = Time.get_ticks_msec() - t0_ms

	var total_errors: int = 0
	var total_duels: int = 0
	for m: BattleSimulator.MatchupMetrics in matchups:
		total_errors += m.errors
		total_duels += m.matches

	var summaries: Array[BattleSimulator.StrategySummary] = BattleSimulator.summarize_strategies(strategies, matchups)
	_print_report(config, config_path, master_seed, matches_per_pair, total_duels, elapsed_ms, strategies, matchups, summaries)

	if write_files:
		_write_reports(out_dir, config, master_seed, matches_per_pair, matchups, summaries)

	if total_errors > 0:
		printerr("ERROR: simulation encountered %d resolver/duel errors" % total_errors)
		quit(1)
		return

	quit(0)


func _load_config(explicit_path: String) -> BalanceConfig:
	var target_path: String = explicit_path
	if target_path.is_empty() and ResourceLoader.exists(DEFAULT_CONFIG_PATH):
		target_path = DEFAULT_CONFIG_PATH
	if target_path.is_empty():
		return BalanceConfig.new()
	var loaded: Resource = ResourceLoader.load(target_path)
	if loaded is BalanceConfig:
		return loaded as BalanceConfig
	return null


func _resolve_strategies(arg: String) -> Array[BotStrategy]:
	if arg.is_empty():
		return BattleSimulator.build_default_strategies()
	var selected: Array[BotStrategy] = []
	for token: String in arg.split(",", false):
		var sid: StringName = StringName(token.strip_edges())
		var bot: BotStrategy = BattleSimulator.create_strategy_by_id(sid)
		if bot == null:
			printerr("WARNING: unknown strategy '%s', skipping" % token)
		else:
			selected.append(bot)
	return selected


func _print_report(
	config: BalanceConfig,
	config_path: String,
	master_seed: int,
	matches_per_pair: int,
	total_duels: int,
	elapsed_ms: int,
	strategies: Array[BotStrategy],
	matchups: Array[BattleSimulator.MatchupMetrics],
	summaries: Array[BattleSimulator.StrategySummary]
) -> void:
	var cfg_label: String = config_path if not config_path.is_empty() else (
		DEFAULT_CONFIG_PATH if ResourceLoader.exists(DEFAULT_CONFIG_PATH) else "BalanceConfig defaults (DEC-005)"
	)
	print("=== Dwarfcraft Core Lab Simulator ===")
	print("Ruleset: %s | Config: %s" % [config.ruleset_version, cfg_label])
	print("Stats: HP=%d STR=%d CHA=%d SP=%d/%d | Strike=%dSP Regen=+%d Guard=+%dSP/%dDMG | Rage=R%d/+%d | MaxR=%d" % [
		config.fixed_max_hp,
		config.fixed_strength,
		config.fixed_charisma,
		config.starting_stamina,
		config.fixed_max_stamina,
		config.strike_cost,
		config.base_stamina_regen,
		config.guard_block_stamina_bonus,
		config.guard_counter_damage,
		config.rage_start_round,
		config.rage_damage_per_round,
		config.max_rounds,
	])
	print("Seed: %d | Matches/pair: %d | Total duels: %d | Elapsed: %d ms" % [
		master_seed,
		matches_per_pair,
		total_duels,
		elapsed_ms,
	])
	print("")

	# 1. Сводка по стратегиям.
	print("--- Strategy Summary (all matchups, both sides) ---")
	print("%-18s %7s %7s %7s %6s %7s %7s %7s %7s" % [
		"Strategy", "Win%", "Loss%", "Draw%", "AvgR", "Strk%", "Grd%", "Tnt%", "LowSP%"
	])
	for s: BattleSimulator.StrategySummary in summaries:
		print("%-18s %6.1f%% %6.1f%% %6.1f%% %6.2f %6.1f%% %6.1f%% %6.1f%% %6.1f%%" % [
			String(s.strategy_id),
			s.win_rate(),
			s.loss_rate(),
			s.draw_rate(),
			s.avg_rounds(),
			s.strike_pct(),
			s.guard_pct(),
			s.taunt_pct(),
			s.low_sp_pct(),
		])
	print("")

	# 2. Матрица Win% бойца A (строка) против бойца B (столбец).
	print("--- Win% Matrix (Row = Fighter A vs Col = Fighter B) ---")
	var header: String = "%-17s" % "A \\ B"
	for bot: BotStrategy in strategies:
		var short_name: String = _short_label(bot.get_strategy_id())
		header += " %8s" % short_name
	print(header)

	var by_pair: Dictionary[String, BattleSimulator.MatchupMetrics] = {}
	for m: BattleSimulator.MatchupMetrics in matchups:
		by_pair[_pair_key(m.strategy_a_id, m.strategy_b_id)] = m

	for bot_a: BotStrategy in strategies:
		var row: String = "%-17s" % String(bot_a.get_strategy_id())
		for bot_b: BotStrategy in strategies:
			var key: String = _pair_key(bot_a.get_strategy_id(), bot_b.get_strategy_id())
			var m: BattleSimulator.MatchupMetrics = by_pair.get(key)
			if m != null:
				row += " %7.1f%%" % m.win_rate_a()
			else:
				row += " %8s" % "-"
		print(row)
	print("")

	# 3. Ключевые диагностические матчапы и проверка симметрии.
	print("--- Key Matchup Diagnostics ---")
	print("%-34s %6s %6s %6s %5s %4s %4s %6s %6s %6s" % [
		"Matchup (A vs B)", "WinA%", "WinB%", "Draw%", "AvgR", "Med", "P90", "Rage%", "Lim%", "Cntr/d"
	])
	var focus_pairs: Array[Array] = [
		[&"random", &"random"],
		[&"stamina_aware", &"random"],
		[&"random", &"stamina_aware"],
		[&"stamina_aware", &"stamina_aware"],
		[&"counter_last", &"random"],
		[&"counter_frequent", &"random"],
		[&"stamina_aware", &"counter_frequent"],
		[&"always_strike", &"random"],
		[&"always_guard", &"random"],
		[&"always_taunt", &"random"],
		[&"always_strike", &"always_guard"],
		[&"always_guard", &"always_taunt"],
		[&"always_taunt", &"always_strike"],
	]
	for pair_arr: Array in focus_pairs:
		var id_a: StringName = pair_arr[0]
		var id_b: StringName = pair_arr[1]
		var key: String = _pair_key(id_a, id_b)
		if not by_pair.has(key):
			continue
		var m: BattleSimulator.MatchupMetrics = by_pair[key]
		var counter_per_duel: float = float(m.counter_hits) / float(maxi(1, m.matches))
		print("%-34s %5.1f%% %5.1f%% %5.1f%% %5.2f %4d %4d %5.1f%% %5.1f%% %6.2f" % [
			"%s vs %s" % [String(id_a), String(id_b)],
			m.win_rate_a(),
			m.win_rate_b(),
			m.draw_rate(),
			m.avg_rounds(),
			m.percentile_rounds(0.5),
			m.percentile_rounds(0.9),
			m.rage_rate(),
			m.limit_rate(),
			counter_per_duel,
		])
	print("")

	# 4. Проверка симметрии A vs B против B vs A.
	var max_asym: float = 0.0
	var max_asym_label: String = "n/a"
	for i: int in range(strategies.size()):
		for j: int in range(i, strategies.size()):
			var id_a: StringName = strategies[i].get_strategy_id()
			var id_b: StringName = strategies[j].get_strategy_id()
			var m_ab: BattleSimulator.MatchupMetrics = by_pair.get(_pair_key(id_a, id_b))
			var m_ba: BattleSimulator.MatchupMetrics = by_pair.get(_pair_key(id_b, id_a))
			if m_ab != null and m_ba != null:
				var diff: float = absf(m_ab.win_rate_a() - m_ba.win_rate_b())
				if diff > max_asym:
					max_asym = diff
					max_asym_label = "%s vs %s" % [String(id_a), String(id_b)]
	print("Symmetry check (max |WR_A(A,B) - WR_B(B,A)|): %.2f pp (%s)" % [max_asym, max_asym_label])


func _write_reports(
	out_dir: String,
	config: BalanceConfig,
	master_seed: int,
	matches_per_pair: int,
	matchups: Array[BattleSimulator.MatchupMetrics],
	summaries: Array[BattleSimulator.StrategySummary]
) -> void:
	var abs_dir: String = ProjectSettings.globalize_path("res://").path_join(out_dir)
	var mk_err: Error = DirAccess.make_dir_recursive_absolute(abs_dir)
	if mk_err != OK:
		printerr("WARNING: could not create report dir %s (err %d)" % [abs_dir, mk_err])
		return

	# Предотвращаем импорт сгенерированных CSV-отчётов движком Godot как файлов локализации.
	var gdignore_path: String = abs_dir.path_join(".gdignore")
	if not FileAccess.file_exists(gdignore_path):
		var ignore_file: FileAccess = FileAccess.open(gdignore_path, FileAccess.WRITE)
		if ignore_file != null:
			ignore_file.close()

	var csv_path: String = abs_dir.path_join("simulation_summary.csv")
	var csv_file: FileAccess = FileAccess.open(csv_path, FileAccess.WRITE)
	if csv_file != null:
		csv_file.store_line("strategy_a,strategy_b,matches,wins_a,wins_b,draws,win_rate_a_pct,win_rate_b_pct,draw_rate_pct,avg_rounds,median_rounds,p90_rounds,rage_rate_pct,limit_rate_pct,counter_hits,strike_a_pct,guard_a_pct,taunt_a_pct,low_sp_a_pct,low_sp_b_pct")
		for m: BattleSimulator.MatchupMetrics in matchups:
			csv_file.store_line("%s,%s,%d,%d,%d,%d,%.2f,%.2f,%.2f,%.2f,%d,%d,%.2f,%.2f,%d,%.2f,%.2f,%.2f,%.2f,%.2f" % [
				String(m.strategy_a_id),
				String(m.strategy_b_id),
				m.matches,
				m.wins_a,
				m.wins_b,
				m.draws,
				m.win_rate_a(),
				m.win_rate_b(),
				m.draw_rate(),
				m.avg_rounds(),
				m.percentile_rounds(0.5),
				m.percentile_rounds(0.9),
				m.rage_rate(),
				m.limit_rate(),
				m.counter_hits,
				m.action_pct_a(CombatActions.STRIKE),
				m.action_pct_a(CombatActions.GUARD),
				m.action_pct_a(CombatActions.TAUNT),
				m.low_sp_rate_a(),
				m.low_sp_rate_b(),
			])
		csv_file.close()

	var json_matchups: Array[Dictionary] = []
	for m: BattleSimulator.MatchupMetrics in matchups:
		json_matchups.append(m.to_dict())

	var json_summaries: Array[Dictionary] = []
	for s: BattleSimulator.StrategySummary in summaries:
		json_summaries.append({
			"strategy": String(s.strategy_id),
			"matches": s.matches,
			"wins": s.wins,
			"losses": s.losses,
			"draws": s.draws,
			"win_rate_pct": snappedf(s.win_rate(), 0.01),
			"avg_rounds": snappedf(s.avg_rounds(), 0.01),
			"strike_pct": snappedf(s.strike_pct(), 0.01),
			"guard_pct": snappedf(s.guard_pct(), 0.01),
			"taunt_pct": snappedf(s.taunt_pct(), 0.01),
			"low_sp_pct": snappedf(s.low_sp_pct(), 0.01),
		})

	var payload: Dictionary = {
		"ruleset_version": config.ruleset_version,
		"seed": master_seed,
		"matches_per_pair": matches_per_pair,
		"config": {
			"fixed_max_hp": config.fixed_max_hp,
			"fixed_strength": config.fixed_strength,
			"fixed_charisma": config.fixed_charisma,
			"fixed_max_stamina": config.fixed_max_stamina,
			"starting_stamina": config.starting_stamina,
			"strike_cost": config.strike_cost,
			"taunt_cost": config.taunt_cost,
			"base_stamina_regen": config.base_stamina_regen,
			"guard_block_stamina_bonus": config.guard_block_stamina_bonus,
			"guard_counter_damage": config.guard_counter_damage,
			"rage_start_round": config.rage_start_round,
			"rage_damage_per_round": config.rage_damage_per_round,
			"max_rounds": config.max_rounds,
		},
		"strategies": json_summaries,
		"matchups": json_matchups,
	}

	var json_path: String = abs_dir.path_join("simulation_summary.json")
	var json_file: FileAccess = FileAccess.open(json_path, FileAccess.WRITE)
	if json_file != null:
		json_file.store_string(JSON.stringify(payload, "\t"))
		json_file.close()
	print("Reports written: %s/simulation_summary.{csv,json}" % out_dir)


func _pair_key(id_a: StringName, id_b: StringName) -> String:
	return "%s|%s" % [String(id_a), String(id_b)]


func _short_label(strategy_id: StringName) -> String:
	match strategy_id:
		&"random":
			return "random"
		&"always_strike":
			return "a_strike"
		&"always_guard":
			return "a_guard"
		&"always_taunt":
			return "a_taunt"
		&"counter_last":
			return "cnt_last"
		&"counter_frequent":
			return "cnt_freq"
		&"stamina_aware":
			return "stam_awr"
		_:
			return String(strategy_id).left(8)
