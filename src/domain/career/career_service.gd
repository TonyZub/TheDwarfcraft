class_name CareerService
extends RefCounted
## Чистый сервис карьеры и династии Этапа 3 (v0.4-career, DEC-003, DEC-007).
## Без Node, SceneTree, FileAccess, DirAccess, OS и глобального RNG; входные снимки не мутируются.

const CAREER_RULESET_VERSION: String = "0.4-career"
const WIN_TARGET: int = 3
const LOSS_TARGET: int = 3

const REASON_STYLE_DEFAULT: StringName = CareerEvaluator.REASON_STYLE_DEFAULT
const REASON_STYLE_TORSO: StringName = CareerEvaluator.REASON_STYLE_TORSO
const REASON_STYLE_HEAD: StringName = CareerEvaluator.REASON_STYLE_HEAD
const REASON_STYLE_LEGS: StringName = CareerEvaluator.REASON_STYLE_LEGS

const TITLE_UNDEFEATED_CHAMPION: StringName = CareerEvaluator.TITLE_UNDEFEATED_CHAMPION
const TITLE_LAST_STAND: StringName = CareerEvaluator.TITLE_LAST_STAND
const TITLE_STUBBORN_DUELIST: StringName = CareerEvaluator.TITLE_STUBBORN_DUELIST
const TITLE_CHAMPION_TORSO: StringName = CareerEvaluator.TITLE_CHAMPION_TORSO
const TITLE_CHAMPION_HEAD: StringName = CareerEvaluator.TITLE_CHAMPION_HEAD
const TITLE_CHAMPION_LEGS: StringName = CareerEvaluator.TITLE_CHAMPION_LEGS
const TITLE_BITTER_ZERO: StringName = CareerEvaluator.TITLE_BITTER_ZERO
const TITLE_CLOSE_RETIREMENT: StringName = CareerEvaluator.TITLE_CLOSE_RETIREMENT
const TITLE_RETIRED_TORSO: StringName = CareerEvaluator.TITLE_RETIRED_TORSO
const TITLE_RETIRED_HEAD: StringName = CareerEvaluator.TITLE_RETIRED_HEAD
const TITLE_RETIRED_LEGS: StringName = CareerEvaluator.TITLE_RETIRED_LEGS


static func start_new_dynasty(
	catalog: DwarfPartCatalog,
	config: BalanceConfig,
	initial_seed: int
) -> DynastyState:
	if catalog == null or not catalog.is_complete():
		return null
	var cfg: BalanceConfig = config if config != null else BalanceConfig.new()
	var founder: DwarfProfile = DwarfGenerator.generate(catalog, cfg, initial_seed)
	if founder == null:
		return null

	var career: CareerState = create_career(founder, "career_g1_1")
	var dynasty: DynastyState = DynastyState.new()
	dynasty.schema_version = 1
	dynasty.ruleset_version = CAREER_RULESET_VERSION
	dynasty.next_seed = initial_seed + 1
	dynasty.duel_counter = 0
	dynasty.active_career = career
	dynasty.ancestors = []
	return dynasty


static func create_career(profile: DwarfProfile, career_id: String) -> CareerState:
	var career: CareerState = CareerState.new()
	career.career_id = career_id
	career.outcome = CareerState.Outcome.ACTIVE
	career.profile = profile.clone() if profile != null else null
	career.stats = CareerStats.new()
	career.recorded_duel_ids = []
	return career


