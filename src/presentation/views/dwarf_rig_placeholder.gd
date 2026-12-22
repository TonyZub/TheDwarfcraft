class_name DwarfPartPlaceholder
extends Node2D
## Векторная картунная заглушка одного слоя дварфа (DEC-001 + DEC-002).
## Рисует слой в точном пространстве холста 512x512 со смещением -joint_pos,
## так что заглушка полностью совпадает по геометрии со спрайтом art (#8).

const PART_LEGS: StringName = &"legs"
const PART_TORSO: StringName = &"torso"
const PART_HEAD: StringName = &"head"
const PART_FRONT_ARM: StringName = &"front_arm"

const OUTLINE_COLOR: Color = Color(0.08, 0.06, 0.09, 1.0)
const OUTLINE_WIDTH: float = 7.0

@export var part_kind: StringName = PART_TORSO:
	set(value):
		part_kind = value
		queue_redraw()

@export var joint_pos: Vector2 = Vector2(256.0, 376.0):
	set(value):
		joint_pos = value
		queue_redraw()

@export var tunic_color: Color = Color(0.24, 0.52, 0.72, 1.0):
	set(value):
		tunic_color = value
		queue_redraw()

@export var beard_color: Color = Color(0.84, 0.42, 0.16, 1.0):
	set(value):
		beard_color = value
		queue_redraw()

@export var metal_color: Color = Color(0.76, 0.80, 0.86, 1.0):
	set(value):
		metal_color = value
		queue_redraw()

@export var accent_color: Color = Color(0.95, 0.76, 0.26, 1.0):
	set(value):
		accent_color = value
		queue_redraw()

@export var skin_color: Color = Color(0.96, 0.78, 0.64, 1.0):
	set(value):
		skin_color = value
		queue_redraw()

@export var helmet_has_horns: bool = true:
	set(value):
		helmet_has_horns = value
		queue_redraw()


func _draw() -> void:
	match part_kind:
		PART_LEGS:
			_draw_legs()
		PART_TORSO:
			_draw_torso()
		PART_HEAD:
			_draw_head()
		PART_FRONT_ARM:
			_draw_front_arm()


func _p(x: float, y: float) -> Vector2:
	return Vector2(x, y) - joint_pos


func _poly(coords: Array[Vector2], fill: Color, width: float = OUTLINE_WIDTH) -> void:
	var pts: PackedVector2Array = PackedVector2Array()
	for v: Vector2 in coords:
		pts.append(v - joint_pos)
	draw_colored_polygon(pts, fill)
	if not pts.is_empty():
		var closed: PackedVector2Array = pts.duplicate()
		closed.append(pts[0])
		draw_polyline(closed, OUTLINE_COLOR, width, true)


func _fill_only(coords: Array[Vector2], fill: Color) -> void:
	var pts: PackedVector2Array = PackedVector2Array()
	for v: Vector2 in coords:
		pts.append(v - joint_pos)
	draw_colored_polygon(pts, fill)


func _draw_legs() -> void:
	var pants_dark: Color = tunic_color.darkened(0.45)
	var pants_mid: Color = tunic_color.darkened(0.28)
	var boot_color: Color = Color(0.32, 0.20, 0.14, 1.0)
	var boot_sole: Color = Color(0.18, 0.11, 0.08, 1.0)

	# Перехлёст таза выше waist (y=350..396)
	_poly([
		Vector2(194, 354), Vector2(318, 354), Vector2(322, 404), Vector2(190, 404),
	], pants_dark)

	# Дальняя (правая) нога и сапог
	_poly([
		Vector2(264, 384), Vector2(316, 384), Vector2(322, 434), Vector2(270, 434),
	], pants_dark)
	_poly([
		Vector2(268, 424), Vector2(328, 424), Vector2(356, 456), Vector2(352, 474), Vector2(266, 474),
	], boot_color.darkened(0.15))
	_fill_only([
		Vector2(270, 462), Vector2(350, 462), Vector2(348, 471), Vector2(270, 471),
	], boot_sole)

	# Ближняя (левая) нога и сапог
	_poly([
		Vector2(192, 384), Vector2(252, 384), Vector2(248, 434), Vector2(192, 434),
	], pants_mid)
	_poly([
		Vector2(188, 424), Vector2(252, 424), Vector2(280, 456), Vector2(276, 474), Vector2(186, 474),
	], boot_color)
	_fill_only([
		Vector2(190, 462), Vector2(274, 462), Vector2(272, 471), Vector2(190, 471),
	], boot_sole)


