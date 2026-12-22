class_name DwarfView
extends Node2D
## 4-слойный модульный риг дварфа Core Lab (DEC-001, DEC-002).
## Координаты суставов синхронизированы с art (#8) на холсте 512x512:
##   feet=(256, 472), waist=(256, 376), neck=(256, 232), shoulder=(216, 268).
## Любой спрайт 512x512 подставляется в Sprite2D без ручной калибровки (centered=false, offset=-joint).
## VFXRoot находится вне BodyRig и никогда не зеркалится.

const CANVAS_SIZE: Vector2 = Vector2(512.0, 512.0)
const JOINT_FEET: Vector2 = Vector2(256.0, 472.0)
const JOINT_WAIST: Vector2 = Vector2(256.0, 376.0)
const JOINT_NECK: Vector2 = Vector2(256.0, 232.0)
const JOINT_SHOULDER: Vector2 = Vector2(216.0, 268.0)

const TORSO_LOCAL_POS: Vector2 = JOINT_WAIST - JOINT_FEET       # (0, -96)
const HEAD_LOCAL_POS: Vector2 = JOINT_NECK - JOINT_WAIST        # (0, -144)
const FRONT_ARM_LOCAL_POS: Vector2 = JOINT_SHOULDER - JOINT_WAIST # (-40, -108)

const ANIM_IDLE: StringName = &"idle"
const ANIM_STRIKE: StringName = &"strike"
const ANIM_GUARD: StringName = &"guard"
const ANIM_TAUNT: StringName = &"taunt"
const ANIM_HIT_PHYS: StringName = &"hit_phys"
const ANIM_HIT_MENTAL: StringName = &"hit_mental"
const ANIM_PASS: StringName = &"pass"
const ANIM_VICTORY: StringName = &"victory"
const ANIM_DEFEAT: StringName = &"defeat"

@onready var _ground_shadow: Polygon2D = $GroundShadow
@onready var _body_rig: Node2D = $BodyRig
@onready var _legs_pivot: Node2D = $BodyRig/LegsPivot
@onready var _legs_sprite: Sprite2D = $BodyRig/LegsPivot/LegsSprite
@onready var _legs_placeholder: DwarfPartPlaceholder = $BodyRig/LegsPivot/LegsPlaceholder
@onready var _torso_pivot: Node2D = $BodyRig/TorsoPivot
@onready var _torso_sprite: Sprite2D = $BodyRig/TorsoPivot/TorsoSprite
@onready var _torso_placeholder: DwarfPartPlaceholder = $BodyRig/TorsoPivot/TorsoPlaceholder
@onready var _head_pivot: Node2D = $BodyRig/TorsoPivot/HeadPivot
@onready var _head_sprite: Sprite2D = $BodyRig/TorsoPivot/HeadPivot/HeadSprite
@onready var _head_placeholder: DwarfPartPlaceholder = $BodyRig/TorsoPivot/HeadPivot/HeadPlaceholder
@onready var _front_arm_pivot: Node2D = $BodyRig/TorsoPivot/FrontArmPivot
@onready var _front_arm_sprite: Sprite2D = $BodyRig/TorsoPivot/FrontArmPivot/FrontArmSprite
@onready var _front_arm_placeholder: DwarfPartPlaceholder = $BodyRig/TorsoPivot/FrontArmPivot/FrontArmPlaceholder
@onready var _vfx_root: Node2D = $VFXRoot
@onready var _overhead_anchor: Marker2D = $VFXRoot/OverheadAnchor
@onready var _center_anchor: Marker2D = $VFXRoot/CenterAnchor

var _facing_sign: float = 1.0
var _idle_tween: Tween = null
var _action_tween: Tween = null
var _flash_tween: Tween = null
var _is_defeated: bool = false


func _ready() -> void:
	_sync_rig_geometry()
	_refresh_placeholder_visibility()
	start_idle()


func _exit_tree() -> void:
	_kill_all_tweens()


