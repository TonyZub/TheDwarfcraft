class_name CombatPassives
extends RefCounted
## Идентификаторы пассивных модификаторов Этапа 2 (Variation, v0.3-variation).

const THICK_SKULL: StringName = &"thick_skull"           # head_bucket: -2 входящий мент. урон (min 1) до Ярости
const HECKLER_MOMENTUM: StringName = &"heckler_momentum" # head_bard: +5 SP за чистый taunt_hit (выжившему)
const RAM_CLASH: StringName = &"ram_clash"               # head_horned: +3 физ. урона в strike_clash до Ярости
const IRON_STANCE: StringName = &"iron_stance"           # legs_iron_boots: +2 урона контратаки Защиты до Ярости
const SECOND_WIND: StringName = &"second_wind"           # legs_slippers: +10 starting_stamina в начале дуэли
const STEADY_PEG: StringName = &"steady_peg"             # legs_pegleg: +4 SP сверх бонуса блока (выжившему)

const ALL_PASSIVES: Array[StringName] = [
	THICK_SKULL,
	HECKLER_MOMENTUM,
	RAM_CLASH,
	IRON_STANCE,
	SECOND_WIND,
	STEADY_PEG,
]


static func is_valid_passive(passive_id: StringName) -> bool:
	return ALL_PASSIVES.has(passive_id)
