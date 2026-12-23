class_name MainMenuScreen
extends Control
## Главное меню PvE MVP (Этап 4, Portrait 9:16 720x1280).
## Контракт: docs/architecture/stage4-pve-mvp-contract.md (§5.2) и docs/gdd/stage4-pve-mvp.md (§2).

signal continue_requested
signal new_dynasty_requested
signal hall_requested
signal rules_requested
signal sound_toggled(enabled: bool)
signal music_toggled(enabled: bool)
signal locale_toggled
signal ghost_duel_requested(challenge: GhostChallenge)

const TAVERN_BG_PATH: String = "res://assets/arenas/tavern_arena.png"
const DEFAULT_CATALOG_PATH: String = "res://content/parts/dwarf_part_catalog.tres"
const DEFAULT_BALANCE_PATH: String = "res://content/balance/variation_balance.tres"
const BASE_MARGIN_PX: int = 18
const COLOR_OUTLINE: Color = Color(0.08, 0.06, 0.10, 1.0)
const COLOR_GOLD: Color = Color(1.0, 0.84, 0.28, 1.0)
const COLOR_GHOST_CYAN: Color = Color(0.42, 0.82, 0.96, 1.0)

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
@onready var _ghost_duel_button: Button = %GhostDuelButton
@onready var _rules_button: Button = %RulesButton
@onready var _sound_toggle_button: Button = %SoundToggleButton
@onready var _music_button: Button = %MusicButton
@onready var _language_button: Button = %LanguageButton

@onready var _confirm_overlay: ColorRect = %NewDynastyConfirmOverlay
@onready var _confirm_card: PanelContainer = %ConfirmCard
@onready var _confirm_title_label: Label = $NewDynastyConfirmOverlay/ConfirmCenter/ConfirmCard/ConfirmMargin/ConfirmVBox/ConfirmTitle
@onready var _confirm_body_label: Label = $NewDynastyConfirmOverlay/ConfirmCenter/ConfirmCard/ConfirmMargin/ConfirmVBox/ConfirmBody
@onready var _confirm_new_dynasty_button: Button = %ConfirmNewDynastyButton
@onready var _cancel_new_dynasty_button: Button = %CancelNewDynastyButton

@onready var _ghost_overlay: ColorRect = %GhostChallengeOverlay
@onready var _ghost_card: PanelContainer = %GhostChallengeCard
@onready var _ghost_dialog_title_label: Label = %GhostDialogTitleLabel
@onready var _ghost_dialog_hint_label: Label = %GhostDialogHintLabel
@onready var _ghost_code_input: LineEdit = %GhostCodeInput
@onready var _paste_ghost_button: Button = %PasteGhostButton
@onready var _ghost_error_label: Label = %GhostErrorLabel
@onready var _ghost_preview_card: PanelContainer = %GhostPreviewCard
@onready var _ghost_preview_stage: Control = %GhostPreviewStage
@onready var _ghost_preview_dwarf_view: DwarfView = %GhostPreviewDwarfView
@onready var _ghost_preview_name_label: Label = %GhostPreviewNameLabel
@onready var _ghost_preview_meta_label: Label = %GhostPreviewMetaLabel
@onready var _ghost_preview_habits_label: Label = %GhostPreviewHabitsLabel
@onready var _ghost_preview_parts_label: Label = %GhostPreviewPartsLabel
@onready var _start_ghost_duel_button: Button = %StartGhostDuelButton
@onready var _close_ghost_overlay_button: Button = %CloseGhostOverlayButton

var _dynasty: DynastyState = null
var _showcase_profile: DwarfProfile = null
var _sound_enabled: bool = true
var _music_enabled: bool = true
var _ghost_catalog: DwarfPartCatalog = null
var _ghost_config: BalanceConfig = null
var _preview_challenge: GhostChallenge = null
var _preview_profile: DwarfProfile = null
var _ghost_error_code: StringName = &""
var _sound_icon: ActionIcon = null
var _music_icon: ActionIcon = null


