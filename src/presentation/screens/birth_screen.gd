class_name BirthScreen
extends Control
## Экран рождения нового дварфа династии (Этап 3 Career, Portrait 9:16 720x1280).
## Контракт: docs/architecture/stage3-career-contract.md (§6.1), DEC-001, DEC-003, DEC-004, DEC-007.
## Не содержит игровой и карьерной логики — отображает переданный CareerState.

signal enter_tavern_requested
signal menu_requested
signal rules_requested

const BASE_MARGIN_PX: int = 16
const COLOR_OUTLINE: Color = Color(0.08, 0.06, 0.10, 1.0)
const COLOR_CARD_BG: Color = Color(0.18, 0.14, 0.22, 0.96)
const COLOR_INHERITED_BG: Color = Color(0.24, 0.19, 0.12, 0.98)
const COLOR_GOLD: Color = Color(1.0, 0.84, 0.28, 1.0)

@onready var _safe_margin: MarginContainer = $SafeAreaMargin
@onready var _menu_button: Button = %MenuButton
@onready var _rules_button: Button = %RulesButton
@onready var _generation_badge: PanelContainer = %GenerationBadge
@onready var _generation_label: Label = %GenerationLabel
@onready var _hero_name_label: Label = %HeroNameLabel
@onready var _inheritance_banner: PanelContainer = %InheritanceBanner
@onready var _inheritance_label: Label = %InheritanceLabel

@onready var _portrait_panel: PanelContainer = %PortraitPanel
@onready var _portrait_stage: Control = %PortraitStage
@onready var _portrait_floor: ColorRect = %PortraitFloor
@onready var _portrait_floor_line: ColorRect = %PortraitFloorLine
@onready var _hero_dwarf_view: DwarfView = %HeroDwarfView
@onready var _stats_summary_label: Label = %StatsSummaryLabel

@onready var _head_part_card: PanelContainer = %HeadPartCard
@onready var _head_title_label: Label = %HeadTitleLabel
@onready var _head_inherited_tag: Label = %HeadInheritedTag
@onready var _head_deltas_label: Label = %HeadDeltasLabel
@onready var _head_feature_label: Label = %HeadFeatureLabel

@onready var _torso_part_card: PanelContainer = %TorsoPartCard
@onready var _torso_title_label: Label = %TorsoTitleLabel
@onready var _torso_inherited_tag: Label = %TorsoInheritedTag
@onready var _torso_deltas_label: Label = %TorsoDeltasLabel
@onready var _torso_feature_label: Label = %TorsoFeatureLabel

@onready var _legs_part_card: PanelContainer = %LegsPartCard
@onready var _legs_title_label: Label = %LegsTitleLabel
@onready var _legs_inherited_tag: Label = %LegsInheritedTag
@onready var _legs_deltas_label: Label = %LegsDeltasLabel
@onready var _legs_feature_label: Label = %LegsFeatureLabel

@onready var _enter_tavern_button: Button = %EnterTavernButton

var _current_career: CareerState = null
var _current_config: BalanceConfig = null


func _ready() -> void:
	_apply_visual_styles()
	if _enter_tavern_button != null:
		var _e1: Error = _enter_tavern_button.pressed.connect(_on_enter_tavern_pressed)
	if _menu_button != null:
		var _e1b: Error = _menu_button.pressed.connect(_on_menu_pressed)
	if _rules_button != null:
		var _e1c: Error = _rules_button.pressed.connect(_on_rules_pressed)
	if _portrait_stage != null:
		var _e2: Error = _portrait_stage.resized.connect(_layout_portrait_dwarf)
	if _hero_dwarf_view != null:
		_hero_dwarf_view.set_facing_right(true)
	_apply_safe_area_margins()
	_layout_portrait_dwarf()
	if _current_career != null:
		_refresh_view()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_apply_safe_area_margins()
		_layout_portrait_dwarf()


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if not (event is InputEventKey):
		return
	var key_event: InputEventKey = event as InputEventKey
	if not key_event.pressed or key_event.echo:
		return
	if key_event.keycode == KEY_ENTER or key_event.keycode == KEY_KP_ENTER or key_event.keycode == KEY_SPACE:
		_on_enter_tavern_pressed()
		get_viewport().set_input_as_handled()


