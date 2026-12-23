class_name RetirementScreen
extends Control
## Экран итогов карьеры и выбора 1 из 3 частей для потомка (Этап 3 Career, Portrait 9:16 720x1280).
## Контракт: docs/architecture/stage3-career-contract.md (§6.2), DEC-001, DEC-003, DEC-004, DEC-007.
## Не содержит карьерной математики — отображает вычисленные поля CareerState.

signal inheritance_confirmed(inherited_slot: StringName)
signal menu_requested
signal share_ghost_requested

const TAVERN_BG_PATH: String = "res://assets/arenas/tavern_arena.png"
const BASE_MARGIN_PX: int = 14
const COLOR_OUTLINE: Color = Color(0.08, 0.06, 0.10, 1.0)
const COLOR_GOLD: Color = Color(1.0, 0.84, 0.28, 1.0)
const COLOR_CHAMPION_BG: Color = Color(0.14, 0.10, 0.08, 0.72)
const COLOR_RETIRED_BG: Color = Color(0.13, 0.10, 0.17, 0.74)
const COLOR_RETIRED_BORDER: Color = Color(0.82, 0.58, 0.42, 1.0)
const COLOR_OPTION_BG: Color = Color(0.14, 0.11, 0.19, 0.86)
const COLOR_OPTION_SELECTED_BG: Color = Color(0.24, 0.19, 0.11, 0.94)

@onready var _retirement_background: TextureRect = %RetirementBackground
@onready var _safe_margin: MarginContainer = $SafeAreaMargin
@onready var _menu_button: Button = %MenuButton
@onready var _top_nav_label: Label = $SafeAreaMargin/MainVBox/TopNavRow/TopNavLabel
@onready var _hero_card_panel: PanelContainer = %HeroCardPanel
@onready var _outcome_banner_label: Label = %OutcomeBannerLabel
@onready var _generation_label: Label = %GenerationLabel
@onready var _portrait_stage: Control = %PortraitStage
@onready var _hero_dwarf_view: DwarfView = %HeroDwarfView
@onready var _hero_name_label: Label = %HeroNameLabel
@onready var _title_label: Label = %TitleLabel
@onready var _epitaph_label: Label = %EpitaphLabel
@onready var _score_label: Label = %ScoreLabel
@onready var _stats_row_label: Label = %StatsRowLabel

@onready var _choice_title_label: Label = $SafeAreaMargin/MainVBox/ChoiceHeaderVBox/ChoiceTitleLabel
@onready var _recommended_reason_label: Label = %RecommendedReasonLabel

@onready var _select_head_button: Button = %SelectHeadButton
@onready var _head_name_label: Label = %HeadNameLabel
@onready var _head_crown_label: Label = %HeadCrownLabel
@onready var _head_deltas_label: Label = %HeadDeltasLabel
@onready var _head_feature_label: Label = %HeadFeatureLabel
@onready var _head_selected_label: Label = %HeadSelectedLabel

@onready var _select_torso_button: Button = %SelectTorsoButton
@onready var _torso_name_label: Label = %TorsoNameLabel
@onready var _torso_crown_label: Label = %TorsoCrownLabel
@onready var _torso_deltas_label: Label = %TorsoDeltasLabel
@onready var _torso_feature_label: Label = %TorsoFeatureLabel
@onready var _torso_selected_label: Label = %TorsoSelectedLabel

@onready var _select_legs_button: Button = %SelectLegsButton
@onready var _legs_name_label: Label = %LegsNameLabel
@onready var _legs_crown_label: Label = %LegsCrownLabel
@onready var _legs_deltas_label: Label = %LegsDeltasLabel
@onready var _legs_feature_label: Label = %LegsFeatureLabel
@onready var _legs_selected_label: Label = %LegsSelectedLabel

@onready var _challenge_friend_button: Button = %ChallengeFriendButton
@onready var _confirm_inheritance_button: Button = %ConfirmInheritanceButton
@onready var _copy_toast_label: Label = %CopyToastLabel

var _current_career: CareerState = null
var _current_config: BalanceConfig = null
var _selected_slot: StringName = DwarfSlots.TORSO
var _toast_tween: Tween = null