func _ready() -> void:
	_load_menu_background()
	_setup_utility_icons()
	_apply_visual_styles()
	_connect_signals()
	_apply_safe_area_margins()
	if _confirm_overlay != null:
		_confirm_overlay.visible = false
	if _ghost_overlay != null:
		_ghost_overlay.visible = false
	if _showcase_dwarf_view != null:
		_showcase_dwarf_view.set_facing_right(true)
	if _ghost_preview_dwarf_view != null:
		_ghost_preview_dwarf_view.set_facing_right(false)
	_layout_showcase_dwarf()
	_layout_ghost_preview_dwarf()
	_refresh_view()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_apply_safe_area_margins()
		_layout_showcase_dwarf()
		_layout_ghost_preview_dwarf()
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

	if _ghost_overlay != null and _ghost_overlay.visible:
		if key_event.keycode == KEY_ESCAPE:
			close_ghost_dialog()
			get_viewport().set_input_as_handled()
		elif key_event.keycode == KEY_ENTER or key_event.keycode == KEY_KP_ENTER:
			if _preview_challenge != null:
				_on_start_ghost_duel_pressed()
				get_viewport().set_input_as_handled()
		return

	if _confirm_overlay != null and _confirm_overlay.visible:
		if key_event.keycode == KEY_ESCAPE:
			_confirm_overlay.visible = false
			get_viewport().set_input_as_handled()
		return

	if key_event.keycode == KEY_ENTER or key_event.keycode == KEY_KP_ENTER or key_event.keycode == KEY_SPACE:
		_on_continue_pressed()
		get_viewport().set_input_as_handled()


func set_ghost_catalog(catalog: DwarfPartCatalog, config: BalanceConfig) -> void:
	_ghost_catalog = catalog
	_ghost_config = config


func open_ghost_dialog(
	prefill_input: String = "",
	preview_challenge: GhostChallenge = null,
	error_code: StringName = &""
) -> void:
	_ensure_ghost_catalog()
	if _confirm_overlay != null:
		_confirm_overlay.visible = false
	if _ghost_overlay != null:
		_ghost_overlay.visible = true
	if _ghost_code_input != null:
		_ghost_code_input.text = prefill_input

	_preview_challenge = null
	_preview_profile = null
	_ghost_error_code = &""

	if preview_challenge != null:
		_preview_challenge = preview_challenge.clone()
		_preview_profile = (
			_preview_challenge.build_dwarf_profile(_ghost_catalog, _ghost_config)
			if _ghost_catalog != null
			else null
		)
	elif error_code != &"":
		_ghost_error_code = error_code
	elif not prefill_input.strip_edges().is_empty():
		_evaluate_ghost_input(prefill_input)

	_refresh_ghost_dialog()
	_layout_ghost_preview_dwarf()
	if _preview_challenge != null and _start_ghost_duel_button != null and is_visible_in_tree():
		_start_ghost_duel_button.grab_focus()
	elif _ghost_code_input != null and is_visible_in_tree():
		_ghost_code_input.grab_focus()


func close_ghost_dialog() -> void:
	if _ghost_overlay != null:
		_ghost_overlay.visible = false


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


func set_music_enabled(enabled: bool) -> void:
	_music_enabled = enabled
	if is_node_ready():
		_refresh_music_button()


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
		_subtitle_label.visible = false
		_subtitle_label.text = L10n.t(&"UI_MENU_SUBTITLE", "")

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
			_continue_sub_label.text = "#1"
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
				_continue_sub_label.text = "#%d · ★" % gen_num
			elif stats.draws > 0:
				_continue_sub_label.text = "#%d · %d–%d (%d)" % [gen_num, stats.wins, stats.losses, stats.draws]
			else:
				_continue_sub_label.text = "#%d · %d–%d" % [gen_num, stats.wins, stats.losses]
		if _new_dynasty_button != null:
			_new_dynasty_button.visible = true
			_new_dynasty_button.text = L10n.t(&"UI_MENU_NEW_DYNASTY", "Новая династия")

	var ancestor_count: int = _dynasty.ancestors.size() if _dynasty != null else 0
	if _hall_button != null:
		_hall_button.text = L10n.tf(&"UI_MENU_HALL", [ancestor_count], "Зал предков (%d)")
	if _ghost_duel_button != null:
		_ghost_duel_button.text = L10n.t(&"UI_GHOST_MENU_BTN", "Дуэль с призраком")
	if _rules_button != null:
		_rules_button.text = "?"
		_rules_button.tooltip_text = L10n.t(&"UI_RULES", "Правила")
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
	_refresh_music_button()
	_refresh_language_button()
	_refresh_ghost_dialog()
	_layout_showcase_dwarf()


