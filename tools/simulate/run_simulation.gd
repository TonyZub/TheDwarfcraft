extends SceneTree
## Headless-симулятор баланса Dwarfcraft (Core Lab v0.2, Stage 2 Variation v0.3, Stage 5B 5x5x5 Expansion).
## Запуск из корня проекта:
##   godot --headless --path . --script res://tools/simulate/run_simulation.gd
## Опциональные аргументы после `--`:
##   --mode=variation|expansion|core_lab|all   (по умолчанию: variation; при каталоге >30 сборок авто-переходит на expansion)
##   --repeats=2                               (для variation 3x3x3: повторов на ячейку 27x27x3x3; 2 => 13 122 боёв)
##   --duels-per-build=100                     (для expansion 5x5x5: дуэлей на сборку на сторону; 100 => 12 500 боёв)
##   --matches=300                             (для core_lab: матчей на пару стратегий)
##   --seed=20261222
##   --config=res://content/balance/variation_balance.tres
##   --catalog=res://content/parts/dwarf_part_catalog.tres
##   --strategies=random,always_strike,...
##   --out-dir=reports
##   --no-files

const CORE_LAB_CONFIG_PATH: String = "res://content/balance/core_lab_balance.tres"
const VARIATION_CONFIG_PATH: String = "res://content/balance/variation_balance.tres"
const PART_CATALOG_PATH: String = "res://content/parts/dwarf_part_catalog.tres"
const BOT_PROFILE_PATHS: Array[String] = [
	"res://content/bots/bot_aggressor.tres",
	"res://content/bots/bot_defender.tres",
	"res://content/bots/bot_provoker.tres",
]

const DEFAULT_MODE: String = "variation"
const DEFAULT_MATCHES_PER_PAIR: int = 300
const DEFAULT_VARIATION_REPEATS: int = 2
const DEFAULT_EXPANSION_DUELS_PER_BUILD: int = 100
const DEFAULT_SEED: int = 20261222
const DEFAULT_OUT_DIR: String = "reports"


func _initialize() -> void:
	var mode: String = DEFAULT_MODE
	var matches_per_pair: int = DEFAULT_MATCHES_PER_PAIR
	var variation_repeats: int = DEFAULT_VARIATION_REPEATS
	var expansion_duels_per_build: int = DEFAULT_EXPANSION_DUELS_PER_BUILD
	var master_seed: int = DEFAULT_SEED
	var config_path: String = ""
	var catalog_path: String = ""
	var strategies_arg: String = ""
	var out_dir: String = DEFAULT_OUT_DIR
	var write_files: bool = true

	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--mode="):
			mode = arg.trim_prefix("--mode=").strip_edges().to_lower()
		elif arg.begins_with("--matches="):
			matches_per_pair = maxi(1, int(arg.trim_prefix("--matches=")))
		elif arg.begins_with("--repeats="):
			variation_repeats = maxi(1, int(arg.trim_prefix("--repeats=")))
		elif arg.begins_with("--duels-per-build="):
			expansion_duels_per_build = maxi(1, int(arg.trim_prefix("--duels-per-build=")))
		elif arg.begins_with("--seed="):
			master_seed = int(arg.trim_prefix("--seed="))
		elif arg.begins_with("--config="):
			config_path = arg.trim_prefix("--config=")
		elif arg.begins_with("--catalog="):
			catalog_path = arg.trim_prefix("--catalog=")
		elif arg.begins_with("--strategies="):
			strategies_arg = arg.trim_prefix("--strategies=")
		elif arg.begins_with("--out-dir="):
			out_dir = arg.trim_prefix("--out-dir=")
		elif arg == "--no-files":
			write_files = false

	var exit_code: int = 0
	if mode == "core_lab" or mode == "all":
		if not _run_core_lab(config_path, strategies_arg, matches_per_pair, master_seed, out_dir, write_files):
			exit_code = 1
	if mode == "variation" or mode == "all":
		if not _run_variation(config_path, catalog_path, variation_repeats, expansion_duels_per_build, master_seed, out_dir, write_files):
			exit_code = 1
	if mode == "expansion" or mode == "all":
		if not _run_expansion(config_path, catalog_path, expansion_duels_per_build, master_seed, out_dir, write_files):
			exit_code = 1
	if mode != "core_lab" and mode != "variation" and mode != "expansion" and mode != "all":
		printerr("ERROR: unknown --mode=%s (expected variation, expansion, core_lab, or all)" % mode)
		exit_code = 1

	quit(exit_code)