func _ready() -> void:
	_load_tavern_background()
	_setup_icons()
	_apply_static_styles()
	if _select_head_button != null:
		var _e1: Error = _select_head_button.pressed.connect(func() -> void: _select_slot(DwarfSlots.HEAD))
	if _select_torso_button != null:
		var _e2: Error = _select_torso_button.pressed.connect(func() -> void: _select_slot(DwarfSlots.TORSO))
	if _select_legs_button != null:
		var _e3: Error = _select_legs_button.pressed.connect(func() -> void: _select_slot(DwarfSlots.LEGS))
	if _challenge_friend_button != null:
		var _e3b: Error = _challenge_friend_button.pressed.connect(_on_challenge_friend_pressed)
	if _confirm_inheritance_button != null:
		var _e4: Error = _confirm_inheritance_button.pressed.connect(_on_confirm_pressed)
	if _menu_button != null:
		var _e4b: Error = _menu_button.pressed.connect(_on_menu_pressed)
	if _portrait_stage != null:
		var _e5: Error = _portrait_stage.resized.connect(_layout_card_dwarf)
	if _hero_dwarf_view != null:
		_hero_dwarf_view.set_facing_right(true)
	if _copy_toast_label != null:
		_copy_toast_label.visible = false
	_apply_safe_area_margins()
	_layout_card_dwarf()
	_apply_static_texts()
	if _current_career != null:
		_refresh_view()
	else:
		_update_selection_visuals()


func _exit_tree() -> void:
	if _toast_tween != null and _toast_tween.is_valid():
		_toast_tween.kill()
	_toast_tween = null


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_apply_safe_area_margins()
		_layout_card_dwarf()
	elif what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		refresh_localization()


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if not (event is InputEventKey):
		return
	var key_event: InputEventKey = event as InputEventKey
	if not key_event.pressed or key_event.echo:
		return

	match key_event.keycode:
		KEY_1, KEY_KP_1:
			_select_slot(DwarfSlots.HEAD)
			get_viewport().set_input_as_handled()
		KEY_2, KEY_KP_2:
			_select_slot(DwarfSlots.TORSO)
			get_viewport().set_input_as_handled()
		KEY_3, KEY_KP_3:
			_select_slot(DwarfSlots.LEGS)
			get_viewport().set_input_as_handled()
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
			_on_confirm_pressed()
			get_viewport().set_input_as_handled()


func show_retirement(career: CareerState, config: BalanceConfig) -> void:
	_current_career = career
	_current_config = config if config != null else BalanceConfig.new()
	if career != null and DwarfSlots.is_valid_slot(career.recommended_slot):
		_selected_slot = career.recommended_slot
	else:
		_selected_slot = DwarfSlots.TORSO
	if is_node_ready():
		_refresh_view()


func get_selected_slot() -> StringName:
	return _selected_slot


func set_locale(_active_locale: String) -> void:
	refresh_localization()


func refresh_localization() -> void:
	if not is_node_ready():
		return
	_apply_static_texts()
	if _current_career != null:
		_refresh_view()
	else:
		_update_selection_visuals()


func _apply_static_texts() -> void:
	if _menu_button != null:
		_menu_button.text = ""
		_menu_button.tooltip_text = L10n.t(&"UI_MENU_SHORT", "Меню")
	if _top_nav_label != null:
		_top_nav_label.visible = false
	if _choice_title_label != null:
		_choice_title_label.text = L10n.t(&"UI_RETIRE_PICK_PROMPT", "ВЫБЕРИТЕ 1 ЧАСТЬ ДЛЯ ПОТОМКА")
	if _recommended_reason_label != null:
		_recommended_reason_label.visible = false
	if _head_crown_label != null:
		_head_crown_label.text = "★"
	if _torso_crown_label != null:
		_torso_crown_label.text = "★"
	if _legs_crown_label != null:
		_legs_crown_label.text = "★"
	if _head_selected_label != null:
		_head_selected_label.text = "✓"
	if _torso_selected_label != null:
		_torso_selected_label.text = "✓"
	if _legs_selected_label != null:
		_legs_selected_label.text = "✓"
	if _challenge_friend_button != null:
		_challenge_friend_button.text = L10n.t(&"UI_GHOST_BTN_CHALLENGE", "Бросить вызов другу")
	if _confirm_inheritance_button != null:
		_confirm_inheritance_button.text = _strip_hotkey_hint(L10n.t(&"UI_RETIRE_CONFIRM", "ПЕРЕДАТЬ ПОТОМКУ"))
	if _copy_toast_label != null:
		_copy_toast_label.text = L10n.t(&"UI_GHOST_COPIED_TOAST", "Код вызова скопирован!")


