class_name ActionIcon
extends Control
## Векторная мини-иконка в стиле DEC-001 (плоский cel-shading + толстый чёрный контур).
## Не зависит от системных emoji-шрифтов — одинаково читаема на Windows, Web и Android.

const ICON_STRIKE: StringName = &"strike"
const ICON_GUARD: StringName = &"guard"
const ICON_TAUNT: StringName = &"taunt"
const ICON_PASS: StringName = &"pass"
const ICON_THROWING_AXE: StringName = &"throwing_axe"
const ICON_ALE_GULP: StringName = &"ale_gulp"
const ICON_STONE_STANCE: StringName = &"stone_stance"
const ICON_HEADBUTT: StringName = &"headbutt"
const ICON_ANCESTRAL_ROAST: StringName = &"ancestral_roast"
const ICON_RAGE: StringName = &"rage"
const ICON_STAMINA: StringName = &"stamina"
const ICON_HEAL: StringName = &"heal"
const ICON_PHYSICAL: StringName = &"physical"
const ICON_MENTAL: StringName = &"mental"
const ICON_PASSIVE: StringName = &"passive"

const OUTLINE_COLOR: Color = Color(0.08, 0.06, 0.09, 1.0)

@export var icon_kind: StringName = ICON_STRIKE:
	set(value):
		icon_kind = value
		queue_redraw()

@export var primary_color: Color = Color(0.92, 0.34, 0.24, 1.0):
	set(value):
		primary_color = value
		queue_redraw()

@export var accent_color: Color = Color(0.98, 0.85, 0.42, 1.0):
	set(value):
		accent_color = value
		queue_redraw()


static func create_for_kind(kind: StringName, icon_size: Vector2 = Vector2(36.0, 36.0)) -> ActionIcon:
	var icon: ActionIcon = ActionIcon.new()
	icon.custom_minimum_size = icon_size
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.set_kind_with_defaults(kind)
	return icon


func set_kind_with_defaults(kind: StringName) -> void:
	icon_kind = kind
	match kind:
		ICON_STRIKE, ICON_PHYSICAL:
			primary_color = Color(0.92, 0.35, 0.24, 1.0)
			accent_color = Color(0.98, 0.84, 0.56, 1.0)
		ICON_GUARD:
			primary_color = Color(0.25, 0.58, 0.88, 1.0)
			accent_color = Color(0.84, 0.90, 0.96, 1.0)
		ICON_TAUNT, ICON_MENTAL:
			primary_color = Color(0.74, 0.36, 0.86, 1.0)
			accent_color = Color(0.98, 0.86, 0.32, 1.0)
		ICON_THROWING_AXE:
			primary_color = Color(0.94, 0.52, 0.16, 1.0)
			accent_color = Color(0.95, 0.96, 0.98, 1.0)
		ICON_ALE_GULP:
			primary_color = Color(0.86, 0.58, 0.16, 1.0)
			accent_color = Color(0.98, 0.95, 0.84, 1.0)
		ICON_STONE_STANCE:
			primary_color = Color(0.46, 0.68, 0.78, 1.0)
			accent_color = Color(0.88, 0.95, 1.0, 1.0)
		ICON_HEADBUTT:
			primary_color = Color(0.88, 0.24, 0.22, 1.0)
			accent_color = Color(1.0, 0.86, 0.30, 1.0)
		ICON_ANCESTRAL_ROAST:
			primary_color = Color(0.95, 0.62, 0.16, 1.0)
			accent_color = Color(1.0, 0.92, 0.44, 1.0)
		ICON_RAGE:
			primary_color = Color(0.98, 0.42, 0.14, 1.0)
			accent_color = Color(1.0, 0.86, 0.28, 1.0)
		ICON_STAMINA:
			primary_color = Color(0.96, 0.74, 0.18, 1.0)
			accent_color = Color(1.0, 0.95, 0.65, 1.0)
		ICON_HEAL:
			primary_color = Color(0.28, 0.84, 0.44, 1.0)
			accent_color = Color(0.84, 1.0, 0.88, 1.0)
		ICON_PASSIVE:
			primary_color = Color(0.95, 0.78, 0.26, 1.0)
			accent_color = Color(1.0, 0.96, 0.72, 1.0)
		_:
			primary_color = Color(0.55, 0.55, 0.62, 1.0)
			accent_color = Color(0.84, 0.84, 0.88, 1.0)
	queue_redraw()


