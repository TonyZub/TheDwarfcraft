class_name CareerEvaluator
extends RefCounted
## Чистые детерминированные формулы итогов карьеры (recommended_slot, favorite_action, 11 титулов).
## Без зависимости от CareerState/CareerService (ациклический DAG).

const REASON_STYLE_DEFAULT: StringName = &"style_default"
const REASON_STYLE_TORSO: StringName = &"style_torso"
const REASON_STYLE_HEAD: StringName = &"style_head"
const REASON_STYLE_LEGS: StringName = &"style_legs"

const TITLE_UNDEFEATED_CHAMPION: StringName = &"title_undefeated_champion"
const TITLE_LAST_STAND: StringName = &"title_last_stand"
const TITLE_STUBBORN_DUELIST: StringName = &"title_stubborn_duelist"
const TITLE_CHAMPION_TORSO: StringName = &"title_champion_torso"
const TITLE_CHAMPION_HEAD: StringName = &"title_champion_head"
const TITLE_CHAMPION_LEGS: StringName = &"title_champion_legs"
const TITLE_BITTER_ZERO: StringName = &"title_bitter_zero"
const TITLE_CLOSE_RETIREMENT: StringName = &"title_close_retirement"
const TITLE_RETIRED_TORSO: StringName = &"title_retired_torso"
const TITLE_RETIRED_HEAD: StringName = &"title_retired_head"
const TITLE_RETIRED_LEGS: StringName = &"title_retired_legs"

const FAVORITE_ABILITY: StringName = &"ability"


static func compute_recommended_slot(stats: CareerStats) -> StringName:
	if stats == null:
		return DwarfSlots.TORSO

	var score_torso: int = stats.strike_uses * 2 + stats.ability_uses * 3
	var score_head: int = stats.taunt_uses * 2 + stats.successful_taunts * 2
	var score_legs: int = stats.guard_uses * 2 + stats.successful_blocks * 3

	var max_score: int = maxi(score_torso, maxi(score_head, score_legs))
	if max_score <= 0:
		return DwarfSlots.TORSO

	# Ступень 2 (профильные срабатывания) и ступень 3 (torso > head > legs при равенстве).
	var best_slot: StringName = &""
	var best_tie2: int = -1
	if score_torso == max_score:
		best_slot = DwarfSlots.TORSO
		best_tie2 = stats.ability_uses
	if score_head == max_score and stats.successful_taunts > best_tie2:
		best_slot = DwarfSlots.HEAD
		best_tie2 = stats.successful_taunts
	if score_legs == max_score and stats.successful_blocks > best_tie2:
		best_slot = DwarfSlots.LEGS
		best_tie2 = stats.successful_blocks
	return best_slot if best_slot != &"" else DwarfSlots.TORSO


static func compute_recommended_reason_code(stats: CareerStats, recommended_slot: StringName) -> StringName:
	if stats == null:
		return REASON_STYLE_DEFAULT
	var score_torso: int = stats.strike_uses * 2 + stats.ability_uses * 3
	var score_head: int = stats.taunt_uses * 2 + stats.successful_taunts * 2
	var score_legs: int = stats.guard_uses * 2 + stats.successful_blocks * 3
	if score_torso == 0 and score_head == 0 and score_legs == 0:
		return REASON_STYLE_DEFAULT
	match recommended_slot:
		DwarfSlots.TORSO:
			return REASON_STYLE_TORSO
		DwarfSlots.HEAD:
			return REASON_STYLE_HEAD
		DwarfSlots.LEGS:
			return REASON_STYLE_LEGS
		_:
			return REASON_STYLE_DEFAULT


static func compute_favorite_action(stats: CareerStats) -> StringName:
	if stats == null:
		return CombatActions.PASS
	var best_count: int = 0
	var best_action: StringName = CombatActions.PASS

	# Порядок тайбрейка: strike > taunt > guard > ability (§2 stage3-career.md).
	if stats.strike_uses > best_count:
		best_count = stats.strike_uses
		best_action = CombatActions.STRIKE
	if stats.taunt_uses > best_count:
		best_count = stats.taunt_uses
		best_action = CombatActions.TAUNT
	if stats.guard_uses > best_count:
		best_count = stats.guard_uses
		best_action = CombatActions.GUARD
	if stats.ability_uses > best_count:
		best_count = stats.ability_uses
		best_action = FAVORITE_ABILITY
	return best_action