func _refresh_sound_button() -> void:
	if _sound_toggle_button == null:
		return
	_sound_toggle_button.text = ""
	_sound_toggle_button.tooltip_text = L10n.t(&"UI_SOUND_ON", "Звук: ВКЛ") if _sound_enabled else L10n.t(&"UI_SOUND_OFF", "Звук: ВЫКЛ")
	if _sound_icon != null:
		_sound_icon.set_kind_with_defaults(ActionIcon.ICON_SPEAKER_ON if _sound_enabled else ActionIcon.ICON_SPEAKER_OFF)
	var bg: Color = Color(0.20, 0.44, 0.34, 0.96) if _sound_enabled else Color(0.24, 0.20, 0.28, 0.96)
	var border: Color = Color(0.46, 0.88, 0.62, 1.0) if _sound_enabled else Color(0.48, 0.44, 0.56, 1.0)
	_sound_toggle_button.add_theme_stylebox_override("normal", _make_icon_box(bg, border))
	_sound_toggle_button.add_theme_stylebox_override("hover", _make_icon_box(bg.lightened(0.10), COLOR_GOLD))
	_sound_toggle_button.add_theme_stylebox_override("pressed", _make_icon_box(bg.darkened(0.08), COLOR_GOLD))


func _refresh_music_button() -> void:
	if _music_button == null:
		return
	_music_button.text = ""
	_music_button.tooltip_text = (
		L10n.t(&"UI_MENU_MUSIC_ON", "Музыка: ВКЛ")
		if _music_enabled
		else L10n.t(&"UI_MENU_MUSIC_OFF", "Музыка: ВЫКЛ")
	)
	if _music_icon != null:
		_music_icon.set_kind_with_defaults(ActionIcon.ICON_MUSIC_ON if _music_enabled else ActionIcon.ICON_MUSIC_OFF)
	var bg: Color = Color(0.22, 0.36, 0.52, 0.96) if _music_enabled else Color(0.24, 0.20, 0.28, 0.96)
	var border: Color = Color(0.56, 0.80, 1.0, 1.0) if _music_enabled else Color(0.48, 0.44, 0.56, 1.0)
	_music_button.add_theme_stylebox_override("normal", _make_icon_box(bg, border))
	_music_button.add_theme_stylebox_override("hover", _make_icon_box(bg.lightened(0.10), COLOR_GOLD))
	_music_button.add_theme_stylebox_override("pressed", _make_icon_box(bg.darkened(0.08), COLOR_GOLD))


func _refresh_language_button() -> void:
	if _language_button == null:
		return
	var short_code: String = "EN" if L10n.get_active_locale() == L10n.LOCALE_EN else "RU"
	_language_button.text = short_code
	_language_button.tooltip_text = L10n.t(&"UI_LANG_BUTTON", "Lang: ENG" if short_code == "EN" else "Язык: РУС")


func _setup_utility_icons() -> void:
	if _sound_toggle_button != null:
		_sound_icon = ActionIcon.attach_centered_icon(_sound_toggle_button, ActionIcon.ICON_SPEAKER_ON, Vector2(26.0, 26.0))
	if _music_button != null:
		_music_icon = ActionIcon.attach_centered_icon(_music_button, ActionIcon.ICON_MUSIC_ON, Vector2(26.0, 26.0))
	if _language_button != null:
		var globe: ActionIcon = ActionIcon.create_for_kind(ActionIcon.ICON_GLOBE, Vector2(18.0, 18.0))
		globe.position = Vector2(7.0, 15.0)
		_language_button.add_child(globe)
		_language_button.alignment = HORIZONTAL_ALIGNMENT_RIGHT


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


func _on_music_toggle_pressed() -> void:
	_music_enabled = not _music_enabled
	_refresh_music_button()
	music_toggled.emit(_music_enabled)


func _on_language_pressed() -> void:
	locale_toggled.emit()


func _on_ghost_duel_button_pressed() -> void:
	open_ghost_dialog()


func _on_ghost_code_text_changed(new_text: String) -> void:
	_evaluate_ghost_input(new_text)
	_refresh_ghost_dialog()
	_layout_ghost_preview_dwarf()


func _on_ghost_code_submitted(_submitted_text: String) -> void:
	if _preview_challenge != null:
		_on_start_ghost_duel_pressed()


func _on_paste_ghost_pressed() -> void:
	var clip_text: String = ""
	if not DisplayServer.get_name().to_lower().begins_with("headless"):
		clip_text = DisplayServer.clipboard_get()
	if _ghost_code_input != null:
		_ghost_code_input.text = clip_text
	_evaluate_ghost_input(clip_text)
	_refresh_ghost_dialog()
	_layout_ghost_preview_dwarf()


func _on_start_ghost_duel_pressed() -> void:
	if _preview_challenge == null:
		return
	var selected: GhostChallenge = _preview_challenge.clone()
	close_ghost_dialog()
	ghost_duel_requested.emit(selected)


