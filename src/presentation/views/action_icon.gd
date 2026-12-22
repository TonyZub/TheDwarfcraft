class_name ActionIcon
extends Control
## Векторная мини-иконка в стиле DEC-001 (плоский cel-shading + толстый чёрный контур).
## Не зависит от системных emoji-шрифтов — одинаково читаема на Windows, Web и Android.

const ICON_STRIKE: StringName = &"strike"
const ICON_GUARD: StringName = &"guard"
const ICON_TAUNT: StringName = &"taunt"
const ICON_PASS: StringName = &"pass"
const ICON_RAGE: StringName = &"rage"
const ICON_STAMINA: StringName = &"stamina"
const ICON_PHYSICAL: StringName = &"physical"
const ICON_MENTAL: StringName = &"mental"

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
			primary_color = Color(0.92, 0.33, 0.24, 1.0)
			accent_color = Color(0.96, 0.86, 0.56, 1.0)
		ICON_GUARD:
			primary_color = Color(0.25, 0.58, 0.88, 1.0)
			accent_color = Color(0.84, 0.90, 0.96, 1.0)
		ICON_TAUNT, ICON_MENTAL:
			primary_color = Color(0.74, 0.36, 0.86, 1.0)
			accent_color = Color(0.98, 0.86, 0.32, 1.0)
		ICON_RAGE:
			primary_color = Color(0.98, 0.42, 0.14, 1.0)
			accent_color = Color(1.0, 0.86, 0.28, 1.0)
		ICON_STAMINA:
			primary_color = Color(0.96, 0.74, 0.18, 1.0)
			accent_color = Color(1.0, 0.95, 0.65, 1.0)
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
			_draw_axe(origin, s, outline_w)
		ICON_GUARD:
			_draw_shield(origin, s, outline_w)
		ICON_TAUNT, ICON_MENTAL:
			_draw_taunt_bubble(origin, s, outline_w)
		ICON_RAGE:
			_draw_flame(origin, s, outline_w)
		ICON_STAMINA:
			_draw_bolt(origin, s, outline_w)
		_:
			_draw_pass(origin, s, outline_w)


func _draw_poly_outlined(points: PackedVector2Array, fill_color: Color, outline_w: float) -> void:
	draw_colored_polygon(points, fill_color)
	var closed: PackedVector2Array = points.duplicate()
	if not closed.is_empty():
		closed.append(closed[0])
	draw_polyline(closed, OUTLINE_COLOR, outline_w, true)


func _draw_axe(o: Vector2, s: float, ow: float) -> void:
	# Рукоять по диагонали
	var handle: PackedVector2Array = PackedVector2Array([
		o + Vector2(0.18, 0.84) * s,
		o + Vector2(0.27, 0.90) * s,
		o + Vector2(0.80, 0.26) * s,
		o + Vector2(0.71, 0.20) * s,
	])
	_draw_poly_outlined(handle, Color(0.58, 0.36, 0.18, 1.0), ow)

	# Двойное лезвие боевого топора
	var blade: PackedVector2Array = PackedVector2Array([
		o + Vector2(0.36, 0.16) * s,
		o + Vector2(0.66, 0.14) * s,
		o + Vector2(0.88, 0.34) * s,
		o + Vector2(0.86, 0.60) * s,
		o + Vector2(0.62, 0.52) * s,
		o + Vector2(0.52, 0.36) * s,
		o + Vector2(0.30, 0.38) * s,
	])
	_draw_poly_outlined(blade, primary_color, ow)

	# Блик на лезвии
	var shine: PackedVector2Array = PackedVector2Array([
		o + Vector2(0.67, 0.20) * s,
		o + Vector2(0.82, 0.36) * s,
		o + Vector2(0.80, 0.52) * s,
		o + Vector2(0.71, 0.45) * s,
	])
	draw_colored_polygon(shine, accent_color)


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

	# Центральный умбон и полоса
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
	# Зубчатое облачко насмешки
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

	# Восклицательный знак внутри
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
