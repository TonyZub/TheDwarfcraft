class_name GhostChallenge
extends RefCounted
## Доменная модель вызова «призрака» дварфа (Этап 5A, v0.6-ghost-pvp).
## Хранит только ID частей, метаданные истории и квантованный профиль привычек (0..100).
## Боевые статы всегда пересчитываются локально из DwarfPartCatalog и BalanceConfig (0 BP античит).

const SCHEMA_VERSION: int = 1
const OUTCOME_ACTIVE: StringName = &"active"
const OUTCOME_CHAMPION: StringName = &"champion"
const OUTCOME_RETIRED: StringName = &"retired"

var schema_version: int = SCHEMA_VERSION
var head_part_id: StringName = &""
var torso_part_id: StringName = &""
var legs_part_id: StringName = &""
var generation: int = 1
var wins: int = 0
var losses: int = 0
var draws: int = 0
var outcome: StringName = OUTCOME_ACTIVE
var title_id: StringName = &""
## Каноническое имя (в UI прогоняется через L10n.dwarf_display_name()).
var display_name: String = ""

## Квантованный профиль привычек игрока (0..100, целые числа):
var strike_pct: int = 34
var guard_pct: int = 33
var taunt_pct: int = 33
var ability_pct: int = 35
var block_skill_pct: int = 40
var taunt_skill_pct: int = 40


func clone() -> GhostChallenge:
	var copy: GhostChallenge = GhostChallenge.new()
	copy.schema_version = schema_version
	copy.head_part_id = head_part_id
	copy.torso_part_id = torso_part_id
	copy.legs_part_id = legs_part_id
	copy.generation = generation
	copy.wins = wins
	copy.losses = losses
	copy.draws = draws
	copy.outcome = outcome
	copy.title_id = title_id
	copy.display_name = display_name
	copy.strike_pct = strike_pct
	copy.guard_pct = guard_pct
	copy.taunt_pct = taunt_pct
	copy.ability_pct = ability_pct
	copy.block_skill_pct = block_skill_pct
	copy.taunt_skill_pct = taunt_skill_pct
	return copy


func build_dwarf_profile(catalog: DwarfPartCatalog, config: BalanceConfig = null) -> DwarfProfile:
	if catalog == null or not catalog.is_complete():
		return null
	var head: DwarfPartDefinition = catalog.find_part(head_part_id)
	var torso: DwarfPartDefinition = catalog.find_part(torso_part_id)
	var legs: DwarfPartDefinition = catalog.find_part(legs_part_id)
	if head == null or torso == null or legs == null:
		return null
	if head.slot != DwarfSlots.HEAD or torso.slot != DwarfSlots.TORSO or legs.slot != DwarfSlots.LEGS:
		return null

	var cfg: BalanceConfig = config if config != null else BalanceConfig.new()
	var resolved_name: String = display_name if not display_name.is_empty() else "Дварф"
	var gen: int = maxi(1, generation)
	var ghost_dwarf_id: String = "ghost_g%d_%s_%s_%s" % [
		gen,
		String(head_part_id),
		String(torso_part_id),
		String(legs_part_id),
	]
	var profile: DwarfProfile = DwarfGenerator.build_profile(
		head,
		torso,
		legs,
		cfg,
		resolved_name,
		0,
		ghost_dwarf_id
	)
	profile.generation = gen
	return profile


func get_dominant_style_code() -> StringName:
	var max_base: int = maxi(strike_pct, maxi(guard_pct, taunt_pct))
	var min_base: int = mini(strike_pct, mini(guard_pct, taunt_pct))
	if max_base <= 0:
		return CareerEvaluator.REASON_STYLE_DEFAULT
	if ability_pct >= 55 and ability_pct >= max_base:
		return CareerEvaluator.REASON_STYLE_TORSO
	if max_base - min_base <= 2 and ability_pct < 50:
		return CareerEvaluator.REASON_STYLE_DEFAULT

	# Тайбрейк совпадает с CareerEvaluator: torso > head > legs.
	if strike_pct >= taunt_pct and strike_pct >= guard_pct:
		return CareerEvaluator.REASON_STYLE_TORSO
	if taunt_pct >= guard_pct:
		return CareerEvaluator.REASON_STYLE_HEAD
	return CareerEvaluator.REASON_STYLE_LEGS