static func record_duel(
	career: CareerState,
	initial_state: DuelState,
	final_state: DuelState,
	round_results: Array[RoundResult],
	config: BalanceConfig
) -> CareerRecordResult:
	if career == null or final_state == null:
		return CareerRecordResult.make_error(CareerRecordResult.ERR_INVALID_INPUT)
	if career.is_finished():
		return CareerRecordResult.make_error(CareerRecordResult.ERR_CAREER_ALREADY_FINISHED)
	if not final_state.finished:
		return CareerRecordResult.make_error(CareerRecordResult.ERR_DUEL_NOT_FINISHED)
	if final_state.duel_id.is_empty():
		return CareerRecordResult.make_error(CareerRecordResult.ERR_EMPTY_DUEL_ID)
	if career.has_recorded_duel(final_state.duel_id):
		return CareerRecordResult.make_error(CareerRecordResult.ERR_DUPLICATE_DUEL_ID)

	var cfg: BalanceConfig = config if config != null else BalanceConfig.new()
	var next_career: CareerState = career.clone()
	if next_career.stats == null:
		next_career.stats = CareerStats.new()
	var stats: CareerStats = next_career.stats

	var player_id: StringName = final_state.fighter_a.actor_id if final_state.fighter_a != null else &"player"
	var strike_cost: int = CombatResolver.get_action_cost(CombatActions.STRIKE, cfg)

	stats.duels_played += 1
	match final_state.outcome:
		DuelState.Outcome.WINNER_A:
			stats.wins += 1
			var final_hp: int = final_state.fighter_a.hp if final_state.fighter_a != null else 0
			if stats.min_win_hp < 0:
				stats.min_win_hp = final_hp
			else:
				stats.min_win_hp = mini(stats.min_win_hp, final_hp)
		DuelState.Outcome.WINNER_B:
			stats.losses += 1
		DuelState.Outcome.DRAW:
			stats.draws += 1

	if round_results.is_empty():
		stats.total_rounds += final_state.history.size()
	else:
		var prev_state: DuelState = initial_state
		for i: int in range(round_results.size()):
			var rr: RoundResult = round_results[i]
			if rr == null or not rr.ok:
				continue
			stats.total_rounds += 1

			# Проверяем нехватку SP на начало этого раунда.
			if prev_state != null and prev_state.fighter_a != null:
				if prev_state.fighter_a.stamina < strike_cost:
					stats.low_sp_rounds += 1

			if rr.action_a != null:
				_count_player_action(stats, rr.action_a.action_id)

			for ev: DuelEvent in rr.events:
				if ev == null:
					continue
				_accumulate_event(stats, ev, player_id)

			if rr.next_state != null:
				prev_state = rr.next_state

	next_career.recorded_duel_ids.append(final_state.duel_id)

	var just_finished: bool = false
	if stats.wins >= WIN_TARGET:
		next_career.outcome = CareerState.Outcome.CHAMPION
		just_finished = true
	elif stats.losses >= LOSS_TARGET:
		next_career.outcome = CareerState.Outcome.RETIRED
		just_finished = true

	if just_finished:
		refresh_summary(next_career)

	return CareerRecordResult.make_ok(next_career, just_finished)


static func compute_recommended_slot(stats: CareerStats) -> StringName:
	return CareerEvaluator.compute_recommended_slot(stats)


static func compute_recommended_reason_code(stats: CareerStats, recommended_slot: StringName) -> StringName:
	return CareerEvaluator.compute_recommended_reason_code(stats, recommended_slot)


static func compute_favorite_action(stats: CareerStats) -> StringName:
	return CareerEvaluator.compute_favorite_action(stats)


static func evaluate_title(
	outcome: CareerState.Outcome,
	stats: CareerStats,
	recommended_slot: StringName
) -> Dictionary:
	return CareerEvaluator.evaluate_title_by_flags(
		outcome != CareerState.Outcome.ACTIVE,
		outcome == CareerState.Outcome.CHAMPION,
		stats,
		recommended_slot
	)


static func refresh_summary(career: CareerState) -> void:
	if career == null:
		return
	career.refresh_computed_summary()