func _ensure_ghost_catalog() -> void:
	if _ghost_catalog == null and ResourceLoader.exists(DEFAULT_CATALOG_PATH):
		var loaded_cat: Resource = ResourceLoader.load(DEFAULT_CATALOG_PATH)
		if loaded_cat is DwarfPartCatalog:
			_ghost_catalog = loaded_cat as DwarfPartCatalog
	if _ghost_config == null and ResourceLoader.exists(DEFAULT_BALANCE_PATH):
		var loaded_cfg: Resource = ResourceLoader.load(DEFAULT_BALANCE_PATH)
		if loaded_cfg is BalanceConfig:
			_ghost_config = loaded_cfg as BalanceConfig


func _evaluate_ghost_input(raw_input: String) -> void:
	_preview_challenge = null
	_preview_profile = null
	_ghost_error_code = &""
	if raw_input.strip_edges().is_empty():
		return
	_ensure_ghost_catalog()
	var decoded: GhostCodec.DecodeResult = GhostCodec.decode(raw_input, _ghost_catalog, _ghost_config)
	if decoded != null and decoded.ok and decoded.challenge != null:
		_preview_challenge = decoded.challenge
		_preview_profile = decoded.profile
	else:
		_ghost_error_code = decoded.error_code if decoded != null else GhostCodec.ERR_INVALID_FORMAT


func _refresh_ghost_dialog() -> void:
	if _ghost_dialog_title_label != null:
		_ghost_dialog_title_label.text = L10n.t(&"UI_GHOST_DIALOG_TITLE", "Дуэль с призраком друга")
	if _ghost_dialog_hint_label != null:
		_ghost_dialog_hint_label.text = L10n.t(
			&"UI_GHOST_DIALOG_HINT",
			"Вставь код DC1-... или ссылку от друга. Бой не влияет на твою карьеру."
		)
	if _ghost_code_input != null:
		_ghost_code_input.placeholder_text = L10n.t(&"UI_GHOST_INPUT_PLACEHOLDER", "Код DC1-... или ссылка")
	if _paste_ghost_button != null:
		_paste_ghost_button.text = L10n.t(&"UI_GHOST_BTN_PASTE", "Из буфера")
	if _close_ghost_overlay_button != null:
		_close_ghost_overlay_button.text = L10n.t(&"UI_GHOST_BTN_CLOSE", "Закрыть")
	if _start_ghost_duel_button != null:
		var fight_txt: String = L10n.t(&"UI_GHOST_BTN_FIGHT", "В БОЙ!").replace("  [Enter]", "").replace("[Enter]", "").strip_edges()
		_start_ghost_duel_button.text = fight_txt
		_start_ghost_duel_button.disabled = _preview_challenge == null

	var has_error: bool = _ghost_error_code != &""
	if _ghost_error_label != null:
		_ghost_error_label.visible = has_error
		if has_error:
			_ghost_error_label.text = _ghost_error_text(_ghost_error_code)

	var has_preview: bool = _preview_challenge != null
	if _ghost_preview_card != null:
		_ghost_preview_card.visible = has_preview
	if has_preview:
		var ch: GhostChallenge = _preview_challenge
		if _ghost_preview_name_label != null:
			_ghost_preview_name_label.text = L10n.tf(
				&"UI_GHOST_OPPONENT_NAME",
				[L10n.dwarf_display_name(ch.display_name)],
				"Призрак: %s"
			)
		if _ghost_preview_meta_label != null:
			var title_str: String = L10n.title_text(ch.title_id)
			_ghost_preview_meta_label.text = L10n.tf(
				&"UI_GHOST_PREVIEW_META",
				[ch.generation, ch.wins, ch.losses, title_str],
				"Пок. #%d · %dВ–%dП · %s"
			)
		if _ghost_preview_habits_label != null:
			_ghost_preview_habits_label.text = L10n.tf(
				&"UI_GHOST_PREVIEW_HABITS",
				[ch.strike_pct, ch.guard_pct, ch.taunt_pct],
				"Стиль: Удар %d%% · Защита %d%% · Насм. %d%%"
			)
		if _ghost_preview_parts_label != null:
			_ghost_preview_parts_label.text = "%s · %s · %s" % [
				L10n.part_name_by_id(ch.head_part_id, _ghost_catalog),
				L10n.part_name_by_id(ch.torso_part_id, _ghost_catalog),
				L10n.part_name_by_id(ch.legs_part_id, _ghost_catalog),
			]
		if _ghost_preview_dwarf_view != null:
			var prof: DwarfProfile = _preview_profile
			if prof == null and _ghost_catalog != null:
				prof = ch.build_dwarf_profile(_ghost_catalog, _ghost_config)
			_ghost_preview_dwarf_view.set_facing_right(false)
			_ghost_preview_dwarf_view.apply_profile(prof)
			_ghost_preview_dwarf_view.reset_to_idle()


