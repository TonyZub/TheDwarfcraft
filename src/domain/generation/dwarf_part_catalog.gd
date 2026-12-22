class_name DwarfPartCatalog
extends Resource
## Явный реестр частей тела дварфа для Этапа 2 (без DirAccess в runtime, Web/APK ready).

@export var heads: Array[DwarfPartDefinition] = []
@export var torsos: Array[DwarfPartDefinition] = []
@export var legs: Array[DwarfPartDefinition] = []
@export var base_names: PackedStringArray = PackedStringArray([
	"Торвальд", "Брин", "Гримнир", "Дургин",
	"Хальвор", "Борин", "Снорри", "Ульфрик",
	"Рагнар", "Кнуд", "Фрости", "Бруни",
	"Трод", "Харальд", "Скильд", "Гуннар",
])


func get_parts_for_slot(slot: StringName) -> Array[DwarfPartDefinition]:
	match slot:
		DwarfSlots.HEAD:
			return heads
		DwarfSlots.TORSO:
			return torsos
		DwarfSlots.LEGS:
			return legs
		_:
			return []


func find_part(part_id: StringName) -> DwarfPartDefinition:
	if part_id == &"":
		return null
	for part: DwarfPartDefinition in heads:
		if part != null and part.part_id == part_id:
			return part
	for part: DwarfPartDefinition in torsos:
		if part != null and part.part_id == part_id:
			return part
	for part: DwarfPartDefinition in legs:
		if part != null and part.part_id == part_id:
			return part
	return null


func is_complete() -> bool:
	if heads.is_empty() or torsos.is_empty() or legs.is_empty():
		return false
	for part: DwarfPartDefinition in heads:
		if part == null or not part.is_valid() or part.slot != DwarfSlots.HEAD:
			return false
	for part: DwarfPartDefinition in torsos:
		if part == null or not part.is_valid() or part.slot != DwarfSlots.TORSO:
			return false
	for part: DwarfPartDefinition in legs:
		if part == null or not part.is_valid() or part.slot != DwarfSlots.LEGS:
			return false
	return true