func _draw_torso() -> void:
	var tunic_shadow: Color = tunic_color.darkened(0.24)
	var belt_color: Color = Color(0.30, 0.18, 0.12, 1.0)

	# Дальняя рука (за торсом, часть torso.png по контракту #8)
	_poly([
		Vector2(304, 256), Vector2(344, 268), Vector2(354, 336), Vector2(314, 340),
	], tunic_shadow)
	draw_circle(_p(334, 344), 22.0, skin_color.darkened(0.12))
	draw_arc(_p(334, 344), 22.0, 0.0, TAU, 18, OUTLINE_COLOR, OUTLINE_WIDTH, true)

	# Основное бочкообразное туловище (перехлёст по шее y=218 и талии y=396)
	_poly([
		Vector2(204, 224), Vector2(308, 224),
		Vector2(334, 270), Vector2(328, 392),
		Vector2(184, 392), Vector2(178, 270),
	], tunic_color)

	# Плоский cel-shading на левом боку
	_fill_only([
		Vector2(186, 272), Vector2(228, 272), Vector2(226, 386), Vector2(190, 386),
	], tunic_shadow)

	# Нагрудная металлическая пластина / наплечная накладка
	_poly([
		Vector2(202, 232), Vector2(310, 232), Vector2(318, 286), Vector2(194, 286),
	], metal_color)

	# Широкий ремень и золотая пряжка
	_poly([
		Vector2(180, 344), Vector2(332, 344), Vector2(332, 378), Vector2(180, 378),
	], belt_color)
	_poly([
		Vector2(252, 338), Vector2(296, 338), Vector2(296, 382), Vector2(252, 382),
	], accent_color)
	_fill_only([
		Vector2(264, 350), Vector2(284, 350), Vector2(284, 370), Vector2(264, 370),
	], belt_color)