static func complete_retirement_and_create_successor(
	dynasty: DynastyState,
	inherited_slot: StringName,
	catalog: DwarfPartCatalog,
	config: BalanceConfig,
	successor_seed: int
) -> DynastyState:
	if dynasty == null or dynasty.active_career == null or catalog == null or not catalog.is_complete():
		return null
	if not dynasty.active_career.is_finished():
		return null
	if dynasty.active_career.profile == null:
		return null
	if not DwarfSlots.is_valid_slot(inherited_slot):
		return null

	var cfg: BalanceConfig = config if config != null else BalanceConfig.new()
	var next_dynasty: DynastyState = dynasty.clone()
	var finished_career: CareerState = next_dynasty.active_career
	refresh_summary(finished_career)

	var parent_profile: DwarfProfile = finished_career.profile
	var passed_part: DwarfPartDefinition = parent_profile.get_part_for_slot(inherited_slot)
	if passed_part == null:
		return null

	var successor: DwarfProfile = DwarfGenerator.generate_successor(
		catalog,
		cfg,
		parent_profile,
		inherited_slot,
		successor_seed
	)
	if successor == null:
		return null

	var ancestor: AncestorRecord = _build_ancestor_record(finished_career, inherited_slot, passed_part.part_id)
	next_dynasty.ancestors.append(ancestor)

	var next_career_id: String = "career_g%d_%d" % [successor.generation, next_dynasty.ancestors.size() + 1]
	next_dynasty.active_career = create_career(successor, next_career_id)
	next_dynasty.next_seed = successor_seed + 1
	next_dynasty.ruleset_version = CAREER_RULESET_VERSION
	return next_dynasty


static func _count_player_action(stats: CareerStats, action_id: StringName) -> void:
	match action_id:
		CombatActions.STRIKE:
			stats.strike_uses += 1
		CombatActions.GUARD:
			stats.guard_uses += 1
		CombatActions.TAUNT:
			stats.taunt_uses += 1
		CombatActions.PASS:
			stats.pass_uses += 1
		_:
			if CombatActions.is_ability_action(action_id):
				stats.ability_uses += 1


static func _accumulate_event(stats: CareerStats, ev: DuelEvent, player_id: StringName) -> void:
	match ev.type:
		DuelEvent.TYPE_ATTACK_BLOCKED:
			if ev.actor_id == player_id and ev.reason != DuelEvent.REASON_ALE_IGNORES_TAUNT and ev.reason != DuelEvent.REASON_ALE_IGNORES_ROAST:
				stats.successful_blocks += 1
		DuelEvent.TYPE_DAMAGE_DEALT:
			if ev.actor_id == player_id:
				if ev.reason == DuelEvent.REASON_GUARD_COUNTER:
					stats.successful_counters += 1
				elif ev.reason == DuelEvent.REASON_TAUNT_HIT:
					stats.successful_taunts += 1
				if ev.damage_type == DuelEvent.DAMAGE_PHYSICAL:
					stats.physical_damage_dealt += ev.value
				elif ev.damage_type == DuelEvent.DAMAGE_MENTAL:
					stats.mental_damage_dealt += ev.value
			if ev.target_id == player_id:
				stats.damage_taken += ev.value
		DuelEvent.TYPE_HP_RESTORED:
			if ev.target_id == player_id:
				stats.hp_restored += ev.value


static func _build_ancestor_record(
	career: CareerState,
	passed_slot: StringName,
	passed_part_id: StringName
) -> AncestorRecord:
	var rec: AncestorRecord = AncestorRecord.new()
	var prof: DwarfProfile = career.profile
	var st: CareerStats = career.stats if career.stats != null else CareerStats.new()

	rec.dwarf_id = prof.dwarf_id
	rec.display_name = prof.display_name
	rec.generation = prof.generation
	rec.head_part_id = prof.head.part_id if prof.head != null else &""
	rec.torso_part_id = prof.torso.part_id if prof.torso != null else &""
	rec.legs_part_id = prof.legs.part_id if prof.legs != null else &""
	rec.inherited_slot = prof.inherited_slot
	rec.inherited_part_id = prof.inherited_part_id
	rec.parent_display_name = prof.parent_display_name
	rec.passed_slot = passed_slot
	rec.passed_part_id = passed_part_id
	rec.outcome = StringName(CareerState.outcome_to_string(career.outcome))
	rec.wins = st.wins
	rec.losses = st.losses
	rec.draws = st.draws
	rec.total_rounds = st.total_rounds
	rec.recommended_slot = career.recommended_slot
	rec.title_id = career.title_id
	rec.career_title = career.career_title
	rec.career_epitaph = career.career_epitaph
	rec.favorite_action = career.favorite_action
	return rec