func _run_variation(
	explicit_config_path: String,
	explicit_catalog_path: String,
	repeats_per_cell: int,
	expansion_duels_per_build: int,
	master_seed: int,
	out_dir: String,
	write_files: bool
) -> bool:
	var config: BalanceConfig = _load_config(explicit_config_path, true)
	if config == null:
		printerr("ERROR: failed to load variation BalanceConfig from %s" % explicit_config_path)
		return false

	var catalog: DwarfPartCatalog = _load_catalog(explicit_catalog_path, config, false)
	if catalog == null or not catalog.is_complete():
		printerr("ERROR: failed to load or validate DwarfPartCatalog")
		return false

	var total_builds: int = catalog.heads.size() * catalog.torsos.size() * catalog.legs.size()
	if total_builds > 30:
		# Каталог уже расширен (например, 5x5x5 = 125 сборок): полная решётка N^2x9 слишком тяжела,
		# используем стратифицированный симметричный прогон.
		var exp_bots: Array[BotStrategy] = _load_expansion_bots()
		var t0_exp: int = Time.get_ticks_msec()
		var exp_report: BattleSimulator.VariationReport = BattleSimulator.run_expansion_simulation(
			catalog,
			exp_bots,
			config,
			expansion_duels_per_build,
			master_seed
		)
		var elapsed_exp: int = Time.get_ticks_msec() - t0_exp
		_print_variation_report(
			config, explicit_config_path, explicit_catalog_path,
			master_seed, expansion_duels_per_build, elapsed_exp, exp_report, true
		)
		if write_files:
			_write_variation_reports(out_dir, config, master_seed, expansion_duels_per_build, exp_report, "variation_summary", true)
		if exp_report.errors > 0:
			printerr("ERROR: variation simulation encountered %d errors" % exp_report.errors)
			return false
		return true

	var bots: Array[BotStrategy] = _load_stage2_bots()
	var t0_ms: int = Time.get_ticks_msec()
	var report: BattleSimulator.VariationReport = BattleSimulator.run_variation_simulation(
		catalog,
		bots,
		config,
		repeats_per_cell,
		master_seed
	)
	var elapsed_ms: int = Time.get_ticks_msec() - t0_ms

	_print_variation_report(config, explicit_config_path, explicit_catalog_path, master_seed, repeats_per_cell, elapsed_ms, report, false)
	if write_files:
		_write_variation_reports(out_dir, config, master_seed, repeats_per_cell, report, "variation_summary", false)

	if report.errors > 0:
		printerr("ERROR: variation simulation encountered %d errors" % report.errors)
		return false
	return true


func _run_expansion(
	explicit_config_path: String,
	explicit_catalog_path: String,
	duels_per_build: int,
	master_seed: int,
	out_dir: String,
	write_files: bool
) -> bool:
	var config: BalanceConfig = _load_config(explicit_config_path, true)
	if config == null:
		printerr("ERROR: failed to load expansion BalanceConfig from %s" % explicit_config_path)
		return false

	var catalog: DwarfPartCatalog = _load_catalog(explicit_catalog_path, config, true)
	if catalog == null or not catalog.is_complete():
		printerr("ERROR: failed to load or validate 5x5x5 DwarfPartCatalog")
		return false

	var bots: Array[BotStrategy] = _load_expansion_bots()
	var t0_ms: int = Time.get_ticks_msec()
	var report: BattleSimulator.VariationReport = BattleSimulator.run_expansion_simulation(
		catalog,
		bots,
		config,
		duels_per_build,
		master_seed
	)
	var elapsed_ms: int = Time.get_ticks_msec() - t0_ms

	_print_variation_report(
		config, explicit_config_path, explicit_catalog_path,
		master_seed, duels_per_build, elapsed_ms, report, true
	)
	if write_files:
		_write_variation_reports(out_dir, config, master_seed, duels_per_build, report, "expansion_summary", true)

	if report.errors > 0:
		printerr("ERROR: expansion simulation encountered %d errors" % report.errors)
		return false
	return true


func _run_core_lab(
	explicit_config_path: String,
	strategies_arg: String,
	matches_per_pair: int,
	master_seed: int,
	out_dir: String,
	write_files: bool
) -> bool:
	var config: BalanceConfig = _load_config(explicit_config_path, false)
	if config == null:
		printerr("ERROR: failed to load BalanceConfig from %s" % explicit_config_path)
		return false

	var strategies: Array[BotStrategy] = _resolve_strategies(strategies_arg)
	if strategies.is_empty():
		printerr("ERROR: no valid strategies selected")
		return false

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
	_print_core_lab_report(config, explicit_config_path, master_seed, matches_per_pair, total_duels, elapsed_ms, strategies, matchups, summaries)

	if write_files:
		_write_core_lab_reports(out_dir, config, master_seed, matches_per_pair, matchups, summaries)

	if total_errors > 0:
		printerr("ERROR: simulation encountered %d resolver/duel errors" % total_errors)
		return false
	return true