func _ghost_error_text(error_code: StringName) -> String:
	return L10n.ghost_error_text(error_code)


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
	if _ghost_duel_button != null:
		var _e3b: Error = _ghost_duel_button.pressed.connect(_on_ghost_duel_button_pressed)
	if _rules_button != null:
		var _e4: Error = _rules_button.pressed.connect(_on_rules_pressed)
	if _sound_toggle_button != null:
		var _e5: Error = _sound_toggle_button.pressed.connect(_on_sound_toggle_pressed)
	if _music_button != null:
		var _e5a: Error = _music_button.pressed.connect(_on_music_toggle_pressed)
	if _language_button != null:
		var _e5b: Error = _language_button.pressed.connect(_on_language_pressed)
	if _confirm_new_dynasty_button != null:
		var _e6: Error = _confirm_new_dynasty_button.pressed.connect(_on_confirm_new_dynasty_pressed)
	if _cancel_new_dynasty_button != null:
		var _e7: Error = _cancel_new_dynasty_button.pressed.connect(_on_cancel_new_dynasty_pressed)
	if _showcase_stage != null:
		var _e8: Error = _showcase_stage.resized.connect(_layout_showcase_dwarf)
	if _ghost_preview_stage != null:
		var _e9: Error = _ghost_preview_stage.resized.connect(_layout_ghost_preview_dwarf)
	if _ghost_code_input != null:
		var _e10: Error = _ghost_code_input.text_changed.connect(_on_ghost_code_text_changed)
		var _e11: Error = _ghost_code_input.text_submitted.connect(_on_ghost_code_submitted)
	if _paste_ghost_button != null:
		var _e12: Error = _paste_ghost_button.pressed.connect(_on_paste_ghost_pressed)
	if _start_ghost_duel_button != null:
		var _e13: Error = _start_ghost_duel_button.pressed.connect(_on_start_ghost_duel_pressed)
	if _close_ghost_overlay_button != null:
		var _e14: Error = _close_ghost_overlay_button.pressed.connect(close_ghost_dialog)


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
	if _ghost_duel_button != null:
		_ghost_duel_button.add_theme_stylebox_override("normal", _make_cartoon_box(Color(0.16, 0.30, 0.44, 0.96), COLOR_GHOST_CYAN, 3, 14))
		_ghost_duel_button.add_theme_stylebox_override("hover", _make_cartoon_box(Color(0.22, 0.40, 0.58, 1.0), COLOR_GOLD, 4, 14))
		_ghost_duel_button.add_theme_stylebox_override("pressed", _make_cartoon_box(Color(0.12, 0.24, 0.36, 1.0), COLOR_GOLD, 4, 14))
	if _rules_button != null:
		_rules_button.add_theme_stylebox_override("normal", _make_icon_box(Color(0.20, 0.32, 0.48, 0.96), COLOR_OUTLINE))
		_rules_button.add_theme_stylebox_override("hover", _make_icon_box(Color(0.26, 0.42, 0.60, 1.0), COLOR_GOLD))
		_rules_button.add_theme_stylebox_override("pressed", _make_icon_box(Color(0.16, 0.26, 0.40, 1.0), COLOR_GOLD))
	if _language_button != null:
		var lang_norm: StyleBoxFlat = _make_icon_box(Color(0.28, 0.24, 0.44, 0.96), Color(0.64, 0.56, 0.84, 1.0))
		lang_norm.content_margin_left = 26.0
		lang_norm.content_margin_right = 8.0
		var lang_hov: StyleBoxFlat = _make_icon_box(Color(0.36, 0.30, 0.56, 1.0), COLOR_GOLD)
		lang_hov.content_margin_left = 26.0
		lang_hov.content_margin_right = 8.0
		_language_button.add_theme_stylebox_override("normal", lang_norm)
		_language_button.add_theme_stylebox_override("hover", lang_hov)
		_language_button.add_theme_stylebox_override("pressed", lang_hov)
	if _confirm_card != null:
		_confirm_card.add_theme_stylebox_override("panel", _make_cartoon_box(Color(0.16, 0.12, 0.21, 0.98), COLOR_GOLD, 4, 16))
	if _cancel_new_dynasty_button != null:
		_cancel_new_dynasty_button.add_theme_stylebox_override("normal", _make_cartoon_box(Color(0.24, 0.52, 0.36, 1.0), COLOR_OUTLINE, 3, 12))
		_cancel_new_dynasty_button.add_theme_stylebox_override("hover", _make_cartoon_box(Color(0.30, 0.62, 0.42, 1.0), COLOR_GOLD, 4, 12))
	if _confirm_new_dynasty_button != null:
		_confirm_new_dynasty_button.add_theme_stylebox_override("normal", _make_cartoon_box(Color(0.76, 0.24, 0.22, 1.0), COLOR_OUTLINE, 3, 12))
		_confirm_new_dynasty_button.add_theme_stylebox_override("hover", _make_cartoon_box(Color(0.88, 0.30, 0.26, 1.0), COLOR_GOLD, 4, 12))
	if _ghost_card != null:
		_ghost_card.add_theme_stylebox_override("panel", _make_cartoon_box(Color(0.14, 0.12, 0.21, 0.98), COLOR_GHOST_CYAN, 4, 16))
	if _ghost_preview_card != null:
		_ghost_preview_card.add_theme_stylebox_override("panel", _make_cartoon_box(Color(0.11, 0.10, 0.18, 0.96), COLOR_GOLD, 3, 12))
	if _ghost_code_input != null:
		_ghost_code_input.add_theme_stylebox_override("normal", _make_cartoon_box(Color(0.09, 0.08, 0.14, 1.0), Color(0.46, 0.42, 0.58, 1.0), 2, 10))
		_ghost_code_input.add_theme_stylebox_override("focus", _make_cartoon_box(Color(0.10, 0.09, 0.16, 1.0), COLOR_GHOST_CYAN, 3, 10))
	if _paste_ghost_button != null:
		_paste_ghost_button.add_theme_stylebox_override("normal", _make_cartoon_box(Color(0.22, 0.34, 0.50, 1.0), COLOR_OUTLINE, 3, 10))
		_paste_ghost_button.add_theme_stylebox_override("hover", _make_cartoon_box(Color(0.28, 0.44, 0.64, 1.0), COLOR_GOLD, 3, 10))
	if _close_ghost_overlay_button != null:
		_close_ghost_overlay_button.add_theme_stylebox_override("normal", _make_cartoon_box(Color(0.26, 0.21, 0.34, 1.0), COLOR_OUTLINE, 3, 12))
		_close_ghost_overlay_button.add_theme_stylebox_override("hover", _make_cartoon_box(Color(0.34, 0.28, 0.46, 1.0), COLOR_GOLD, 3, 12))
	if _start_ghost_duel_button != null:
		_start_ghost_duel_button.add_theme_stylebox_override("normal", _make_cartoon_box(Color(0.20, 0.64, 0.38, 1.0), COLOR_OUTLINE, 4, 12))
		_start_ghost_duel_button.add_theme_stylebox_override("hover", _make_cartoon_box(Color(0.26, 0.74, 0.44, 1.0), COLOR_GOLD, 4, 12))
		_start_ghost_duel_button.add_theme_stylebox_override("disabled", _make_cartoon_box(Color(0.24, 0.22, 0.30, 0.85), Color(0.36, 0.34, 0.44, 1.0), 3, 12))


func _make_icon_box(bg_color: Color, border_color: Color) -> StyleBoxFlat:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = bg_color
	box.border_color = border_color
	box.set_border_width_all(3)
	box.set_corner_radius_all(12)
	box.content_margin_left = 4.0
	box.content_margin_right = 4.0
	box.content_margin_top = 4.0
	box.content_margin_bottom = 4.0
	return box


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


func _layout_ghost_preview_dwarf() -> void:
	if _ghost_preview_stage == null or _ghost_preview_dwarf_view == null:
		return
	var stage_size: Vector2 = _ghost_preview_stage.size
	if stage_size.x <= 1.0 or stage_size.y <= 1.0:
		return
	var dwarf_scale: float = clampf(minf(stage_size.x / 340.0, (stage_size.y - 16.0) / 440.0), 0.34, 0.54)
	_ghost_preview_dwarf_view.position = Vector2(stage_size.x * 0.5, stage_size.y - 14.0)
	_ghost_preview_dwarf_view.scale = Vector2(dwarf_scale, dwarf_scale)