## Собирает канонический каталог 3x3x3 из docs/gdd/stage2-parts-catalog.md в памяти
## (для юнит-тестов и headless-симулятора без зависимости от .tres файлов).
static func create_default_stage2_catalog(config: BalanceConfig = null) -> DwarfPartCatalog:
	var cfg: BalanceConfig = config if config != null else BalanceConfig.new()
	var catalog: DwarfPartCatalog = DwarfPartCatalog.new()

	var axe: AbilityDefinition = cfg.get_ability_definition(CombatActions.THROWING_AXE)
	var ale: AbilityDefinition = cfg.get_ability_definition(CombatActions.ALE_GULP)
	var stone: AbilityDefinition = cfg.get_ability_definition(CombatActions.STONE_STANCE)

	catalog.heads = [
		_make_part(
			&"head_bucket", DwarfSlots.HEAD, "Ведро на голове",
			PackedStringArray(["Ведроголовый", "Медный Лоб"]),
			"Помятое ведро гасит обиды",
			4, 0, -2, 0,
			null,
			CombatPassives.THICK_SKULL, "Толстолобый", "-2 входящего мент. урона (мин. 1)",
			"res://assets/dwarves/parts/head/head_bucket.png", ""
		),
		_make_part(
			&"head_bard", DwarfSlots.HEAD, "Хмельной бард",
			PackedStringArray(["Острослов", "Краснобай"]),
			"Ядовитая шутка заряжает куражом",
			-4, 0, 2, 0,
			null,
			CombatPassives.HECKLER_MOMENTUM, "Кураж заводилы", "+5 SP за чистую насмешку",
			"res://assets/dwarves/parts/head/head_bard.png", ""
		),
		_make_part(
			&"head_horned", DwarfSlots.HEAD, "Рогатый забияка",
			PackedStringArray(["Рогатый", "Твёрдолоб"]),
			"В лобовом размене бьёт сильнее",
			0, 0, 0, 0,
			null,
			CombatPassives.RAM_CLASH, "Лоб в лоб", "+3 физ. урона при размене Ударов",
			"res://assets/dwarves/parts/head/head_horned.png", ""
		),
	]

	catalog.torsos = [
		_make_part(
			&"torso_blacksmith", DwarfSlots.TORSO, "Кузнец-костолом",
			PackedStringArray(["Костолом", "Железный Кулак"]),
			"Силовой пробиватель Защиты",
			-4, 2, 0, 0,
			axe,
			&"", "", "",
			"res://assets/dwarves/parts/torso/torso_blacksmith_torso.png",
			"res://assets/dwarves/parts/torso/torso_blacksmith_front_arm.png"
		),
		_make_part(
			&"torso_brewer", DwarfSlots.TORSO, "Пивовар",
			PackedStringArray(["Пивовар", "Хмельной"]),
			"Ресурсный темповик с кружкой эля",
			-4, 0, 0, 10,
			ale,
			&"", "", "",
			"res://assets/dwarves/parts/torso/torso_brewer_torso.png",
			"res://assets/dwarves/parts/torso/torso_brewer_front_arm.png"
		),
		_make_part(
			&"torso_bouncer", DwarfSlots.TORSO, "Вышибала",
			PackedStringArray(["Вышибала", "Бочкопуз"]),
			"Живучий защитник в бочке-кирасе",
			4, -2, 0, 0,
			stone,
			&"", "", "",
			"res://assets/dwarves/parts/torso/torso_bouncer_torso.png",
			"res://assets/dwarves/parts/torso/torso_bouncer_front_arm.png"
		),
	]

	catalog.legs = [
		_make_part(
			&"legs_iron_boots", DwarfSlots.LEGS, "Кованые сапоги",
			PackedStringArray(["Железнопят", "Тяжелоступ"]),
			"Усиленная контратака Защиты",
			4, 0, 0, -5,
			null,
			CombatPassives.IRON_STANCE, "Железная стойка", "+2 урона контратаки Защиты",
			"res://assets/dwarves/parts/legs/legs_iron_boots.png", ""
		),
		_make_part(
			&"legs_slippers", DwarfSlots.LEGS, "Тавернские тапки",
			PackedStringArray(["В Тапках", "Домосед"]),
			"Бодрый старт с лишними SP",
			-4, 0, 0, 10,
			null,
			CombatPassives.SECOND_WIND, "Лёгкий шаг", "+10 стартового SP в начале дуэли",
			"res://assets/dwarves/parts/legs/legs_slippers.png", ""
		),
		_make_part(
			&"legs_pegleg", DwarfSlots.LEGS, "Штаны с деревяшкой",
			PackedStringArray(["Деревяшка", "Одноногий"]),
			"Дополнительный SP за удачный блок",
			0, 0, 0, 0,
			null,
			CombatPassives.STEADY_PEG, "Упор на деревяшку", "+4 SP сверх бонуса блока",
			"res://assets/dwarves/parts/legs/legs_pegleg.png", ""
		),
	]

	return catalog


static func _make_part(
	p_part_id: StringName,
	p_slot: StringName,
	p_display_name: String,
	p_nicknames: PackedStringArray,
	p_description: String,
	p_hp_delta: int,
	p_strength_delta: int,
	p_charisma_delta: int,
	p_stamina_delta: int,
	p_ability: AbilityDefinition,
	p_passive_id: StringName,
	p_passive_name: String,
	p_passive_description: String,
	p_sprite_path: String,
	p_front_arm_sprite_path: String
) -> DwarfPartDefinition:
	var part: DwarfPartDefinition = DwarfPartDefinition.new()
	part.part_id = p_part_id
	part.slot = p_slot
	part.display_name = p_display_name
	part.nicknames = p_nicknames
	part.description = p_description
	part.hp_delta = p_hp_delta
	part.strength_delta = p_strength_delta
	part.charisma_delta = p_charisma_delta
	part.stamina_delta = p_stamina_delta
	part.ability = p_ability
	part.passive_id = p_passive_id
	part.passive_name = p_passive_name
	part.passive_description = p_passive_description
	part.sprite_path = p_sprite_path
	part.front_arm_sprite_path = p_front_arm_sprite_path
	return part