func _load_config(explicit_path: String, is_variation: bool) -> BalanceConfig:
	var target_path: String = explicit_path
	if target_path.is_empty():
		if is_variation and ResourceLoader.exists(VARIATION_CONFIG_PATH):
			target_path = VARIATION_CONFIG_PATH
		elif ResourceLoader.exists(CORE_LAB_CONFIG_PATH):
			target_path = CORE_LAB_CONFIG_PATH
	if target_path.is_empty():
		var cfg: BalanceConfig = BalanceConfig.new()
		if is_variation:
			cfg.ruleset_version = "0.3-variation"
		return cfg
	var loaded: Resource = ResourceLoader.load(target_path)
	if loaded is BalanceConfig:
		var loaded_cfg: BalanceConfig = loaded as BalanceConfig
		if is_variation and explicit_path.is_empty() and target_path == CORE_LAB_CONFIG_PATH:
			var copy_cfg: BalanceConfig = loaded_cfg.duplicate() as BalanceConfig
			copy_cfg.ruleset_version = "0.3-variation"
			return copy_cfg
		return loaded_cfg
	return null


func _load_catalog(explicit_path: String, config: BalanceConfig, prefer_5x5x5: bool) -> DwarfPartCatalog:
	var target_path: String = explicit_path
	if target_path.is_empty() and ResourceLoader.exists(PART_CATALOG_PATH):
		target_path = PART_CATALOG_PATH
	if not target_path.is_empty():
		var loaded: Resource = ResourceLoader.load(target_path)
		if loaded is DwarfPartCatalog:
			var cat: DwarfPartCatalog = loaded as DwarfPartCatalog
			if not prefer_5x5x5 or not explicit_path.is_empty():
				return cat
			if cat.heads.size() >= 5 and cat.torsos.size() >= 5 and cat.legs.size() >= 5:
				return cat
			return DwarfPartCatalog.create_default_5x5x5_catalog(config)
		return null
	if prefer_5x5x5:
		return DwarfPartCatalog.create_default_5x5x5_catalog(config)
	return DwarfPartCatalog.create_default_stage2_catalog(config)


func _load_stage2_bots() -> Array[BotStrategy]:
	var bots: Array[BotStrategy] = []
	for path: String in BOT_PROFILE_PATHS:
		if ResourceLoader.exists(path):
			var loaded: Resource = ResourceLoader.load(path)
			if loaded is BotProfile:
				bots.append(ProfileBotStrategy.new(loaded as BotProfile))
	if bots.size() == BOT_PROFILE_PATHS.size():
		return bots
	return BattleSimulator.build_stage2_bots()


func _load_expansion_bots() -> Array[BotStrategy]:
	# Используем .tres ботов, только если в них уже прописаны веса Stage 5B (headbutt/roast);
	# иначе используем кодовые профили Stage 5B из BotProfile.make_*().
	var all_migrated: bool = true
	for path: String in BOT_PROFILE_PATHS:
		if not ResourceLoader.exists(path):
			all_migrated = false
			break
		var raw_text: String = FileAccess.get_file_as_string(path)
		if not raw_text.contains("headbutt_high_weight"):
			all_migrated = false
			break
	if all_migrated:
		return _load_stage2_bots()
	return BattleSimulator.build_stage2_bots()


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