func set_facing_right(facing_right: bool) -> void:
	_facing_sign = 1.0 if facing_right else -1.0
	if _body_rig != null:
		_body_rig.scale = Vector2(_facing_sign, 1.0)


func configure_palette(
	tunic_color: Color,
	beard_color: Color,
	accent_color: Color,
	metal_color: Color,
	helmet_has_horns: bool
) -> void:
	var parts: Array[DwarfPartPlaceholder] = [
		_legs_placeholder,
		_torso_placeholder,
		_head_placeholder,
		_front_arm_placeholder,
	]
	for part: DwarfPartPlaceholder in parts:
		if part == null:
			continue
		part.tunic_color = tunic_color
		part.beard_color = beard_color
		part.accent_color = accent_color
		part.metal_color = metal_color
		part.helmet_has_horns = helmet_has_horns


func set_part_textures(
	legs_tex: Texture2D,
	torso_tex: Texture2D,
	head_tex: Texture2D,
	front_arm_tex: Texture2D
) -> void:
	if _legs_sprite != null:
		_legs_sprite.texture = legs_tex
	if _torso_sprite != null:
		_torso_sprite.texture = torso_tex
	if _head_sprite != null:
		_head_sprite.texture = head_tex
	if _front_arm_sprite != null:
		_front_arm_sprite.texture = front_arm_tex
	_refresh_placeholder_visibility()


func clear_vfx() -> void:
	_clear_transient_vfx()


func reset_to_idle() -> void:
	_is_defeated = false
	_kill_all_tweens()
	_reset_pose()
	_clear_transient_vfx()
	start_idle()


func start_idle() -> void:
	if _is_defeated or not is_inside_tree():
		return
	_kill_idle_tween()
	if _torso_pivot == null or _head_pivot == null or _front_arm_pivot == null:
		return

	_idle_tween = create_tween()
	var _loop_ref: Tween = _idle_tween.set_loops()
	var _t1: PropertyTweener = _idle_tween.tween_property(_torso_pivot, "position:y", TORSO_LOCAL_POS.y + 4.0, 0.55).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	var _t2: PropertyTweener = _idle_tween.parallel().tween_property(_head_pivot, "rotation_degrees", 2.5, 0.55).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	var _t3: PropertyTweener = _idle_tween.parallel().tween_property(_front_arm_pivot, "rotation_degrees", 4.0, 0.55).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	var _t4: PropertyTweener = _idle_tween.tween_property(_torso_pivot, "position:y", TORSO_LOCAL_POS.y - 2.0, 0.55).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	var _t5: PropertyTweener = _idle_tween.parallel().tween_property(_head_pivot, "rotation_degrees", -2.0, 0.55).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	var _t6: PropertyTweener = _idle_tween.parallel().tween_property(_front_arm_pivot, "rotation_degrees", -3.0, 0.55).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func play_animation(anim_name: StringName) -> float:
	if not is_inside_tree() or _body_rig == null:
		return 0.0

	_kill_idle_tween()
	_kill_action_tween()
	_reset_pose()

	match anim_name:
		ANIM_STRIKE:
			return _play_strike()
		ANIM_GUARD:
			return _play_guard()
		ANIM_TAUNT:
			return _play_taunt()
		ANIM_HIT_PHYS:
			return _play_hit_phys()
		ANIM_HIT_MENTAL:
			return _play_hit_mental()
		ANIM_PASS:
			return _play_pass()
		ANIM_VICTORY:
			return _play_victory()
		ANIM_DEFEAT:
			return _play_defeat()
		_:
			start_idle()
			return 0.0