func show_copy_toast() -> void:
	if _copy_toast_label == null:
		return
	_copy_toast_label.text = L10n.t(&"UI_GHOST_COPIED_TOAST", "Код вызова скопирован!")
	_copy_toast_label.modulate = Color.WHITE
	_copy_toast_label.visible = true
	if _toast_tween != null and _toast_tween.is_valid():
		_toast_tween.kill()
	if not is_inside_tree():
		return
	_toast_tween = create_tween()
	var _wait: IntervalTweener = _toast_tween.tween_interval(1.6)
	var _fade: PropertyTweener = _toast_tween.tween_property(_copy_toast_label, "modulate:a", 0.0, 0.4)
	var _hide: CallbackTweener = _toast_tween.tween_callback(func() -> void:
		if _copy_toast_label != null:
			_copy_toast_label.visible = false
			_copy_toast_label.modulate = Color.WHITE
	)


func _select_slot(slot: StringName) -> void:
	if not DwarfSlots.is_valid_slot(slot):
		return
	_selected_slot = slot
	_update_selection_visuals()


func _on_confirm_pressed() -> void:
	if not DwarfSlots.is_valid_slot(_selected_slot):
		_selected_slot = DwarfSlots.TORSO
	inheritance_confirmed.emit(_selected_slot)


func _on_menu_pressed() -> void:
	menu_requested.emit()


func _on_challenge_friend_pressed() -> void:
	share_ghost_requested.emit()
	show_copy_toast()


func _refresh_view() -> void:
	_apply_static_texts()
	if _current_career == null or _current_career.profile == null:
		return
	var career: CareerState = _current_career
	var profile: DwarfProfile = career.profile
	var stats: CareerStats = career.stats if career.stats != null else CareerStats.new()
	var is_champ: bool = career.is_champion()

	if _hero_card_panel != null:
		var card_bg: Color = COLOR_CHAMPION_BG if is_champ else COLOR_RETIRED_BG
		var card_border: Color = COLOR_GOLD if is_champ else COLOR_RETIRED_BORDER
		_hero_card_panel.add_theme_stylebox_override("panel", _make_cartoon_box(card_bg, card_border, 4, 16))

	if _outcome_banner_label != null:
		_outcome_banner_label.text = (
			L10n.t(&"UI_RETIRE_CHAMPION_BANNER", "ЗАЛ ДОБЛЕСТИ")
			if is_champ
			else L10n.t(&"UI_RETIRE_RETIRED_BANNER", "ЗАСЛУЖЕННАЯ ПЕНСИЯ")
		)
		_outcome_banner_label.add_theme_color_override(
			"font_color",
			COLOR_GOLD if is_champ else Color(0.96, 0.76, 0.58, 1.0)
		)

	if _generation_label != null:
		_generation_label.text = "#%d" % maxi(1, profile.generation)
	if _hero_name_label != null:
		_hero_name_label.text = L10n.dwarf_display_name(profile.display_name)
	if _title_label != null:
		_title_label.text = L10n.title_text(career.title_id, career.career_title)
	if _epitaph_label != null:
		_epitaph_label.text = L10n.epitaph_text(career.title_id, career.career_epitaph)
	if _score_label != null:
		if stats.draws > 0:
			_score_label.text = "%d–%d (%d)" % [stats.wins, stats.losses, stats.draws]
		else:
			_score_label.text = "%d–%d" % [stats.wins, stats.losses]
	if _stats_row_label != null:
		var total_dmg: int = stats.physical_damage_dealt + stats.mental_damage_dealt
		if L10n.get_active_locale() == L10n.LOCALE_EN:
			_stats_row_label.text = "%d r · %d dmg · %d blk" % [
				stats.total_rounds,
				total_dmg,
				stats.successful_blocks,
			]
		else:
			_stats_row_label.text = "%d р. · %d ур. · %d бл." % [
				stats.total_rounds,
				total_dmg,
				stats.successful_blocks,
			]

	if _hero_dwarf_view != null:
		_hero_dwarf_view.set_facing_right(true)
		_hero_dwarf_view.apply_profile(profile)
		_hero_dwarf_view.reset_to_idle()

	if _recommended_reason_label != null:
		_recommended_reason_label.text = L10n.recommend_reason_text(career.recommended_reason_code)
		_recommended_reason_label.visible = false

	var rec_slot: StringName = career.recommended_slot
	_populate_option_button(
		_head_name_label,
		_head_crown_label,
		_head_deltas_label,
		_head_feature_label,
		"[1] %s" % L10n.slot_name(DwarfSlots.HEAD, true),
		profile.head,
		rec_slot == DwarfSlots.HEAD
	)
	_populate_option_button(
		_torso_name_label,
		_torso_crown_label,
		_torso_deltas_label,
		_torso_feature_label,
		"[2] %s" % L10n.slot_name(DwarfSlots.TORSO, true),
		profile.torso,
		rec_slot == DwarfSlots.TORSO
	)
	_populate_option_button(
		_legs_name_label,
		_legs_crown_label,
		_legs_deltas_label,
		_legs_feature_label,
		"[3] %s" % L10n.slot_name(DwarfSlots.LEGS, true),
		profile.legs,
		rec_slot == DwarfSlots.LEGS
	)

	_update_selection_visuals()
	_layout_card_dwarf()
	if _confirm_inheritance_button != null and is_visible_in_tree():
		_confirm_inheritance_button.grab_focus()


