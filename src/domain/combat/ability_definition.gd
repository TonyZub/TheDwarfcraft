class_name AbilityDefinition
extends Resource
## Read-only определение активной спецспособности (слот torso, Этап 2).

@export var ability_id: StringName = &""
@export var display_name: String = ""
@export var short_description: String = ""
@export var stamina_cost: int = 0
@export var max_charges: int = 1
@export var cooldown_rounds: int = 0
@export var damage: int = 0
@export var heal_hp: int = 0
@export var restore_stamina: int = 0


static func make(
	p_ability_id: StringName,
	p_display_name: String,
	p_short_description: String,
	p_stamina_cost: int,
	p_max_charges: int,
	p_cooldown_rounds: int,
	p_damage: int,
	p_heal_hp: int,
	p_restore_stamina: int
) -> AbilityDefinition:
	var def: AbilityDefinition = AbilityDefinition.new()
	def.ability_id = p_ability_id
	def.display_name = p_display_name
	def.short_description = p_short_description
	def.stamina_cost = p_stamina_cost
	def.max_charges = p_max_charges
	def.cooldown_rounds = p_cooldown_rounds
	def.damage = p_damage
	def.heal_hp = p_heal_hp
	def.restore_stamina = p_restore_stamina
	return def
