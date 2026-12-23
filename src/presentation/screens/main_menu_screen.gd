class_name MainMenuScreen
extends Control
## Главное меню PvE MVP (Этап 4, Portrait 9:16 720x1280).
## Контракт: docs/architecture/stage4-pve-mvp-contract.md (§5.2) и docs/gdd/stage4-pve-mvp.md (§2).

signal continue_requested
signal new_dynasty_requested
signal hall_requested
signal rules_requested
signal sound_toggled(enabled: bool)
signal locale_toggled

const TAVERN_BG_PATH: String = "res://assets/arenas/tavern_arena.png"
const BASE_MARGIN_PX: int = 18
const COLOR_OUTLINE: Color = Color(0.08, 0.06, 0.10, 1.0)
const COLOR_GOLD: Color = Color(1.0, 0.84, 0.28, 1.0)

@onready var _menu_background: TextureRect = %MenuBackground
@onready var _safe_margin: MarginContainer = $SafeAreaMargin
@onready var _title_label: Label = %TitleLabel
@onready var _subtitle_label: Label = %SubtitleLabel
@onready var _showcase_stage: Control = %ShowcaseStage
@onready var _showcase_dwarf_view: DwarfView = %ShowcaseDwarfView

@onready var _continue_button: Button = %ContinueButton
@onready var _continue_title_label: Label = %ContinueTitleLabel
@onready var _continue_sub_label: Label = %ContinueSubLabel
@onready var _new_dynasty_button: Button = %NewDynastyButton
@onready var _hall_button: Button = %HallButton
@onready var _rules_button: Button = %RulesButton
@onready var _sound_toggle_button: Button = %SoundToggleButton
@onready var _language_button: Button = %LanguageButton

@onready var _confirm_overlay: ColorRect = %NewDynastyConfirmOverlay
@onready var _confirm_card: PanelContainer = %ConfirmCard
@onready var _confirm_title_label: Label = $NewDynastyConfirmOverlay/ConfirmCenter/ConfirmCard/ConfirmMargin/ConfirmVBox/ConfirmTitle
@onready var _confirm_body_label: Label = $NewDynastyConfirmOverlay/ConfirmCenter/ConfirmCard/ConfirmMargin/ConfirmVBox/ConfirmBody
@onready var _confirm_new_dynasty_button: Button = %ConfirmNewDynastyButton
@onready var _cancel_new_dynasty_button: Button = %CancelNewDynastyButton

var _dynasty: DynastyState = null
var _showcase_profile: DwarfProfile = null
var _sound_enabled: bool = true


func _ready() -> void:
	_load_menu_background()
	_apply_visual_styles()
	_connect_signals()
	_apply_safe_area_margins()
	if _confirm_overlay != null:
		_confirm_overlay.visible = false
	if _showcase_dwarf_view != null:
		_showcase_dwarf_view.set_facing_right(true)
	_layout_showcase_dwarf()
	_refresh_view()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_apply_safe_area_margins()
		_layout_showcase_dwarf()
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

	if _confirm_overlay != null and _confirm_overlay.visible:
		if key_event.keycode == KEY_ESCAPE:
			_confirm_overlay.visible = false
			get_viewport().set_input_as_handled()
		return

	if key_event.keycode == KEY_ENTER or key_event.keycode == KEY_KP_ENTER or key_event.keycode == KEY_SPACE:
		_on_continue_pressed()
		get_viewport().set_input_as_handled()


func show_menu(
	dynasty: DynastyState,
	showcase_profile: DwarfProfile,
	sound_enabled: bool
) -> void:
	_dynasty = dynasty
	_showcase_profile = showcase_profile
	_sound_enabled = sound_enabled
	if is_node_ready():
		if _confirm_overlay != null:
			_confirm_overlay.visible = false
		_refresh_view()


func set_sound_enabled(enabled: bool) -> void:
	_sound_enabled = enabled
	if is_node_ready():
		_refresh_sound_button()


func set_locale(_active_locale: String) -> void:
	refresh_localization()


func refresh_localization() -> void:
	if not is_node_ready():
		return
	_refresh_view()


