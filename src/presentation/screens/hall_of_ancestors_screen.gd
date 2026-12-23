class_name HallOfAncestorsScreen
extends Control
## Экран Зала предков (Этап 4 PvE MVP, Portrait 9:16 720x1280).
## Контракт: docs/architecture/stage4-pve-mvp-contract.md (§5.3) и docs/gdd/stage4-pve-mvp.md (§4).
## Только чтение массива AncestorRecord; никаких боевых бонусов.

signal back_requested
signal share_ancestor_ghost_requested(record: AncestorRecord)

const BASE_MARGIN_PX: int = 14
const COLOR_OUTLINE: Color = Color(0.08, 0.06, 0.10, 1.0)
const COLOR_GOLD: Color = Color(1.0, 0.84, 0.28, 1.0)
const COLOR_BRONZE: Color = Color(0.86, 0.62, 0.42, 1.0)
const COLOR_CARD_CHAMP: Color = Color(0.20, 0.16, 0.12, 0.98)
const COLOR_CARD_RETIRED: Color = Color(0.18, 0.14, 0.22, 0.98)

@onready var _safe_margin: MarginContainer = $SafeAreaMargin
@onready var _back_button: Button = %BackButton
@onready var _header_title_label: Label = $SafeAreaMargin/MainVBox/HeaderRow/HeaderTitle
@onready var _summary_panel: PanelContainer = %SummaryPanel
@onready var _summary_label: Label = %SummaryLabel

@onready var _empty_state_panel: PanelContainer = %EmptyStatePanel
@onready var _empty_title_label: Label = $SafeAreaMargin/MainVBox/EmptyStatePanel/EmptyCenter/EmptyVBox/EmptyTitle
@onready var _empty_desc_label: Label = $SafeAreaMargin/MainVBox/EmptyStatePanel/EmptyCenter/EmptyVBox/EmptyDesc
@onready var _empty_back_button: Button = %EmptyBackButton

@onready var _content_container: VBoxContainer = %ContentContainer
@onready var _list_header_label: Label = $SafeAreaMargin/MainVBox/ContentContainer/ListHeaderLabel
@onready var _selected_card_panel: PanelContainer = %SelectedCardPanel
@onready var _portrait_stage: Control = %PortraitStage
@onready var _selected_dwarf_view: DwarfView = %SelectedDwarfView
@onready var _selected_name_label: Label = %SelectedNameLabel
@onready var _selected_generation_label: Label = %SelectedGenerationLabel
@onready var _selected_outcome_label: Label = %SelectedOutcomeLabel
@onready var _selected_title_label: Label = %SelectedTitleLabel
@onready var _selected_epitaph_label: Label = %SelectedEpitaphLabel
@onready var _selected_stats_label: Label = %SelectedStatsLabel
@onready var _selected_passed_part_label: Label = %SelectedPassedPartLabel
@onready var _selected_inherited_label: Label = %SelectedInheritedLabel
@onready var _challenge_ancestor_button: Button = %ChallengeAncestorButton
@onready var _ancestors_list: VBoxContainer = %AncestorsList
@onready var _copy_toast_label: Label = %CopyToastLabel

var _sorted_ancestors: Array[AncestorRecord] = []
var _catalog: DwarfPartCatalog = null
var _config: BalanceConfig = null
var _selected_index: int = -1
var _row_buttons: Array[Button] = []
var _toast_tween: Tween = null


func _ready() -> void:
	_apply_static_styles()
	if _back_button != null:
		var _e1: Error = _back_button.pressed.connect(_on_back_pressed)
	if _empty_back_button != null:
		var _e2: Error = _empty_back_button.pressed.connect(_on_back_pressed)
	if _challenge_ancestor_button != null:
		var _e2b: Error = _challenge_ancestor_button.pressed.connect(_on_challenge_ancestor_pressed)
	if _portrait_stage != null:
		var _e3: Error = _portrait_stage.resized.connect(_layout_selected_dwarf)
	if _selected_dwarf_view != null:
		_selected_dwarf_view.set_facing_right(true)
	if _copy_toast_label != null:
		_copy_toast_label.visible = false
	_apply_safe_area_margins()
	_layout_selected_dwarf()
	_refresh_view()


func _exit_tree() -> void:
	if _toast_tween != null and _toast_tween.is_valid():
		_toast_tween.kill()
	_toast_tween = null


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_apply_safe_area_margins()
		_layout_selected_dwarf()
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
	if key_event.keycode == KEY_ESCAPE:
		_on_back_pressed()
		get_viewport().set_input_as_handled()