func _print_variation_report(
	config: BalanceConfig,
	config_path: String,
	catalog_path: String,
	master_seed: int,
	sample_param: int,
	elapsed_ms: int,
	report: BattleSimulator.VariationReport,
	is_expansion: bool
) -> void:
	var cfg_label: String = config_path if not config_path.is_empty() else (
		VARIATION_CONFIG_PATH if ResourceLoader.exists(VARIATION_CONFIG_PATH) else "BalanceConfig defaults (0.3-variation)"
	)
	var cat_label: String = catalog_path
	if cat_label.is_empty():
		if is_expansion:
			cat_label = "DwarfPartCatalog 5x5x5 (%dx%dx%d)" % [report.by_head.size(), report.by_torso.size(), report.by_legs.size()]
		else:
			cat_label = PART_CATALOG_PATH if ResourceLoader.exists(PART_CATALOG_PATH) else "DwarfPartCatalog defaults (3x3x3)"
	var title_prefix: String = "Stage 5B 5x5x5 Expansion" if is_expansion else "Stage 2 Variation"
	var sample_label: String = "Duels/build/side" if is_expansion else "Repeats/cell"
	print("=== Dwarfcraft %s Simulator (%d builds x %d bots) ===" % [title_prefix, report.by_build.size(), report.by_bot.size()])
	print("Ruleset: %s | Config: %s | Catalog: %s" % [config.ruleset_version, cfg_label, cat_label])
	print("Seed: %d | %s: %d | Total duels: %d | Elapsed: %d ms" % [
		master_seed,
		sample_label,
		sample_param,
		report.total_duels,
		elapsed_ms,
	])
	print("Global: SideA=%.2f%% SideB=%.2f%% Draw=%.2f%% | AvgR=%.2f Med=%d P90=%d | Rage=%.1f%% Lim=%.1f%%" % [
		report.side_a_win_rate(),
		report.side_b_win_rate(),
		report.draw_rate(),
		report.avg_rounds(),
		report.percentile_rounds(0.5),
		report.percentile_rounds(0.9),
		report.rage_rate(),
		report.limit_rate(),
	])
	print("")

	_print_bucket_table("Heads (%d parts)" % report.by_head.size(), report.by_head)
	_print_bucket_table("Torsos (%d parts)" % report.by_torso.size(), report.by_torso)
	_print_bucket_table("Legs (%d parts)" % report.by_legs.size(), report.by_legs)
	_print_bucket_table("Active Abilities (%d)" % report.by_ability.size(), report.by_ability)
	_print_bucket_table("Passives (%d)" % report.by_passive.size(), report.by_passive)
	_print_bucket_table("Bot Profiles (%d)" % report.by_bot.size(), report.by_bot)

	print("--- Top 5 & Bottom 5 Builds (out of %d) ---" % report.by_build.size())
	print("%-28s %7s %7s %6s %7s %7s %7s" % [
		"Build (head+torso+legs)", "Win%", "Draw%", "AvgR", "Abil%", "Ab/D", "LowSP%"
	])
	var top_n: int = mini(5, report.by_build.size())
	for i: int in range(top_n):
		var b: BattleSimulator.BucketStats = report.by_build[i]
		print("%-28s %6.2f%% %6.2f%% %6.2f %6.1f%% %7.2f %6.1f%%" % [
			b.label, b.win_rate(), b.draw_rate(), b.avg_rounds(),
			b.ability_duel_pct(), b.ability_uses_per_duel(), b.low_sp_pct(),
		])
	if report.by_build.size() > 5:
		print("...")
		var start_bot: int = maxi(top_n, report.by_build.size() - 5)
		for i: int in range(start_bot, report.by_build.size()):
			var b: BattleSimulator.BucketStats = report.by_build[i]
			print("%-28s %6.2f%% %6.2f%% %6.2f %6.1f%% %7.2f %6.1f%%" % [
				b.label, b.win_rate(), b.draw_rate(), b.avg_rounds(),
				b.ability_duel_pct(), b.ability_uses_per_duel(), b.low_sp_pct(),
			])
	print("")


func _print_bucket_table(title: String, buckets: Array[BattleSimulator.BucketStats]) -> void:
	print("--- %s ---" % title)
	print("%-20s %7s %7s %6s %7s %7s %7s %7s %6s %6s" % [
		"ID", "Win%", "Draw%", "AvgR", "Strk%", "Grd%", "Tnt%", "AbilD%", "AbR1%", "LowSP%"
	])
	for b: BattleSimulator.BucketStats in buckets:
		print("%-20s %6.2f%% %6.2f%% %6.2f %6.1f%% %6.1f%% %6.1f%% %6.1f%% %5.1f%% %5.1f%%" % [
			String(b.key),
			b.win_rate(),
			b.draw_rate(),
			b.avg_rounds(),
			b.strike_pct(),
			b.guard_pct(),
			b.taunt_pct(),
			b.ability_duel_pct(),
			b.ability_round1_pct(),
			b.low_sp_pct(),
		])
	print("")