func _refresh_view() -> void:
	if _title_label != null:
		_title_label.text = L10n.t(&"UI_MENU_TITLE", "DWARFCRAFT")
	if _subtitle_label != null:
		_subtitle_label.text = L10n.t(&"UI_MENU_SUBTITLE", "«Три хода, борода и честь таверны»")

	var display_profile: DwarfProfile = _showcase_profile
	if display_profile == null and _dynasty != null and _dynasty.active_career != null:
		display_profile = _dynasty.active_career.profile
	if _showcase_dwarf_view != null:
		_showcase_dwarf_view.set_facing_right(true)
		_showcase_dwarf_view.apply_profile(display_profile)
		_showcase_dwarf_view.reset_to_idle()

	var has_save: bool = _dynasty != null and _dynasty.active_career != null
	if not has_save:
		if _continue_title_label != null:
			_continue_title_label.text = L10n.t(&"UI_MENU_START_DYNASTY", "Начать династию")
		if _continue_sub_label != null:
			_continue_sub_label.text = L10n.t(&"UI_MENU_START_SUB", "Новый герой · Пок. #1")
		if _new_dynasty_button != null:
			_new_dynasty_button.visible = false
	else:
		var career: CareerState = _dynasty.active_career
		var stats: CareerStats = career.stats if career.stats != null else CareerStats.new()
		var gen_num: int = career.get_generation()
		if _continue_title_label != null:
			_continue_title_label.text = L10n.t(&"UI_MENU_CONTINUE_DYNASTY", "Продолжить династию")
		if _continue_sub_label != null:
			if career.is_finished():
				_continue_sub_label.text = L10n.tf(
					&"UI_MENU_CONTINUE_RETIREMENT_SUB",
					[gen_num],
					"Пок. #%d · Итоги пенсии"
				)
			elif stats.draws > 0:
				_continue_sub_label.text = L10n.tf(
					&"UI_MENU_CONTINUE_RECORD_DRAWS_SUB",
					[gen_num, stats.wins, stats.losses, stats.draws],
					"Пок. #%d · %dВ–%dП · %dН"
				)
			else:
				_continue_sub_label.text = L10n.tf(
					&"UI_MENU_CONTINUE_RECORD_SUB",
					[gen_num, stats.wins, stats.losses],
					"Пок. #%d · %dВ–%dП"
				)
		if _new_dynasty_button != null:
			_new_dynasty_button.visible = true
			_new_dynasty_button.text = L10n.t(&"UI_MENU_NEW_DYNASTY", "Новая династия")

	var ancestor_count: int = _dynasty.ancestors.size() if _dynasty != null else 0
	if _hall_button != null:
		_hall_button.text = L10n.tf(&"UI_MENU_HALL", [ancestor_count], "Зал предков (%d)")
	if _rules_button != null:
		_rules_button.text = L10n.t(&"UI_RULES", "Правила")
	if _confirm_title_label != null:
		_confirm_title_label.text = L10n.t(&"UI_MENU_CONFIRM_TITLE", "Начать новую династию?")
	if _confirm_body_label != null:
		_confirm_body_label.text = L10n.t(
			&"UI_MENU_CONFIRM_BODY",
			"Текущий дварф и весь Зал предков будут сброшены. Начать с 1-го поколения?"
		)
	if _cancel_new_dynasty_button != null:
		_cancel_new_dynasty_button.text = L10n.t(&"UI_MENU_CONFIRM_CANCEL", "Отмена")
	if _confirm_new_dynasty_button != null:
		_confirm_new_dynasty_button.text = L10n.t(&"UI_MENU_CONFIRM_OK", "Сбросить и начать")

	_refresh_sound_button()
	_refresh_language_button()
	_layout_showcase_dwarf()


func _refresh_sound_button() -> void:
	if _sound_toggle_button == null:
		return
	_sound_toggle_button.text = L10n.t(&"UI_SOUND_ON", "Звук: ВКЛ") if _sound_enabled else L10n.t(&"UI_SOUND_OFF", "Звук: ВЫКЛ")
	var bg: Color = Color(0.20, 0.44, 0.34, 0.96) if _sound_enabled else Color(0.24, 0.20, 0.28, 0.96)
	var border: Color = Color(0.46, 0.88, 0.62, 1.0) if _sound_enabled else Color(0.48, 0.44, 0.56, 1.0)
	_sound_toggle_button.add_theme_stylebox_override("normal", _make_cartoon_box(bg, border, 3, 12))
	_sound_toggle_button.add_theme_stylebox_override("hover", _make_cartoon_box(bg.lightened(0.10), COLOR_GOLD, 3, 12))
	_sound_toggle_button.add_theme_stylebox_override("pressed", _make_cartoon_box(bg.darkened(0.08), COLOR_GOLD, 4, 12))