func _populate_option_button(
	name_lbl: Label,
	crown_lbl: Label,
	deltas_lbl: Label,
	feature_lbl: Label,
	slot_prefix: String,
	part: DwarfPartDefinition,
	is_recommended: bool
) -> void:
	if crown_lbl != null:
		crown_lbl.visible = is_recommended

	if part == null:
		if name_lbl != null:
			name_lbl.text = "%s: —" % slot_prefix
		if deltas_lbl != null:
			deltas_lbl.text = ""
		if feature_lbl != null:
			feature_lbl.text = ""
		return

	if name_lbl != null:
		name_lbl.text = L10n.part_name(part)
	if deltas_lbl != null:
		var deltas_txt: String = _format_part_deltas(part)
		deltas_lbl.text = deltas_txt
		deltas_lbl.visible = not deltas_txt.is_empty()
	if feature_lbl != null:
		if part.ability != null:
			var ab: AbilityDefinition = part.ability
			feature_lbl.text = "%s · %s" % [L10n.ability_name(ab), L10n.ability_desc(ab)]
		elif part.passive_id != &"":
			var short_p: String = L10n.passive_short(part.passive_id, L10n.passive_desc(part))
			feature_lbl.text = "%s · %s" % [L10n.passive_name(part), short_p]
		else:
			feature_lbl.text = L10n.part_desc(part)


func _update_selection_visuals() -> void:
	_style_option_button(_select_head_button, _head_selected_label, _selected_slot == DwarfSlots.HEAD)
	_style_option_button(_select_torso_button, _torso_selected_label, _selected_slot == DwarfSlots.TORSO)
	_style_option_button(_select_legs_button, _legs_selected_label, _selected_slot == DwarfSlots.LEGS)


func _style_option_button(btn: Button, selected_lbl: Label, is_selected: bool) -> void:
	if selected_lbl != null:
		selected_lbl.visible = is_selected
	if btn == null:
		return
	var bg: Color = COLOR_OPTION_SELECTED_BG if is_selected else COLOR_OPTION_BG
	var border: Color = COLOR_GOLD if is_selected else Color(0.36, 0.31, 0.46, 1.0)
	var border_w: int = 5 if is_selected else 3
	var normal_style: StyleBoxFlat = _make_cartoon_box(bg, border, border_w, 12)
	var hover_style: StyleBoxFlat = _make_cartoon_box(bg.lightened(0.08), COLOR_GOLD, 4, 12)
	var pressed_style: StyleBoxFlat = _make_cartoon_box(bg.darkened(0.06), COLOR_GOLD, 5, 12)
	btn.add_theme_stylebox_override("normal", normal_style)
	btn.add_theme_stylebox_override("hover", hover_style)
	btn.add_theme_stylebox_override("pressed", pressed_style)
	btn.add_theme_stylebox_override("focus", hover_style)


