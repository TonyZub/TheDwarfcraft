class_name DwarfStats
extends RefCounted
## Базовые целочисленные боевые характеристики дварфа.

var max_hp: int = 0
var strength: int = 0
var max_stamina: int = 0
var charisma: int = 0


func _init(
	p_max_hp: int = 0,
	p_strength: int = 0,
	p_max_stamina: int = 0,
	p_charisma: int = 0
) -> void:
	max_hp = p_max_hp
	strength = p_strength
	max_stamina = p_max_stamina
	charisma = p_charisma


func clone() -> DwarfStats:
	return DwarfStats.new(max_hp, strength, max_stamina, charisma)