func _draw() -> void:
	var s: float = minf(size.x, size.y)
	if s <= 2.0:
		return
	var origin: Vector2 = (size - Vector2(s, s)) * 0.5
	var outline_w: float = clampf(s * 0.085, 2.0, 4.5)

	match icon_kind:
		ICON_STRIKE, ICON_PHYSICAL:
			_draw_fist(origin, s, outline_w)
		ICON_GUARD:
			_draw_shield(origin, s, outline_w)
		ICON_TAUNT, ICON_MENTAL:
			_draw_taunt_bubble(origin, s, outline_w)
		ICON_THROWING_AXE:
			_draw_axe(origin, s, outline_w)
		ICON_ALE_GULP:
			_draw_ale_mug(origin, s, outline_w)
		ICON_STONE_STANCE:
			_draw_stone_bastion(origin, s, outline_w)
		ICON_HEADBUTT:
			_draw_headbutt(origin, s, outline_w)
		ICON_ANCESTRAL_ROAST:
			_draw_war_horn(origin, s, outline_w)
		ICON_RAGE:
			_draw_flame(origin, s, outline_w)
		ICON_STAMINA:
			_draw_bolt(origin, s, outline_w)
		ICON_HEAL:
			_draw_heal_cross(origin, s, outline_w)
		ICON_PASSIVE:
			_draw_star(origin, s, outline_w)
		_:
			_draw_pass(origin, s, outline_w)


func _draw_poly_outlined(points: PackedVector2Array, fill_color: Color, outline_w: float) -> void:
	draw_colored_polygon(points, fill_color)
	var closed: PackedVector2Array = points.duplicate()
	if not closed.is_empty():
		closed.append(closed[0])
	draw_polyline(closed, OUTLINE_COLOR, outline_w, true)


func _draw_fist(o: Vector2, s: float, ow: float) -> void:
	# Боевая перчатка / сжатый кулак (DEC-006: тавернская рукопашка)
	var cuff: PackedVector2Array = PackedVector2Array([
		o + Vector2(0.14, 0.62) * s,
		o + Vector2(0.42, 0.86) * s,
		o + Vector2(0.28, 0.94) * s,
		o + Vector2(0.06, 0.72) * s,
	])
	_draw_poly_outlined(cuff, Color(0.56, 0.62, 0.70, 1.0), ow)

	var palm: PackedVector2Array = PackedVector2Array([
		o + Vector2(0.18, 0.54) * s,
		o + Vector2(0.42, 0.22) * s,
		o + Vector2(0.76, 0.18) * s,
		o + Vector2(0.90, 0.42) * s,
		o + Vector2(0.76, 0.74) * s,
		o + Vector2(0.44, 0.82) * s,
	])
	_draw_poly_outlined(palm, primary_color, ow)

	# Костяшки перчатки
	var knuckles: PackedVector2Array = PackedVector2Array([
		o + Vector2(0.46, 0.26) * s,
		o + Vector2(0.74, 0.23) * s,
		o + Vector2(0.84, 0.40) * s,
		o + Vector2(0.54, 0.44) * s,
	])
	_draw_poly_outlined(knuckles, accent_color, ow * 0.75)

	# Линии пальцев
	draw_line(o + Vector2(0.56, 0.24) * s, o + Vector2(0.64, 0.42) * s, OUTLINE_COLOR, ow * 0.7, true)
	draw_line(o + Vector2(0.66, 0.23) * s, o + Vector2(0.74, 0.41) * s, OUTLINE_COLOR, ow * 0.7, true)


func _draw_axe(o: Vector2, s: float, ow: float) -> void:
	# Метательный топор
	var handle: PackedVector2Array = PackedVector2Array([
		o + Vector2(0.16, 0.84) * s,
		o + Vector2(0.26, 0.90) * s,
		o + Vector2(0.80, 0.24) * s,
		o + Vector2(0.70, 0.18) * s,
	])
	_draw_poly_outlined(handle, Color(0.58, 0.36, 0.18, 1.0), ow)

	var blade: PackedVector2Array = PackedVector2Array([
		o + Vector2(0.36, 0.14) * s,
		o + Vector2(0.66, 0.12) * s,
		o + Vector2(0.88, 0.34) * s,
		o + Vector2(0.86, 0.62) * s,
		o + Vector2(0.62, 0.52) * s,
		o + Vector2(0.52, 0.36) * s,
		o + Vector2(0.30, 0.38) * s,
	])
	_draw_poly_outlined(blade, primary_color, ow)

	var shine: PackedVector2Array = PackedVector2Array([
		o + Vector2(0.67, 0.18) * s,
		o + Vector2(0.82, 0.36) * s,
		o + Vector2(0.80, 0.54) * s,
		o + Vector2(0.71, 0.46) * s,
	])
	draw_colored_polygon(shine, accent_color)