func _refresh_language_button() -> void:
	if _language_button == null:
		return
	var fallback_lang: String = "Lang: ENG" if L10n.get_active_locale() == L10n.LOCALE_EN else "Язык: РУС"
	_language_button.text = L10n.t(&"UI_LANG_BUTTON", fallback_lang)


func _has_dynasty_progress() -> bool:
	if _dynasty == null or _dynasty.active_career == null:
		return false
	if not _dynasty.ancestors.is_empty():
		return true
	var career: CareerState = _dynasty.active_career
	if career.get_generation() > 1:
		return true
	if career.stats != null and career.stats.duels_played > 0:
		return true
	return false


func _on_continue_pressed() -> void:
	continue_requested.emit()


func _on_new_dynasty_pressed() -> void:
	if _has_dynasty_progress():
		if _confirm_overlay != null:
			_confirm_overlay.visible = true
		if _cancel_new_dynasty_button != null:
			_cancel_new_dynasty_button.grab_focus()
		return
	new_dynasty_requested.emit()


func _on_confirm_new_dynasty_pressed() -> void:
	if _confirm_overlay != null:
		_confirm_overlay.visible = false
	new_dynasty_requested.emit()


func _on_cancel_new_dynasty_pressed() -> void:
	if _confirm_overlay != null:
		_confirm_overlay.visible = false


func _on_hall_pressed() -> void:
	hall_requested.emit()


func _on_rules_pressed() -> void:
	rules_requested.emit()


func _on_sound_toggle_pressed() -> void:
	_sound_enabled = not _sound_enabled
	_refresh_sound_button()
	sound_toggled.emit(_sound_enabled)


func _on_language_pressed() -> void:
	locale_toggled.emit()


func _load_menu_background() -> void:
	if _menu_background == null:
		return
	if ResourceLoader.exists(TAVERN_BG_PATH):
		var loaded: Resource = ResourceLoader.load(TAVERN_BG_PATH)
		if loaded is Texture2D:
			_menu_background.texture = loaded as Texture2D
			_menu_background.visible = true
			return
	_menu_background.visible = false


func _connect_signals() -> void:
	if _continue_button != null:
		var _e1: Error = _continue_button.pressed.connect(_on_continue_pressed)
	if _new_dynasty_button != null:
		var _e2: Error = _new_dynasty_button.pressed.connect(_on_new_dynasty_pressed)
	if _hall_button != null:
		var _e3: Error = _hall_button.pressed.connect(_on_hall_pressed)
	if _rules_button != null:
		var _e4: Error = _rules_button.pressed.connect(_on_rules_pressed)
	if _sound_toggle_button != null:
		var _e5: Error = _sound_toggle_button.pressed.connect(_on_sound_toggle_pressed)
	if _language_button != null:
		var _e5b: Error = _language_button.pressed.connect(_on_language_pressed)
	if _confirm_new_dynasty_button != null:
		var _e6: Error = _confirm_new_dynasty_button.pressed.connect(_on_confirm_new_dynasty_pressed)
	if _cancel_new_dynasty_button != null:
		var _e7: Error = _cancel_new_dynasty_button.pressed.connect(_on_cancel_new_dynasty_pressed)
	if _showcase_stage != null:
		var _e8: Error = _showcase_stage.resized.connect(_layout_showcase_dwarf)