func _draw_head() -> void:
	var beard_shadow: Color = beard_color.darkened(0.22)
	var helmet_shadow: Color = metal_color.darkened(0.22)

	# Шея (перехлёст под воротник торса y=224..250)
	_poly([
		Vector2(224, 214), Vector2(288, 214), Vector2(292, 250), Vector2(220, 250),
	], skin_color.darkened(0.14))

	# Основа головы
	draw_circle(_p(258, 174), 68.0, skin_color)
	draw_arc(_p(258, 174), 68.0, 0.0, TAU, 28, OUTLINE_COLOR, OUTLINE_WIDTH, true)

	# Ухо (слева, со стороны затылка)
	draw_circle(_p(190, 176), 17.0, skin_color.darkened(0.08))
	draw_arc(_p(190, 176), 17.0, 0.0, TAU, 16, OUTLINE_COLOR, OUTLINE_WIDTH, true)

	# Пышная борода поверх нижней половины лица и груди
	_poly([
		Vector2(202, 186), Vector2(322, 186),
		Vector2(334, 234), Vector2(304, 284),
		Vector2(264, 294), Vector2(218, 276),
		Vector2(194, 232),
	], beard_color)
	_fill_only([
		Vector2(204, 210), Vector2(246, 210), Vector2(252, 284), Vector2(220, 270), Vector2(200, 232),
	], beard_shadow)

	# Усы
	_poly([
		Vector2(236, 184), Vector2(328, 178), Vector2(342, 202), Vector2(302, 212), Vector2(240, 202),
	], beard_color.lightened(0.10))

	# Суровые глаза и густые брови (смотрит вправо +X)
	draw_circle(_p(282, 160), 11.0, Color.WHITE)
	draw_arc(_p(282, 160), 11.0, 0.0, TAU, 14, OUTLINE_COLOR, 4.5, true)
	draw_circle(_p(286, 160), 5.0, OUTLINE_COLOR)

	draw_circle(_p(314, 160), 10.0, Color.WHITE)
	draw_arc(_p(314, 160), 10.0, 0.0, TAU, 14, OUTLINE_COLOR, 4.5, true)
	draw_circle(_p(318, 160), 4.5, OUTLINE_COLOR)

	# Брови
	_poly([
		Vector2(262, 138), Vector2(298, 146), Vector2(296, 156), Vector2(260, 150),
	], beard_color.darkened(0.10), 5.0)
	_poly([
		Vector2(302, 146), Vector2(330, 138), Vector2(332, 150), Vector2(304, 156),
	], beard_color.darkened(0.10), 5.0)

	# Выразительный крупный нос дварфа
	draw_circle(_p(306, 178), 18.0, Color(0.95, 0.66, 0.56, 1.0))
	draw_arc(_p(306, 178), 18.0, 0.0, TAU, 18, OUTLINE_COLOR, 5.5, true)

	# Шлем (купол + обод + рога/гребень для отличия бойцов)
	if helmet_has_horns:
		_poly([
			Vector2(186, 114), Vector2(150, 74), Vector2(174, 62), Vector2(212, 98),
		], Color(0.95, 0.91, 0.78, 1.0))
		_poly([
			Vector2(316, 108), Vector2(354, 72), Vector2(336, 58), Vector2(296, 94),
		], Color(0.95, 0.91, 0.78, 1.0))
	else:
		# Гребень на шлеме соперника
		_poly([
			Vector2(214, 100), Vector2(246, 52), Vector2(294, 58), Vector2(312, 104),
		], accent_color)

	_poly([
		Vector2(186, 142), Vector2(194, 102), Vector2(232, 80),
		Vector2(288, 80), Vector2(324, 104), Vector2(330, 142),
	], metal_color)
	_fill_only([
		Vector2(192, 136), Vector2(202, 106), Vector2(232, 86), Vector2(242, 136),
	], helmet_shadow)
	# Обод шлема
	_poly([
		Vector2(180, 128), Vector2(336, 128), Vector2(336, 146), Vector2(180, 146),
	], accent_color)


func _draw_front_arm() -> void:
	var sleeve_color: Color = tunic_color.lightened(0.08)
	var gauntlet_color: Color = metal_color.darkened(0.08)
	var knuckle_color: Color = accent_color

	# Округлённое плечо вокруг shoulder=(216, 268) для чистого поворота +/-45 deg
	draw_circle(_p(216, 268), 32.0, metal_color)
	draw_arc(_p(216, 268), 32.0, 0.0, TAU, 20, OUTLINE_COLOR, OUTLINE_WIDTH, true)

	# Рукав предплечья от плеча вперёд-вправо (DEC-006: тавернская рукопашка без топора в idle)
	_poly([
		Vector2(212, 250), Vector2(252, 254), Vector2(330, 290), Vector2(312, 330), Vector2(202, 294),
	], sleeve_color)

	# Латный наруч перед кулаком
	_poly([
		Vector2(296, 282), Vector2(336, 292), Vector2(326, 334), Vector2(286, 322),
	], gauntlet_color)

	# Мощный сжатый кулак / боевая перчатка вперёд (+X)
	_poly([
		Vector2(326, 284), Vector2(374, 286), Vector2(388, 314),
		Vector2(374, 344), Vector2(326, 338), Vector2(316, 312),
	], gauntlet_color.lightened(0.10))

	# Золотые заклёпки на костяшках кулака
	draw_circle(_p(370, 298), 7.5, knuckle_color)
	draw_arc(_p(370, 298), 7.5, 0.0, TAU, 12, OUTLINE_COLOR, 4.0, true)
	draw_circle(_p(376, 314), 7.5, knuckle_color)
	draw_arc(_p(376, 314), 7.5, 0.0, TAU, 12, OUTLINE_COLOR, 4.0, true)
	draw_circle(_p(370, 330), 7.5, knuckle_color)
	draw_arc(_p(370, 330), 7.5, 0.0, TAU, 12, OUTLINE_COLOR, 4.0, true)