func show_hero(career: CareerState, config: BalanceConfig) -> void:
	_current_career = career
	_current_config = config if config != null else BalanceConfig.new()
	if is_node_ready():
		_refresh_view()


func _on_enter_tavern_pressed() -> void:
	enter_tavern_requested.emit()


func _on_menu_pressed() -> void:
	menu_requested.emit()


func _on_rules_pressed() -> void:
	rules_requested.emit()


func _refresh_view() -> void:
	if _current_career == null or _current_career.profile == null:
		return
	var profile: DwarfProfile = _current_career.profile
	var gen_num: int = maxi(1, profile.generation)

	if _generation_label != null:
		_generation_label.text = "ПОКОЛЕНИЕ #%d" % gen_num
	if _hero_name_label != null:
		_hero_name_label.text = profile.display_name

	var has_inh: bool = profile.has_inheritance()
	if _inheritance_banner != null:
		_inheritance_banner.visible = has_inh
	if _inheritance_label != null and has_inh:
		var parent_name: String = profile.parent_display_name if not profile.parent_display_name.is_empty() else "предка"
		var inh_part: DwarfPartDefinition = profile.get_inherited_part()
		var part_label: String = inh_part.display_name if inh_part != null else String(profile.inherited_part_id)
		_inheritance_label.text = "★ Наследие от %s: %s" % [parent_name, part_label]

	if _hero_dwarf_view != null:
		_hero_dwarf_view.set_facing_right(true)
		_hero_dwarf_view.apply_profile(profile)
		_hero_dwarf_view.reset_to_idle()

	if _stats_summary_label != null and profile.stats != null:
		var start_sp: int = _compute_starting_sp(profile)
		_stats_summary_label.text = "HP %d   ·   СИЛ %d   ·   ХАР %d   ·   SP %d/%d" % [
			profile.stats.max_hp,
			profile.stats.strength,
			profile.stats.charisma,
			start_sp,
			profile.stats.max_stamina,
		]

	_populate_part_card(
		_head_part_card,
		_head_title_label,
		_head_inherited_tag,
		_head_deltas_label,
		_head_feature_label,
		"ГОЛОВА",
		profile.head,
		has_inh and profile.inherited_slot == DwarfSlots.HEAD
	)
	_populate_part_card(
		_torso_part_card,
		_torso_title_label,
		_torso_inherited_tag,
		_torso_deltas_label,
		_torso_feature_label,
		"ТОРС",
		profile.torso,
		has_inh and profile.inherited_slot == DwarfSlots.TORSO
	)
	_populate_part_card(
		_legs_part_card,
		_legs_title_label,
		_legs_inherited_tag,
		_legs_deltas_label,
		_legs_feature_label,
		"НОГИ",
		profile.legs,
		has_inh and profile.inherited_slot == DwarfSlots.LEGS
	)

	_layout_portrait_dwarf()
	if _enter_tavern_button != null and is_visible_in_tree():
		_enter_tavern_button.grab_focus()