func show_hall(
	ancestors: Array[AncestorRecord],
	catalog: DwarfPartCatalog,
	config: BalanceConfig
) -> void:
	_catalog = catalog
	_config = config if config != null else BalanceConfig.new()
	_sorted_ancestors = []
	for rec: AncestorRecord in ancestors:
		if rec != null:
			_sorted_ancestors.append(rec.clone())

	# Сортировка строго по generation по убыванию (#N -> #1).
	_sorted_ancestors.sort_custom(func(a: AncestorRecord, b: AncestorRecord) -> bool:
		return a.generation > b.generation
	)
	_selected_index = 0 if not _sorted_ancestors.is_empty() else -1

	if is_node_ready():
		_refresh_view()


func get_selected_ancestor_index() -> int:
	return _selected_index


func set_locale(_active_locale: String) -> void:
	refresh_localization()


func refresh_localization() -> void:
	if not is_node_ready():
		return
	_refresh_view()


func _apply_static_texts() -> void:
	if _back_button != null:
		_back_button.text = L10n.t(&"UI_BACK_MENU", "← Меню")
	if _header_title_label != null:
		_header_title_label.text = L10n.t(&"UI_HALL_HEADER", "ЗАЛ ПРЕДКОВ")
	if _empty_title_label != null:
		_empty_title_label.text = L10n.t(&"UI_HALL_EMPTY_TITLE", "Зал пока пуст")
	if _empty_desc_label != null:
		_empty_desc_label.text = L10n.t(
			&"UI_HALL_EMPTY_BODY",
			"Сыграй первую карьеру до 3 побед или 3 поражений — здесь появится твой первый легендарный предок."
		)
	if _empty_back_button != null:
		_empty_back_button.text = L10n.t(&"UI_HALL_EMPTY_BACK", "Вернуться в меню")
	if _list_header_label != null:
		_list_header_label.text = L10n.t(&"UI_HALL_LIST_HEADER", "История династии (от свежего к первому):")
	if _challenge_ancestor_button != null:
		_challenge_ancestor_button.text = L10n.t(&"UI_GHOST_BTN_CHALLENGE", "Бросить вызов другу")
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


func _on_back_pressed() -> void:
	back_requested.emit()


func _on_challenge_ancestor_pressed() -> void:
	if _selected_index < 0 or _selected_index >= _sorted_ancestors.size():
		return
	share_ancestor_ghost_requested.emit(_sorted_ancestors[_selected_index].clone())
	show_copy_toast()


func _select_ancestor(index: int) -> void:
	if index < 0 or index >= _sorted_ancestors.size():
		return
	_selected_index = index
	_refresh_selected_card()
	_refresh_row_styles()


func _refresh_view() -> void:
	_apply_static_texts()
	var total: int = _sorted_ancestors.size()
	var champs: int = 0
	var retired: int = 0
	for rec: AncestorRecord in _sorted_ancestors:
		if rec.outcome == &"champion":
			champs += 1
		else:
			retired += 1

	if _summary_label != null:
		_summary_label.text = L10n.tf(
			&"UI_HALL_SUMMARY",
			[total, champs, retired],
			"Поколений: %d · Чемпионов: %d · На пенсии: %d"
		)

	var is_empty: bool = _sorted_ancestors.is_empty()
	if _empty_state_panel != null:
		_empty_state_panel.visible = is_empty
	if _content_container != null:
		_content_container.visible = not is_empty

	if is_empty:
		_selected_index = -1
		_clear_ancestors_list()
		return

	if _selected_index < 0 or _selected_index >= _sorted_ancestors.size():
		_selected_index = 0

	_rebuild_ancestors_list()
	_refresh_selected_card()
	_refresh_row_styles()
	_layout_selected_dwarf()