func _write_variation_reports(
	out_dir: String,
	config: BalanceConfig,
	master_seed: int,
	sample_param: int,
	report: BattleSimulator.VariationReport,
	file_stem: String,
	is_expansion: bool
) -> void:
	var abs_dir: String = _ensure_report_dir(out_dir)
	if abs_dir.is_empty():
		return

	var csv_path: String = abs_dir.path_join("%s.csv" % file_stem)
	var csv_file: FileAccess = FileAccess.open(csv_path, FileAccess.WRITE)
	if csv_file != null:
		csv_file.store_line("category,key,label,duels,wins,losses,draws,win_rate_pct,draw_rate_pct,avg_rounds,strike_pct,guard_pct,taunt_pct,ability_turn_pct,ability_duel_pct,ability_uses_per_duel,ability_round1_pct,low_sp_pct")
		for b: BattleSimulator.BucketStats in report.all_buckets():
			csv_file.store_line("%s,%s,%s,%d,%d,%d,%d,%.2f,%.2f,%.2f,%.2f,%.2f,%.2f,%.2f,%.2f,%.2f,%.2f,%.2f" % [
				b.category,
				String(b.key),
				b.label,
				b.duels,
				b.wins,
				b.losses,
				b.draws,
				b.win_rate(),
				b.draw_rate(),
				b.avg_rounds(),
				b.strike_pct(),
				b.guard_pct(),
				b.taunt_pct(),
				b.ability_turn_pct(),
				b.ability_duel_pct(),
				b.ability_uses_per_duel(),
				b.ability_round1_pct(),
				b.low_sp_pct(),
			])
		csv_file.close()

	var payload: Dictionary = {
		"ruleset_version": config.ruleset_version,
		"mode": "expansion" if is_expansion else "variation",
		"seed": master_seed,
		"total_duels": report.total_duels,
		"errors": report.errors,
		"global": {
			"side_a_win_rate_pct": snappedf(report.side_a_win_rate(), 0.01),
			"side_b_win_rate_pct": snappedf(report.side_b_win_rate(), 0.01),
			"draw_rate_pct": snappedf(report.draw_rate(), 0.01),
			"avg_rounds": snappedf(report.avg_rounds(), 0.01),
			"median_rounds": report.percentile_rounds(0.5),
			"p90_rounds": report.percentile_rounds(0.9),
			"rage_rate_pct": snappedf(report.rage_rate(), 0.01),
			"limit_rate_pct": snappedf(report.limit_rate(), 0.01),
		},
		"heads": _buckets_to_array(report.by_head),
		"torsos": _buckets_to_array(report.by_torso),
		"legs": _buckets_to_array(report.by_legs),
		"abilities": _buckets_to_array(report.by_ability),
		"passives": _buckets_to_array(report.by_passive),
		"bots": _buckets_to_array(report.by_bot),
		"builds": _buckets_to_array(report.by_build),
	}
	if is_expansion:
		payload["duels_per_build"] = sample_param
	else:
		payload["repeats_per_cell"] = sample_param

	var json_path: String = abs_dir.path_join("%s.json" % file_stem)
	var json_file: FileAccess = FileAccess.open(json_path, FileAccess.WRITE)
	if json_file != null:
		json_file.store_string(JSON.stringify(payload, "\t"))
		json_file.close()
	print("Reports written: %s/%s.{csv,json}" % [out_dir, file_stem])


func _buckets_to_array(buckets: Array[BattleSimulator.BucketStats]) -> Array[Dictionary]:
	var arr: Array[Dictionary] = []
	for b: BattleSimulator.BucketStats in buckets:
		arr.append(b.to_dict())
	return arr


func _ensure_report_dir(out_dir: String) -> String:
	var abs_dir: String = ProjectSettings.globalize_path("res://").path_join(out_dir)
	var mk_err: Error = DirAccess.make_dir_recursive_absolute(abs_dir)
	if mk_err != OK:
		printerr("WARNING: could not create report dir %s (err %d)" % [abs_dir, mk_err])
		return ""
	# Предотвращаем импорт сгенерированных CSV-отчётов движком Godot как файлов локализации.
	var gdignore_path: String = abs_dir.path_join(".gdignore")
	if not FileAccess.file_exists(gdignore_path):
		var ignore_file: FileAccess = FileAccess.open(gdignore_path, FileAccess.WRITE)
		if ignore_file != null:
			ignore_file.close()
	return abs_dir


func _print_core_lab_report(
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
		CORE_LAB_CONFIG_PATH if ResourceLoader.exists(CORE_LAB_CONFIG_PATH) else "BalanceConfig defaults (DEC-005)"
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


func _write_core_lab_reports(
	out_dir: String,
	config: BalanceConfig,
	master_seed: int,
	matches_per_pair: int,
	matchups: Array[BattleSimulator.MatchupMetrics],
	summaries: Array[BattleSimulator.StrategySummary]
) -> void:
	var abs_dir: String = _ensure_report_dir(out_dir)
	if abs_dir.is_empty():
		return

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