func _draw_ale_mug(o: Vector2, s: float, ow: float) -> void:
	# Ручка кружки
	var handle: PackedVector2Array = PackedVector2Array([
		o + Vector2(0.68, 0.42) * s,
		o + Vector2(0.90, 0.42) * s,
		o + Vector2(0.90, 0.76) * s,
		o + Vector2(0.68, 0.76) * s,
		o + Vector2(0.68, 0.66) * s,
		o + Vector2(0.80, 0.66) * s,
		o + Vector2(0.80, 0.52) * s,
		o + Vector2(0.68, 0.52) * s,
	])
	_draw_poly_outlined(handle, Color(0.46, 0.30, 0.16, 1.0), ow * 0.85)

	# Дубовая кружка
	var mug: PackedVector2Array = PackedVector2Array([
		o + Vector2(0.20, 0.34) * s,
		o + Vector2(0.72, 0.34) * s,
		o + Vector2(0.68, 0.88) * s,
		o + Vector2(0.24, 0.88) * s,
	])
	_draw_poly_outlined(mug, primary_color, ow)

	# Обруч кружки
	var band: PackedVector2Array = PackedVector2Array([
		o + Vector2(0.22, 0.62) * s,
		o + Vector2(0.70, 0.62) * s,
		o + Vector2(0.69, 0.72) * s,
		o + Vector2(0.23, 0.72) * s,
	])
	_draw_poly_outlined(band, Color(0.62, 0.66, 0.72, 1.0), ow * 0.7)

	# Шапка пены
	var foam: PackedVector2Array = PackedVector2Array([
		o + Vector2(0.16, 0.36) * s,
		o + Vector2(0.22, 0.18) * s,
		o + Vector2(0.40, 0.14) * s,
		o + Vector2(0.56, 0.16) * s,
		o + Vector2(0.74, 0.24) * s,
		o + Vector2(0.74, 0.38) * s,
		o + Vector2(0.56, 0.44) * s,
		o + Vector2(0.48, 0.36) * s,
		o + Vector2(0.32, 0.42) * s,
	])
	_draw_poly_outlined(foam, accent_color, ow * 0.9)


func _draw_stone_bastion(o: Vector2, s: float, ow: float) -> void:
	# Тяжёлый каменный ромбовидный бастион (Каменная стойка)
	var rock: PackedVector2Array = PackedVector2Array([
		o + Vector2(0.50, 0.08) * s,
		o + Vector2(0.86, 0.28) * s,
		o + Vector2(0.86, 0.72) * s,
		o + Vector2(0.50, 0.92) * s,
		o + Vector2(0.14, 0.72) * s,
		o + Vector2(0.14, 0.28) * s,
	])
	_draw_poly_outlined(rock, primary_color, ow)

	var facet: PackedVector2Array = PackedVector2Array([
		o + Vector2(0.50, 0.20) * s,
		o + Vector2(0.74, 0.34) * s,
		o + Vector2(0.74, 0.66) * s,
		o + Vector2(0.50, 0.80) * s,
		o + Vector2(0.26, 0.66) * s,
		o + Vector2(0.26, 0.34) * s,
	])
	_draw_poly_outlined(facet, accent_color * Color(1.0, 1.0, 1.0, 0.72), ow * 0.75)

	draw_line(o + Vector2(0.50, 0.22) * s, o + Vector2(0.50, 0.78) * s, OUTLINE_COLOR, ow * 0.7, true)
	draw_line(o + Vector2(0.28, 0.50) * s, o + Vector2(0.72, 0.50) * s, OUTLINE_COLOR, ow * 0.7, true)