func play_round_exchange(
	action_id: StringName,
	took_phys: bool,
	took_mental: bool,
	was_interrupted: bool
) -> float:
	if not is_inside_tree():
		return 0.0

	if was_interrupted and took_phys:
		# Короткая попытка насмешки, затем резкое прерывание физическим ударом.
		_kill_idle_tween()
		_kill_action_tween()
		_reset_pose()
		_action_tween = create_tween()
		var _a1: PropertyTweener = _action_tween.tween_property(_head_pivot, "rotation_degrees", -18.0, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		var _a2: PropertyTweener = _action_tween.parallel().tween_property(_front_arm_pivot, "rotation_degrees", -45.0, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		var _c1: CallbackTweener = _action_tween.tween_callback(func() -> void:
			show_impact_flash(Color(1.0, 0.36, 0.28, 1.0))
		)
		var _a3: PropertyTweener = _action_tween.tween_property(_body_rig, "position:x", -44.0 * _facing_sign, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		var _a4: PropertyTweener = _action_tween.parallel().tween_property(_torso_pivot, "rotation_degrees", -20.0, 0.14)
		var _a5: PropertyTweener = _action_tween.parallel().tween_property(_head_pivot, "rotation_degrees", 18.0, 0.14)
		var _a6: PropertyTweener = _action_tween.parallel().tween_property(_body_rig, "scale", Vector2(_facing_sign * 0.92, 1.06), 0.14)
		var _a7: PropertyTweener = _action_tween.tween_property(_body_rig, "position:x", 0.0, 0.30).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
		var _a8: PropertyTweener = _action_tween.parallel().tween_property(_torso_pivot, "rotation_degrees", 0.0, 0.30)
		var _a9: PropertyTweener = _action_tween.parallel().tween_property(_head_pivot, "rotation_degrees", 0.0, 0.30)
		var _a10: PropertyTweener = _action_tween.parallel().tween_property(_front_arm_pivot, "rotation_degrees", 0.0, 0.30)
		var _a11: PropertyTweener = _action_tween.parallel().tween_property(_body_rig, "scale", Vector2(_facing_sign, 1.0), 0.30)
		var _c2: CallbackTweener = _action_tween.tween_callback(start_idle)
		return 0.62

	if action_id == CombatActions.GUARD and took_mental:
		# Поднимает защиту, затем сжимается от ментальной насмешки.
		_kill_idle_tween()
		_kill_action_tween()
		_reset_pose()
		_action_tween = create_tween()
		var _g1: PropertyTweener = _action_tween.tween_property(_front_arm_pivot, "rotation_degrees", -36.0, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		var _g2: PropertyTweener = _action_tween.parallel().tween_property(_body_rig, "scale", Vector2(_facing_sign * 1.08, 0.92), 0.16)
		var _gc1: CallbackTweener = _action_tween.tween_callback(func() -> void:
			show_impact_flash(Color(0.84, 0.44, 1.0, 1.0))
		)
		var _g3: PropertyTweener = _action_tween.tween_property(_head_pivot, "rotation_degrees", 24.0, 0.14)
		var _g4: PropertyTweener = _action_tween.parallel().tween_property(_body_rig, "position:x", -16.0 * _facing_sign, 0.08)
		var _g5: PropertyTweener = _action_tween.tween_property(_body_rig, "position:x", 12.0 * _facing_sign, 0.08)
		var _g6: PropertyTweener = _action_tween.tween_property(_body_rig, "position:x", 0.0, 0.24)
		var _g7: PropertyTweener = _action_tween.parallel().tween_property(_head_pivot, "rotation_degrees", 0.0, 0.24)
		var _g8: PropertyTweener = _action_tween.parallel().tween_property(_front_arm_pivot, "rotation_degrees", 0.0, 0.24)
		var _g9: PropertyTweener = _action_tween.parallel().tween_property(_body_rig, "scale", Vector2(_facing_sign, 1.0), 0.24)
		var _gc2: CallbackTweener = _action_tween.tween_callback(start_idle)
		return 0.70

	if action_id == CombatActions.PASS:
		if took_phys:
			return play_animation(ANIM_HIT_PHYS)
		if took_mental:
			return play_animation(ANIM_HIT_MENTAL)
		return play_animation(ANIM_PASS)

	if took_phys and action_id != CombatActions.STRIKE:
		return play_animation(ANIM_HIT_PHYS)
	if took_mental and action_id != CombatActions.TAUNT:
		return play_animation(ANIM_HIT_MENTAL)

	var duration: float = play_animation(action_id)
	if took_phys:
		show_impact_flash(Color(1.0, 0.36, 0.28, 1.0))
	elif took_mental:
		show_impact_flash(Color(0.84, 0.44, 1.0, 1.0))
	return duration


func show_impact_flash(flash_color: Color) -> void:
	if not is_inside_tree() or _body_rig == null:
		return
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	_body_rig.modulate = flash_color
	_flash_tween = create_tween()
	var _t: PropertyTweener = _flash_tween.tween_property(_body_rig, "modulate", Color.WHITE, 0.26).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func show_action_badge(action_id: StringName) -> void:
	if not is_inside_tree() or _vfx_root == null or _overhead_anchor == null:
		return
	var badge_text: String = _action_label(action_id)
	var badge_color: Color = _action_color(action_id)
	var icon_kind: StringName = _action_icon_kind(action_id)

	var container: PanelContainer = PanelContainer.new()
	container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(0.11, 0.09, 0.14, 0.94)
	style.border_color = badge_color
	style.set_border_width_all(3)
	style.set_corner_radius_all(12)
	style.content_margin_left = 10.0
	style.content_margin_right = 12.0
	style.content_margin_top = 5.0
	style.content_margin_bottom = 5.0
	container.add_theme_stylebox_override("panel", style)

	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	container.add_child(row)

	var icon: ActionIcon = ActionIcon.create_for_kind(icon_kind, Vector2(26.0, 26.0))
	row.add_child(icon)

	var label: Label = Label.new()
	label.text = badge_text
	label.add_theme_font_size_override("font_size", 22)
	label.add_theme_color_override("font_color", badge_color)
	label.add_theme_color_override("font_outline_color", Color(0.06, 0.05, 0.08, 1.0))
	label.add_theme_constant_override("outline_size", 5)
	row.add_child(label)

	var holder: Node2D = Node2D.new()
	var est_width: float = maxf(140.0, float(badge_text.length()) * 14.0 + 54.0)
	holder.position = _overhead_anchor.position + Vector2(-est_width * 0.5, -24.0)
	holder.add_child(container)
	_vfx_root.add_child(holder)

	holder.scale = Vector2(0.75, 0.75)
	var tw: Tween = create_tween()
	var _t1: PropertyTweener = tw.tween_property(holder, "scale", Vector2(1.04, 1.04), 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var _t2: PropertyTweener = tw.tween_property(holder, "scale", Vector2.ONE, 0.08)
	var _t3: PropertyTweener = tw.tween_property(holder, "position:y", holder.position.y - 16.0, 0.45).set_delay(0.18)
	var _t4: PropertyTweener = tw.parallel().tween_property(holder, "modulate:a", 0.0, 0.25).set_delay(0.45)
	var _c1: CallbackTweener = tw.tween_callback(holder.queue_free)


func show_floating_popup(
	text: String,
	color: Color,
	icon_kind: StringName,
	vertical_index: int = 0
) -> void:
	if not is_inside_tree() or _vfx_root == null or _center_anchor == null:
		return

	var row: HBoxContainer = HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 6)

	var icon: ActionIcon = ActionIcon.create_for_kind(icon_kind, Vector2(28.0, 28.0))
	row.add_child(icon)

	var label: Label = Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 32)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(0.06, 0.04, 0.08, 1.0))
	label.add_theme_constant_override("outline_size", 7)
	row.add_child(label)

	var holder: Node2D = Node2D.new()
	var y_stack: float = float(vertical_index) * -42.0
	holder.position = _center_anchor.position + Vector2(-56.0, -54.0 + y_stack)
	holder.add_child(row)
	_vfx_root.add_child(holder)

	holder.scale = Vector2(0.7, 0.7)
	var tw: Tween = create_tween()
	var _t1: PropertyTweener = tw.tween_property(holder, "scale", Vector2(1.12, 1.12), 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var _t2: PropertyTweener = tw.tween_property(holder, "scale", Vector2.ONE, 0.10)
	var _t3: PropertyTweener = tw.parallel().tween_property(holder, "position:y", holder.position.y - 54.0, 0.65).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	var _t4: PropertyTweener = tw.tween_property(holder, "modulate:a", 0.0, 0.24).set_delay(0.10)
	var _c1: CallbackTweener = tw.tween_callback(holder.queue_free)


func _play_strike() -> float:
	_action_tween = create_tween()
	# Замах назад
	var _t1: PropertyTweener = _action_tween.tween_property(_front_arm_pivot, "rotation_degrees", -62.0, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	var _t2: PropertyTweener = _action_tween.parallel().tween_property(_torso_pivot, "rotation_degrees", -12.0, 0.14)
	var _t3: PropertyTweener = _action_tween.parallel().tween_property(_body_rig, "position:x", -18.0 * _facing_sign, 0.14)
	# Резкий выпад и удар топором
	var _t4: PropertyTweener = _action_tween.tween_property(_body_rig, "position:x", 72.0 * _facing_sign, 0.13).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var _t5: PropertyTweener = _action_tween.parallel().tween_property(_front_arm_pivot, "rotation_degrees", 64.0, 0.13).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	var _t6: PropertyTweener = _action_tween.parallel().tween_property(_torso_pivot, "rotation_degrees", 16.0, 0.13)
	var _t7: PropertyTweener = _action_tween.parallel().tween_property(_body_rig, "scale", Vector2(_facing_sign * 1.09, 0.93), 0.13)
	# Возврат в стойку
	var _t8: PropertyTweener = _action_tween.tween_property(_body_rig, "position:x", 0.0, 0.30).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	var _t9: PropertyTweener = _action_tween.parallel().tween_property(_front_arm_pivot, "rotation_degrees", 0.0, 0.30)
	var _t10: PropertyTweener = _action_tween.parallel().tween_property(_torso_pivot, "rotation_degrees", 0.0, 0.30)
	var _t11: PropertyTweener = _action_tween.parallel().tween_property(_body_rig, "scale", Vector2(_facing_sign, 1.0), 0.30)
	var _c1: CallbackTweener = _action_tween.tween_callback(start_idle)
	return 0.60


func _play_guard() -> float:
	_action_tween = create_tween()
	var _t1: PropertyTweener = _action_tween.tween_property(_body_rig, "scale", Vector2(_facing_sign * 1.12, 0.88), 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var _t2: PropertyTweener = _action_tween.parallel().tween_property(_front_arm_pivot, "rotation_degrees", -42.0, 0.16)
	var _t3: PropertyTweener = _action_tween.parallel().tween_property(_front_arm_pivot, "position", FRONT_ARM_LOCAL_POS + Vector2(26.0, -8.0), 0.16)
	var _t4: PropertyTweener = _action_tween.parallel().tween_property(_torso_pivot, "rotation_degrees", -6.0, 0.16)
	var _t5: PropertyTweener = _action_tween.tween_property(_body_rig, "scale", Vector2(_facing_sign, 1.0), 0.28).set_delay(0.20)
	var _t6: PropertyTweener = _action_tween.parallel().tween_property(_front_arm_pivot, "rotation_degrees", 0.0, 0.28).set_delay(0.20)
	var _t7: PropertyTweener = _action_tween.parallel().tween_property(_front_arm_pivot, "position", FRONT_ARM_LOCAL_POS, 0.28).set_delay(0.20)
	var _t8: PropertyTweener = _action_tween.parallel().tween_property(_torso_pivot, "rotation_degrees", 0.0, 0.28).set_delay(0.20)
	var _c1: CallbackTweener = _action_tween.tween_callback(start_idle)
	return 0.65


func _play_taunt() -> float:
	_action_tween = create_tween()
	var _t1: PropertyTweener = _action_tween.tween_property(_body_rig, "position:y", -28.0, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	var _t2: PropertyTweener = _action_tween.parallel().tween_property(_ground_shadow, "scale", Vector2(0.84, 0.84), 0.14)
	var _t3: PropertyTweener = _action_tween.parallel().tween_property(_head_pivot, "rotation_degrees", -24.0, 0.14)
	var _t4: PropertyTweener = _action_tween.parallel().tween_property(_front_arm_pivot, "rotation_degrees", -74.0, 0.14)
	# Покачивание головой (насмешливый хохот)
	var _t5: PropertyTweener = _action_tween.tween_property(_head_pivot, "rotation_degrees", -8.0, 0.10)
	var _t6: PropertyTweener = _action_tween.parallel().tween_property(_body_rig, "position:y", 0.0, 0.14).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	var _t7: PropertyTweener = _action_tween.parallel().tween_property(_ground_shadow, "scale", Vector2.ONE, 0.14)
	var _t8: PropertyTweener = _action_tween.tween_property(_head_pivot, "rotation_degrees", -22.0, 0.10)
	var _t9: PropertyTweener = _action_tween.tween_property(_head_pivot, "rotation_degrees", 0.0, 0.22)
	var _t10: PropertyTweener = _action_tween.parallel().tween_property(_front_arm_pivot, "rotation_degrees", 0.0, 0.22)
	var _c1: CallbackTweener = _action_tween.tween_callback(start_idle)
	return 0.60


func _play_hit_phys() -> float:
	show_impact_flash(Color(1.0, 0.34, 0.26, 1.0))
	_action_tween = create_tween()
	var _t1: PropertyTweener = _action_tween.tween_property(_body_rig, "position:x", -46.0 * _facing_sign, 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	var _t2: PropertyTweener = _action_tween.parallel().tween_property(_torso_pivot, "rotation_degrees", -20.0, 0.12)
	var _t3: PropertyTweener = _action_tween.parallel().tween_property(_head_pivot, "rotation_degrees", 18.0, 0.12)
	var _t4: PropertyTweener = _action_tween.parallel().tween_property(_body_rig, "scale", Vector2(_facing_sign * 0.90, 1.08), 0.12)
	var _t5: PropertyTweener = _action_tween.tween_property(_body_rig, "position:x", 0.0, 0.34).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	var _t6: PropertyTweener = _action_tween.parallel().tween_property(_torso_pivot, "rotation_degrees", 0.0, 0.30)
	var _t7: PropertyTweener = _action_tween.parallel().tween_property(_head_pivot, "rotation_degrees", 0.0, 0.30)
	var _t8: PropertyTweener = _action_tween.parallel().tween_property(_body_rig, "scale", Vector2(_facing_sign, 1.0), 0.30)
	var _c1: CallbackTweener = _action_tween.tween_callback(start_idle)
	return 0.50


func _play_hit_mental() -> float:
	show_impact_flash(Color(0.84, 0.44, 1.0, 1.0))
	_action_tween = create_tween()
	var _t1: PropertyTweener = _action_tween.tween_property(_body_rig, "scale", Vector2(_facing_sign * 0.90, 0.90), 0.12)
	var _t2: PropertyTweener = _action_tween.parallel().tween_property(_head_pivot, "rotation_degrees", 26.0, 0.12)
	var _t3: PropertyTweener = _action_tween.tween_property(_body_rig, "position:x", -14.0 * _facing_sign, 0.07)
	var _t4: PropertyTweener = _action_tween.tween_property(_body_rig, "position:x", 14.0 * _facing_sign, 0.07)
	var _t5: PropertyTweener = _action_tween.tween_property(_body_rig, "position:x", -8.0 * _facing_sign, 0.07)
	var _t6: PropertyTweener = _action_tween.tween_property(_body_rig, "position:x", 0.0, 0.22)
	var _t7: PropertyTweener = _action_tween.parallel().tween_property(_head_pivot, "rotation_degrees", 0.0, 0.22)
	var _t8: PropertyTweener = _action_tween.parallel().tween_property(_body_rig, "scale", Vector2(_facing_sign, 1.0), 0.22)
	var _c1: CallbackTweener = _action_tween.tween_callback(start_idle)
	return 0.56


func _play_pass() -> float:
	_action_tween = create_tween()
	var _t1: PropertyTweener = _action_tween.tween_property(_head_pivot, "rotation_degrees", 14.0, 0.18)
	var _t2: PropertyTweener = _action_tween.tween_property(_head_pivot, "rotation_degrees", -10.0, 0.18)
	var _t3: PropertyTweener = _action_tween.tween_property(_head_pivot, "rotation_degrees", 0.0, 0.18)
	var _c1: CallbackTweener = _action_tween.tween_callback(start_idle)
	return 0.55


func _play_victory() -> float:
	_is_defeated = false
	_action_tween = create_tween()
	var _loop_ref: Tween = _action_tween.set_loops(3)
	var _t1: PropertyTweener = _action_tween.tween_property(_body_rig, "position:y", -36.0, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	var _t2: PropertyTweener = _action_tween.parallel().tween_property(_ground_shadow, "scale", Vector2(0.76, 0.76), 0.18)
	var _t3: PropertyTweener = _action_tween.parallel().tween_property(_front_arm_pivot, "rotation_degrees", -82.0, 0.18)
	var _t4: PropertyTweener = _action_tween.parallel().tween_property(_head_pivot, "rotation_degrees", -14.0, 0.18)
	var _t5: PropertyTweener = _action_tween.tween_property(_body_rig, "position:y", 0.0, 0.20).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	var _t6: PropertyTweener = _action_tween.parallel().tween_property(_ground_shadow, "scale", Vector2.ONE, 0.20)
	var _t7: PropertyTweener = _action_tween.parallel().tween_property(_front_arm_pivot, "rotation_degrees", -48.0, 0.20)
	return 0.76


func _play_defeat() -> float:
	_is_defeated = true
	_action_tween = create_tween()
	var _t1: PropertyTweener = _action_tween.tween_property(_body_rig, "rotation_degrees", -82.0 * _facing_sign, 0.34).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	var _t2: PropertyTweener = _action_tween.parallel().tween_property(_body_rig, "position", Vector2(-36.0 * _facing_sign, 18.0), 0.34)
	var _t3: PropertyTweener = _action_tween.parallel().tween_property(_body_rig, "modulate", Color(0.68, 0.65, 0.72, 1.0), 0.34)
	var _t4: PropertyTweener = _action_tween.parallel().tween_property(_ground_shadow, "scale", Vector2(1.35, 0.75), 0.34)
	return 0.50


func _sync_rig_geometry() -> void:
	if _legs_pivot != null:
		_legs_pivot.position = Vector2.ZERO
	if _torso_pivot != null:
		_torso_pivot.position = TORSO_LOCAL_POS
	if _head_pivot != null:
		_head_pivot.position = HEAD_LOCAL_POS
	if _front_arm_pivot != null:
		_front_arm_pivot.position = FRONT_ARM_LOCAL_POS

	if _legs_sprite != null:
		_legs_sprite.centered = false
		_legs_sprite.offset = -JOINT_FEET
	if _torso_sprite != null:
		_torso_sprite.centered = false
		_torso_sprite.offset = -JOINT_WAIST
	if _head_sprite != null:
		_head_sprite.centered = false
		_head_sprite.offset = -JOINT_NECK
	if _front_arm_sprite != null:
		_front_arm_sprite.centered = false
		_front_arm_sprite.offset = -JOINT_SHOULDER

	if _legs_placeholder != null:
		_legs_placeholder.part_kind = DwarfPartPlaceholder.PART_LEGS
		_legs_placeholder.joint_pos = JOINT_FEET
	if _torso_placeholder != null:
		_torso_placeholder.part_kind = DwarfPartPlaceholder.PART_TORSO
		_torso_placeholder.joint_pos = JOINT_WAIST
	if _head_placeholder != null:
		_head_placeholder.part_kind = DwarfPartPlaceholder.PART_HEAD
		_head_placeholder.joint_pos = JOINT_NECK
	if _front_arm_placeholder != null:
		_front_arm_placeholder.part_kind = DwarfPartPlaceholder.PART_FRONT_ARM
		_front_arm_placeholder.joint_pos = JOINT_SHOULDER


func _refresh_placeholder_visibility() -> void:
	if _legs_placeholder != null and _legs_sprite != null:
		_legs_placeholder.visible = _legs_sprite.texture == null
	if _torso_placeholder != null and _torso_sprite != null:
		_torso_placeholder.visible = _torso_sprite.texture == null
	if _head_placeholder != null and _head_sprite != null:
		_head_placeholder.visible = _head_sprite.texture == null
	if _front_arm_placeholder != null and _front_arm_sprite != null:
		_front_arm_placeholder.visible = _front_arm_sprite.texture == null


func _reset_pose() -> void:
	if _body_rig != null:
		_body_rig.position = Vector2.ZERO
		_body_rig.rotation_degrees = 0.0
		_body_rig.scale = Vector2(_facing_sign, 1.0)
		_body_rig.modulate = Color.WHITE
	if _ground_shadow != null:
		_ground_shadow.scale = Vector2.ONE
	if _torso_pivot != null:
		_torso_pivot.position = TORSO_LOCAL_POS
		_torso_pivot.rotation_degrees = 0.0
	if _head_pivot != null:
		_head_pivot.position = HEAD_LOCAL_POS
		_head_pivot.rotation_degrees = 0.0
	if _front_arm_pivot != null:
		_front_arm_pivot.position = FRONT_ARM_LOCAL_POS
		_front_arm_pivot.rotation_degrees = 0.0


func _kill_idle_tween() -> void:
	if _idle_tween != null and _idle_tween.is_valid():
		_idle_tween.kill()
	_idle_tween = null


func _kill_action_tween() -> void:
	if _action_tween != null and _action_tween.is_valid():
		_action_tween.kill()
	_action_tween = null


func _kill_all_tweens() -> void:
	_kill_idle_tween()
	_kill_action_tween()
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	_flash_tween = null


func _clear_transient_vfx() -> void:
	if _vfx_root == null:
		return
	for child: Node in _vfx_root.get_children():
		if child == _overhead_anchor or child == _center_anchor:
			continue
		child.queue_free()


func _action_label(action_id: StringName) -> String:
	match action_id:
		CombatActions.STRIKE:
			return "УДАР"
		CombatActions.GUARD:
			return "ЗАЩИТА"
		CombatActions.TAUNT:
			return "НАСМЕШКА"
		CombatActions.PASS:
			return "ПРОПУСК"
		_:
			return String(action_id)


func _action_color(action_id: StringName) -> Color:
	match action_id:
		CombatActions.STRIKE:
			return Color(0.98, 0.42, 0.32, 1.0)
		CombatActions.GUARD:
			return Color(0.42, 0.76, 1.0, 1.0)
		CombatActions.TAUNT:
			return Color(0.86, 0.52, 1.0, 1.0)
		_:
			return Color(0.75, 0.75, 0.80, 1.0)


func _action_icon_kind(action_id: StringName) -> StringName:
	match action_id:
		CombatActions.STRIKE:
			return ActionIcon.ICON_STRIKE
		CombatActions.GUARD:
			return ActionIcon.ICON_GUARD
		CombatActions.TAUNT:
			return ActionIcon.ICON_TAUNT
		_:
			return ActionIcon.ICON_PASS