func _populate_part_card(
	card: PanelContainer,
	title_lbl: Label,
	inh_tag: Label,
	deltas_lbl: Label,
	feature_lbl: Label,
	slot_title: String,
	part: DwarfPartDefinition,
	is_inherited: bool
) -> void:
	if card != null:
		var bg: Color = COLOR_INHERITED_BG if is_inherited else COLOR_CARD_BG
		var border: Color = COLOR_GOLD if is_inherited else Color(0.36, 0.31, 0.46, 1.0)
		var border_w: int = 4 if is_inherited else 3
		card.add_theme_stylebox_override("panel", _make_cartoon_box(bg, border, border_w, 12))

	if inh_tag != null:
		inh_tag.visible = is_inherited

	if part == null:
		if title_lbl != null:
			title_lbl.text = "%s: —" % slot_title
		if deltas_lbl != null:
			deltas_lbl.text = ""
		if feature_lbl != null:
			feature_lbl.text = ""
		return

	if title_lbl != null:
		title_lbl.text = "%s · %s" % [slot_title, part.display_name]
	if deltas_lbl != null:
		deltas_lbl.text = _format_part_deltas(part)
	if feature_lbl != null:
		if part.ability != null:
			var ab: AbilityDefinition = part.ability
			var cost_text: String = "%d SP" % ab.stamina_cost
			var cd_text: String = (" · КД %d р." % ab.cooldown_rounds) if ab.cooldown_rounds > 0 else ""
			feature_lbl.text = "Активка: %s (%s · %d зар.%s) — %s" % [
				ab.display_name,
				cost_text,
				ab.max_charges,
				cd_text,
				ab.short_description,
			]
			feature_lbl.add_theme_color_override("font_color", Color(0.96, 0.88, 0.62, 1.0))
		elif part.passive_id != &"":
			feature_lbl.text = "Пассив: %s — %s" % [part.passive_name, part.passive_description]
			feature_lbl.add_theme_color_override("font_color", Color(0.84, 0.92, 1.0, 1.0))
		else:
			feature_lbl.text = part.description
			feature_lbl.add_theme_color_override("font_color", Color(0.82, 0.80, 0.88, 1.0))


func _compute_starting_sp(profile: DwarfProfile) -> int:
	if _current_config == null or profile == null or profile.stats == null:
		return 40
	var base_sp: int = _current_config.starting_stamina
	if profile.has_passive(CombatPassives.SECOND_WIND):
		base_sp += _current_config.get_passive_value(CombatPassives.SECOND_WIND)
	return clampi(base_sp, 0, profile.stats.max_stamina)


func _format_part_deltas(part: DwarfPartDefinition) -> String:
	var chunks: Array[String] = []
	if part.hp_delta != 0:
		chunks.append("%+d HP" % part.hp_delta)
	if part.strength_delta != 0:
		chunks.append("%+d СИЛ" % part.strength_delta)
	if part.charisma_delta != 0:
		chunks.append("%+d ХАР" % part.charisma_delta)
	if part.stamina_delta != 0:
		chunks.append("%+d SP" % part.stamina_delta)
	return " · ".join(chunks) if not chunks.is_empty() else "Базовые статы"


func _apply_visual_styles() -> void:
	if _generation_badge != null:
		_generation_badge.add_theme_stylebox_override(
			"panel",
			_make_cartoon_box(Color(0.20, 0.15, 0.28, 0.96), COLOR_GOLD, 3, 10)
		)
	if _menu_button != null:
		_menu_button.add_theme_stylebox_override("normal", _make_cartoon_box(Color(0.22, 0.18, 0.30, 0.96), COLOR_OUTLINE, 3, 10))
		_menu_button.add_theme_stylebox_override("hover", _make_cartoon_box(Color(0.30, 0.24, 0.42, 1.0), COLOR_GOLD, 3, 10))
	if _rules_button != null:
		_rules_button.add_theme_stylebox_override("normal", _make_cartoon_box(Color(0.20, 0.32, 0.48, 0.96), COLOR_OUTLINE, 3, 10))
		_rules_button.add_theme_stylebox_override("hover", _make_cartoon_box(Color(0.28, 0.44, 0.64, 1.0), COLOR_GOLD, 3, 10))
	if _inheritance_banner != null:
		_inheritance_banner.add_theme_stylebox_override(
			"panel",
			_make_cartoon_box(Color(0.28, 0.21, 0.10, 0.96), COLOR_GOLD, 3, 10)
		)
	if _portrait_panel != null:
		_portrait_panel.add_theme_stylebox_override(
			"panel",
			_make_cartoon_box(Color(0.15, 0.12, 0.19, 0.96), COLOR_OUTLINE, 4, 16)
		)
	if _enter_tavern_button != null:
		_enter_tavern_button.add_theme_stylebox_override("normal", _make_cartoon_box(Color(0.22, 0.66, 0.38, 1.0), COLOR_OUTLINE, 4, 14))
		_enter_tavern_button.add_theme_stylebox_override("hover", _make_cartoon_box(Color(0.28, 0.76, 0.44, 1.0), COLOR_GOLD, 4, 14))
		_enter_tavern_button.add_theme_stylebox_override("pressed", _make_cartoon_box(Color(0.18, 0.54, 0.30, 1.0), COLOR_GOLD, 5, 14))
		_enter_tavern_button.add_theme_stylebox_override("focus", _make_cartoon_box(Color(0.28, 0.76, 0.44, 1.0), COLOR_GOLD, 4, 14))