func _draw_headbutt(o: Vector2, s: float, ow: float) -> void:
	# Таран головой: наклонённый боевой шлем + яркие искры столкновения впереди
	var dome: PackedVector2Array = PackedVector2Array([
		o + Vector2(0.10, 0.66) * s,
		o + Vector2(0.14, 0.36) * s,
		o + Vector2(0.32, 0.20) * s,
		o + Vector2(0.56, 0.22) * s,
		o + Vector2(0.70, 0.44) * s,
		o + Vector2(0.60, 0.72) * s,
		o + Vector2(0.26, 0.78) * s,
	])
	_draw_poly_outlined(dome, primary_color, ow)

	var brow_band: PackedVector2Array = PackedVector2Array([
		o + Vector2(0.14, 0.56) * s,
		o + Vector2(0.66, 0.44) * s,
		o + Vector2(0.63, 0.58) * s,
		o + Vector2(0.18, 0.68) * s,
	])
	_draw_poly_outlined(brow_band, Color(0.62, 0.68, 0.76, 1.0), ow * 0.75)

	# Звезда-удар прямо у лба
	var spark: PackedVector2Array = PackedVector2Array([
		o + Vector2(0.76, 0.14) * s,
		o + Vector2(0.80, 0.34) * s,
		o + Vector2(0.94, 0.38) * s,
		o + Vector2(0.82, 0.50) * s,
		o + Vector2(0.90, 0.68) * s,
		o + Vector2(0.74, 0.58) * s,
		o + Vector2(0.64, 0.44) * s,
		o + Vector2(0.72, 0.34) * s,
	])
	_draw_poly_outlined(spark, accent_color, ow * 0.7)


func _draw_war_horn(o: Vector2, s: float, ow: float) -> void:
	# Боевой рог скальда + 2 огненно-золотые звуковые волны
	var horn: PackedVector2Array = PackedVector2Array([
		o + Vector2(0.10, 0.72) * s,
		o + Vector2(0.26, 0.62) * s,
		o + Vector2(0.42, 0.42) * s,
		o + Vector2(0.56, 0.18) * s,
		o + Vector2(0.66, 0.56) * s,
		o + Vector2(0.42, 0.76) * s,
		o + Vector2(0.18, 0.84) * s,
	])
	_draw_poly_outlined(horn, primary_color, ow)

	var rim: PackedVector2Array = PackedVector2Array([
		o + Vector2(0.52, 0.20) * s,
		o + Vector2(0.60, 0.18) * s,
		o + Vector2(0.70, 0.56) * s,
		o + Vector2(0.62, 0.58) * s,
	])
	_draw_poly_outlined(rim, accent_color, ow * 0.75)

	# Звуковые дуги
	var wave_center: Vector2 = o + Vector2(0.58, 0.38) * s
	draw_arc(wave_center, s * 0.22, -0.65, 0.65, 10, accent_color, ow * 1.15, true)
	draw_arc(wave_center, s * 0.34, -0.75, 0.75, 12, Color(0.96, 0.42, 0.84, 1.0), ow * 1.0, true)


func _draw_shield(o: Vector2, s: float, ow: float) -> void:
	var shield: PackedVector2Array = PackedVector2Array([
		o + Vector2(0.50, 0.10) * s,
		o + Vector2(0.86, 0.22) * s,
		o + Vector2(0.80, 0.62) * s,
		o + Vector2(0.50, 0.92) * s,
		o + Vector2(0.20, 0.62) * s,
		o + Vector2(0.14, 0.22) * s,
	])
	_draw_poly_outlined(shield, primary_color, ow)

	var inner: PackedVector2Array = PackedVector2Array([
		o + Vector2(0.50, 0.22) * s,
		o + Vector2(0.74, 0.30) * s,
		o + Vector2(0.69, 0.58) * s,
		o + Vector2(0.50, 0.78) * s,
		o + Vector2(0.31, 0.58) * s,
		o + Vector2(0.26, 0.30) * s,
	])
	draw_colored_polygon(inner, accent_color * Color(1.0, 1.0, 1.0, 0.38))
	draw_circle(o + Vector2(0.50, 0.48) * s, s * 0.12, accent_color)
	draw_arc(o + Vector2(0.50, 0.48) * s, s * 0.12, 0.0, TAU, 16, OUTLINE_COLOR, ow * 0.85, true)


