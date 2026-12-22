class_name DwarfPartDefinition
extends Resource
## Read-only описание одной модульной части дварфа (head / torso / legs, DEC-002).

@export var part_id: StringName = &""
@export var slot: StringName = &""
@export var display_name: String = ""
@export var nicknames: PackedStringArray = PackedStringArray()
@export var description: String = ""

@export_group("Stat Deltas")
@export var hp_delta: int = 0
@export var strength_delta: int = 0
@export var charisma_delta: int = 0
@export var stamina_delta: int = 0

@export_group("Combat Feature")
@export var ability: AbilityDefinition = null
@export var passive_id: StringName = &""
@export var passive_name: String = ""
@export var passive_description: String = ""

@export_group("Visual Assets")
@export var sprite_path: String = ""
@export var front_arm_sprite_path: String = ""
@export var sprite_texture: Texture2D = null
@export var front_arm_texture: Texture2D = null


func get_ability_id() -> StringName:
	return ability.ability_id if ability != null else &""


func is_valid() -> bool:
	if part_id == &"" or not DwarfSlots.is_valid_slot(slot):
		return false
	if slot == DwarfSlots.TORSO:
		return ability != null and ability.ability_id != &""
	return ability == null