func _refresh_selected_card() -> void:
	if _selected_index < 0 or _selected_index >= _sorted_ancestors.size():
		return
	var rec: AncestorRecord = _sorted_ancestors[_selected_index]
	var is_champ: bool = rec.outcome == &"champion"

	if _selected_card_panel != null:
		var bg: Color = COLOR_CARD_CHAMP if is_champ else COLOR_CARD_RETIRED
		var border: Color = COLOR_GOLD if is_champ else COLOR_BRONZE
		_selected_card_panel.add_theme_stylebox_override("panel", _make_box(bg, border, 4, 16))

	if _selected_name_label != null:
		_selected_name_label.text = L10n.dwarf_display_name(rec.display_name)
	if _selected_generation_label != null:
		_selected_generation_label.text = L10n.tf(&"UI_HALL_GEN", [rec.generation], "Поколение #%d")
	if _selected_outcome_label != null:
		var score_str: String = "%d–%d" % [rec.wins, rec.losses]
		if rec.draws > 0:
			score_str += L10n.tf(&"UI_HALL_DRAWS_INLINE", [rec.draws], " · %dН")
		_selected_outcome_label.text = (
			L10n.tf(&"UI_HALL_OUTCOME_CHAMP", [score_str], "★ Чемпион · %s")
			if is_champ
			else L10n.tf(&"UI_HALL_OUTCOME_RETIRED", [score_str], "◆ Пенсия · %s")
		)
		_selected_outcome_label.add_theme_color_override("font_color", COLOR_GOLD if is_champ else Color(0.96, 0.78, 0.58, 1.0))

	if _selected_title_label != null:
		_selected_title_label.text = L10n.title_text(rec.title_id, rec.career_title)
	if _selected_epitaph_label != null:
		var ep_text: String = L10n.epitaph_text(rec.title_id, rec.career_epitaph)
		if ep_text.is_empty():
			_selected_epitaph_label.text = ""
		elif L10n.get_active_locale() == L10n.LOCALE_EN:
			_selected_epitaph_label.text = "\"%s\"" % ep_text
		else:
			_selected_epitaph_label.text = "«%s»" % ep_text
	if _selected_stats_label != null:
		_selected_stats_label.text = L10n.tf(
			&"UI_HALL_STATS",
			[rec.total_rounds, L10n.action_name(rec.favorite_action)],
			"Раундов: %d · Любимый ход: %s"
		)
	if _selected_passed_part_label != null:
		var passed_name: String = L10n.part_name_by_id(rec.passed_part_id, _catalog)
		var passed_slot: String = L10n.slot_name(rec.passed_slot)
		_selected_passed_part_label.text = L10n.tf(
			&"UI_HALL_PASSED",
			[passed_name, passed_slot],
			"Передал потомку: %s (%s)"
		)

	if _selected_inherited_label != null:
		var has_inh: bool = not rec.parent_display_name.is_empty() and rec.inherited_part_id != &""
		_selected_inherited_label.visible = has_inh
		if has_inh:
			var inh_name: String = L10n.part_name_by_id(rec.inherited_part_id, _catalog)
			_selected_inherited_label.text = L10n.tf(
				&"UI_HALL_INHERITED",
				[L10n.dwarf_display_name(rec.parent_display_name), inh_name],
				"Унаследовал от %s: %s"
			)

	if _selected_dwarf_view != null:
		var prof: DwarfProfile = _build_record_profile(rec)
		_selected_dwarf_view.set_facing_right(true)
		_selected_dwarf_view.apply_profile(prof)
		_selected_dwarf_view.reset_to_idle()


func _rebuild_ancestors_list() -> void:
	_clear_ancestors_list()
	if _ancestors_list == null:
		return

	for i: int in range(_sorted_ancestors.size()):
		var rec: AncestorRecord = _sorted_ancestors[i]
		var btn: Button = Button.new()
		btn.custom_minimum_size = Vector2(0.0, 66.0)
		btn.focus_mode = Control.FOCUS_NONE

		var margin: MarginContainer = MarginContainer.new()
		margin.set_anchors_preset(Control.PRESET_FULL_RECT)
		margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
		margin.add_theme_constant_override("margin_left", 12)
		margin.add_theme_constant_override("margin_right", 12)
		margin.add_theme_constant_override("margin_top", 6)
		margin.add_theme_constant_override("margin_bottom", 6)
		btn.add_child(margin)

		var vbox: VBoxContainer = VBoxContainer.new()
		vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vbox.add_theme_constant_override("separation", 2)
		vbox.alignment = BoxContainer.ALIGNMENT_CENTER
		margin.add_child(vbox)

		var top_row: HBoxContainer = HBoxContainer.new()
		top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		top_row.add_theme_constant_override("separation", 8)
		vbox.add_child(top_row)

		var is_champ: bool = rec.outcome == &"champion"
		var name_lbl: Label = Label.new()
		name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_lbl.clip_text = true
		name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		name_lbl.add_theme_font_size_override("font_size", 18)
		name_lbl.text = "#%d · %s" % [rec.generation, L10n.dwarf_display_name(rec.display_name)]
		top_row.add_child(name_lbl)

		var badge_lbl: Label = Label.new()
		badge_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge_lbl.add_theme_font_size_override("font_size", 16)
		badge_lbl.add_theme_color_override("font_color", COLOR_GOLD if is_champ else COLOR_BRONZE)
		var score_str: String = "%d–%d" % [rec.wins, rec.losses]
		if rec.draws > 0:
			score_str += L10n.tf(&"UI_HALL_DRAWS_PAREN", [rec.draws], " (%dН)")
		badge_lbl.text = ("%s %s" % ["★" if is_champ else "◆", score_str])
		top_row.add_child(badge_lbl)

		var title_lbl: Label = Label.new()
		title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		title_lbl.clip_text = true
		title_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		title_lbl.add_theme_font_size_override("font_size", 14)
		title_lbl.add_theme_color_override("font_color", Color(0.84, 0.82, 0.90, 1.0))
		title_lbl.text = L10n.title_text(rec.title_id, rec.career_title)
		vbox.add_child(title_lbl)

		var captured_idx: int = i
		var _err: Error = btn.pressed.connect(func() -> void:
			_select_ancestor(captured_idx)
		)
		_ancestors_list.add_child(btn)
		_row_buttons.append(btn)