func _make_cartoon_box(
	bg_color: Color,
	border_color: Color,
	border_width: int,
	corner_radius: int
) -> StyleBoxFlat:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = bg_color
	box.border_color = border_color
	box.set_border_width_all(border_width)
	box.set_corner_radius_all(corner_radius)
	box.content_margin_left = 12.0
	box.content_margin_right = 12.0
	box.content_margin_top = 8.0
	box.content_margin_bottom = 8.0
	return box


func _apply_safe_area_margins() -> void:
	if _safe_margin == null:
		return
	var left_pad: int = BASE_MARGIN_PX
	var right_pad: int = BASE_MARGIN_PX
	var top_pad: int = BASE_MARGIN_PX
	var bottom_pad: int = BASE_MARGIN_PX

	if OS.has_feature("android") or OS.has_feature("ios"):
		var safe_area: Rect2i = DisplayServer.get_display_safe_area()
		var win_pos: Vector2i = DisplayServer.window_get_position()
		var win_size: Vector2i = DisplayServer.window_get_size()
		var viewport_rect: Rect2 = get_viewport_rect()
		if safe_area.size.x > 0 and safe_area.size.y > 0 and win_size.x > 0 and win_size.y > 0 and viewport_rect.size.x > 0.0 and viewport_rect.size.y > 0.0:
			var win_end: Vector2i = win_pos + win_size
			var scale_x: float = viewport_rect.size.x / float(win_size.x)
			var scale_y: float = viewport_rect.size.y / float(win_size.y)
			var max_pad_x: int = int(viewport_rect.size.x * 0.15)
			var max_pad_y: int = int(viewport_rect.size.y * 0.15)
			left_pad += clampi(int(roundf(float(safe_area.position.x - win_pos.x) * scale_x)), 0, max_pad_x)
			top_pad += clampi(int(roundf(float(safe_area.position.y - win_pos.y) * scale_y)), 0, max_pad_y)
			right_pad += clampi(int(roundf(float(win_end.x - safe_area.end.x) * scale_x)), 0, max_pad_x)
			bottom_pad += clampi(int(roundf(float(win_end.y - safe_area.end.y) * scale_y)), 0, max_pad_y)

	_safe_margin.add_theme_constant_override("margin_left", left_pad)
	_safe_margin.add_theme_constant_override("margin_right", right_pad)
	_safe_margin.add_theme_constant_override("margin_top", top_pad)
	_safe_margin.add_theme_constant_override("margin_bottom", bottom_pad)


func _layout_portrait_dwarf() -> void:
	if _portrait_stage == null:
		return
	var stage_size: Vector2 = _portrait_stage.size
	if stage_size.x <= 1.0 or stage_size.y <= 1.0:
		return

	var ground_y: float = stage_size.y - 36.0
	var dwarf_scale: float = clampf(minf(stage_size.x / 520.0, (stage_size.y - 44.0) / 420.0), 0.48, 0.88)

	if _portrait_floor != null:
		var floor_top: float = ground_y - 26.0
		_portrait_floor.position = Vector2(0.0, floor_top)
		_portrait_floor.size = Vector2(stage_size.x, stage_size.y - floor_top)
	if _portrait_floor_line != null:
		_portrait_floor_line.position = Vector2(0.0, ground_y - 30.0)
		_portrait_floor_line.size = Vector2(stage_size.x, 5.0)
	if _hero_dwarf_view != null:
		_hero_dwarf_view.position = Vector2(stage_size.x * 0.5, ground_y)
		_hero_dwarf_view.scale = Vector2(dwarf_scale, dwarf_scale)