func _format_part_deltas(part: DwarfPartDefinition) -> String:
	var chunks: Array[String] = []
	if part.hp_delta != 0:
		chunks.append("%+d HP" % part.hp_delta)
	if part.strength_delta != 0:
		chunks.append("%+d %s" % [part.strength_delta, L10n.t(&"UI_STAT_STR_SHORT", "СИЛ")])
	if part.charisma_delta != 0:
		chunks.append("%+d %s" % [part.charisma_delta, L10n.t(&"UI_STAT_CHA_SHORT", "ХАР")])
	if part.stamina_delta != 0:
		chunks.append("%+d SP" % part.stamina_delta)
	return " · ".join(chunks)


func _setup_icons() -> void:
	if _menu_button != null:
		var _back_icon: ActionIcon = ActionIcon.attach_centered_icon(_menu_button, ActionIcon.ICON_BACK, Vector2(22.0, 22.0))


static func _strip_hotkey_hint(raw: String) -> String:
	return raw.replace("  [Enter]", "").replace(" [Enter]", "").replace("[Enter]", "").strip_edges()


func _load_tavern_background() -> void:
	if _retirement_background == null:
		return
	if ResourceLoader.exists(TAVERN_BG_PATH):
		var res: Resource = ResourceLoader.load(TAVERN_BG_PATH)
		if res is Texture2D:
			_retirement_background.texture = res as Texture2D
			_retirement_background.visible = true
			return
	_retirement_background.texture = null
	_retirement_background.visible = false


func _apply_static_styles() -> void:
	if _menu_button != null:
		_menu_button.add_theme_stylebox_override("normal", _make_cartoon_box(Color(0.22, 0.18, 0.30, 0.96), COLOR_OUTLINE, 3, 10))
		_menu_button.add_theme_stylebox_override("hover", _make_cartoon_box(Color(0.30, 0.24, 0.42, 1.0), COLOR_GOLD, 3, 10))
	if _challenge_friend_button != null:
		_challenge_friend_button.add_theme_stylebox_override("normal", _make_cartoon_box(Color(0.16, 0.30, 0.44, 0.96), Color(0.42, 0.82, 0.96, 1.0), 3, 12))
		_challenge_friend_button.add_theme_stylebox_override("hover", _make_cartoon_box(Color(0.22, 0.40, 0.58, 1.0), COLOR_GOLD, 3, 12))
		_challenge_friend_button.add_theme_stylebox_override("pressed", _make_cartoon_box(Color(0.12, 0.24, 0.36, 1.0), COLOR_GOLD, 4, 12))
	if _copy_toast_label != null:
		_copy_toast_label.add_theme_stylebox_override("normal", _make_cartoon_box(Color(0.10, 0.22, 0.28, 0.96), COLOR_GOLD, 3, 12))
	if _confirm_inheritance_button != null:
		_confirm_inheritance_button.add_theme_stylebox_override("normal", _make_cartoon_box(Color(0.22, 0.66, 0.38, 1.0), COLOR_OUTLINE, 4, 14))
		_confirm_inheritance_button.add_theme_stylebox_override("hover", _make_cartoon_box(Color(0.28, 0.76, 0.44, 1.0), COLOR_GOLD, 4, 14))
		_confirm_inheritance_button.add_theme_stylebox_override("pressed", _make_cartoon_box(Color(0.18, 0.54, 0.30, 1.0), COLOR_GOLD, 5, 14))
		_confirm_inheritance_button.add_theme_stylebox_override("focus", _make_cartoon_box(Color(0.28, 0.76, 0.44, 1.0), COLOR_GOLD, 4, 14))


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


func _layout_card_dwarf() -> void:
	if _portrait_stage == null or _hero_dwarf_view == null:
		return
	var stage_size: Vector2 = _portrait_stage.size
	if stage_size.x <= 1.0 or stage_size.y <= 1.0:
		return
	var dwarf_scale: float = clampf(minf(stage_size.x / 420.0, (stage_size.y - 30.0) / 420.0), 0.56, 1.08)
	_hero_dwarf_view.position = Vector2(stage_size.x * 0.5, stage_size.y - 24.0)
	_hero_dwarf_view.scale = Vector2(dwarf_scale, dwarf_scale)