func _draw_taunt_bubble(o: Vector2, s: float, ow: float) -> void:
	var bubble: PackedVector2Array = PackedVector2Array([
		o + Vector2(0.14, 0.30) * s,
		o + Vector2(0.30, 0.14) * s,
		o + Vector2(0.52, 0.20) * s,
		o + Vector2(0.74, 0.12) * s,
		o + Vector2(0.88, 0.32) * s,
		o + Vector2(0.84, 0.58) * s,
		o + Vector2(0.64, 0.68) * s,
		o + Vector2(0.42, 0.68) * s,
		o + Vector2(0.22, 0.88) * s,
		o + Vector2(0.26, 0.64) * s,
		o + Vector2(0.12, 0.52) * s,
	])
	_draw_poly_outlined(bubble, primary_color, ow)

	var bar: PackedVector2Array = PackedVector2Array([
		o + Vector2(0.45, 0.26) * s,
		o + Vector2(0.57, 0.26) * s,
		o + Vector2(0.55, 0.48) * s,
		o + Vector2(0.47, 0.48) * s,
	])
	_draw_poly_outlined(bar, accent_color, ow * 0.7)
	draw_circle(o + Vector2(0.51, 0.58) * s, s * 0.055, accent_color)
	draw_arc(o + Vector2(0.51, 0.58) * s, s * 0.055, 0.0, TAU, 12, OUTLINE_COLOR, ow * 0.65, true)


func _draw_flame(o: Vector2, s: float, ow: float) -> void:
	var outer: PackedVector2Array = PackedVector2Array([
		o + Vector2(0.50, 0.08) * s,
		o + Vector2(0.68, 0.32) * s,
		o + Vector2(0.82, 0.48) * s,
		o + Vector2(0.76, 0.78) * s,
		o + Vector2(0.50, 0.92) * s,
		o + Vector2(0.24, 0.78) * s,
		o + Vector2(0.18, 0.48) * s,
		o + Vector2(0.36, 0.34) * s,
	])
	_draw_poly_outlined(outer, primary_color, ow)
	var inner: PackedVector2Array = PackedVector2Array([
		o + Vector2(0.50, 0.38) * s,
		o + Vector2(0.66, 0.62) * s,
		o + Vector2(0.50, 0.84) * s,
		o + Vector2(0.34, 0.62) * s,
	])
	draw_colored_polygon(inner, accent_color)


func _draw_bolt(o: Vector2, s: float, ow: float) -> void:
	var bolt: PackedVector2Array = PackedVector2Array([
		o + Vector2(0.58, 0.08) * s,
		o + Vector2(0.24, 0.54) * s,
		o + Vector2(0.48, 0.54) * s,
		o + Vector2(0.38, 0.92) * s,
		o + Vector2(0.76, 0.44) * s,
		o + Vector2(0.52, 0.44) * s,
	])
	_draw_poly_outlined(bolt, primary_color, ow)


func _draw_heal_cross(o: Vector2, s: float, ow: float) -> void:
	var cross: PackedVector2Array = PackedVector2Array([
		o + Vector2(0.36, 0.14) * s,
		o + Vector2(0.64, 0.14) * s,
		o + Vector2(0.64, 0.36) * s,
		o + Vector2(0.86, 0.36) * s,
		o + Vector2(0.86, 0.64) * s,
		o + Vector2(0.64, 0.64) * s,
		o + Vector2(0.64, 0.86) * s,
		o + Vector2(0.36, 0.86) * s,
		o + Vector2(0.36, 0.64) * s,
		o + Vector2(0.14, 0.64) * s,
		o + Vector2(0.14, 0.36) * s,
		o + Vector2(0.36, 0.36) * s,
	])
	_draw_poly_outlined(cross, primary_color, ow)


func _draw_star(o: Vector2, s: float, ow: float) -> void:
	var pts: PackedVector2Array = PackedVector2Array()
	var center: Vector2 = o + Vector2(0.5, 0.5) * s
	for i: int in range(8):
		var angle: float = -PI * 0.5 + float(i) * (TAU / 8.0)
		var r: float = s * (0.42 if (i % 2 == 0) else 0.18)
		pts.append(center + Vector2(cos(angle), sin(angle)) * r)
	_draw_poly_outlined(pts, primary_color, ow)


func _draw_pass(o: Vector2, s: float, ow: float) -> void:
	var center: Vector2 = o + Vector2(0.5, 0.5) * s
	var radius: float = s * 0.36
	draw_circle(center, radius, primary_color)
	draw_arc(center, radius, 0.0, TAU, 24, OUTLINE_COLOR, ow, true)
	draw_line(
		o + Vector2(0.30, 0.50) * s,
		o + Vector2(0.70, 0.50) * s,
		accent_color,
		ow * 1.3,
		true
	)
