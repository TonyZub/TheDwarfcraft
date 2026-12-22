class_name CareerStats
extends RefCounted
## Целочисленная статистика карьеры одного дварфа (19 счётчиков, stage3-career.md §2).

var duels_played: int = 0
var wins: int = 0
var losses: int = 0
var draws: int = 0
var total_rounds: int = 0

var strike_uses: int = 0
var guard_uses: int = 0
var taunt_uses: int = 0
var ability_uses: int = 0
var pass_uses: int = 0

var successful_blocks: int = 0
var successful_counters: int = 0
var successful_taunts: int = 0

var physical_damage_dealt: int = 0
var mental_damage_dealt: int = 0
var damage_taken: int = 0
var hp_restored: int = 0

var low_sp_rounds: int = 0
var min_win_hp: int = -1


func clone() -> CareerStats:
	var copy: CareerStats = CareerStats.new()
	copy.duels_played = duels_played
	copy.wins = wins
	copy.losses = losses
	copy.draws = draws
	copy.total_rounds = total_rounds
	copy.strike_uses = strike_uses
	copy.guard_uses = guard_uses
	copy.taunt_uses = taunt_uses
	copy.ability_uses = ability_uses
	copy.pass_uses = pass_uses
	copy.successful_blocks = successful_blocks
	copy.successful_counters = successful_counters
	copy.successful_taunts = successful_taunts
	copy.physical_damage_dealt = physical_damage_dealt
	copy.mental_damage_dealt = mental_damage_dealt
	copy.damage_taken = damage_taken
	copy.hp_restored = hp_restored
	copy.low_sp_rounds = low_sp_rounds
	copy.min_win_hp = min_win_hp
	return copy


func to_dict() -> Dictionary:
	return {
		"duels_played": duels_played,
		"wins": wins,
		"losses": losses,
		"draws": draws,
		"total_rounds": total_rounds,
		"strike_uses": strike_uses,
		"guard_uses": guard_uses,
		"taunt_uses": taunt_uses,
		"ability_uses": ability_uses,
		"pass_uses": pass_uses,
		"successful_blocks": successful_blocks,
		"successful_counters": successful_counters,
		"successful_taunts": successful_taunts,
		"physical_damage_dealt": physical_damage_dealt,
		"mental_damage_dealt": mental_damage_dealt,
		"damage_taken": damage_taken,
		"hp_restored": hp_restored,
		"low_sp_rounds": low_sp_rounds,
		"min_win_hp": min_win_hp,
	}


static func from_dict(data: Dictionary) -> CareerStats:
	var stats: CareerStats = CareerStats.new()
	if not _read_non_neg_int(data, "duels_played", 0, func(v: int) -> void: stats.duels_played = v):
		return null
	if not _read_non_neg_int(data, "wins", 0, func(v: int) -> void: stats.wins = v):
		return null
	if not _read_non_neg_int(data, "losses", 0, func(v: int) -> void: stats.losses = v):
		return null
	if not _read_non_neg_int(data, "draws", 0, func(v: int) -> void: stats.draws = v):
		return null
	if not _read_non_neg_int(data, "total_rounds", 0, func(v: int) -> void: stats.total_rounds = v):
		return null
	if not _read_non_neg_int(data, "strike_uses", 0, func(v: int) -> void: stats.strike_uses = v):
		return null
	if not _read_non_neg_int(data, "guard_uses", 0, func(v: int) -> void: stats.guard_uses = v):
		return null
	if not _read_non_neg_int(data, "taunt_uses", 0, func(v: int) -> void: stats.taunt_uses = v):
		return null
	if not _read_non_neg_int(data, "ability_uses", 0, func(v: int) -> void: stats.ability_uses = v):
		return null
	if not _read_non_neg_int(data, "pass_uses", 0, func(v: int) -> void: stats.pass_uses = v):
		return null
	if not _read_non_neg_int(data, "successful_blocks", 0, func(v: int) -> void: stats.successful_blocks = v):
		return null
	if not _read_non_neg_int(data, "successful_counters", 0, func(v: int) -> void: stats.successful_counters = v):
		return null
	if not _read_non_neg_int(data, "successful_taunts", 0, func(v: int) -> void: stats.successful_taunts = v):
		return null
	if not _read_non_neg_int(data, "physical_damage_dealt", 0, func(v: int) -> void: stats.physical_damage_dealt = v):
		return null
	if not _read_non_neg_int(data, "mental_damage_dealt", 0, func(v: int) -> void: stats.mental_damage_dealt = v):
		return null
	if not _read_non_neg_int(data, "damage_taken", 0, func(v: int) -> void: stats.damage_taken = v):
		return null
	if not _read_non_neg_int(data, "hp_restored", 0, func(v: int) -> void: stats.hp_restored = v):
		return null
	if not _read_non_neg_int(data, "low_sp_rounds", 0, func(v: int) -> void: stats.low_sp_rounds = v):
		return null

	var min_hp_raw: Variant = data.get("min_win_hp", -1)
	if not _is_number(min_hp_raw):
		return null
	var min_hp_val: int = int(min_hp_raw)
	if min_hp_val < -1:
		return null
	stats.min_win_hp = min_hp_val
	return stats


static func _read_non_neg_int(data: Dictionary, key: String, default_val: int, setter: Callable) -> bool:
	var raw: Variant = data.get(key, default_val)
	if not _is_number(raw):
		return false
	var val: int = int(raw)
	if val < 0:
		return false
	setter.call(val)
	return true


static func _is_number(value: Variant) -> bool:
	var t: int = typeof(value)
	return t == TYPE_INT or t == TYPE_FLOAT