static func evaluate_title_by_flags(
	is_finished: bool,
	is_champion: bool,
	stats: CareerStats,
	recommended_slot: StringName
) -> Dictionary:
	if not is_finished or stats == null:
		return {
			"title_id": &"",
			"career_title": "",
			"career_epitaph": "",
		}

	var slot: StringName = recommended_slot if DwarfSlots.is_valid_slot(recommended_slot) else DwarfSlots.TORSO

	# Приоритет 1: Непобедимый Чемпион Таверны (3-0-0)
	if is_champion and stats.wins >= 3 and stats.losses == 0 and stats.draws == 0:
		return _title_dict(
			TITLE_UNDEFEATED_CHAMPION,
			"Непобедимый Чемпион Таверны",
			"Три боя, три победы — ни царапины на репутации!"
		)

	# Приоритет 2: Чудом Уцелевший (wins == 3 и min_win_hp в [1..10])
	if is_champion and stats.wins >= 3 and stats.min_win_hp >= 1 and stats.min_win_hp <= 10:
		return _title_dict(
			TITLE_LAST_STAND,
			"Чудом Уцелевший",
			"Вырвал победу на волоске — в таверне до сих пор не верят."
		)

	# Приоритет 3: Мастер Вечных Ничьих (draws >= 2 при завершённой карьере)
	if stats.draws >= 2:
		return _title_dict(
			TITLE_STUBBORN_DUELIST,
			"Мастер Вечных Ничьих",
			"Спорил кулаками до хрипоты и не уступил ни пяди."
		)

	# Приоритеты 4–6: Чемпион по стилю слота
	if is_champion:
		match slot:
			DwarfSlots.TORSO:
				return _title_dict(
					TITLE_CHAMPION_TORSO,
					"Костолом Зала Доблести",
					"Решал все споры кулаком и коронным приёмом."
				)
			DwarfSlots.HEAD:
				return _title_dict(
					TITLE_CHAMPION_HEAD,
					"Король Кабацких Насмешек",
					"Доводил соперников до слёз раньше, чем поднимал кулак."
				)
			DwarfSlots.LEGS:
				return _title_dict(
					TITLE_CHAMPION_LEGS,
					"Несдвигаемая Стена",
					"Переждал все удары и забрал три кружки победителя."
				)

	# Приоритет 7: Озлобленный Завсегдатай (0–3)
	if stats.losses >= 3 and stats.wins == 0:
		return _title_dict(
			TITLE_BITTER_ZERO,
			"Озлобленный Завсегдатай",
			"Ни одной победы, но клятву мести передал потомкам!"
		)

	# Приоритет 8: В Шаге от Славы (2–3)
	if stats.losses >= 3 and stats.wins == 2:
		return _title_dict(
			TITLE_CLOSE_RETIREMENT,
			"В Шаге от Славы",
			"Две победы в кармане — до легенды не хватило одного удара."
		)

	# Приоритеты 9–11: Пенсия по стилю слота
	match slot:
		DwarfSlots.TORSO:
			return _title_dict(
				TITLE_RETIRED_TORSO,
				"Упрямый Драчун на Пенсии",
				"Бил от души, но таверна оказалась крепче."
			)
		DwarfSlots.HEAD:
			return _title_dict(
				TITLE_RETIRED_HEAD,
				"Непонятый Шутник",
				"Острил до последнего раунда, пока не отправили отдыхать."
			)
		_:
			return _title_dict(
				TITLE_RETIRED_LEGS,
				"Усталый Страж Лавки",
				"Держал стойку изо всех сил и честно заработал пенсию."
			)


static func _title_dict(p_id: StringName, p_title: String, p_epitaph: String) -> Dictionary:
	return {
		"title_id": p_id,
		"career_title": p_title,
		"career_epitaph": p_epitaph,
	}