func _apply_visual_styles() -> void:
	if _continue_button != null:
		_continue_button.add_theme_stylebox_override("normal", _make_cartoon_box(Color(0.20, 0.62, 0.36, 0.98), COLOR_GOLD, 4, 16))
		_continue_button.add_theme_stylebox_override("hover", _make_cartoon_box(Color(0.26, 0.72, 0.42, 1.0), COLOR_GOLD, 5, 16))
		_continue_button.add_theme_stylebox_override("pressed", _make_cartoon_box(Color(0.16, 0.50, 0.28, 1.0), COLOR_GOLD, 5, 16))
		_continue_button.add_theme_stylebox_override("focus", _make_cartoon_box(Color(0.26, 0.72, 0.42, 1.0), COLOR_GOLD, 5, 16))
	if _new_dynasty_button != null:
		_new_dynasty_button.add_theme_stylebox_override("normal", _make_cartoon_box(Color(0.32, 0.22, 0.34, 0.96), COLOR_OUTLINE, 3, 14))
		_new_dynasty_button.add_theme_stylebox_override("hover", _make_cartoon_box(Color(0.42, 0.28, 0.44, 1.0), COLOR_GOLD, 4, 14))
		_new_dynasty_button.add_theme_stylebox_override("pressed", _make_cartoon_box(Color(0.26, 0.18, 0.28, 1.0), COLOR_GOLD, 4, 14))
	if _hall_button != null:
		_hall_button.add_theme_stylebox_override("normal", _make_cartoon_box(Color(0.26, 0.22, 0.40, 0.96), Color(0.76, 0.62, 0.32, 1.0), 3, 14))
		_hall_button.add_theme_stylebox_override("hover", _make_cartoon_box(Color(0.34, 0.28, 0.52, 1.0), COLOR_GOLD, 4, 14))
		_hall_button.add_theme_stylebox_override("pressed", _make_cartoon_box(Color(0.20, 0.16, 0.32, 1.0), COLOR_GOLD, 4, 14))
	if _rules_button != null:
		_rules_button.add_theme_stylebox_override("normal", _make_cartoon_box(Color(0.20, 0.32, 0.48, 0.96), COLOR_OUTLINE, 3, 12))
		_rules_button.add_theme_stylebox_override("hover", _make_cartoon_box(Color(0.26, 0.42, 0.60, 1.0), COLOR_GOLD, 3, 12))
		_rules_button.add_theme_stylebox_override("pressed", _make_cartoon_box(Color(0.16, 0.26, 0.40, 1.0), COLOR_GOLD, 4, 12))
	if _language_button != null:
		_language_button.add_theme_stylebox_override("normal", _make_cartoon_box(Color(0.28, 0.24, 0.44, 0.96), Color(0.64, 0.56, 0.84, 1.0), 3, 12))
		_language_button.add_theme_stylebox_override("hover", _make_cartoon_box(Color(0.36, 0.30, 0.56, 1.0), COLOR_GOLD, 3, 12))
		_language_button.add_theme_stylebox_override("pressed", _make_cartoon_box(Color(0.22, 0.18, 0.36, 1.0), COLOR_GOLD, 4, 12))
	if _confirm_card != null:
		_confirm_card.add_theme_stylebox_override("panel", _make_cartoon_box(Color(0.16, 0.12, 0.21, 0.98), COLOR_GOLD, 4, 16))
	if _cancel_new_dynasty_button != null:
		_cancel_new_dynasty_button.add_theme_stylebox_override("normal", _make_cartoon_box(Color(0.24, 0.52, 0.36, 1.0), COLOR_OUTLINE, 3, 12))
		_cancel_new_dynasty_button.add_theme_stylebox_override("hover", _make_cartoon_box(Color(0.30, 0.62, 0.42, 1.0), COLOR_GOLD, 4, 12))
	if _confirm_new_dynasty_button != null:
		_confirm_new_dynasty_button.add_theme_stylebox_override("normal", _make_cartoon_box(Color(0.76, 0.24, 0.22, 1.0), COLOR_OUTLINE, 3, 12))
		_confirm_new_dynasty_button.add_theme_stylebox_override("hover", _make_cartoon_box(Color(0.88, 0.30, 0.26, 1.0), COLOR_GOLD, 4, 12))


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
	box.content_margin_left = 14.0
	box.content_margin_right = 14.0
	box.content_margin_top = 10.0
	box.content_margin_bottom = 10.0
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


func _layout_showcase_dwarf() -> void:
	if _showcase_stage == null or _showcase_dwarf_view == null:
		return
	var stage_size: Vector2 = _showcase_stage.size
	if stage_size.x <= 1.0 or stage_size.y <= 1.0:
		return
	var dwarf_scale: float = clampf(minf(stage_size.x / 460.0, (stage_size.y - 24.0) / 420.0), 0.56, 0.96)
	_showcase_dwarf_view.position = Vector2(stage_size.x * 0.5, stage_size.y - 22.0)
	_showcase_dwarf_view.scale = Vector2(dwarf_scale, dwarf_scale)
