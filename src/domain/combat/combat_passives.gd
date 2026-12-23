class_name CombatPassives
extends RefCounted
## Идентификаторы пассивных модификаторов (Stage 2 + Stage 5B 5x5x5).

# Stage 2 (3x3x3)
const THICK_SKULL: StringName = &"thick_skull"           # head_bucket: -2 входящий мент. урон (min 1) до Ярости
const HECKLER_MOMENTUM: StringName = &"heckler_momentum" # head_bard: +5 SP за чистый taunt_hit (выжившему)
const RAM_CLASH: StringName = &"ram_clash"               # head_horned: +3 физ. урона в strike_clash до Ярости
const IRON_STANCE: StringName = &"iron_stance"           # legs_iron_boots: +2 урона контратаки Защиты до Ярости
const SECOND_WIND: StringName = &"second_wind"           # legs_slippers: +10 starting_stamina в начале дуэли
const STEADY_PEG: StringName = &"steady_peg"             # legs_pegleg: +4 SP сверх бонуса блока (выжившему)

# Stage 5B (5x5x5, append-only)
const CANDLE_FOCUS: StringName = &"candle_focus"         # head_miner: +3 SP выжившему после раунда, начатого с SP < strike_cost
const ROYAL_BOAST: StringName = &"royal_boast"           # head_crown: +2 к любому ненулевому урону в раундах Ярости
const OPENING_LUNGE: StringName = &"opening_lunge"       # legs_spring_boots: +5 физ. урона в 1-м раунде дуэли
const GRIT_GUARD: StringName = &"grit_guard"             # legs_kilt: +3 физ. урона, когда обычный strike прерывает ход врага

const ALL_PASSIVES: Array[StringName] = [
	THICK_SKULL,
	HECKLER_MOMENTUM,
	RAM_CLASH,
	IRON_STANCE,
	SECOND_WIND,
	STEADY_PEG,
	CANDLE_FOCUS,
	ROYAL_BOAST,
	OPENING_LUNGE,
	GRIT_GUARD,
]


static func is_valid_passive(passive_id: StringName) -> bool:
	return ALL_PASSIVES.has(passive_id)