func _refresh_row_styles() -> void:
	for idx: int in range(_row_buttons.size()):
		var btn: Button = _row_buttons[idx]
		if btn == null:
			continue
		var is_sel: bool = idx == _selected_index
		var bg: Color = Color(0.26, 0.21, 0.14, 0.98) if is_sel else Color(0.16, 0.13, 0.21, 0.94)
		var border: Color = COLOR_GOLD if is_sel else Color(0.34, 0.30, 0.44, 1.0)
		var bw: int = 4 if is_sel else 2
		btn.add_theme_stylebox_override("normal", _make_box(bg, border, bw, 10))
		btn.add_theme_stylebox_override("hover", _make_box(bg.lightened(0.08), COLOR_GOLD, 3, 10))
		btn.add_theme_stylebox_override("pressed", _make_box(bg.darkened(0.06), COLOR_GOLD, 4, 10))


func _clear_ancestors_list() -> void:
	_row_buttons.clear()
	if _ancestors_list == null:
		return
	for child: Node in _ancestors_list.get_children():
		child.queue_free()


func _build_record_profile(rec: AncestorRecord) -> DwarfProfile:
	if _catalog == null or rec == null:
		return null
	var head: DwarfPartDefinition = _catalog.find_part(rec.head_part_id)
	var torso: DwarfPartDefinition = _catalog.find_part(rec.torso_part_id)
	var legs: DwarfPartDefinition = _catalog.find_part(rec.legs_part_id)
	if head == null or torso == null or legs == null:
		return null
	return DwarfGenerator.build_profile(head, torso, legs, _config, rec.display_name, 0, rec.dwarf_id)


func _apply_static_styles() -> void:
	if _back_button != null:
		_back_button.add_theme_stylebox_override("normal", _make_box(Color(0.22, 0.18, 0.30, 0.96), COLOR_OUTLINE, 3, 10))
		_back_button.add_theme_stylebox_override("hover", _make_box(Color(0.30, 0.24, 0.42, 1.0), COLOR_GOLD, 3, 10))
	if _summary_panel != null:
		_summary_panel.add_theme_stylebox_override("panel", _make_box(Color(0.16, 0.13, 0.21, 0.96), Color(0.42, 0.36, 0.52, 1.0), 3, 10))
	if _empty_state_panel != null:
		_empty_state_panel.add_theme_stylebox_override("panel", _make_box(Color(0.17, 0.13, 0.22, 0.98), COLOR_BRONZE, 4, 16))
	if _empty_back_button != null:
		_empty_back_button.add_theme_stylebox_override("normal", _make_box(Color(0.22, 0.62, 0.38, 1.0), COLOR_OUTLINE, 4, 14))
		_empty_back_button.add_theme_stylebox_override("hover", _make_box(Color(0.28, 0.72, 0.44, 1.0), COLOR_GOLD, 4, 14))
	if _challenge_ancestor_button != null:
		_challenge_ancestor_button.add_theme_stylebox_override("normal", _make_box(Color(0.16, 0.30, 0.44, 0.96), Color(0.42, 0.82, 0.96, 1.0), 3, 10))
		_challenge_ancestor_button.add_theme_stylebox_override("hover", _make_box(Color(0.22, 0.40, 0.58, 1.0), COLOR_GOLD, 3, 10))
		_challenge_ancestor_button.add_theme_stylebox_override("pressed", _make_box(Color(0.12, 0.24, 0.36, 1.0), COLOR_GOLD, 4, 10))
	if _copy_toast_label != null:
		_copy_toast_label.add_theme_stylebox_override("normal", _make_box(Color(0.10, 0.22, 0.28, 0.96), COLOR_GOLD, 3, 12))


func _make_box(bg: Color, border: Color, border_w: int, radius: int) -> StyleBoxFlat:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = border
	box.set_border_width_all(border_w)
	box.set_corner_radius_all(radius)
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


func _layout_selected_dwarf() -> void:
	if _portrait_stage == null or _selected_dwarf_view == null:
		return
	var stage_size: Vector2 = _portrait_stage.size
	if stage_size.x <= 1.0 or stage_size.y <= 1.0:
		return
	var dwarf_scale: float = clampf(minf(stage_size.x / 360.0, stage_size.y / 455.0), 0.36, 0.62)
	_selected_dwarf_view.position = Vector2(stage_size.x * 0.5, stage_size.y - 16.0)
	_selected_dwarf_view.scale = Vector2(dwarf_scale, dwarf_scale)
