class_name DwarfView
extends Node2D
## 4-слойный модульный риг дварфа (Core Lab + Stage 2 Variation, DEC-001, DEC-002, DEC-006).
## Координаты суставов синхронизированы с art (#8/#13) на холсте 512x512:
##   feet=(256, 472), waist=(256, 376), neck=(256, 232), shoulder=(216, 268).
## Любой спрайт 512x512 подставляется в Sprite2D без ручной калибровки (centered=false, offset=-joint).
## apply_profile(profile) загружает 4 слоя с послойным fallback на DwarfPartPlaceholder.
## VFXRoot находится вне BodyRig и никогда не зеркалится.

const CANVAS_SIZE: Vector2 = Vector2(512.0, 512.0)
const JOINT_FEET: Vector2 = Vector2(256.0, 472.0)
const JOINT_WAIST: Vector2 = Vector2(256.0, 376.0)
const JOINT_NECK: Vector2 = Vector2(256.0, 232.0)
const JOINT_SHOULDER: Vector2 = Vector2(216.0, 268.0)

const TORSO_LOCAL_POS: Vector2 = JOINT_WAIST - JOINT_FEET         # (0, -96)
const HEAD_LOCAL_POS: Vector2 = JOINT_NECK - JOINT_WAIST          # (0, -144)
const FRONT_ARM_LOCAL_POS: Vector2 = JOINT_SHOULDER - JOINT_WAIST # (-40, -108)

const DEFEAT_ANGLE_DEG: float = 80.0
const DEFEAT_PIVOT_HEIGHT: float = 210.0
const DEFEAT_DROP_Y: float = -16.0

const ANIM_IDLE: StringName = &"idle"
const ANIM_STRIKE: StringName = &"strike"
const ANIM_GUARD: StringName = &"guard"
const ANIM_TAUNT: StringName = &"taunt"
const ANIM_THROWING_AXE: StringName = &"throwing_axe"
const ANIM_ALE_GULP: StringName = &"ale_gulp"
const ANIM_STONE_STANCE: StringName = &"stone_stance"
const ANIM_HEADBUTT: StringName = &"headbutt"
const ANIM_ANCESTRAL_ROAST: StringName = &"ancestral_roast"
const ANIM_HIT_PHYS: StringName = &"hit_phys"
const ANIM_HIT_MENTAL: StringName = &"hit_mental"
const ANIM_PASS: StringName = &"pass"
const ANIM_VICTORY: StringName = &"victory"
const ANIM_DEFEAT: StringName = &"defeat"

const VFX_OUTLINE: Color = Color(0.08, 0.06, 0.10, 1.0)

static var _texture_cache: Dictionary = {}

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
var _target_distance_local: float = 520.0
var _projectile_spawn_count: int = 0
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


func set_target_distance(distance_local: float) -> void:
	_target_distance_local = maxf(240.0, distance_local)


func get_projectile_spawn_count() -> int:
	return _projectile_spawn_count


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


func apply_profile(profile: DwarfProfile) -> void:
	if profile == null:
		set_part_textures(null, null, null, null)
		return
	var legs_tex: Texture2D = _resolve_part_texture(profile.legs, false)
	var torso_tex: Texture2D = _resolve_part_texture(profile.torso, false)
	var head_tex: Texture2D = _resolve_part_texture(profile.head, false)
	var front_arm_tex: Texture2D = _resolve_part_texture(profile.torso, true)
	set_part_textures(legs_tex, torso_tex, head_tex, front_arm_tex)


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