static func from_career(career: CareerState) -> GhostChallenge:
	if career == null or career.profile == null:
		return null
	var prof: DwarfProfile = career.profile
	if prof.head == null or prof.torso == null or prof.legs == null:
		return null

	var challenge: GhostChallenge = GhostChallenge.new()
	challenge.schema_version = SCHEMA_VERSION
	challenge.head_part_id = prof.head.part_id
	challenge.torso_part_id = prof.torso.part_id
	challenge.legs_part_id = prof.legs.part_id
	challenge.generation = clampi(career.get_generation(), 1, 65535)
	challenge.display_name = prof.display_name
	challenge.outcome = StringName(CareerState.outcome_to_string(career.outcome))

	var stats: CareerStats = career.stats if career.stats != null else CareerStats.new()
	challenge.wins = clampi(stats.wins, 0, 255)
	challenge.losses = clampi(stats.losses, 0, 255)
	challenge.draws = clampi(stats.draws, 0, 255)

	if career.is_finished():
		if career.title_id != &"":
			challenge.title_id = career.title_id
		else:
			var rec_slot: StringName = CareerEvaluator.compute_recommended_slot(stats)
			var title_info: Dictionary = CareerEvaluator.evaluate_title_by_flags(
				true,
				career.is_champion(),
				stats,
				rec_slot
			)
			challenge.title_id = title_info.get("title_id", &"") as StringName
	else:
		challenge.title_id = &""

	var base_total: int = stats.strike_uses + stats.guard_uses + stats.taunt_uses
	if base_total > 0:
		var s_pct: int = clampi(int(round(100.0 * float(stats.strike_uses) / float(base_total))), 0, 100)
		var g_pct: int = clampi(int(round(100.0 * float(stats.guard_uses) / float(base_total))), 0, 100)
		if s_pct + g_pct > 100:
			var excess: int = s_pct + g_pct - 100
			if g_pct >= s_pct:
				g_pct = maxi(0, g_pct - excess)
			else:
				s_pct = maxi(0, s_pct - excess)
		challenge.strike_pct = s_pct
		challenge.guard_pct = g_pct
		challenge.taunt_pct = clampi(100 - s_pct - g_pct, 0, 100)
	else:
		challenge.strike_pct = 34
		challenge.guard_pct = 33
		challenge.taunt_pct = 33

	if stats.total_rounds > 0:
		challenge.ability_pct = clampi(int(round(100.0 * float(stats.ability_uses) / float(stats.total_rounds))), 0, 100)
	else:
		challenge.ability_pct = 35

	if stats.guard_uses > 0:
		challenge.block_skill_pct = clampi(int(round(100.0 * float(stats.successful_blocks) / float(stats.guard_uses))), 0, 100)
	else:
		challenge.block_skill_pct = 40

	if stats.taunt_uses > 0:
		challenge.taunt_skill_pct = clampi(int(round(100.0 * float(stats.successful_taunts) / float(stats.taunt_uses))), 0, 100)
	else:
		challenge.taunt_skill_pct = 40

	return challenge


static func from_ancestor(record: AncestorRecord) -> GhostChallenge:
	if record == null:
		return null
	if record.head_part_id == &"" or record.torso_part_id == &"" or record.legs_part_id == &"":
		return null

	var challenge: GhostChallenge = GhostChallenge.new()
	challenge.schema_version = SCHEMA_VERSION
	challenge.head_part_id = record.head_part_id
	challenge.torso_part_id = record.torso_part_id
	challenge.legs_part_id = record.legs_part_id
	challenge.generation = clampi(record.generation, 1, 65535)
	challenge.wins = clampi(record.wins, 0, 255)
	challenge.losses = clampi(record.losses, 0, 255)
	challenge.draws = clampi(record.draws, 0, 255)
	challenge.outcome = _normalize_outcome(record.outcome)
	challenge.title_id = record.title_id
	challenge.display_name = record.display_name

	var fav_slot: StringName = &""
	match record.favorite_action:
		CombatActions.STRIKE:
			challenge.strike_pct = 54
			challenge.guard_pct = 22
			challenge.taunt_pct = 24
			challenge.ability_pct = 35
			challenge.block_skill_pct = 40
			challenge.taunt_skill_pct = 40
			fav_slot = DwarfSlots.TORSO
		CombatActions.GUARD:
			challenge.strike_pct = 24
			challenge.guard_pct = 52
			challenge.taunt_pct = 24
			challenge.ability_pct = 35
			challenge.block_skill_pct = 65
			challenge.taunt_skill_pct = 35
			fav_slot = DwarfSlots.LEGS
		CombatActions.TAUNT:
			challenge.strike_pct = 24
			challenge.guard_pct = 22
			challenge.taunt_pct = 54
			challenge.ability_pct = 35
			challenge.block_skill_pct = 35
			challenge.taunt_skill_pct = 65
			fav_slot = DwarfSlots.HEAD
		CareerEvaluator.FAVORITE_ABILITY:
			challenge.strike_pct = 36
			challenge.guard_pct = 30
			challenge.taunt_pct = 34
			challenge.ability_pct = 65
			challenge.block_skill_pct = 45
			challenge.taunt_skill_pct = 45
			fav_slot = DwarfSlots.TORSO
		_:
			challenge.strike_pct = 34
			challenge.guard_pct = 33
			challenge.taunt_pct = 33
			challenge.ability_pct = 35
			challenge.block_skill_pct = 40
			challenge.taunt_skill_pct = 40

	# Мягкий сдвиг (+8 к профильному действию рекомендованного слота) при отличии от favorite_action.
	if DwarfSlots.is_valid_slot(record.recommended_slot) and record.recommended_slot != fav_slot:
		match record.recommended_slot:
			DwarfSlots.TORSO:
				challenge.strike_pct += 8
				challenge.guard_pct -= 4
				challenge.taunt_pct -= 4
			DwarfSlots.HEAD:
				challenge.taunt_pct += 8
				challenge.strike_pct -= 4
				challenge.guard_pct -= 4
			DwarfSlots.LEGS:
				challenge.guard_pct += 8
				challenge.strike_pct -= 4
				challenge.taunt_pct -= 4

	return challenge


static func _normalize_outcome(raw: StringName) -> StringName:
	if raw == OUTCOME_CHAMPION or raw == OUTCOME_RETIRED or raw == OUTCOME_ACTIVE:
		return raw
	return OUTCOME_RETIRED