func has_loaded_sprite_for_slot(slot_name: StringName) -> bool:
	match slot_name:
		&"legs":
			return _legs_sprite != null and _legs_sprite.texture != null
		&"torso":
			return _torso_sprite != null and _torso_sprite.texture != null
		&"head":
			return _head_sprite != null and _head_sprite.texture != null
		&"front_arm":
			return _front_arm_sprite != null and _front_arm_sprite.texture != null
		_:
			return false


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
		ANIM_THROWING_AXE:
			return _play_throwing_axe()
		ANIM_ALE_GULP:
			return _play_ale_gulp()
		ANIM_STONE_STANCE:
			return _play_stone_stance()
		ANIM_HEADBUTT:
			return _play_headbutt(false)
		ANIM_ANCESTRAL_ROAST:
			return _play_ancestral_roast()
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
	was_interrupted: bool,
	was_blocked: bool = false
) -> float:
	if not is_inside_tree():
		return 0.0

	if was_interrupted and took_phys:
		# Короткая попытка насмешки / броска топора / глотка эля / проклятия предков, затем резкое прерывание физ. ударом.
		_kill_idle_tween()
		_kill_action_tween()
		_reset_pose()
		_action_tween = create_tween()
		var windup_arm: float = -66.0 if action_id == CombatActions.THROWING_AXE else (-64.0 if action_id == CombatActions.ANCESTRAL_ROAST else (-58.0 if action_id == CombatActions.ALE_GULP else -48.0))
		var windup_head: float = -20.0 if (action_id == CombatActions.TAUNT or action_id == CombatActions.ALE_GULP or action_id == CombatActions.ANCESTRAL_ROAST) else -8.0
		var is_interrupted_axe: bool = action_id == CombatActions.THROWING_AXE
		var _a1: PropertyTweener = _action_tween.tween_property(_head_pivot, "rotation_degrees", windup_head, 0.13).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		var _a2: PropertyTweener = _action_tween.parallel().tween_property(_front_arm_pivot, "rotation_degrees", windup_arm, 0.13).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		var _c1: CallbackTweener = _action_tween.tween_callback(func() -> void:
			show_impact_flash(Color(1.0, 0.36, 0.28, 1.0))
			if is_interrupted_axe:
				_spawn_interrupted_axe()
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

	if action_id == CombatActions.THROWING_AXE:
		# Во всех не-прерванных исходах 9x9 (guard, taunt, ale_gulp, pass, stone_stance, axe clash, roast)
		# топор гарантированно летит к сопернику; при stone_stance — отскакивает с искрами.
		_kill_idle_tween()
		_kill_action_tween()
		_reset_pose()
		var axe_dur: float = _play_throwing_axe(was_blocked)
		if took_phys:
			show_impact_flash(Color(1.0, 0.36, 0.28, 1.0))
		elif took_mental:
			show_impact_flash(Color(0.84, 0.44, 1.0, 1.0))
		return axe_dur

	if action_id == CombatActions.HEADBUTT:
		# Таран головой всегда совершает рывок вперёд; при блоке guard/stone_stance — отскакивает со вспышкой.
		_kill_idle_tween()
		_kill_action_tween()
		_reset_pose()
		var hb_dur: float = _play_headbutt(was_blocked)
		if took_phys:
			show_impact_flash(Color(1.0, 0.32, 0.24, 1.0))
		return hb_dur

	if action_id == CombatActions.ANCESTRAL_ROAST:
		# Непрерванный рёв рога (против guard, taunt, stone_stance, ale_gulp, pass или roast_clash).
		_kill_idle_tween()
		_kill_action_tween()
		_reset_pose()
		var roast_dur: float = _play_ancestral_roast()
		if took_mental:
			show_impact_flash(Color(0.96, 0.56, 1.0, 1.0))
		return roast_dur

	if action_id == CombatActions.STONE_STANCE and took_mental:
		# Каменная стойка поднята, но Проклятие предков пробивает её звуковой волной!
		_kill_idle_tween()
		_kill_action_tween()
		_reset_pose()
		_spawn_guard_aura(Color(0.76, 0.88, 0.98, 0.72), true)
		_action_tween = create_tween()
		var _ss1: PropertyTweener = _action_tween.tween_property(_body_rig, "scale", Vector2(_facing_sign * 1.16, 0.84), 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		var _ss2: PropertyTweener = _action_tween.parallel().tween_property(_front_arm_pivot, "rotation_degrees", -50.0, 0.14)
		var _ssc1: CallbackTweener = _action_tween.tween_callback(func() -> void:
			show_impact_flash(Color(1.0, 0.68, 0.24, 1.0))
		)
		var _ss3: PropertyTweener = _action_tween.tween_property(_head_pivot, "rotation_degrees", 26.0, 0.12)
		var _ss4: PropertyTweener = _action_tween.parallel().tween_property(_body_rig, "position:x", -22.0 * _facing_sign, 0.08)
		var _ss5: PropertyTweener = _action_tween.tween_property(_body_rig, "position:x", 14.0 * _facing_sign, 0.08)
		var _ss6: PropertyTweener = _action_tween.tween_property(_body_rig, "position:x", 0.0, 0.26)
		var _ss7: PropertyTweener = _action_tween.parallel().tween_property(_head_pivot, "rotation_degrees", 0.0, 0.26)
		var _ss8: PropertyTweener = _action_tween.parallel().tween_property(_front_arm_pivot, "rotation_degrees", 0.0, 0.26)
		var _ss9: PropertyTweener = _action_tween.parallel().tween_property(_body_rig, "scale", Vector2(_facing_sign, 1.0), 0.26)
		var _ssc2: CallbackTweener = _action_tween.tween_callback(start_idle)
		return 0.72

	if action_id == CombatActions.GUARD and took_phys:
		# Поднимает боксёрский блок, но метательный топор пробивает защиту!
		_kill_idle_tween()
		_kill_action_tween()
		_reset_pose()
		_action_tween = create_tween()
		var _gp1: PropertyTweener = _action_tween.tween_property(_front_arm_pivot, "rotation_degrees", -44.0, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		var _gp2: PropertyTweener = _action_tween.parallel().tween_property(_body_rig, "scale", Vector2(_facing_sign * 1.08, 0.92), 0.14)
		var _gpc1: CallbackTweener = _action_tween.tween_callback(func() -> void:
			show_impact_flash(Color(1.0, 0.42, 0.24, 1.0))
		)
		var _gp3: PropertyTweener = _action_tween.tween_property(_body_rig, "position:x", -40.0 * _facing_sign, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		var _gp4: PropertyTweener = _action_tween.parallel().tween_property(_torso_pivot, "rotation_degrees", -18.0, 0.14)
		var _gp5: PropertyTweener = _action_tween.tween_property(_body_rig, "position:x", 0.0, 0.28)
		var _gp6: PropertyTweener = _action_tween.parallel().tween_property(_torso_pivot, "rotation_degrees", 0.0, 0.28)
		var _gp7: PropertyTweener = _action_tween.parallel().tween_property(_front_arm_pivot, "rotation_degrees", 0.0, 0.28)
		var _gp8: PropertyTweener = _action_tween.parallel().tween_property(_body_rig, "scale", Vector2(_facing_sign, 1.0), 0.28)
		var _gpc2: CallbackTweener = _action_tween.tween_callback(start_idle)
		return 0.62

	if action_id == CombatActions.GUARD and took_mental:
		# Поднимает защиту, затем сжимается от ментальной насмешки.
		_kill_idle_tween()
		_kill_action_tween()
		_reset_pose()
		_action_tween = create_tween()
		var _g1: PropertyTweener = _action_tween.tween_property(_front_arm_pivot, "rotation_degrees", -44.0, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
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

	if took_phys and action_id != CombatActions.STRIKE and action_id != CombatActions.THROWING_AXE:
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
	var est_width: float = maxf(138.0, float(badge_text.length()) * 14.0 + 54.0)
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
	holder.position = _center_anchor.position + Vector2(-62.0, -48.0 + y_stack)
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
	# Рукопашный хук / мощный выпад вперёд + дуга удара в VFXRoot (DEC-006)
	_action_tween = create_tween()
	var _t1: PropertyTweener = _action_tween.tween_property(_front_arm_pivot, "rotation_degrees", -56.0, 0.13).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	var _t2: PropertyTweener = _action_tween.parallel().tween_property(_front_arm_pivot, "position:x", FRONT_ARM_LOCAL_POS.x - 16.0, 0.13)
	var _t3: PropertyTweener = _action_tween.parallel().tween_property(_torso_pivot, "rotation_degrees", -14.0, 0.13)
	var _t4: PropertyTweener = _action_tween.parallel().tween_property(_body_rig, "position:x", -20.0 * _facing_sign, 0.13)
	var _c_arc: CallbackTweener = _action_tween.tween_callback(_spawn_strike_arc)
	var _t5: PropertyTweener = _action_tween.tween_property(_body_rig, "position:x", 76.0 * _facing_sign, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var _t6: PropertyTweener = _action_tween.parallel().tween_property(_front_arm_pivot, "rotation_degrees", 42.0, 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	var _t7: PropertyTweener = _action_tween.parallel().tween_property(_front_arm_pivot, "position:x", FRONT_ARM_LOCAL_POS.x + 28.0, 0.12)
	var _t8: PropertyTweener = _action_tween.parallel().tween_property(_torso_pivot, "rotation_degrees", 16.0, 0.12)
	var _t9: PropertyTweener = _action_tween.parallel().tween_property(_body_rig, "scale", Vector2(_facing_sign * 1.09, 0.93), 0.12)
	var _t10: PropertyTweener = _action_tween.tween_property(_body_rig, "position:x", 0.0, 0.30).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	var _t11: PropertyTweener = _action_tween.parallel().tween_property(_front_arm_pivot, "rotation_degrees", 0.0, 0.30)
	var _t12: PropertyTweener = _action_tween.parallel().tween_property(_front_arm_pivot, "position", FRONT_ARM_LOCAL_POS, 0.30)
	var _t13: PropertyTweener = _action_tween.parallel().tween_property(_torso_pivot, "rotation_degrees", 0.0, 0.30)
	var _t14: PropertyTweener = _action_tween.parallel().tween_property(_body_rig, "scale", Vector2(_facing_sign, 1.0), 0.30)
	var _c1: CallbackTweener = _action_tween.tween_callback(start_idle)
	return 0.60


func _play_guard() -> float:
	# Боксёрский блок поднятой передней рукой + синий VFX-ореол блока (DEC-006)
	_spawn_guard_aura(Color(0.32, 0.74, 1.0, 0.62), false)
	_action_tween = create_tween()
	var _t1: PropertyTweener = _action_tween.tween_property(_body_rig, "scale", Vector2(_facing_sign * 1.11, 0.89), 0.15).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var _t2: PropertyTweener = _action_tween.parallel().tween_property(_front_arm_pivot, "rotation_degrees", -48.0, 0.15)
	var _t3: PropertyTweener = _action_tween.parallel().tween_property(_front_arm_pivot, "position", FRONT_ARM_LOCAL_POS + Vector2(32.0, -14.0), 0.15)
	var _t4: PropertyTweener = _action_tween.parallel().tween_property(_torso_pivot, "rotation_degrees", -7.0, 0.15)
	var _t5: PropertyTweener = _action_tween.tween_property(_body_rig, "scale", Vector2(_facing_sign, 1.0), 0.28).set_delay(0.22)
	var _t6: PropertyTweener = _action_tween.parallel().tween_property(_front_arm_pivot, "rotation_degrees", 0.0, 0.28).set_delay(0.22)
	var _t7: PropertyTweener = _action_tween.parallel().tween_property(_front_arm_pivot, "position", FRONT_ARM_LOCAL_POS, 0.28).set_delay(0.22)
	var _t8: PropertyTweener = _action_tween.parallel().tween_property(_torso_pivot, "rotation_degrees", 0.0, 0.28).set_delay(0.22)
	var _c1: CallbackTweener = _action_tween.tween_callback(start_idle)
	return 0.66


func _play_taunt() -> float:
	_action_tween = create_tween()
	var _t1: PropertyTweener = _action_tween.tween_property(_body_rig, "position:y", -28.0, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	var _t2: PropertyTweener = _action_tween.parallel().tween_property(_ground_shadow, "scale", Vector2(0.84, 0.84), 0.14)
	var _t3: PropertyTweener = _action_tween.parallel().tween_property(_head_pivot, "rotation_degrees", -24.0, 0.14)
	var _t4: PropertyTweener = _action_tween.parallel().tween_property(_front_arm_pivot, "rotation_degrees", -74.0, 0.14)
	var _t5: PropertyTweener = _action_tween.tween_property(_head_pivot, "rotation_degrees", -8.0, 0.10)
	var _t6: PropertyTweener = _action_tween.parallel().tween_property(_body_rig, "position:y", 0.0, 0.14).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	var _t7: PropertyTweener = _action_tween.parallel().tween_property(_ground_shadow, "scale", Vector2.ONE, 0.14)
	var _t8: PropertyTweener = _action_tween.tween_property(_head_pivot, "rotation_degrees", -22.0, 0.10)
	var _t9: PropertyTweener = _action_tween.tween_property(_head_pivot, "rotation_degrees", 0.0, 0.22)
	var _t10: PropertyTweener = _action_tween.parallel().tween_property(_front_arm_pivot, "rotation_degrees", 0.0, 0.22)
	var _c1: CallbackTweener = _action_tween.tween_callback(start_idle)
	return 0.60


func _play_throwing_axe(is_blocked: bool = false) -> float:
	# Быстрый замах (0.08 с) + бросок крупного вращающегося 2D-топорика точно до соперника
	_action_tween = create_tween()
	var _t1: PropertyTweener = _action_tween.tween_property(_front_arm_pivot, "rotation_degrees", -78.0, 0.08).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	var _t2: PropertyTweener = _action_tween.parallel().tween_property(_torso_pivot, "rotation_degrees", -16.0, 0.08)
	var _t3: PropertyTweener = _action_tween.parallel().tween_property(_body_rig, "position:x", -20.0 * _facing_sign, 0.08)
	var _c_throw: CallbackTweener = _action_tween.tween_callback(func() -> void:
		_spawn_throwing_axe_projectile(is_blocked)
	)
	var _t4: PropertyTweener = _action_tween.tween_property(_front_arm_pivot, "rotation_degrees", 58.0, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var _t5: PropertyTweener = _action_tween.parallel().tween_property(_torso_pivot, "rotation_degrees", 14.0, 0.14)
	var _t6: PropertyTweener = _action_tween.parallel().tween_property(_body_rig, "position:x", 28.0 * _facing_sign, 0.14)
	var _t7: PropertyTweener = _action_tween.tween_property(_front_arm_pivot, "rotation_degrees", 0.0, 0.28).set_delay(0.14)
	var _t8: PropertyTweener = _action_tween.parallel().tween_property(_torso_pivot, "rotation_degrees", 0.0, 0.28).set_delay(0.14)
	var _t9: PropertyTweener = _action_tween.parallel().tween_property(_body_rig, "position:x", 0.0, 0.28).set_delay(0.14)
	var _c1: CallbackTweener = _action_tween.tween_callback(start_idle)
	return 0.68


func _play_ale_gulp() -> float:
	# Подъём кружки ко рту, запрокидывание головы + зелёно-золотая вспышка и брызги
	_action_tween = create_tween()
	var _t1: PropertyTweener = _action_tween.tween_property(_front_arm_pivot, "rotation_degrees", -76.0, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	var _t2: PropertyTweener = _action_tween.parallel().tween_property(_front_arm_pivot, "position", FRONT_ARM_LOCAL_POS + Vector2(22.0, -20.0), 0.16)
	var _t3: PropertyTweener = _action_tween.parallel().tween_property(_head_pivot, "rotation_degrees", -24.0, 0.16)
	var _c_splash: CallbackTweener = _action_tween.tween_callback(func() -> void:
		show_impact_flash(Color(0.72, 1.0, 0.56, 1.0))
		_spawn_ale_splash()
	)
	var _t4: PropertyTweener = _action_tween.tween_property(_body_rig, "scale", Vector2(_facing_sign * 1.08, 1.06), 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var _t5: PropertyTweener = _action_tween.tween_property(_body_rig, "scale", Vector2(_facing_sign, 1.0), 0.28).set_delay(0.10)
	var _t6: PropertyTweener = _action_tween.parallel().tween_property(_front_arm_pivot, "rotation_degrees", 0.0, 0.28).set_delay(0.10)
	var _t7: PropertyTweener = _action_tween.parallel().tween_property(_front_arm_pivot, "position", FRONT_ARM_LOCAL_POS, 0.28).set_delay(0.10)
	var _t8: PropertyTweener = _action_tween.parallel().tween_property(_head_pivot, "rotation_degrees", 0.0, 0.28).set_delay(0.10)
	var _c1: CallbackTweener = _action_tween.tween_callback(start_idle)
	return 0.68


func _play_stone_stance() -> float:
	# Глубокая каменная стойка + мощный стальной щит-ореол
	show_impact_flash(Color(0.76, 0.90, 1.0, 1.0))
	_spawn_guard_aura(Color(0.76, 0.88, 0.98, 0.82), true)
	_action_tween = create_tween()
	var _t1: PropertyTweener = _action_tween.tween_property(_body_rig, "scale", Vector2(_facing_sign * 1.18, 0.82), 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var _t2: PropertyTweener = _action_tween.parallel().tween_property(_front_arm_pivot, "rotation_degrees", -54.0, 0.16)
	var _t3: PropertyTweener = _action_tween.parallel().tween_property(_front_arm_pivot, "position", FRONT_ARM_LOCAL_POS + Vector2(40.0, -18.0), 0.16)
	var _t4: PropertyTweener = _action_tween.parallel().tween_property(_torso_pivot, "rotation_degrees", -10.0, 0.16)
	var _t5: PropertyTweener = _action_tween.parallel().tween_property(_ground_shadow, "scale", Vector2(1.22, 1.05), 0.16)
	var _t6: PropertyTweener = _action_tween.tween_property(_body_rig, "scale", Vector2(_facing_sign, 1.0), 0.28).set_delay(0.24)
	var _t7: PropertyTweener = _action_tween.parallel().tween_property(_front_arm_pivot, "rotation_degrees", 0.0, 0.28).set_delay(0.24)
	var _t8: PropertyTweener = _action_tween.parallel().tween_property(_front_arm_pivot, "position", FRONT_ARM_LOCAL_POS, 0.28).set_delay(0.24)
	var _t9: PropertyTweener = _action_tween.parallel().tween_property(_torso_pivot, "rotation_degrees", 0.0, 0.28).set_delay(0.24)
	var _t10: PropertyTweener = _action_tween.parallel().tween_property(_ground_shadow, "scale", Vector2.ONE, 0.28).set_delay(0.24)
	var _c1: CallbackTweener = _action_tween.tween_callback(start_idle)
	return 0.70


func _play_headbutt(is_blocked: bool = false) -> float:
	# Глубокий замах назад -> бешеный рывок-таран головой вперёд + искры и отдача (самоурон -8 HP)
	_action_tween = create_tween()
	var _t1: PropertyTweener = _action_tween.tween_property(_body_rig, "position:x", -34.0 * _facing_sign, 0.10).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	var _t2: PropertyTweener = _action_tween.parallel().tween_property(_torso_pivot, "rotation_degrees", -18.0, 0.10)
	var _t3: PropertyTweener = _action_tween.parallel().tween_property(_head_pivot, "rotation_degrees", -24.0, 0.10)
	var _t4: PropertyTweener = _action_tween.parallel().tween_property(_body_rig, "scale", Vector2(_facing_sign * 1.08, 0.90), 0.10)
	var _t5: PropertyTweener = _action_tween.tween_property(_body_rig, "position:x", (78.0 if is_blocked else 118.0) * _facing_sign, 0.12).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	var _t6: PropertyTweener = _action_tween.parallel().tween_property(_torso_pivot, "rotation_degrees", 26.0, 0.12)
	var _t7: PropertyTweener = _action_tween.parallel().tween_property(_head_pivot, "rotation_degrees", 34.0, 0.12)
	var _t8: PropertyTweener = _action_tween.parallel().tween_property(_front_arm_pivot, "rotation_degrees", -36.0, 0.12)
	var _t9: PropertyTweener = _action_tween.parallel().tween_property(_body_rig, "scale", Vector2(_facing_sign * 1.12, 0.92), 0.12)
	var _c_hit: CallbackTweener = _action_tween.tween_callback(func() -> void:
		_spawn_headbutt_impact(is_blocked)
		show_impact_flash(Color(1.0, 0.44, 0.34, 1.0))
	)
	if is_blocked:
		var _rb1: PropertyTweener = _action_tween.tween_property(_body_rig, "position:x", -44.0 * _facing_sign, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		var _rb2: PropertyTweener = _action_tween.parallel().tween_property(_torso_pivot, "rotation_degrees", -22.0, 0.14)
		var _rb3: PropertyTweener = _action_tween.parallel().tween_property(_head_pivot, "rotation_degrees", 16.0, 0.14)
	var _t10: PropertyTweener = _action_tween.tween_property(_body_rig, "position:x", 0.0, 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	var _t11: PropertyTweener = _action_tween.parallel().tween_property(_torso_pivot, "rotation_degrees", 0.0, 0.28)
	var _t12: PropertyTweener = _action_tween.parallel().tween_property(_head_pivot, "rotation_degrees", 0.0, 0.28)
	var _t13: PropertyTweener = _action_tween.parallel().tween_property(_front_arm_pivot, "rotation_degrees", 0.0, 0.28)
	var _t14: PropertyTweener = _action_tween.parallel().tween_property(_body_rig, "scale", Vector2(_facing_sign, 1.0), 0.28)
	var _c1: CallbackTweener = _action_tween.tween_callback(start_idle)
	return 0.68


func _play_ancestral_roast() -> float:
	# Поднятый боевой рог + запрокинутая голова + огненно-золотая звуковая волна до соперника
	_action_tween = create_tween()
	var _t1: PropertyTweener = _action_tween.tween_property(_front_arm_pivot, "rotation_degrees", -78.0, 0.13).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	var _t2: PropertyTweener = _action_tween.parallel().tween_property(_front_arm_pivot, "position", FRONT_ARM_LOCAL_POS + Vector2(18.0, -18.0), 0.13)
	var _t3: PropertyTweener = _action_tween.parallel().tween_property(_head_pivot, "rotation_degrees", -26.0, 0.13)
	var _t4: PropertyTweener = _action_tween.parallel().tween_property(_body_rig, "scale", Vector2(_facing_sign * 1.08, 1.06), 0.13)
	var _c_roar: CallbackTweener = _action_tween.tween_callback(func() -> void:
		show_impact_flash(Color(1.0, 0.84, 0.42, 1.0))
		_spawn_roast_soundwave()
	)
	var _t5: PropertyTweener = _action_tween.tween_property(_torso_pivot, "rotation_degrees", -10.0, 0.12)
	var _t6: PropertyTweener = _action_tween.parallel().tween_property(_body_rig, "position:x", -14.0 * _facing_sign, 0.12)
	var _t7: PropertyTweener = _action_tween.tween_property(_body_rig, "position:x", 0.0, 0.28).set_delay(0.14)
	var _t8: PropertyTweener = _action_tween.parallel().tween_property(_torso_pivot, "rotation_degrees", 0.0, 0.28).set_delay(0.14)
	var _t9: PropertyTweener = _action_tween.parallel().tween_property(_head_pivot, "rotation_degrees", 0.0, 0.28).set_delay(0.14)
	var _t10: PropertyTweener = _action_tween.parallel().tween_property(_front_arm_pivot, "rotation_degrees", 0.0, 0.28).set_delay(0.14)
	var _t11: PropertyTweener = _action_tween.parallel().tween_property(_front_arm_pivot, "position", FRONT_ARM_LOCAL_POS, 0.28).set_delay(0.14)
	var _t12: PropertyTweener = _action_tween.parallel().tween_property(_body_rig, "scale", Vector2(_facing_sign, 1.0), 0.28).set_delay(0.14)
	var _c1: CallbackTweener = _action_tween.tween_callback(start_idle)
	return 0.70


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
	var _t1: MethodTweener = _action_tween.tween_method(
		_apply_defeat_pose,
		0.0,
		1.0,
		0.34
	).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	return 0.50


func _apply_defeat_pose(progress: float) -> void:
	var clamped: float = clampf(progress, 0.0, 1.0)
	var deg: float = DEFEAT_ANGLE_DEG * clamped
	var rad: float = deg_to_rad(deg)
	if _body_rig != null:
		_body_rig.rotation_degrees = -deg * _facing_sign
		_body_rig.position = Vector2(
			DEFEAT_PIVOT_HEIGHT * sin(rad) * _facing_sign,
			DEFEAT_DROP_Y * clamped
		)
		_body_rig.modulate = Color.WHITE.lerp(Color(0.68, 0.65, 0.72, 1.0), clamped)
	if _ground_shadow != null:
		_ground_shadow.position = Vector2(-8.0 * _facing_sign * clamped, 12.0 * clamped)
		_ground_shadow.scale = Vector2.ONE.lerp(Vector2(1.45, 0.72), clamped)


func _spawn_strike_arc() -> void:
	if not is_inside_tree() or _vfx_root == null:
		return
	var holder: Node2D = Node2D.new()
	holder.position = Vector2(120.0 * _facing_sign, -225.0)
	holder.scale = Vector2(_facing_sign, 1.0)

	var arc: Polygon2D = Polygon2D.new()
	arc.color = Color(1.0, 0.86, 0.36, 0.88)
	arc.polygon = PackedVector2Array([
		Vector2(-10, -76), Vector2(36, -54), Vector2(58, -8),
		Vector2(44, 48), Vector2(4, 72), Vector2(22, 34),
		Vector2(30, -8), Vector2(12, -44),
	])
	holder.add_child(arc)
	_vfx_root.add_child(holder)

	holder.scale = Vector2(_facing_sign * 0.5, 0.6)
	var tw: Tween = create_tween()
	var _t1: PropertyTweener = tw.tween_property(holder, "scale", Vector2(_facing_sign * 1.15, 1.15), 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	var _t2: PropertyTweener = tw.parallel().tween_property(holder, "position:x", holder.position.x + 56.0 * _facing_sign, 0.16)
	var _t3: PropertyTweener = tw.tween_property(holder, "modulate:a", 0.0, 0.14)
	var _c1: CallbackTweener = tw.tween_callback(holder.queue_free)


func _spawn_guard_aura(aura_color: Color, heavy_stone: bool) -> void:
	if not is_inside_tree() or _vfx_root == null:
		return
	var holder: Node2D = Node2D.new()
	holder.position = Vector2(88.0 * _facing_sign, -210.0)

	var shield_poly: Polygon2D = Polygon2D.new()
	shield_poly.color = aura_color
	if heavy_stone:
		shield_poly.polygon = PackedVector2Array([
			Vector2(0, -108), Vector2(68, -62), Vector2(68, 56),
			Vector2(0, 106), Vector2(-68, 56), Vector2(-68, -62),
		])
	else:
		shield_poly.polygon = PackedVector2Array([
			Vector2(0, -90), Vector2(58, -56), Vector2(48, 36),
			Vector2(0, 88), Vector2(-48, 36), Vector2(-58, -56),
		])
	holder.add_child(shield_poly)

	var outline: Line2D = Line2D.new()
	var pts: PackedVector2Array = shield_poly.polygon.duplicate()
	pts.append(pts[0])
	outline.points = pts
	outline.width = 7.0 if heavy_stone else 5.0
	outline.default_color = Color(0.92, 0.97, 1.0, 0.92) if heavy_stone else Color(0.68, 0.90, 1.0, 0.88)
	holder.add_child(outline)

	_vfx_root.add_child(holder)
	holder.scale = Vector2(0.55, 0.55)
	var tw: Tween = create_tween()
	var _t1: PropertyTweener = tw.tween_property(holder, "scale", Vector2(1.06, 1.06), 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var _t2: PropertyTweener = tw.tween_property(holder, "scale", Vector2.ONE, 0.12)
	var _t3: PropertyTweener = tw.tween_property(holder, "modulate:a", 0.0, 0.22).set_delay(0.16)
	var _c1: CallbackTweener = tw.tween_callback(holder.queue_free)


func _build_axe_visual(show_spin_ring: bool) -> Node2D:
	var proj: Node2D = Node2D.new()
	proj.z_index = 25
	proj.scale = Vector2(_facing_sign * 1.28, 1.28)

	if show_spin_ring:
		var ring: Line2D = Line2D.new()
		var ring_pts: PackedVector2Array = PackedVector2Array()
		for i: int in range(13):
			var angle: float = -PI * 0.75 + float(i) * (PI * 1.25 / 12.0)
			ring_pts.append(Vector2(cos(angle), sin(angle)) * 56.0)
		ring.points = ring_pts
		ring.width = 10.0
		ring.default_color = Color(1.0, 0.78, 0.28, 0.62)
		proj.add_child(ring)

	var handle: Polygon2D = Polygon2D.new()
	handle.color = Color(0.58, 0.34, 0.16, 1.0)
	handle.polygon = PackedVector2Array([
		Vector2(-10, -48), Vector2(10, -48), Vector2(10, 52), Vector2(-10, 52),
	])
	proj.add_child(handle)

	var handle_edge: Line2D = Line2D.new()
	var h_pts: PackedVector2Array = handle.polygon.duplicate()
	h_pts.append(h_pts[0])
	handle_edge.points = h_pts
	handle_edge.width = 5.5
	handle_edge.default_color = VFX_OUTLINE
	proj.add_child(handle_edge)

	var blade: Polygon2D = Polygon2D.new()
	blade.color = Color(0.90, 0.94, 0.98, 1.0)
	blade.polygon = PackedVector2Array([
		Vector2(4, -40), Vector2(52, -52), Vector2(62, -6), Vector2(46, 26), Vector2(4, 14),
	])
	proj.add_child(blade)

	var glint: Polygon2D = Polygon2D.new()
	glint.color = Color(1.0, 0.86, 0.38, 0.90)
	glint.polygon = PackedVector2Array([
		Vector2(38, -42), Vector2(52, -46), Vector2(58, -6), Vector2(44, 18), Vector2(36, 12),
	])
	proj.add_child(glint)

	var edge: Line2D = Line2D.new()
	var edge_pts: PackedVector2Array = blade.polygon.duplicate()
	edge_pts.append(edge_pts[0])
	edge.points = edge_pts
	edge.width = 6.5
	edge.default_color = VFX_OUTLINE
	proj.add_child(edge)

	return proj


func _spawn_axe_impact_burst(local_pos: Vector2, is_blocked: bool) -> void:
	if not is_inside_tree() or _vfx_root == null:
		return
	var burst: Node2D = Node2D.new()
	burst.position = local_pos
	burst.z_index = 26

	var star: Polygon2D = Polygon2D.new()
	star.color = Color(0.74, 0.92, 1.0, 0.95) if is_blocked else Color(1.0, 0.64, 0.22, 0.95)
	var pts: PackedVector2Array = PackedVector2Array()
	for i: int in range(10):
		var a: float = float(i) * (TAU / 10.0)
		var r: float = 54.0 if (i % 2 == 0) else 22.0
		pts.append(Vector2(cos(a), sin(a)) * r)
	star.polygon = pts
	burst.add_child(star)

	var ring: Line2D = Line2D.new()
	var r_pts: PackedVector2Array = pts.duplicate()
	r_pts.append(pts[0])
	ring.points = r_pts
	ring.width = 5.0
	ring.default_color = VFX_OUTLINE
	burst.add_child(ring)

	_vfx_root.add_child(burst)
	burst.scale = Vector2(0.45, 0.45)
	var tw: Tween = burst.create_tween()
	var _t1: PropertyTweener = tw.tween_property(burst, "scale", Vector2(1.18, 1.18), 0.11).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var _t2: PropertyTweener = tw.tween_property(burst, "modulate:a", 0.0, 0.14)
	var _c1: CallbackTweener = tw.tween_callback(burst.queue_free)


func _spawn_throwing_axe_projectile(is_blocked: bool = false) -> void:
	if not is_inside_tree() or _vfx_root == null:
		return
	_projectile_spawn_count += 1
	var proj: Node2D = _build_axe_visual(true)
	var start_pos: Vector2 = Vector2(56.0 * _facing_sign, -248.0)
	proj.position = start_pos
	_vfx_root.add_child(proj)

	var travel_dist: float = maxf(240.0, _target_distance_local - (112.0 if is_blocked else 56.0))
	var target_x: float = start_pos.x + travel_dist * _facing_sign
	var impact_pos: Vector2 = Vector2(target_x, start_pos.y + 8.0)
	var arc_height: float = 74.0
	var spin_total: float = 720.0 * _facing_sign

	# Один MethodTweener по t in [0..1] даёт точную параболу без конфликтов параллельных твинов.
	var tw: Tween = proj.create_tween()
	var _t_fly: MethodTweener = tw.tween_method(
		func(t: float) -> void:
			if not is_instance_valid(proj):
				return
			var x: float = lerpf(start_pos.x, impact_pos.x, t)
			var y: float = lerpf(start_pos.y, impact_pos.y, t) - 4.0 * arc_height * t * (1.0 - t)
			proj.position = Vector2(x, y)
			proj.rotation_degrees = spin_total * t,
		0.0,
		1.0,
		0.34
	)
	var _c_hit: CallbackTweener = tw.tween_callback(func() -> void:
		_spawn_axe_impact_burst(impact_pos, is_blocked)
	)
	if is_blocked:
		# Рикошет вверх-назад от Каменной стойки
		var rebound_end: Vector2 = Vector2(target_x - 120.0 * _facing_sign, impact_pos.y - 42.0)
		var _t_rb: MethodTweener = tw.tween_method(
			func(t: float) -> void:
				if not is_instance_valid(proj):
					return
				var x: float = lerpf(impact_pos.x, rebound_end.x, t)
				var y: float = lerpf(impact_pos.y, rebound_end.y, t) - 4.0 * 52.0 * t * (1.0 - t)
				proj.position = Vector2(x, y)
				proj.rotation_degrees = spin_total - 360.0 * _facing_sign * t
				proj.modulate.a = 1.0 - t,
			0.0,
			1.0,
			0.22
		)
	else:
		var _fade: PropertyTweener = tw.tween_property(proj, "modulate:a", 0.0, 0.09)
	var _c_free: CallbackTweener = tw.tween_callback(proj.queue_free)


func _spawn_interrupted_axe() -> void:
	# При прерывании броска ударом показываем выбитый топорик, улетающий вверх-назад
	if not is_inside_tree() or _vfx_root == null:
		return
	var proj: Node2D = _build_axe_visual(false)
	var start_pos: Vector2 = Vector2(36.0 * _facing_sign, -252.0)
	var end_pos: Vector2 = Vector2(start_pos.x - 148.0 * _facing_sign, start_pos.y + 44.0)
	proj.position = start_pos
	_vfx_root.add_child(proj)

	var tw: Tween = proj.create_tween()
	var _t_drop: MethodTweener = tw.tween_method(
		func(t: float) -> void:
			if not is_instance_valid(proj):
				return
			var x: float = lerpf(start_pos.x, end_pos.x, t)
			var y: float = lerpf(start_pos.y, end_pos.y, t) - 4.0 * 110.0 * t * (1.0 - t)
			proj.position = Vector2(x, y)
			proj.rotation_degrees = -460.0 * _facing_sign * t
			proj.modulate.a = clampf(1.0 - maxf(0.0, (t - 0.55) / 0.45), 0.0, 1.0),
		0.0,
		1.0,
		0.36
	)
	var _c1: CallbackTweener = tw.tween_callback(proj.queue_free)


func _spawn_ale_splash() -> void:
	if not is_inside_tree() or _vfx_root == null:
		return
	var offsets: Array[Vector2] = [
		Vector2(-56.0, -300.0),
		Vector2(0.0, -330.0),
		Vector2(56.0, -296.0),
		Vector2(-30.0, -264.0),
		Vector2(34.0, -260.0),
	]
	for idx: int in range(offsets.size()):
		var drop: Polygon2D = Polygon2D.new()
		drop.color = Color(0.46, 0.94, 0.50, 0.92) if (idx % 2 == 0) else Color(1.0, 0.88, 0.36, 0.92)
		drop.polygon = PackedVector2Array([
			Vector2(0, -14), Vector2(12, 0), Vector2(0, 14), Vector2(-12, 0),
		])
		drop.position = offsets[idx]
		_vfx_root.add_child(drop)
		var tw: Tween = create_tween()
		var _t1: PropertyTweener = tw.tween_property(drop, "position:y", drop.position.y - 54.0, 0.36).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		var _t2: PropertyTweener = tw.parallel().tween_property(drop, "modulate:a", 0.0, 0.36)
		var _c1: CallbackTweener = tw.tween_callback(drop.queue_free)


func _spawn_headbutt_impact(is_blocked: bool) -> void:
	if not is_inside_tree() or _vfx_root == null:
		return
	var burst: Node2D = Node2D.new()
	burst.position = Vector2((148.0 if is_blocked else 188.0) * _facing_sign, -278.0)
	burst.z_index = 26

	var star: Polygon2D = Polygon2D.new()
	star.color = Color(0.68, 0.90, 1.0, 0.95) if is_blocked else Color(1.0, 0.38, 0.20, 0.95)
	var pts: PackedVector2Array = PackedVector2Array()
	for i: int in range(12):
		var a: float = float(i) * (TAU / 12.0)
		var r: float = 72.0 if (i % 2 == 0) else 28.0
		pts.append(Vector2(cos(a), sin(a)) * r)
	star.polygon = pts
	burst.add_child(star)

	var core: Polygon2D = Polygon2D.new()
	core.color = Color(1.0, 0.92, 0.42, 0.95)
	var core_pts: PackedVector2Array = PackedVector2Array()
	for i: int in range(8):
		var a2: float = float(i) * (TAU / 8.0)
		core_pts.append(Vector2(cos(a2), sin(a2)) * 26.0)
	core.polygon = core_pts
	burst.add_child(core)

	var ring: Line2D = Line2D.new()
	var r_pts: PackedVector2Array = pts.duplicate()
	r_pts.append(pts[0])
	ring.points = r_pts
	ring.width = 6.0
	ring.default_color = VFX_OUTLINE
	burst.add_child(ring)

	_vfx_root.add_child(burst)
	burst.scale = Vector2(0.4, 0.4)
	var tw: Tween = burst.create_tween()
	var _t1: PropertyTweener = tw.tween_property(burst, "scale", Vector2(1.28, 1.28), 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var _t2: PropertyTweener = tw.tween_property(burst, "modulate:a", 0.0, 0.18)
	var _c1: CallbackTweener = tw.tween_callback(burst.queue_free)


func _spawn_roast_soundwave() -> void:
	if not is_inside_tree() or _vfx_root == null:
		return
	var start_x: float = 96.0 * _facing_sign
	var travel_dist: float = maxf(240.0, _target_distance_local - 64.0)
	var wave_colors: Array[Color] = [
		Color(1.0, 0.86, 0.28, 0.95),
		Color(1.0, 0.48, 0.18, 0.92),
		Color(0.92, 0.40, 0.96, 0.90),
	]
	for idx: int in range(wave_colors.size()):
		var wave: Node2D = Node2D.new()
		wave.position = Vector2(start_x, -268.0)
		wave.z_index = 25
		wave.scale = Vector2(_facing_sign * 0.55, 0.55)

		var outer: Line2D = Line2D.new()
		var inner: Line2D = Line2D.new()
		var pts: PackedVector2Array = PackedVector2Array()
		var radius: float = 68.0 + float(idx) * 16.0
		for step: int in range(13):
			var a: float = -0.82 + float(step) * (1.64 / 12.0)
			pts.append(Vector2(cos(a), sin(a)) * radius)
		outer.points = pts
		outer.width = 20.0
		outer.default_color = VFX_OUTLINE
		outer.begin_cap_mode = Line2D.LINE_CAP_ROUND
		outer.end_cap_mode = Line2D.LINE_CAP_ROUND
		wave.add_child(outer)

		inner.points = pts
		inner.width = 11.0
		inner.default_color = wave_colors[idx]
		inner.begin_cap_mode = Line2D.LINE_CAP_ROUND
		inner.end_cap_mode = Line2D.LINE_CAP_ROUND
		wave.add_child(inner)

		_vfx_root.add_child(wave)
		var delay_sec: float = float(idx) * 0.065
		var tw: Tween = wave.create_tween()
		var _t1: PropertyTweener = tw.tween_property(wave, "position:x", start_x + travel_dist * _facing_sign, 0.34).set_delay(delay_sec).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		var _t2: PropertyTweener = tw.parallel().tween_property(wave, "scale", Vector2(_facing_sign * 1.45, 1.45), 0.34).set_delay(delay_sec)
		var _t3: PropertyTweener = tw.parallel().tween_property(wave, "modulate:a", 0.0, 0.14).set_delay(delay_sec + 0.22)
		var _c1: CallbackTweener = tw.tween_callback(wave.queue_free)


func _resolve_part_texture(part: DwarfPartDefinition, is_front_arm: bool) -> Texture2D:
	if part == null:
		return null
	var direct_tex: Texture2D = part.front_arm_texture if is_front_arm else part.sprite_texture
	if direct_tex != null:
		return direct_tex

	var path: String = part.front_arm_sprite_path if is_front_arm else part.sprite_path
	if path.is_empty():
		return null
	if _texture_cache.has(path):
		var cached: Variant = _texture_cache.get(path)
		if cached is Texture2D:
			return cached as Texture2D
		return null
	if not ResourceLoader.exists(path):
		return null
	var loaded: Resource = ResourceLoader.load(path)
	if loaded is Texture2D:
		var tex: Texture2D = loaded as Texture2D
		_texture_cache[path] = tex
		return tex
	return null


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
		_ground_shadow.position = Vector2.ZERO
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
	return L10n.action_callout(action_id)


func _action_color(action_id: StringName) -> Color:
	match action_id:
		CombatActions.STRIKE:
			return Color(0.98, 0.42, 0.32, 1.0)
		CombatActions.GUARD:
			return Color(0.42, 0.76, 1.0, 1.0)
		CombatActions.TAUNT:
			return Color(0.86, 0.52, 1.0, 1.0)
		CombatActions.THROWING_AXE:
			return Color(1.0, 0.62, 0.24, 1.0)
		CombatActions.ALE_GULP:
			return Color(0.54, 0.94, 0.52, 1.0)
		CombatActions.STONE_STANCE:
			return Color(0.64, 0.86, 0.98, 1.0)
		CombatActions.HEADBUTT:
			return Color(1.0, 0.36, 0.28, 1.0)
		CombatActions.ANCESTRAL_ROAST:
			return Color(1.0, 0.72, 0.24, 1.0)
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
		CombatActions.THROWING_AXE:
			return ActionIcon.ICON_THROWING_AXE
		CombatActions.ALE_GULP:
			return ActionIcon.ICON_ALE_GULP
		CombatActions.STONE_STANCE:
			return ActionIcon.ICON_STONE_STANCE
		CombatActions.HEADBUTT:
			return ActionIcon.ICON_HEADBUTT
		CombatActions.ANCESTRAL_ROAST:
			return ActionIcon.ICON_ANCESTRAL_ROAST
		_:
			return ActionIcon.ICON_PASS
