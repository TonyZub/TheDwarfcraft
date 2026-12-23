class_name DuelScreen
extends Control
## Вертикальный экран дуэли (Core Lab v0.2 + Stage 2 Variation v0.3, Portrait 9:16 720x1280).
## Контракты: docs/architecture/core-lab-contract.md (§6), docs/architecture/stage2-variation-contract.md (§6).
## Не содержит боевой логики: читает только снимки DuelState, RoundResult, DuelEvent и BalanceConfig.

signal rematch_requested
signal new_dwarf_requested
signal retirement_requested
signal rules_requested
signal menu_requested
signal sound_toggled(enabled: bool)
signal music_toggled(enabled: bool)

const ARENA_BG_PATH: String = "res://assets/arenas/tavern_arena.png"
const ARENA_BACKGROUND_PATHS: Array[String] = [
	"res://assets/arenas/tavern_arena.png",
	"res://assets/arenas/courtyard_arena.png",
	"res://assets/arenas/mountain_bridge_arena.png",
	"res://assets/arenas/brewery_arena.png",
]
const ARENA_FLOOR_Y_RATIO: float = 0.725
const BASE_MARGIN_PX: int = 12
const MAX_HISTORY_CHIPS: int = 5
const PRESENTATION_DURATION_SEC: float = 0.84

const COLOR_OUTLINE: Color = Color(0.08, 0.06, 0.10, 1.0)
const COLOR_PANEL_BG: Color = Color(0.15, 0.12, 0.18, 0.94)
const COLOR_CARD_BG: Color = Color(0.18, 0.14, 0.22, 0.96)
const COLOR_STRIKE: Color = Color(0.84, 0.27, 0.20, 1.0)
const COLOR_GUARD: Color = Color(0.20, 0.50, 0.78, 1.0)
const COLOR_TAUNT: Color = Color(0.60, 0.28, 0.74, 1.0)
const COLOR_ABILITY_AXE: Color = Color(0.86, 0.44, 0.14, 1.0)
const COLOR_ABILITY_ALE: Color = Color(0.24, 0.62, 0.34, 1.0)
const COLOR_ABILITY_STONE: Color = Color(0.32, 0.56, 0.66, 1.0)
const COLOR_ABILITY_HEADBUTT: Color = Color(0.78, 0.22, 0.24, 1.0)
const COLOR_ABILITY_ROAST: Color = Color(0.76, 0.40, 0.14, 1.0)
const COLOR_DISABLED: Color = Color(0.26, 0.24, 0.30, 0.85)
const COLOR_LOCKED_BORDER: Color = Color(1.0, 0.86, 0.30, 1.0)
const COLOR_PHYS_DMG: Color = Color(1.0, 0.42, 0.30, 1.0)
const COLOR_MENTAL_DMG: Color = Color(0.88, 0.54, 1.0, 1.0)
const COLOR_HEAL: Color = Color(0.42, 0.94, 0.52, 1.0)
const COLOR_SP_GAIN: Color = Color(1.0, 0.86, 0.34, 1.0)

@onready var _arena_background: TextureRect = %ArenaBackground
@onready var _safe_margin: MarginContainer = $SafeAreaMargin
@onready var _round_badge_panel: PanelContainer = %RoundBadgePanel
@onready var _round_label: Label = %RoundLabel
@onready var _career_badge_panel: PanelContainer = %CareerBadgePanel
@onready var _career_badge_label: Label = %CareerBadgeLabel
@onready var _rage_badge_panel: PanelContainer = %RageBadgePanel
@onready var _rage_icon_slot: CenterContainer = %RageIconSlot
@onready var _rage_label: Label = %RageLabel
@onready var _phase_label: Label = %PhaseLabel
@onready var _rules_button: Button = %RulesButton
@onready var _sound_button: Button = %SoundButton
@onready var _music_button: Button = %MusicButton
@onready var _menu_button: Button = %MenuButton
@onready var _header_reroll_button: Button = %HeaderRerollButton

@onready var _timer_bar: ProgressBar = %TimerBar
@onready var _timer_label: Label = %TimerLabel

@onready var _player_card: PanelContainer = %PlayerCard
@onready var _player_name_label: Label = %PlayerNameLabel
@onready var _player_you_tag: Label = $SafeAreaMargin/MainVBox/TopHUD/FightersRow/PlayerCard/PlayerVBox/PlayerNameRow/PlayerYouTag
@onready var _player_hp_bar: ProgressBar = %PlayerHPBar
@onready var _player_hp_label: Label = %PlayerHPLabel
@onready var _player_sp_bar: ProgressBar = %PlayerSPBar
@onready var _player_sp_label: Label = %PlayerSPLabel
@onready var _player_stats_label: Label = %PlayerStatsLabel
@onready var _player_ability_chip: Button = %PlayerAbilityChip
@onready var _player_passives_box: VBoxContainer = %PlayerPassivesBox

@onready var _opponent_card: PanelContainer = %OpponentCard
@onready var _opponent_name_label: Label = %OpponentNameLabel
@onready var _opponent_bot_style_label: Label = %OpponentBotStyleLabel
@onready var _opponent_ready_label: Label = %OpponentReadyLabel
@onready var _opponent_hp_bar: ProgressBar = %OpponentHPBar
@onready var _opponent_hp_label: Label = %OpponentHPLabel
@onready var _opponent_sp_bar: ProgressBar = %OpponentSPBar
@onready var _opponent_sp_label: Label = %OpponentSPLabel
@onready var _opponent_stats_label: Label = %OpponentStatsLabel
@onready var _opponent_ability_chip: Button = %OpponentAbilityChip
@onready var _opponent_passives_box: VBoxContainer = %OpponentPassivesBox

@onready var _arena_section: Control = %ArenaSection
@onready var _arena_wall: ColorRect = %ArenaWall
@onready var _arena_glow: ColorRect = %ArenaGlow
@onready var _arena_floor: ColorRect = %ArenaFloor
@onready var _arena_floor_line: ColorRect = %ArenaFloorLine
@onready var _player_dwarf: DwarfView = %PlayerDwarf
@onready var _opponent_dwarf: DwarfView = %OpponentDwarf

@onready var _outcome_banner: PanelContainer = %OutcomeBanner
@onready var _outcome_title_label: Label = %OutcomeTitleLabel
@onready var _outcome_detail_label: Label = %OutcomeDetailLabel

@onready var _history_panel: PanelContainer = %HistoryPanel
@onready var _history_list: HBoxContainer = %HistoryList

@onready var _legend_label: Label = %LegendLabel
@onready var _action_buttons_grid: GridContainer = %ActionButtonsGrid

@onready var _strike_button: Button = %StrikeButton
@onready var _strike_icon_slot: CenterContainer = %StrikeIconSlot
@onready var _strike_title_label: Label = %StrikeTitleLabel
@onready var _strike_desc_label: Label = %StrikeDescLabel
@onready var _strike_cost_label: Label = %StrikeCostLabel

@onready var _guard_button: Button = %GuardButton
@onready var _guard_icon_slot: CenterContainer = %GuardIconSlot
@onready var _guard_title_label: Label = %GuardTitleLabel
@onready var _guard_desc_label: Label = %GuardDescLabel
@onready var _guard_cost_label: Label = %GuardCostLabel

@onready var _taunt_button: Button = %TauntButton
@onready var _taunt_icon_slot: CenterContainer = %TauntIconSlot
@onready var _taunt_title_label: Label = %TauntTitleLabel
@onready var _taunt_desc_label: Label = %TauntDescLabel
@onready var _taunt_cost_label: Label = %TauntCostLabel

@onready var _ability_button: Button = %AbilityButton
@onready var _ability_icon_slot: CenterContainer = %AbilityIconSlot
@onready var _ability_title_label: Label = %AbilityTitleLabel
@onready var _ability_desc_label: Label = %AbilityDescLabel
@onready var _ability_cost_label: Label = %AbilityCostLabel

@onready var _finish_overlay: ColorRect = %FinishOverlay
@onready var _finish_card: PanelContainer = %FinishCard
@onready var _finish_title_label: Label = %FinishTitleLabel
@onready var _finish_reason_label: Label = %FinishReasonLabel
@onready var _finish_summary_label: Label = %FinishSummaryLabel
@onready var _ghost_finish_note_label: Label = %GhostFinishNoteLabel
@onready var _rematch_button: Button = %RematchButton
@onready var _finish_menu_button: Button = %FinishMenuButton
@onready var _retirement_button: Button = %RetirementButton
@onready var _new_dwarf_button: Button = %NewDwarfButton

var _controller: DuelController = null
var _config: BalanceConfig = null
var _last_state: DuelState = null
var _career_context: CareerState = null
var _ghost_context: GhostChallenge = null
var _available_actions: Array[StringName] = []
var _locked_action: StringName = &""
var _player_ability_id: StringName = &""
var _is_variation_ui: bool = false
var _sound_enabled: bool = true
var _music_enabled: bool = true
var _input_open: bool = false
var _last_phase: DuelController.Phase = DuelController.Phase.IDLE
var _last_timer_left: float = 4.0
var _last_timer_duration: float = 4.0
var _last_opponent_action_id: StringName = &""
var _last_display_round: int = 1
var _last_finish_outcome: DuelState.Outcome = DuelState.Outcome.NONE
var _last_finish_end_reason: DuelState.EndReason = DuelState.EndReason.NONE
var _last_banner_mode: StringName = &""
var _last_banner_round: int = 1
var _last_banner_rage: int = 0
var _current_arena_path: String = ""
var _arena_rotation_index: int = -1
var _presentation_tween: Tween = null
var _banner_tween: Tween = null
var _timer_fill_style: StyleBoxFlat = null
var _ability_icon: ActionIcon = null


func _ready() -> void:
	_load_arena_background(ARENA_BG_PATH)
	_setup_icons()
	_setup_dwarf_palettes()
	_apply_visual_styles()
	_connect_ui_signals()
	_apply_safe_area_margins()
	_layout_arena_dwarves()
	call_deferred("_layout_arena_dwarves")
	if _finish_overlay != null:
		_finish_overlay.visible = false
	if _rage_badge_panel != null:
		_rage_badge_panel.visible = false
	_apply_mode_layout(false)
	_apply_static_texts()
	_refresh_sound_button()
	_refresh_music_button()
	_update_action_buttons()


func _exit_tree() -> void:
	_kill_presentation_tween()
	_kill_banner_tween()
	_unbind_controller()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_apply_safe_area_margins()
		_layout_arena_dwarves()
		call_deferred("_layout_arena_dwarves")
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

	if _finish_overlay != null and _finish_overlay.visible:
		if key_event.keycode == KEY_ENTER or key_event.keycode == KEY_KP_ENTER or key_event.keycode == KEY_SPACE:
			if _ghost_context != null:
				_on_rematch_pressed()
			elif _career_context != null and _career_context.is_finished():
				_on_retirement_pressed()
			else:
				_on_rematch_pressed()
			get_viewport().set_input_as_handled()
		elif key_event.keycode == KEY_ESCAPE and _ghost_context != null:
			_on_finish_menu_pressed()
			get_viewport().set_input_as_handled()
		elif key_event.keycode == KEY_R and _is_variation_ui and _career_context == null and _ghost_context == null:
			_on_new_dwarf_pressed()
			get_viewport().set_input_as_handled()
		return

	if not _input_open:
		return

	match key_event.keycode:
		KEY_1, KEY_KP_1:
			_request_action(CombatActions.STRIKE)
			get_viewport().set_input_as_handled()
		KEY_2, KEY_KP_2:
			_request_action(CombatActions.GUARD)
			get_viewport().set_input_as_handled()
		KEY_3, KEY_KP_3:
			_request_action(CombatActions.TAUNT)
			get_viewport().set_input_as_handled()
		KEY_4, KEY_KP_4:
			if _player_ability_id != &"":
				_request_action(_player_ability_id)
				get_viewport().set_input_as_handled()


func set_career_context(career: CareerState) -> void:
	_career_context = career.clone() if career != null else null
	if is_node_ready():
		_refresh_career_ui()


func set_ghost_context(challenge: GhostChallenge) -> void:
	_ghost_context = challenge.clone() if challenge != null else null
	if is_node_ready():
		_refresh_career_ui()
		if _last_state != null:
			_refresh_hud_from_state(_last_state, _last_display_round)
		if _finish_overlay != null and _finish_overlay.visible and _last_state != null:
			_show_finish_overlay(_last_state, _last_finish_outcome, _last_finish_end_reason)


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
	_apply_static_texts()
	_refresh_sound_button()
	_refresh_music_button()
	_refresh_phase_label()
	_refresh_legend_label()
	_refresh_career_ui()
	_update_timer_display(_last_timer_left, _last_timer_duration)
	if _last_state != null:
		_refresh_hud_from_state(_last_state, _last_display_round)
		_refresh_history(_last_state)
	_refresh_opponent_ready_label()
	_refresh_banner_localization()
	_update_action_button_descriptions()
	_update_action_buttons()
	if _finish_overlay != null and _finish_overlay.visible and _last_state != null:
		_show_finish_overlay(_last_state, _last_finish_outcome, _last_finish_end_reason)


func _refresh_banner_localization() -> void:
	if _last_banner_mode == &"start":
		_set_outcome_banner(
			L10n.t(&"UI_DUEL_START_TITLE", "Бой начался! Выберите действие"),
			(
				L10n.t(&"UI_DUEL_START_SUB_CORE", "Удар > Насмешка > Защита > Удар")
				if not _is_variation_ui
				else L10n.t(&"UI_DUEL_START_SUB_VAR", "Тап по пассиву/активке в карточке показывает описание")
			),
			Color(0.95, 0.80, 0.36, 1.0)
		)
	elif _last_banner_mode == &"select":
		var hotkeys_hint: String = "1 / 2 / 3 / 4" if _is_variation_ui else "1 / 2 / 3"
		if _last_banner_rage > 0:
			_set_outcome_banner(
				L10n.tf(&"UI_DUEL_SELECT_RAGE_TITLE", [_last_banner_round, _last_banner_rage], "Раунд %d — ЯРОСТЬ +%d урона!"),
				L10n.tf(&"UI_DUEL_SELECT_HINT", [hotkeys_hint], "Нажмите действие (%s) — ввод в 1 касание"),
				Color(1.0, 0.48, 0.22, 1.0)
			)
		else:
			_set_outcome_banner(
				L10n.tf(&"UI_DUEL_SELECT_TITLE", [_last_banner_round], "Раунд %d — выберите действие!"),
				L10n.tf(&"UI_DUEL_SELECT_HINT", [hotkeys_hint], "Нажмите действие (%s) — ввод в 1 касание"),
				Color(0.76, 0.82, 0.94, 1.0)
			)


func _apply_static_texts() -> void:
	if _menu_button != null:
		_menu_button.text = L10n.t(&"UI_MENU_SHORT", "Меню")
	if _header_reroll_button != null:
		_header_reroll_button.text = L10n.t(&"UI_DUEL_NEW_DWARF", "Новый дварф")
	if _new_dwarf_button != null:
		_new_dwarf_button.text = L10n.t(&"UI_DUEL_NEW_DWARF_BTN", "НОВЫЙ ДВАРФ  [R]")
	if _player_you_tag != null:
		_player_you_tag.text = L10n.t(&"UI_DUEL_YOU_TAG", "ВЫ")


func _refresh_legend_label() -> void:
	if _legend_label == null:
		return
	if _is_variation_ui:
		_legend_label.text = L10n.t(&"UI_DUEL_LEGEND_VAR", "Удар > Насмешка > Защита > Удар  ·  Клавиши 1–4")
	else:
		_legend_label.text = L10n.t(&"UI_DUEL_LEGEND_CORE", "Удар > Насмешка > Защита > Удар  ·  Клавиши 1 / 2 / 3")


func _refresh_opponent_ready_label() -> void:
	if _opponent_ready_label == null:
		return
	if _last_opponent_action_id == &"":
		_opponent_ready_label.text = L10n.t(&"UI_DUEL_READY_TAG", "ГОТОВ")
		_opponent_ready_label.add_theme_color_override("font_color", Color(1.0, 0.82, 0.42, 1.0))
	else:
		_opponent_ready_label.text = _short_action_name(_last_opponent_action_id)
		_opponent_ready_label.add_theme_color_override("font_color", Color(0.86, 0.82, 0.94, 1.0))


func bind_controller(controller: DuelController) -> void:
	if _controller == controller:
		return
	_unbind_controller()
	_controller = controller
	if _controller == null:
		return

	var _e1: Error = _controller.duel_started.connect(_on_duel_started)
	var _e2: Error = _controller.phase_changed.connect(_on_phase_changed)
	var _e3: Error = _controller.round_opened.connect(_on_round_opened)
	var _e4: Error = _controller.selection_timer_updated.connect(_on_selection_timer_updated)
	var _e5: Error = _controller.player_action_locked.connect(_on_player_action_locked)
	var _e6: Error = _controller.round_resolved.connect(_on_round_resolved)
	var _e7: Error = _controller.duel_finished.connect(_on_duel_finished)

	# Если контроллер уже запустил бой до привязки экрана — синхронизируем текущее состояние.
	var existing_state: DuelState = _controller.get_state()
	if existing_state != null:
		_on_duel_started(existing_state, _controller.get_config())
		var current_phase: DuelController.Phase = _controller.get_phase()
		if current_phase == DuelController.Phase.SELECTING:
			_on_round_opened(
				existing_state.round_index,
				_controller.get_available_player_actions(),
				_controller.get_selection_duration()
			)
			_on_selection_timer_updated(
				_controller.get_selection_time_left(),
				_controller.get_selection_duration()
			)
		elif current_phase == DuelController.Phase.FINISHED:
			_on_duel_finished(existing_state, existing_state.outcome, existing_state.end_reason)


func _unbind_controller() -> void:
	if _controller == null or not is_instance_valid(_controller):
		_controller = null
		return
	if _controller.duel_started.is_connected(_on_duel_started):
		_controller.duel_started.disconnect(_on_duel_started)
	if _controller.phase_changed.is_connected(_on_phase_changed):
		_controller.phase_changed.disconnect(_on_phase_changed)
	if _controller.round_opened.is_connected(_on_round_opened):
		_controller.round_opened.disconnect(_on_round_opened)
	if _controller.selection_timer_updated.is_connected(_on_selection_timer_updated):
		_controller.selection_timer_updated.disconnect(_on_selection_timer_updated)
	if _controller.player_action_locked.is_connected(_on_player_action_locked):
		_controller.player_action_locked.disconnect(_on_player_action_locked)
	if _controller.round_resolved.is_connected(_on_round_resolved):
		_controller.round_resolved.disconnect(_on_round_resolved)
	if _controller.duel_finished.is_connected(_on_duel_finished):
		_controller.duel_finished.disconnect(_on_duel_finished)
	_controller = null


func _on_duel_started(state: DuelState, config: BalanceConfig) -> void:
	_kill_presentation_tween()
	_config = config if config != null else BalanceConfig.new()
	_last_state = state
	_locked_action = &""
	_available_actions = []
	_input_open = false

	_player_ability_id = state.fighter_a.ability_id if (state != null and state.fighter_a != null) else &""
	var has_variation: bool = false
	if state != null and state.fighter_a != null and state.fighter_b != null:
		has_variation = (
			state.fighter_a.has_ability()
			or state.fighter_b.has_ability()
			or state.fighter_a.profile != null
			or state.fighter_b.profile != null
		)
	_apply_mode_layout(has_variation)
	_select_arena_for_duel(state)

	if _finish_overlay != null:
		_finish_overlay.visible = false
	if _player_dwarf != null:
		_player_dwarf.apply_profile(state.fighter_a.profile if (state != null and state.fighter_a != null) else null)
		_player_dwarf.reset_to_idle()
	if _opponent_dwarf != null:
		_opponent_dwarf.apply_profile(state.fighter_b.profile if (state != null and state.fighter_b != null) else null)
		_opponent_dwarf.reset_to_idle()

	_refresh_hud_from_state(state)
	_refresh_history(state)
	_update_action_button_descriptions()
	_update_action_buttons()
	_last_opponent_action_id = &""
	_refresh_opponent_ready_label()
	_last_banner_mode = &"start"
	_refresh_banner_localization()


func _on_phase_changed(new_phase: DuelController.Phase, _old_phase: DuelController.Phase) -> void:
	_last_phase = new_phase
	_refresh_phase_label()


func _refresh_phase_label() -> void:
	if _phase_label == null:
		return
	match _last_phase:
		DuelController.Phase.SELECTING:
			_phase_label.text = L10n.t(&"UI_DUEL_PHASE_YOUR_TURN", "ВАШ ХОД")
			_phase_label.add_theme_color_override("font_color", Color(0.56, 0.94, 0.62, 1.0))
		DuelController.Phase.RESOLVING, DuelController.Phase.PRESENTING:
			_phase_label.text = L10n.t(&"UI_DUEL_PHASE_EXCHANGE", "ОБМЕН")
			_phase_label.add_theme_color_override("font_color", Color(1.0, 0.82, 0.38, 1.0))
		DuelController.Phase.FINISHED:
			_phase_label.text = L10n.t(&"UI_DUEL_PHASE_FINISH", "ФИНАЛ")
			_phase_label.add_theme_color_override("font_color", Color(0.96, 0.56, 0.56, 1.0))
		_:
			_phase_label.text = L10n.t(&"UI_DUEL_PHASE_START", "СТАРТ")
			_phase_label.add_theme_color_override("font_color", Color(0.82, 0.80, 0.86, 1.0))


func _on_round_opened(round_index: int, available_player_actions: Array[StringName], duration_sec: float) -> void:
	_available_actions = available_player_actions.duplicate()
	_locked_action = &""
	_input_open = true
	_last_display_round = round_index

	if _controller != null:
		var live_state: DuelState = _controller.get_state()
		if live_state != null:
			_last_state = live_state

	if _last_state != null:
		_refresh_hud_from_state(_last_state, round_index)
	else:
		_update_round_and_rage(round_index, 0)

	_update_timer_display(duration_sec, duration_sec)
	_last_opponent_action_id = &""
	_refresh_opponent_ready_label()

	_update_action_button_descriptions()
	_update_action_buttons()

	if round_index > 1:
		var rage_now: int = _last_state.rage_bonus_damage if _last_state != null else 0
		_last_banner_mode = &"select"
		_last_banner_round = round_index
		_last_banner_rage = rage_now
		_refresh_banner_localization()


func _on_selection_timer_updated(time_left_sec: float, duration_sec: float) -> void:
	_update_timer_display(time_left_sec, duration_sec)


func _on_player_action_locked(action_id: StringName) -> void:
	_locked_action = action_id
	_input_open = false
	_update_action_buttons()


func _on_round_resolved(result: RoundResult) -> void:
	_input_open = false
	_update_action_buttons()
	if result == null or not result.ok or result.next_state == null:
		if _controller != null:
			_controller.notify_presentation_finished()
		return

	_last_state = result.next_state

	# Важно (GDD §8.2, core-lab-contract §6): HP, SP, заряды и история обновляются немедленно,
	# не дожидаясь окончания анимации. Номер раунда в шапке сохраняем текущим до открытия нового раунда.
	_last_display_round = result.resolved_round_index
	_refresh_hud_from_state(result.next_state, result.resolved_round_index)
	_refresh_history(result.next_state)
	_last_opponent_action_id = result.action_b.action_id
	_refresh_opponent_ready_label()

	_present_round_outcome(result)
	_schedule_presentation_complete()


func _on_duel_finished(
	final_state: DuelState,
	outcome: DuelState.Outcome,
	end_reason: DuelState.EndReason
) -> void:
	_kill_presentation_tween()
	_input_open = false
	_last_state = final_state
	_last_finish_outcome = outcome
	_last_finish_end_reason = end_reason
	if final_state != null:
		_last_display_round = final_state.round_index
	_refresh_hud_from_state(final_state)
	_refresh_history(final_state)
	_update_action_buttons()

	if _player_dwarf != null and _opponent_dwarf != null:
		_player_dwarf.clear_vfx()
		_opponent_dwarf.clear_vfx()
		match outcome:
			DuelState.Outcome.WINNER_A:
				var _d1: float = _player_dwarf.play_animation(DwarfView.ANIM_VICTORY)
				var _d2: float = _opponent_dwarf.play_animation(DwarfView.ANIM_DEFEAT)
			DuelState.Outcome.WINNER_B:
				var _d3: float = _player_dwarf.play_animation(DwarfView.ANIM_DEFEAT)
				var _d4: float = _opponent_dwarf.play_animation(DwarfView.ANIM_VICTORY)
			_:
				if final_state != null and final_state.fighter_a != null and not final_state.fighter_a.is_alive():
					var _d5: float = _player_dwarf.play_animation(DwarfView.ANIM_DEFEAT)
				if final_state != null and final_state.fighter_b != null and not final_state.fighter_b.is_alive():
					var _d6: float = _opponent_dwarf.play_animation(DwarfView.ANIM_DEFEAT)

	_show_finish_overlay(final_state, outcome, end_reason)


func _request_action(action_id: StringName) -> void:
	if not _input_open or _controller == null:
		return
	if not _available_actions.has(action_id):
		return
	var _accepted: bool = _controller.submit_player_action(action_id)


func _on_strike_pressed() -> void:
	_request_action(CombatActions.STRIKE)


func _on_guard_pressed() -> void:
	_request_action(CombatActions.GUARD)


func _on_taunt_pressed() -> void:
	_request_action(CombatActions.TAUNT)


func _on_ability_pressed() -> void:
	if _player_ability_id != &"":
		_request_action(_player_ability_id)


func _on_rematch_pressed() -> void:
	if _finish_overlay != null:
		_finish_overlay.visible = false
	rematch_requested.emit()


func _on_new_dwarf_pressed() -> void:
	if _finish_overlay != null:
		_finish_overlay.visible = false
	new_dwarf_requested.emit()


func _on_retirement_pressed() -> void:
	if _finish_overlay != null:
		_finish_overlay.visible = false
	retirement_requested.emit()


func _on_rules_pressed() -> void:
	rules_requested.emit()


func _on_menu_pressed() -> void:
	menu_requested.emit()


func _on_finish_menu_pressed() -> void:
	if _finish_overlay != null:
		_finish_overlay.visible = false
	menu_requested.emit()


func _on_sound_pressed() -> void:
	_sound_enabled = not _sound_enabled
	_refresh_sound_button()
	sound_toggled.emit(_sound_enabled)


func _on_music_pressed() -> void:
	_music_enabled = not _music_enabled
	_refresh_music_button()
	music_toggled.emit(_music_enabled)


static func get_available_arena_paths() -> Array[String]:
	var available: Array[String] = []
	for path: String in ARENA_BACKGROUND_PATHS:
		if ResourceLoader.exists(path):
			available.append(path)
	return available


static func resolve_arena_path_for_index(index: int) -> String:
	var available: Array[String] = get_available_arena_paths()
	if available.is_empty():
		return ARENA_BG_PATH if ResourceLoader.exists(ARENA_BG_PATH) else ""
	var safe_idx: int = posmod(index, available.size())
	return available[safe_idx]


func get_current_arena_path() -> String:
	return _current_arena_path


func _select_arena_for_duel(state: DuelState) -> void:
	var available: Array[String] = get_available_arena_paths()
	if available.is_empty():
		_load_arena_background(ARENA_BG_PATH)
		return
	if available.size() == 1:
		_load_arena_background(available[0])
		return

	var chosen_idx: int = 0
	var duel_id: String = state.duel_id if state != null else ""
	if not duel_id.is_empty():
		chosen_idx = _deterministic_arena_index(duel_id, available.size())
		if available[chosen_idx] == _current_arena_path:
			chosen_idx = (chosen_idx + 1) % available.size()
	else:
		_arena_rotation_index = (_arena_rotation_index + 1) % available.size()
		chosen_idx = _arena_rotation_index
	_load_arena_background(available[chosen_idx])


func _deterministic_arena_index(duel_id: String, count: int) -> int:
	if count <= 1:
		return 0
	var tail_digits: String = ""
	var idx: int = duel_id.length() - 1
	while idx >= 0:
		var ch: String = duel_id.substr(idx, 1)
		if ch >= "0" and ch <= "9":
			tail_digits = ch + tail_digits
			idx -= 1
		else:
			break
	if not tail_digits.is_empty():
		return posmod(maxi(0, int(tail_digits) - 1), count)
	return posmod(absi(duel_id.hash()), count)


func _load_arena_background(preferred_path: String = ARENA_BG_PATH) -> void:
	var loaded_ok: bool = false
	var target_path: String = preferred_path if not preferred_path.is_empty() else ARENA_BG_PATH
	if not ResourceLoader.exists(target_path) and ResourceLoader.exists(ARENA_BG_PATH):
		target_path = ARENA_BG_PATH

	if _arena_background != null and ResourceLoader.exists(target_path):
		var loaded: Resource = ResourceLoader.load(target_path)
		if loaded is Texture2D:
			_arena_background.texture = loaded as Texture2D
			_arena_background.visible = true
			_current_arena_path = target_path
			loaded_ok = true
	if not loaded_ok and _arena_background != null:
		_arena_background.texture = null
		_arena_background.visible = false
		_current_arena_path = ""
	# Если цельный фон арены загружен, скрываем цветные заглушки арены.
	if _arena_wall != null:
		_arena_wall.visible = not loaded_ok
	if _arena_glow != null:
		_arena_glow.visible = not loaded_ok
	if _arena_floor != null:
		_arena_floor.visible = not loaded_ok
	if _arena_floor_line != null:
		_arena_floor_line.visible = not loaded_ok
	_layout_arena_dwarves()


func _refresh_sound_button() -> void:
	if _sound_button == null:
		return
	_sound_button.text = (
		L10n.t(&"UI_SOUND_SHORT_ON", "Звук")
		if _sound_enabled
		else L10n.t(&"UI_SOUND_SHORT_OFF", "Тихо")
	)
	var bg: Color = Color(0.20, 0.44, 0.34, 0.96) if _sound_enabled else Color(0.24, 0.20, 0.28, 0.96)
	var border: Color = Color(0.46, 0.88, 0.62, 1.0) if _sound_enabled else Color(0.46, 0.42, 0.54, 1.0)
	_sound_button.add_theme_stylebox_override("normal", _make_compact_header_box(bg, border))
	_sound_button.add_theme_stylebox_override("hover", _make_compact_header_box(bg.lightened(0.10), COLOR_LOCKED_BORDER))
	_sound_button.add_theme_stylebox_override("pressed", _make_compact_header_box(bg.darkened(0.08), COLOR_LOCKED_BORDER))


func _refresh_music_button() -> void:
	if _music_button == null:
		return
	_music_button.text = (
		L10n.t(&"UI_DUEL_MUSIC_ON", "Муз.")
		if _music_enabled
		else L10n.t(&"UI_DUEL_MUSIC_OFF", "Муз.×")
	)
	var bg: Color = Color(0.22, 0.36, 0.52, 0.96) if _music_enabled else Color(0.24, 0.20, 0.28, 0.96)
	var border: Color = Color(0.56, 0.80, 1.0, 1.0) if _music_enabled else Color(0.46, 0.42, 0.54, 1.0)
	_music_button.add_theme_stylebox_override("normal", _make_compact_header_box(bg, border))
	_music_button.add_theme_stylebox_override("hover", _make_compact_header_box(bg.lightened(0.10), COLOR_LOCKED_BORDER))
	_music_button.add_theme_stylebox_override("pressed", _make_compact_header_box(bg.darkened(0.08), COLOR_LOCKED_BORDER))


func _make_compact_header_box(bg_color: Color, border_color: Color) -> StyleBoxFlat:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = bg_color
	box.border_color = border_color
	box.set_border_width_all(2)
	box.set_corner_radius_all(8)
	box.content_margin_left = 7.0
	box.content_margin_right = 7.0
	box.content_margin_top = 3.0
	box.content_margin_bottom = 3.0
	return box


func _present_round_outcome(result: RoundResult) -> void:
	var state: DuelState = result.next_state
	var id_a: StringName = state.fighter_a.actor_id
	var id_b: StringName = state.fighter_b.actor_id
	var act_a: StringName = result.action_a.action_id
	var act_b: StringName = result.action_b.action_id

	var took_phys_a: bool = false
	var took_mental_a: bool = false
	var interrupted_a: bool = false
	var blocked_a: bool = false
	var took_phys_b: bool = false
	var took_mental_b: bool = false
	var interrupted_b: bool = false
	var blocked_b: bool = false

	var popups_a: int = 0
	var popups_b: int = 0
	var rage_in_round: int = 0
	var extra_notes: Array[String] = []

	if _player_dwarf != null:
		_player_dwarf.show_action_badge(act_a)
	if _opponent_dwarf != null:
		_opponent_dwarf.show_action_badge(act_b)

	for ev: DuelEvent in result.events:
		match ev.type:
			DuelEvent.TYPE_STATUS_APPLIED:
				match ev.reason:
					DuelEvent.REASON_RAGE:
						rage_in_round = ev.value
					DuelEvent.REASON_STONE_STANCE_WASTED:
						var wasted_txt: String = L10n.t(&"UI_DUEL_POPUP_WASTED", "ВПУСТУЮ")
						if ev.actor_id == id_a and _player_dwarf != null:
							_player_dwarf.show_floating_popup(wasted_txt, Color(0.76, 0.78, 0.84, 1.0), ActionIcon.ICON_STONE_STANCE, popups_a)
							popups_a += 1
						elif ev.actor_id == id_b and _opponent_dwarf != null:
							_opponent_dwarf.show_floating_popup(wasted_txt, Color(0.76, 0.78, 0.84, 1.0), ActionIcon.ICON_STONE_STANCE, popups_b)
							popups_b += 1
					DuelEvent.REASON_HEADBUTT_SELF_COST:
						if ev.value > 0:
							if ev.target_id == id_a and _player_dwarf != null:
								_player_dwarf.show_floating_popup("-%d HP" % ev.value, COLOR_PHYS_DMG, ActionIcon.ICON_HEADBUTT, popups_a)
								popups_a += 1
							elif ev.target_id == id_b and _opponent_dwarf != null:
								_opponent_dwarf.show_floating_popup("-%d HP" % ev.value, COLOR_PHYS_DMG, ActionIcon.ICON_HEADBUTT, popups_b)
								popups_b += 1
					DuelEvent.REASON_PASSIVE_THICK_SKULL:
						extra_notes.append(L10n.tf(&"UI_DUEL_NOTE_THICK_SKULL", [ev.value], "Толстолобый -%d"))
					DuelEvent.REASON_PASSIVE_RAM_CLASH:
						extra_notes.append(L10n.tf(&"UI_DUEL_NOTE_RAM_CLASH", [ev.value], "Лоб в лоб +%d"))
					DuelEvent.REASON_PASSIVE_IRON_STANCE:
						extra_notes.append(L10n.tf(&"UI_DUEL_NOTE_IRON_STANCE", [ev.value], "Жел. стойка +%d"))
					DuelEvent.REASON_PASSIVE_OPENING_LUNGE:
						extra_notes.append(L10n.tf(&"UI_DUEL_NOTE_OPENING_LUNGE", [ev.value], "Первый выпад +%d"))
					DuelEvent.REASON_PASSIVE_GRIT_GUARD:
						extra_notes.append(L10n.tf(&"UI_DUEL_NOTE_GRIT_GUARD", [ev.value], "Упрямый норов +%d"))
					DuelEvent.REASON_PASSIVE_ROYAL_BOAST:
						extra_notes.append(L10n.tf(&"UI_DUEL_NOTE_ROYAL_BOAST", [ev.value], "Царский гонор +%d"))
					_:
						pass
			DuelEvent.TYPE_STAMINA_SPENT:
				if ev.reason == DuelEvent.REASON_ANCESTRAL_ROAST_DRAIN and ev.value > 0:
					if ev.target_id == id_a and _player_dwarf != null:
						_player_dwarf.show_floating_popup("-%d SP" % ev.value, Color(1.0, 0.56, 0.24, 1.0), ActionIcon.ICON_STAMINA, popups_a)
						popups_a += 1
					elif ev.target_id == id_b and _opponent_dwarf != null:
						_opponent_dwarf.show_floating_popup("-%d SP" % ev.value, Color(1.0, 0.56, 0.24, 1.0), ActionIcon.ICON_STAMINA, popups_b)
						popups_b += 1
			DuelEvent.TYPE_ACTION_INTERRUPTED:
				if ev.target_id == id_a:
					interrupted_a = true
				elif ev.target_id == id_b:
					interrupted_b = true
			DuelEvent.TYPE_DAMAGE_DEALT:
				var is_mental: bool = ev.damage_type == DuelEvent.DAMAGE_MENTAL
				var dmg_color: Color = COLOR_MENTAL_DMG if is_mental else COLOR_PHYS_DMG
				var dmg_icon: StringName = ActionIcon.ICON_MENTAL if is_mental else ActionIcon.ICON_PHYSICAL
				if ev.reason == DuelEvent.REASON_THROWING_AXE_HIT or ev.reason == DuelEvent.REASON_THROWING_AXE_PIERCES_GUARD or ev.reason == DuelEvent.REASON_THROWING_AXE_INTERRUPTS_TAUNT or ev.reason == DuelEvent.REASON_THROWING_AXE_INTERRUPTS_ALE or ev.reason == DuelEvent.REASON_THROWING_AXE_INTERRUPTS_ROAST or ev.reason == DuelEvent.REASON_THROWING_AXE_CLASH:
					dmg_icon = ActionIcon.ICON_THROWING_AXE
				elif ev.reason == DuelEvent.REASON_HEADBUTT_HIT or ev.reason == DuelEvent.REASON_HEADBUTT_OVERPOWERS_STRIKE or ev.reason == DuelEvent.REASON_HEADBUTT_INTERRUPTS_TAUNT or ev.reason == DuelEvent.REASON_HEADBUTT_INTERRUPTS_AXE or ev.reason == DuelEvent.REASON_HEADBUTT_INTERRUPTS_ALE or ev.reason == DuelEvent.REASON_HEADBUTT_INTERRUPTS_ROAST or ev.reason == DuelEvent.REASON_HEADBUTT_CLASH:
					dmg_icon = ActionIcon.ICON_HEADBUTT
				elif ev.reason == DuelEvent.REASON_ROAST_HIT or ev.reason == DuelEvent.REASON_ROAST_PIERCES_GUARD or ev.reason == DuelEvent.REASON_ROAST_PIERCES_STONE_STANCE or ev.reason == DuelEvent.REASON_ROAST_INTERRUPTS_TAUNT or ev.reason == DuelEvent.REASON_ROAST_CLASH:
					dmg_icon = ActionIcon.ICON_ANCESTRAL_ROAST
				var dmg_text: String = "-%d" % ev.value
				if ev.target_id == id_a:
					if is_mental:
						took_mental_a = true
					else:
						took_phys_a = true
					if _player_dwarf != null:
						if ev.reason == DuelEvent.REASON_ROAST_PIERCES_STONE_STANCE:
							_player_dwarf.show_floating_popup(L10n.t(&"UI_DUEL_POPUP_ROAST_PIERCE", "ПРОБИЛ!"), Color(1.0, 0.78, 0.24, 1.0), ActionIcon.ICON_ANCESTRAL_ROAST, popups_a)
							popups_a += 1
						_player_dwarf.show_floating_popup(dmg_text, dmg_color, dmg_icon, popups_a)
						popups_a += 1
				elif ev.target_id == id_b:
					if is_mental:
						took_mental_b = true
					else:
						took_phys_b = true
					if _opponent_dwarf != null:
						if ev.reason == DuelEvent.REASON_ROAST_PIERCES_STONE_STANCE:
							_opponent_dwarf.show_floating_popup(L10n.t(&"UI_DUEL_POPUP_ROAST_PIERCE", "ПРОБИЛ!"), Color(1.0, 0.78, 0.24, 1.0), ActionIcon.ICON_ANCESTRAL_ROAST, popups_b)
							popups_b += 1
						_opponent_dwarf.show_floating_popup(dmg_text, dmg_color, dmg_icon, popups_b)
						popups_b += 1
			DuelEvent.TYPE_HP_RESTORED:
				if ev.value > 0:
					if ev.target_id == id_a and _player_dwarf != null:
						_player_dwarf.show_floating_popup("+%d HP" % ev.value, COLOR_HEAL, ActionIcon.ICON_HEAL, popups_a)
						popups_a += 1
					elif ev.target_id == id_b and _opponent_dwarf != null:
						_opponent_dwarf.show_floating_popup("+%d HP" % ev.value, COLOR_HEAL, ActionIcon.ICON_HEAL, popups_b)
						popups_b += 1
			DuelEvent.TYPE_ATTACK_BLOCKED:
				var block_text: String = L10n.t(&"UI_DUEL_POPUP_BLOCK", "БЛОК!")
				var block_color: Color = Color(0.48, 0.82, 1.0, 1.0)
				var block_icon: StringName = ActionIcon.ICON_GUARD
				if ev.reason == DuelEvent.REASON_ALE_IGNORES_TAUNT or ev.reason == DuelEvent.REASON_ALE_IGNORES_ROAST:
					block_text = L10n.t(&"UI_DUEL_POPUP_IGNORE", "ИГНОР!")
					block_color = Color(0.96, 0.82, 0.34, 1.0)
					block_icon = ActionIcon.ICON_ALE_GULP
					if ev.reason == DuelEvent.REASON_ALE_IGNORES_TAUNT:
						extra_notes.append(L10n.t(&"UI_DUEL_NOTE_ALE_IGNORES_TAUNT", "Эль проигнорировал насмешку"))
				elif ev.reason == DuelEvent.REASON_GUARD_BLOCKS_HEADBUTT:
					if ev.target_id == id_a:
						blocked_a = true
					elif ev.target_id == id_b:
						blocked_b = true
				elif ev.reason == DuelEvent.REASON_STONE_STANCE_BLOCKS_STRIKE or ev.reason == DuelEvent.REASON_STONE_STANCE_BLOCKS_TAUNT or ev.reason == DuelEvent.REASON_STONE_STANCE_BLOCKS_AXE or ev.reason == DuelEvent.REASON_STONE_STANCE_BLOCKS_HEADBUTT:
					block_text = L10n.t(&"UI_DUEL_POPUP_STONE_BLOCK", "КАМ. БЛОК!")
					block_color = Color(0.76, 0.92, 1.0, 1.0)
					block_icon = ActionIcon.ICON_STONE_STANCE
					if ev.reason == DuelEvent.REASON_STONE_STANCE_BLOCKS_AXE or ev.reason == DuelEvent.REASON_STONE_STANCE_BLOCKS_HEADBUTT:
						if ev.target_id == id_a:
							blocked_a = true
						elif ev.target_id == id_b:
							blocked_b = true
				if ev.actor_id == id_a and _player_dwarf != null:
					_player_dwarf.show_floating_popup(block_text, block_color, block_icon, popups_a)
					popups_a += 1
				elif ev.actor_id == id_b and _opponent_dwarf != null:
					_opponent_dwarf.show_floating_popup(block_text, block_color, block_icon, popups_b)
					popups_b += 1
			DuelEvent.TYPE_STAMINA_RESTORED:
				if ev.value > 0 and ev.reason != DuelEvent.REASON_BASE_REGEN:
					var sp_icon: StringName = ActionIcon.ICON_STAMINA
					if ev.reason == DuelEvent.REASON_ALE_GULP_SP:
						sp_icon = ActionIcon.ICON_ALE_GULP
					elif ev.reason == DuelEvent.REASON_PASSIVE_HECKLER_SP:
						extra_notes.append(L10n.tf(&"UI_DUEL_NOTE_HECKLER", [ev.value], "Кураж +%d SP"))
					elif ev.reason == DuelEvent.REASON_PASSIVE_STEADY_PEG:
						extra_notes.append(L10n.tf(&"UI_DUEL_NOTE_STEADY_PEG", [ev.value], "Опора +%d SP"))
					elif ev.reason == DuelEvent.REASON_PASSIVE_CANDLE_FOCUS:
						extra_notes.append(L10n.tf(&"UI_DUEL_NOTE_CANDLE_FOCUS", [ev.value], "Свет свечи +%d SP"))
					elif ev.reason == DuelEvent.REASON_GUARD_BONUS:
						var bonus_who: String = (
							L10n.dwarf_display_name(state.fighter_a.display_name)
							if ev.target_id == id_a
							else L10n.dwarf_display_name(state.fighter_b.display_name)
						)
						extra_notes.append("%s +%d SP" % [bonus_who, ev.value])
					if ev.target_id == id_a and _player_dwarf != null:
						_player_dwarf.show_floating_popup("+%d SP" % ev.value, COLOR_SP_GAIN, sp_icon, popups_a)
						popups_a += 1
					elif ev.target_id == id_b and _opponent_dwarf != null:
						_opponent_dwarf.show_floating_popup("+%d SP" % ev.value, COLOR_SP_GAIN, sp_icon, popups_b)
						popups_b += 1
			_:
				pass

	if _player_dwarf != null:
		var _dur_a: float = _player_dwarf.play_round_exchange(act_a, took_phys_a, took_mental_a, interrupted_a, blocked_a)
	if _opponent_dwarf != null:
		var _dur_b: float = _opponent_dwarf.play_round_exchange(act_b, took_phys_b, took_mental_b, interrupted_b, blocked_b)

	var banner_data: Dictionary = _build_outcome_banner_text(result, rage_in_round, extra_notes)
	var title_text: String = str(banner_data.get("title", L10n.tf(&"UI_DUEL_LOG_ROUND_DONE", [result.resolved_round_index], "Раунд %d завершён")))
	var detail_text: String = str(banner_data.get("detail", ""))
	var accent_col: Color = banner_data.get("color", Color(0.95, 0.82, 0.38, 1.0)) as Color
	_last_banner_mode = &"custom"
	_set_outcome_banner(title_text, detail_text, accent_col)


func _build_outcome_banner_text(
	result: RoundResult,
	rage_in_round: int,
	extra_notes: Array[String]
) -> Dictionary:
	var state: DuelState = result.next_state
	var name_a: String = L10n.dwarf_display_name(state.fighter_a.display_name)
	var name_b: String = L10n.dwarf_display_name(state.fighter_b.display_name)
	var act_a: StringName = result.action_a.action_id
	var act_b: StringName = result.action_b.action_id
	var summary_code: StringName = &""
	if not state.history.is_empty():
		summary_code = state.history[state.history.size() - 1].summary_code

	var title: String = L10n.tf(&"UI_DUEL_LOG_ROUND_DONE", [result.resolved_round_index], "Раунд %d завершён")
	var accent: Color = Color(0.95, 0.82, 0.38, 1.0)

	match summary_code:
		CombatResolver.SUMMARY_STRIKE_INTERRUPTS_TAUNT:
			var attacker: String = name_a if act_a == CombatActions.STRIKE else name_b
			title = L10n.tf(&"UI_DUEL_LOG_STRIKE_INTERRUPTS_TAUNT", [attacker], "%s: удар прервал насмешку!")
			accent = COLOR_PHYS_DMG
		CombatResolver.SUMMARY_GUARD_COUNTER:
			var defender: String = name_a if act_a == CombatActions.GUARD else name_b
			title = L10n.tf(&"UI_DUEL_LOG_GUARD_COUNTER", [defender], "%s: блок и контратака!")
			accent = Color(0.45, 0.80, 1.0, 1.0)
		CombatResolver.SUMMARY_TAUNT_HIT:
			var taunter: String = name_a if act_a == CombatActions.TAUNT else name_b
			title = L10n.tf(&"UI_DUEL_LOG_TAUNT_PIERCES_GUARD", [taunter], "%s: насмешка пробила защиту!")
			accent = COLOR_MENTAL_DMG
		CombatResolver.SUMMARY_STRIKE_CLASH:
			title = L10n.t(&"UI_DUEL_LOG_STRIKE_CLASH", "Размен ударами!")
			accent = COLOR_PHYS_DMG
		CombatResolver.SUMMARY_TAUNT_CLASH:
			title = L10n.t(&"UI_DUEL_LOG_TAUNT_CLASH", "Обмен насмешками!")
			accent = COLOR_MENTAL_DMG
		CombatResolver.SUMMARY_GUARD_STALEMATE:
			title = L10n.t(&"UI_DUEL_LOG_BOTH_GUARD", "Оба в защите — передышка")
			accent = Color(0.56, 0.78, 0.96, 1.0)
		CombatResolver.SUMMARY_STRIKE_VS_PASS:
			var striker: String = name_a if act_a == CombatActions.STRIKE else name_b
			title = L10n.tf(&"UI_DUEL_LOG_STRIKE_PASS", [striker], "%s ударил по пропуску хода!")
			accent = COLOR_PHYS_DMG
		CombatResolver.SUMMARY_TAUNT_VS_PASS:
			var mocker: String = name_a if act_a == CombatActions.TAUNT else name_b
			title = L10n.tf(&"UI_DUEL_LOG_TAUNT_PASS", [mocker], "%s высмеял пропуск хода!")
			accent = COLOR_MENTAL_DMG
		CombatResolver.SUMMARY_GUARD_VS_PASS:
			title = L10n.t(&"UI_DUEL_LOG_GUARD_PASS", "Защита против пропуска хода")
			accent = Color(0.72, 0.74, 0.82, 1.0)
		CombatResolver.SUMMARY_DOUBLE_PASS:
			title = L10n.t(&"UI_DUEL_LOG_BOTH_PASS", "Оба пропустили ход")
			accent = Color(0.70, 0.70, 0.76, 1.0)
		CombatResolver.SUMMARY_THROWING_AXE_PIERCE:
			var thrower: String = name_a if act_a == CombatActions.THROWING_AXE else name_b
			title = L10n.tf(&"UI_DUEL_LOG_AXE_PIERCES_GUARD", [thrower], "%s: топор пробил защиту!")
			accent = Color(1.0, 0.60, 0.24, 1.0)
		CombatResolver.SUMMARY_THROWING_AXE_HIT:
			var axe_who: String = name_a if act_a == CombatActions.THROWING_AXE else name_b
			title = L10n.tf(&"UI_DUEL_LOG_AXE_HIT", [axe_who], "%s: меткий бросок топора!")
			accent = Color(1.0, 0.60, 0.24, 1.0)
		CombatResolver.SUMMARY_THROWING_AXE_CLASH:
			title = L10n.t(&"UI_DUEL_LOG_AXE_CLASH", "Встречный бросок топоров!")
			accent = Color(1.0, 0.60, 0.24, 1.0)
		CombatResolver.SUMMARY_STRIKE_INTERRUPTS_AXE:
			var breaker: String = name_a if act_a == CombatActions.STRIKE else name_b
			title = L10n.tf(&"UI_DUEL_LOG_STRIKE_INTERRUPTS_AXE", [breaker], "%s: удар прервал бросок топора!")
			accent = COLOR_PHYS_DMG
		CombatResolver.SUMMARY_ALE_GULP_SUCCESS:
			var drinker: String = name_a if act_a == CombatActions.ALE_GULP else name_b
			if act_a == CombatActions.ANCESTRAL_ROAST or act_b == CombatActions.ANCESTRAL_ROAST:
				title = L10n.tf(&"UI_DUEL_LOG_ALE_IGNORES_ROAST", [drinker], "%s: эль заглушил Проклятие предков!")
			else:
				title = L10n.tf(&"UI_DUEL_LOG_ALE_DRINK", [drinker], "%s выпил кружку эля!")
			accent = COLOR_HEAL
		CombatResolver.SUMMARY_ALE_DOUBLE_GULP:
			title = L10n.t(&"UI_DUEL_LOG_BOTH_ALE", "Оба выпили по кружке эля!")
			accent = COLOR_HEAL
		CombatResolver.SUMMARY_ALE_INTERRUPTED:
			var spoiler: String = name_b if act_a == CombatActions.ALE_GULP else name_a
			title = L10n.tf(&"UI_DUEL_LOG_ALE_INTERRUPTED", [spoiler], "%s: сбил кружку эля!")
			accent = COLOR_PHYS_DMG
		CombatResolver.SUMMARY_STONE_STANCE_COUNTER:
			var rock_def: String = name_a if act_a == CombatActions.STONE_STANCE else name_b
			title = L10n.tf(&"UI_DUEL_LOG_STONE_COUNTER", [rock_def], "%s: Каменная стойка — блок и контр!")
			accent = Color(0.66, 0.88, 1.0, 1.0)
		CombatResolver.SUMMARY_STONE_STANCE_BLOCK:
			var rock_blk: String = name_a if act_a == CombatActions.STONE_STANCE else name_b
			title = L10n.tf(&"UI_DUEL_LOG_STONE_BLOCK", [rock_blk], "%s: Каменная стойка отразила атаку!")
			accent = Color(0.66, 0.88, 1.0, 1.0)
		CombatResolver.SUMMARY_STONE_STANCE_WASTED:
			var rock_waste: String = name_a if act_a == CombatActions.STONE_STANCE else name_b
			title = L10n.tf(&"UI_DUEL_LOG_STONE_WASTED", [rock_waste], "%s: Каменная стойка впустую")
			accent = Color(0.72, 0.76, 0.84, 1.0)
		CombatResolver.SUMMARY_HEADBUTT_OVERPOWER:
			var rammer: String = name_a if act_a == CombatActions.HEADBUTT else name_b
			title = L10n.tf(&"UI_DUEL_LOG_HEADBUTT_OVERPOWER", [rammer], "%s: Удар головой проломил атаку!")
			accent = COLOR_PHYS_DMG
		CombatResolver.SUMMARY_HEADBUTT_HIT:
			var hb_who: String = name_a if act_a == CombatActions.HEADBUTT else name_b
			title = L10n.tf(&"UI_DUEL_LOG_HEADBUTT_HIT", [hb_who], "%s: впечатал Удар головой!")
			accent = COLOR_PHYS_DMG
		CombatResolver.SUMMARY_HEADBUTT_CLASH:
			title = L10n.t(&"UI_DUEL_LOG_HEADBUTT_CLASH", "Лоб в лоб — двойной Удар головой!")
			accent = COLOR_PHYS_DMG
		CombatResolver.SUMMARY_HEADBUTT_BLOCKED:
			var hb_def: String = name_b if act_a == CombatActions.HEADBUTT else name_a
			title = L10n.tf(&"UI_DUEL_LOG_HEADBUTT_BLOCKED", [hb_def], "%s: блок и контратака против Удара головой!")
			accent = Color(0.45, 0.80, 1.0, 1.0)
		CombatResolver.SUMMARY_ROAST_PIERCES_STONE:
			var roaster_s: String = name_a if act_a == CombatActions.ANCESTRAL_ROAST else name_b
			title = L10n.tf(&"UI_DUEL_LOG_ROAST_PIERCES_STONE", [roaster_s], "%s: Проклятие предков пробило Стойку!")
			accent = Color(1.0, 0.72, 0.24, 1.0)
		CombatResolver.SUMMARY_ROAST_HIT:
			var roaster_h: String = name_a if act_a == CombatActions.ANCESTRAL_ROAST else name_b
			title = L10n.tf(&"UI_DUEL_LOG_ROAST_HIT", [roaster_h], "%s: обрушил Проклятие предков (-15 SP)!")
			accent = Color(1.0, 0.68, 0.24, 1.0)
		CombatResolver.SUMMARY_ROAST_CLASH:
			title = L10n.t(&"UI_DUEL_LOG_ROAST_CLASH", "Громовая перебранка рогов!")
			accent = COLOR_MENTAL_DMG
		CombatResolver.SUMMARY_ROAST_INTERRUPTED:
			var roast_brk: String = name_b if act_a == CombatActions.ANCESTRAL_ROAST else name_a
			title = L10n.tf(&"UI_DUEL_LOG_ROAST_INTERRUPTED", [roast_brk], "%s: прервал Проклятие предков!")
			accent = COLOR_PHYS_DMG
		_:
			title = L10n.tf(&"UI_DUEL_LOG_ROUND_DONE", [result.resolved_round_index], "Раунд %d завершён")

	var detail_parts: Array[String] = [
		"%s vs %s" % [_short_action_name(act_a), _short_action_name(act_b)],
	]
	for note: String in extra_notes:
		if not detail_parts.has(note):
			detail_parts.append(note)
	if rage_in_round > 0:
		detail_parts.append(L10n.tf(&"UI_DUEL_NOTE_RAGE", [rage_in_round], "Ярость +%d"))

	return {
		"title": title,
		"detail": " · ".join(detail_parts),
		"color": accent,
	}


func _schedule_presentation_complete() -> void:
	_kill_presentation_tween()
	if not is_inside_tree():
		return
	_presentation_tween = create_tween()
	var _wait: IntervalTweener = _presentation_tween.tween_interval(PRESENTATION_DURATION_SEC)
	var _cb: CallbackTweener = _presentation_tween.tween_callback(_on_presentation_timer_done)


func _on_presentation_timer_done() -> void:
	_presentation_tween = null
	if _controller != null and _controller.get_phase() == DuelController.Phase.PRESENTING:
		_controller.notify_presentation_finished()


func _refresh_hud_from_state(state: DuelState, display_round_override: int = -1) -> void:
	if state == null:
		return
	var shown_round: int = display_round_override if display_round_override > 0 else state.round_index
	_update_round_and_rage(shown_round, state.rage_bonus_damage)

	if state.fighter_a != null:
		_update_fighter_card(
			state.fighter_a,
			true,
			state.round_index,
			_player_name_label,
			null,
			_player_hp_bar,
			_player_hp_label,
			_player_sp_bar,
			_player_sp_label,
			_player_stats_label,
			_player_ability_chip,
			_player_passives_box
		)
	if state.fighter_b != null:
		_update_fighter_card(
			state.fighter_b,
			false,
			state.round_index,
			_opponent_name_label,
			_opponent_bot_style_label,
			_opponent_hp_bar,
			_opponent_hp_label,
			_opponent_sp_bar,
			_opponent_sp_label,
			_opponent_stats_label,
			_opponent_ability_chip,
			_opponent_passives_box
		)


func _update_round_and_rage(round_index: int, rage_bonus: int) -> void:
	if _round_label != null:
		var max_r: int = _config.max_rounds if _config != null else 0
		if max_r > 0:
			_round_label.text = L10n.tf(&"UI_DUEL_ROUND", [round_index, max_r], "РАУНД %d / %d")
		else:
			_round_label.text = L10n.tf(&"UI_DUEL_ROUND_SHORT", [round_index], "РАУНД %d")

	if _rage_badge_panel != null and _rage_label != null:
		_rage_badge_panel.visible = rage_bonus > 0
		if rage_bonus > 0:
			_rage_label.text = L10n.tf(&"UI_DUEL_RAGE_BADGE", [rage_bonus], "ЯРОСТЬ +%d")


func _update_fighter_card(
	fighter: CombatantState,
	is_player: bool,
	current_round: int,
	name_lbl: Label,
	bot_style_lbl: Label,
	hp_bar: ProgressBar,
	hp_lbl: Label,
	sp_bar: ProgressBar,
	sp_lbl: Label,
	stats_lbl: Label,
	ability_chip: Button,
	passives_box: VBoxContainer
) -> void:
	if name_lbl != null:
		if not is_player and _ghost_context != null:
			var ghost_raw: String = (
				_ghost_context.display_name
				if not _ghost_context.display_name.is_empty()
				else fighter.display_name
			)
			name_lbl.text = L10n.tf(
				&"UI_GHOST_OPPONENT_NAME",
				[L10n.dwarf_display_name(ghost_raw)],
				"Призрак: %s"
			)
		else:
			name_lbl.text = L10n.dwarf_display_name(fighter.display_name)
	if bot_style_lbl != null:
		if not is_player and _ghost_context != null:
			bot_style_lbl.text = L10n.tf(
				&"UI_GHOST_OPPONENT_BADGE",
				[_ghost_context.generation, _ghost_context.wins, _ghost_context.losses],
				"Призрак · Пок. #%d · %dВ–%dП"
			)
		else:
			var bot_strategy_id: StringName = _controller.get_bot_strategy_id() if _controller != null else &""
			var bot_fallback: String = _controller.get_bot_display_name() if _controller != null else ""
			bot_style_lbl.text = L10n.bot_name(bot_strategy_id, bot_fallback)
		bot_style_lbl.visible = true

	if hp_bar != null:
		hp_bar.max_value = maxf(1.0, float(fighter.stats.max_hp))
		hp_bar.value = float(fighter.hp)
	if hp_lbl != null:
		hp_lbl.text = "HP %d / %d" % [fighter.hp, fighter.stats.max_hp]
	if sp_bar != null:
		sp_bar.max_value = maxf(1.0, float(fighter.stats.max_stamina))
		sp_bar.value = float(fighter.stamina)
	if sp_lbl != null:
		sp_lbl.text = "SP %d / %d" % [fighter.stamina, fighter.stats.max_stamina]
	if stats_lbl != null:
		stats_lbl.text = L10n.tf(&"UI_DUEL_STATS_LINE", [fighter.stats.strength, fighter.stats.charisma], "СИЛ %d  ·  ХАР %d")

	if ability_chip != null:
		if fighter.has_ability():
			ability_chip.visible = true
			var ab_def: AbilityDefinition = _resolve_ability_def(fighter)
			var ab_name: String = L10n.ability_name(ab_def) if ab_def != null else L10n.ability_name_by_id(fighter.ability_id)
			var cd_rem: int = fighter.get_cooldown_remaining(current_round)
			var status_str: String = "%d/%d" % [fighter.ability_charges, fighter.ability_max_charges]
			if fighter.ability_charges <= 0:
				status_str = "0/%d" % fighter.ability_max_charges
			elif cd_rem > 0:
				status_str = L10n.tf(&"UI_DUEL_ABILITY_STATUS_CD", [fighter.ability_charges, fighter.ability_max_charges, cd_rem], "%d/%d · КД %dр")
			ability_chip.text = "%s (%s)" % [ab_name, status_str]
		else:
			ability_chip.visible = false

	if passives_box != null:
		_rebuild_passive_badges(passives_box, fighter)


func _rebuild_passive_badges(container: VBoxContainer, fighter: CombatantState) -> void:
	for child: Node in container.get_children():
		child.queue_free()

	if fighter == null or fighter.profile == null:
		container.visible = false
		return

	var passive_parts: Array[DwarfPartDefinition] = fighter.profile.get_passive_parts()
	if passive_parts.is_empty():
		container.visible = false
		return

	container.visible = true
	for part: DwarfPartDefinition in passive_parts:
		var badge: Button = Button.new()
		badge.focus_mode = Control.FOCUS_NONE
		badge.alignment = HORIZONTAL_ALIGNMENT_LEFT
		badge.clip_text = true
		badge.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		badge.custom_minimum_size = Vector2(0.0, 22.0)
		var p_name: String = L10n.passive_name(part)
		var p_short: String = L10n.passive_short(part.passive_id, L10n.passive_desc(part))
		badge.text = "• %s: %s" % [p_name, p_short]
		badge.add_theme_font_size_override("font_size", 12)
		badge.add_theme_color_override("font_color", Color(0.95, 0.88, 0.66, 1.0))
		badge.add_theme_color_override("font_hover_color", Color(1.0, 0.96, 0.78, 1.0))
		badge.add_theme_stylebox_override("normal", _make_passive_chip_box(Color(0.12, 0.10, 0.16, 0.88), Color(0.42, 0.36, 0.52, 1.0)))
		badge.add_theme_stylebox_override("hover", _make_passive_chip_box(Color(0.18, 0.14, 0.24, 0.95), Color(0.96, 0.80, 0.34, 1.0)))
		badge.add_theme_stylebox_override("pressed", _make_passive_chip_box(Color(0.22, 0.17, 0.28, 1.0), Color(0.96, 0.80, 0.34, 1.0)))
		var captured_part: DwarfPartDefinition = part
		var _err: Error = badge.pressed.connect(func() -> void:
			_set_outcome_banner(
				"%s (%s)" % [L10n.passive_name(captured_part), L10n.part_name(captured_part)],
				L10n.passive_desc(captured_part),
				Color(0.96, 0.80, 0.32, 1.0)
			)
		)
		container.add_child(badge)


func _on_ability_chip_pressed(is_player: bool) -> void:
	if _last_state == null:
		return
	var fighter: CombatantState = _last_state.fighter_a if is_player else _last_state.fighter_b
	if fighter == null or not fighter.has_ability():
		return
	var ab_def: AbilityDefinition = _resolve_ability_def(fighter)
	if ab_def == null:
		return
	var cost_part: String = _format_ability_cost(ab_def)
	var cd_part: String = (
		L10n.tf(&"UI_BIRTH_COOLDOWN_PART", [ab_def.cooldown_rounds], " · КД %d р.")
		if ab_def.cooldown_rounds > 0
		else ""
	)
	_set_outcome_banner(
		"%s (%d/%d)" % [L10n.ability_name(ab_def), fighter.ability_charges, fighter.ability_max_charges],
		"%s%s · %s" % [cost_part, cd_part, L10n.ability_desc(ab_def)],
		_ability_color(fighter.ability_id)
	)


func _update_timer_display(time_left_sec: float, duration_sec: float) -> void:
	_last_timer_left = time_left_sec
	_last_timer_duration = duration_sec
	var safe_duration: float = maxf(0.01, duration_sec)
	var clamped_left: float = clampf(time_left_sec, 0.0, safe_duration)
	var ratio: float = clamped_left / safe_duration

	if _timer_bar != null:
		_timer_bar.max_value = safe_duration
		_timer_bar.value = clamped_left
	if _timer_label != null:
		_timer_label.text = L10n.tf(&"UI_DUEL_TIMER_SEC", [clamped_left], "%.1f с")
	if _timer_fill_style != null:
		if ratio > 0.5:
			_timer_fill_style.bg_color = Color(0.26, 0.78, 0.48, 1.0)
		elif ratio > 0.25:
			_timer_fill_style.bg_color = Color(0.95, 0.72, 0.20, 1.0)
		else:
			_timer_fill_style.bg_color = Color(0.92, 0.28, 0.24, 1.0)


func _refresh_history(state: DuelState) -> void:
	if _history_list == null:
		return
	for child: Node in _history_list.get_children():
		child.queue_free()

	if state == null or state.history.is_empty():
		var empty_lbl: Label = Label.new()
		empty_lbl.text = L10n.t(&"UI_DUEL_HISTORY_EMPTY", "История раундов появится после 1-го хода")
		empty_lbl.add_theme_font_size_override("font_size", 15)
		empty_lbl.add_theme_color_override("font_color", Color(0.72, 0.69, 0.78, 1.0))
		_history_list.add_child(empty_lbl)
		return

	var total: int = state.history.size()
	var start_idx: int = maxi(0, total - MAX_HISTORY_CHIPS)
	for i: int in range(start_idx, total):
		var entry: RoundHistoryEntry = state.history[i]
		_history_list.add_child(_create_history_chip(entry))


func _create_history_chip(entry: RoundHistoryEntry) -> PanelContainer:
	var chip: PanelContainer = PanelContainer.new()
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(0.11, 0.09, 0.15, 0.92)
	style.border_color = Color(0.36, 0.31, 0.44, 1.0)
	style.set_border_width_all(2)
	style.set_corner_radius_all(8)
	style.content_margin_left = 7.0
	style.content_margin_right = 7.0
	style.content_margin_top = 4.0
	style.content_margin_bottom = 4.0
	chip.add_theme_stylebox_override("panel", style)

	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	chip.add_child(row)

	var num_lbl: Label = Label.new()
	num_lbl.text = L10n.tf(&"UI_DUEL_HISTORY_ROUND", [entry.round_index], "Р%d")
	num_lbl.add_theme_font_size_override("font_size", 14)
	num_lbl.add_theme_color_override("font_color", Color(0.78, 0.76, 0.85, 1.0))
	row.add_child(num_lbl)

	row.add_child(ActionIcon.create_for_kind(_action_to_icon(entry.action_a), Vector2(22.0, 22.0)))

	var vs_lbl: Label = Label.new()
	vs_lbl.text = ":"
	vs_lbl.add_theme_font_size_override("font_size", 14)
	vs_lbl.add_theme_color_override("font_color", Color(0.65, 0.62, 0.72, 1.0))
	row.add_child(vs_lbl)

	row.add_child(ActionIcon.create_for_kind(_action_to_icon(entry.action_b), Vector2(22.0, 22.0)))
	return chip


func _update_action_button_descriptions() -> void:
	var strike_cost: int = _config.strike_cost if _config != null else 20
	var taunt_cost: int = _config.taunt_cost if _config != null else 0
	var counter_dmg: int = _config.guard_counter_damage if _config != null else 8
	var total_block_sp: int = (_config.base_stamina_regen + _config.guard_block_stamina_bonus) if _config != null else 15
	var player_str: int = _last_state.fighter_a.stats.strength if (_last_state != null and _last_state.fighter_a != null) else 20
	var player_cha: int = _last_state.fighter_a.stats.charisma if (_last_state != null and _last_state.fighter_a != null) else 15

	if _strike_title_label != null:
		_strike_title_label.text = L10n.t(&"UI_DUEL_BTN_STRIKE", "[1] УДАР")
	if _strike_cost_label != null:
		_strike_cost_label.text = "%d SP" % strike_cost
	if _strike_desc_label != null:
		var strike_allowed: bool = _available_actions.has(CombatActions.STRIKE) or not _input_open
		if not strike_allowed and _input_open:
			_strike_desc_label.text = L10n.tf(&"UI_DUEL_BTN_NO_SP", [strike_cost], "Нет выносливости (нужно %d SP)")
		elif _is_variation_ui:
			_strike_desc_label.text = L10n.tf(&"UI_DUEL_BTN_STRIKE_DESC_VAR", [player_str], "%d физ. · сбивает Насм./Эль")
		else:
			_strike_desc_label.text = L10n.tf(&"UI_DUEL_BTN_STRIKE_DESC_CORE", [player_str], "%d физ. урона · прерывает Насмешку · слаб к Защите")

	if _guard_title_label != null:
		_guard_title_label.text = L10n.t(&"UI_DUEL_BTN_GUARD", "[2] ЗАЩИТА")
	if _guard_cost_label != null:
		_guard_cost_label.text = "0 SP"
	if _guard_desc_label != null:
		if _is_variation_ui:
			_guard_desc_label.text = L10n.tf(&"UI_DUEL_BTN_GUARD_DESC_VAR", [counter_dmg, total_block_sp], "Блок Удара: контр %d, +%d SP")
		else:
			_guard_desc_label.text = L10n.tf(&"UI_DUEL_BTN_GUARD_DESC_CORE", [counter_dmg, total_block_sp], "Блок Удара: контр %d и +%d SP · уязвима к Насмешке")

	if _taunt_title_label != null:
		_taunt_title_label.text = L10n.t(&"UI_DUEL_BTN_TAUNT", "[3] НАСМЕШКА")
	if _taunt_cost_label != null:
		_taunt_cost_label.text = "%d SP" % taunt_cost
	if _taunt_desc_label != null:
		if _is_variation_ui:
			_taunt_desc_label.text = L10n.tf(&"UI_DUEL_BTN_TAUNT_DESC_VAR", [player_cha], "%d мент. · пробивает Защиту")
		else:
			_taunt_desc_label.text = L10n.tf(&"UI_DUEL_BTN_TAUNT_DESC_CORE", [player_cha], "%d мент. урона · пробивает Защиту · слаба к Удару")

	_update_ability_button_texts()


func _update_ability_button_texts() -> void:
	if _ability_button == null or _last_state == null or _last_state.fighter_a == null:
		return
	var fighter: CombatantState = _last_state.fighter_a
	if not fighter.has_ability():
		_ability_button.visible = false
		return

	_ability_button.visible = true
	var ab_def: AbilityDefinition = _resolve_ability_def(fighter)
	var ab_name: String = L10n.ability_name(ab_def) if ab_def != null else L10n.ability_name_by_id(fighter.ability_id)
	var ab_cost: int = ab_def.stamina_cost if ab_def != null else 0
	var ab_hp_cost: int = ab_def.self_damage_hp if ab_def != null else 0
	var ab_desc: String = L10n.ability_desc(ab_def) if ab_def != null else L10n.ability_desc_by_id(fighter.ability_id)
	var cd_rem: int = fighter.get_cooldown_remaining(_last_state.round_index)
	var unavail_reason: StringName = _controller.get_player_ability_unavailable_reason() if _controller != null else RoundResult.ERR_NONE

	if _ability_icon != null:
		_ability_icon.set_kind_with_defaults(_action_to_icon(fighter.ability_id))
	if _ability_title_label != null:
		_ability_title_label.text = "[4] %s" % ab_name
		_ability_title_label.add_theme_font_size_override("font_size", 15 if ab_name.length() > 14 else (16 if ab_name.length() > 12 else 18))
	if _ability_cost_label != null:
		if fighter.ability_charges <= 0:
			_ability_cost_label.text = "0/%d" % fighter.ability_max_charges
		elif cd_rem > 0:
			_ability_cost_label.text = L10n.tf(&"UI_DUEL_BTN_ABILITY_CD_COST", [cd_rem], "КД: %d р.")
		else:
			_ability_cost_label.text = "%s · %d/%d" % [_format_ability_cost(ab_def), fighter.ability_charges, fighter.ability_max_charges]
	if _ability_desc_label != null:
		match unavail_reason:
			RoundResult.ERR_NO_ABILITY_CHARGES:
				_ability_desc_label.text = L10n.tf(&"UI_DUEL_BTN_ABILITY_NO_CHARGES", [fighter.ability_max_charges], "Заряды исчерпаны (0/%d)")
			RoundResult.ERR_ABILITY_ON_COOLDOWN:
				_ability_desc_label.text = L10n.tf(&"UI_DUEL_BTN_ABILITY_COOLDOWN", [cd_rem], "Перезарядка: ещё %d р.")
			RoundResult.ERR_INSUFFICIENT_HP:
				_ability_desc_label.text = L10n.tf(&"UI_DUEL_BTN_NO_HP", [ab_hp_cost], "Мало HP (нужно > %d HP)")
			RoundResult.ERR_INSUFFICIENT_STAMINA:
				_ability_desc_label.text = L10n.tf(&"UI_DUEL_BTN_NO_SP", [ab_cost], "Нет выносливости (нужно %d SP)")
			_:
				_ability_desc_label.text = ab_desc


func _update_action_buttons() -> void:
	_apply_single_button_state(_strike_button, CombatActions.STRIKE, COLOR_STRIKE)
	_apply_single_button_state(_guard_button, CombatActions.GUARD, COLOR_GUARD)
	_apply_single_button_state(_taunt_button, CombatActions.TAUNT, COLOR_TAUNT)
	if _ability_button != null and _player_ability_id != &"":
		var ab_available: bool = _input_open and _available_actions.has(_player_ability_id)
		if _controller != null and _controller.get_player_ability_unavailable_reason() != RoundResult.ERR_NONE:
			ab_available = false
		_apply_button_visual(_ability_button, _player_ability_id, _ability_color(_player_ability_id), ab_available)


func _apply_single_button_state(btn: Button, action_id: StringName, base_color: Color) -> void:
	var is_available: bool = _input_open and _available_actions.has(action_id)
	_apply_button_visual(btn, action_id, base_color, is_available)


func _apply_button_visual(btn: Button, action_id: StringName, base_color: Color, is_available: bool) -> void:
	if btn == null:
		return
	var is_locked: bool = _locked_action == action_id
	btn.disabled = not is_available

	var border_col: Color = COLOR_LOCKED_BORDER if is_locked else COLOR_OUTLINE
	var border_w: int = 5 if is_locked else 4
	var normal_bg: Color = base_color if is_available else (base_color.darkened(0.18) if is_locked else COLOR_DISABLED)

	var normal_style: StyleBoxFlat = _make_cartoon_box(normal_bg, border_col, border_w, 14)
	var hover_style: StyleBoxFlat = _make_cartoon_box(base_color.lightened(0.10), COLOR_OUTLINE, 4, 14)
	var pressed_style: StyleBoxFlat = _make_cartoon_box(base_color.darkened(0.14), COLOR_LOCKED_BORDER, 5, 14)
	var disabled_style: StyleBoxFlat = _make_cartoon_box(normal_bg, border_col, border_w, 14)

	btn.add_theme_stylebox_override("normal", normal_style)
	btn.add_theme_stylebox_override("hover", hover_style)
	btn.add_theme_stylebox_override("pressed", pressed_style)
	btn.add_theme_stylebox_override("focus", hover_style)
	btn.add_theme_stylebox_override("disabled", disabled_style)

	btn.modulate = Color.WHITE if (is_available or is_locked) else Color(0.75, 0.75, 0.80, 0.88)


func _apply_mode_layout(is_variation: bool) -> void:
	_is_variation_ui = is_variation
	if _action_buttons_grid != null:
		_action_buttons_grid.columns = 2 if is_variation else 1

	var btn_h: float = 104.0 if is_variation else 92.0
	var buttons: Array[Button] = [_strike_button, _guard_button, _taunt_button, _ability_button]
	for btn: Button in buttons:
		if btn != null:
			btn.custom_minimum_size = Vector2(0.0, btn_h)

	if _ability_button != null:
		_ability_button.visible = is_variation and _player_ability_id != &""
	if _header_reroll_button != null:
		_header_reroll_button.visible = is_variation and _career_context == null
	if _new_dwarf_button != null:
		_new_dwarf_button.visible = is_variation and _career_context == null
	_refresh_legend_label()

	_refresh_career_ui()
	call_deferred("_layout_arena_dwarves")


func _show_finish_overlay(
	final_state: DuelState,
	outcome: DuelState.Outcome,
	end_reason: DuelState.EndReason
) -> void:
	if _finish_overlay == null:
		return
	_finish_overlay.visible = true

	var title_text: String = L10n.t(&"UI_DUEL_OUTCOME_DRAW", "НИЧЬЯ")
	var title_color: Color = Color(0.84, 0.88, 0.96, 1.0)
	match outcome:
		DuelState.Outcome.WINNER_A:
			title_text = L10n.t(&"UI_DUEL_OUTCOME_WIN", "ПОБЕДА!")
			title_color = Color(1.0, 0.86, 0.30, 1.0)
		DuelState.Outcome.WINNER_B:
			title_text = L10n.t(&"UI_DUEL_OUTCOME_LOSS", "ПОРАЖЕНИЕ")
			title_color = Color(1.0, 0.40, 0.34, 1.0)
		_:
			title_text = L10n.t(&"UI_DUEL_OUTCOME_DRAW", "НИЧЬЯ")
			title_color = Color(0.82, 0.86, 0.95, 1.0)

	if _finish_title_label != null:
		_finish_title_label.text = title_text
		_finish_title_label.add_theme_color_override("font_color", title_color)

	if _finish_reason_label != null:
		_finish_reason_label.text = L10n.finish_reason_text(end_reason, outcome)

	if _finish_summary_label != null and final_state != null and final_state.fighter_a != null and final_state.fighter_b != null:
		var rounds_played: int = final_state.history.size()
		var opp_name_display: String = L10n.dwarf_display_name(final_state.fighter_b.display_name)
		if _ghost_context != null:
			var ghost_raw: String = (
				_ghost_context.display_name
				if not _ghost_context.display_name.is_empty()
				else final_state.fighter_b.display_name
			)
			opp_name_display = L10n.tf(
				&"UI_GHOST_OPPONENT_NAME",
				[L10n.dwarf_display_name(ghost_raw)],
				"Призрак: %s"
			)
		_finish_summary_label.text = L10n.tf(
			&"UI_DUEL_FINISH_SUMMARY",
			[
				L10n.dwarf_display_name(final_state.fighter_a.display_name),
				final_state.fighter_a.hp,
				final_state.fighter_a.stats.max_hp,
				opp_name_display,
				final_state.fighter_b.hp,
				final_state.fighter_b.stats.max_hp,
				rounds_played,
			],
			"%s: %d/%d HP\n%s: %d/%d HP\nСыграно раундов: %d"
		)

	_update_finish_overlay_buttons()


func _refresh_career_ui() -> void:
	var is_ghost: bool = _ghost_context != null
	var has_career: bool = _career_context != null and not is_ghost
	if _career_badge_panel != null:
		_career_badge_panel.visible = has_career
	if has_career and _career_badge_label != null:
		var stats: CareerStats = _career_context.stats if _career_context.stats != null else CareerStats.new()
		var gen_num: int = _career_context.get_generation()
		if stats.draws > 0:
			_career_badge_label.text = L10n.tf(
				&"UI_DUEL_CAREER_BADGE_DRAWS",
				[gen_num, stats.wins, stats.losses, stats.draws],
				"Пок. #%d · %dВ–%dП · %dН"
			)
		else:
			_career_badge_label.text = L10n.tf(
				&"UI_DUEL_CAREER_BADGE",
				[gen_num, stats.wins, stats.losses],
				"Пок. #%d · %dВ–%dП"
			)

	if _header_reroll_button != null:
		_header_reroll_button.visible = _is_variation_ui and not has_career and not is_ghost
	if _menu_button != null:
		_menu_button.visible = has_career or is_ghost
	if _new_dwarf_button != null:
		_new_dwarf_button.visible = _is_variation_ui and not has_career and not is_ghost

	_update_finish_overlay_buttons()


func _update_finish_overlay_buttons() -> void:
	var is_ghost: bool = _ghost_context != null
	var has_career: bool = _career_context != null and not is_ghost
	var career_done: bool = has_career and _career_context.is_finished()

	if _ghost_finish_note_label != null:
		_ghost_finish_note_label.visible = is_ghost
		if is_ghost:
			_ghost_finish_note_label.text = L10n.t(
				&"UI_GHOST_FINISH_NOTE",
				"Бой с призраком · карьера не изменена"
			)
	if _finish_menu_button != null:
		_finish_menu_button.visible = is_ghost
		if is_ghost:
			_finish_menu_button.text = L10n.t(&"UI_GHOST_BTN_BACK_MENU", "В МЕНЮ")
	if _retirement_button != null:
		_retirement_button.visible = career_done and not is_ghost
		_retirement_button.text = L10n.t(&"UI_DUEL_BTN_CAREER_SUMMARY", "ИТОГИ КАРЬЕРЫ  [Enter]")
	if _rematch_button != null:
		_rematch_button.visible = is_ghost or not career_done
		if is_ghost:
			_rematch_button.text = L10n.t(&"UI_GHOST_BTN_REMATCH", "РЕВАНШ  [Enter]")
		elif has_career:
			_rematch_button.text = L10n.t(&"UI_DUEL_BTN_NEXT_OPPONENT", "СЛЕДУЮЩИЙ СОПЕРНИК  [Enter]")
		elif _is_variation_ui:
			_rematch_button.text = L10n.t(&"UI_DUEL_BTN_NEXT_DUEL", "СЛЕДУЮЩИЙ БОЙ  [Enter]")
		else:
			_rematch_button.text = L10n.t(&"UI_DUEL_BTN_REMATCH", "ЕЩЁ БОЙ  [Enter]")
	if _new_dwarf_button != null:
		_new_dwarf_button.visible = _is_variation_ui and not has_career and not is_ghost

	if _finish_overlay != null and _finish_overlay.visible and is_visible_in_tree():
		if career_done and _retirement_button != null:
			_retirement_button.grab_focus()
		elif _rematch_button != null:
			_rematch_button.grab_focus()


func _set_outcome_banner(title_text: String, detail_text: String, border_color: Color) -> void:
	if _outcome_title_label != null:
		_outcome_title_label.text = title_text
	if _outcome_detail_label != null:
		_outcome_detail_label.text = detail_text
	if _outcome_banner != null:
		_outcome_banner.add_theme_stylebox_override(
			"panel",
			_make_cartoon_box(Color(0.13, 0.10, 0.17, 0.95), border_color, 3, 12)
		)
		if is_inside_tree():
			_kill_banner_tween()
			_outcome_banner.pivot_offset = _outcome_banner.size * 0.5
			_outcome_banner.scale = Vector2(0.95, 0.95)
			_banner_tween = create_tween()
			var _t: PropertyTweener = _banner_tween.tween_property(_outcome_banner, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _setup_icons() -> void:
	if _rage_icon_slot != null:
		_rage_icon_slot.add_child(ActionIcon.create_for_kind(ActionIcon.ICON_RAGE, Vector2(20.0, 20.0)))
	if _strike_icon_slot != null:
		_strike_icon_slot.add_child(ActionIcon.create_for_kind(ActionIcon.ICON_STRIKE, Vector2(36.0, 36.0)))
	if _guard_icon_slot != null:
		_guard_icon_slot.add_child(ActionIcon.create_for_kind(ActionIcon.ICON_GUARD, Vector2(36.0, 36.0)))
	if _taunt_icon_slot != null:
		_taunt_icon_slot.add_child(ActionIcon.create_for_kind(ActionIcon.ICON_TAUNT, Vector2(36.0, 36.0)))
	if _ability_icon_slot != null:
		_ability_icon = ActionIcon.create_for_kind(ActionIcon.ICON_THROWING_AXE, Vector2(36.0, 36.0))
		_ability_icon_slot.add_child(_ability_icon)


func _setup_dwarf_palettes() -> void:
	if _player_dwarf != null:
		_player_dwarf.set_facing_right(true)
		_player_dwarf.configure_palette(
			Color(0.20, 0.50, 0.72, 1.0),
			Color(0.86, 0.44, 0.16, 1.0),
			Color(0.96, 0.78, 0.24, 1.0),
			Color(0.76, 0.82, 0.88, 1.0),
			true
		)
	if _opponent_dwarf != null:
		_opponent_dwarf.set_facing_right(false)
		_opponent_dwarf.configure_palette(
			Color(0.72, 0.24, 0.28, 1.0),
			Color(0.32, 0.25, 0.28, 1.0),
			Color(0.90, 0.56, 0.24, 1.0),
			Color(0.66, 0.64, 0.70, 1.0),
			false
		)


func _apply_visual_styles() -> void:
	if _round_badge_panel != null:
		_round_badge_panel.add_theme_stylebox_override("panel", _make_cartoon_box(COLOR_PANEL_BG, COLOR_OUTLINE, 3, 10))
	if _career_badge_panel != null:
		_career_badge_panel.add_theme_stylebox_override(
			"panel",
			_make_cartoon_box(Color(0.22, 0.17, 0.28, 0.96), Color(0.95, 0.80, 0.34, 1.0), 3, 10)
		)
	if _rage_badge_panel != null:
		_rage_badge_panel.add_theme_stylebox_override(
			"panel",
			_make_cartoon_box(Color(0.58, 0.16, 0.10, 0.96), Color(1.0, 0.58, 0.18, 1.0), 3, 10)
		)
	if _header_reroll_button != null:
		_header_reroll_button.add_theme_stylebox_override("normal", _make_cartoon_box(Color(0.26, 0.20, 0.34, 0.96), COLOR_OUTLINE, 3, 10))
		_header_reroll_button.add_theme_stylebox_override("hover", _make_cartoon_box(Color(0.34, 0.26, 0.46, 1.0), COLOR_LOCKED_BORDER, 3, 10))
		_header_reroll_button.add_theme_stylebox_override("pressed", _make_cartoon_box(Color(0.20, 0.15, 0.28, 1.0), COLOR_LOCKED_BORDER, 3, 10))
	if _rules_button != null:
		_rules_button.add_theme_stylebox_override("normal", _make_compact_header_box(Color(0.20, 0.32, 0.48, 0.96), COLOR_OUTLINE))
		_rules_button.add_theme_stylebox_override("hover", _make_compact_header_box(Color(0.28, 0.44, 0.64, 1.0), COLOR_LOCKED_BORDER))
		_rules_button.add_theme_stylebox_override("pressed", _make_compact_header_box(Color(0.16, 0.26, 0.40, 1.0), COLOR_LOCKED_BORDER))
	if _menu_button != null:
		_menu_button.add_theme_stylebox_override("normal", _make_compact_header_box(Color(0.26, 0.20, 0.34, 0.96), COLOR_OUTLINE))
		_menu_button.add_theme_stylebox_override("hover", _make_compact_header_box(Color(0.36, 0.28, 0.48, 1.0), COLOR_LOCKED_BORDER))
		_menu_button.add_theme_stylebox_override("pressed", _make_compact_header_box(Color(0.20, 0.15, 0.28, 1.0), COLOR_LOCKED_BORDER))
	if _player_card != null:
		_player_card.add_theme_stylebox_override(
			"panel",
			_make_cartoon_box(COLOR_CARD_BG, Color(0.32, 0.66, 0.90, 1.0), 3, 12)
		)
	if _opponent_card != null:
		_opponent_card.add_theme_stylebox_override(
			"panel",
			_make_cartoon_box(COLOR_CARD_BG, Color(0.88, 0.36, 0.38, 1.0), 3, 12)
		)
	if _player_ability_chip != null:
		_style_ability_chip(_player_ability_chip, Color(0.22, 0.34, 0.46, 0.95))
	if _opponent_ability_chip != null:
		_style_ability_chip(_opponent_ability_chip, Color(0.42, 0.22, 0.28, 0.95))
	if _history_panel != null:
		_history_panel.add_theme_stylebox_override(
			"panel",
			_make_cartoon_box(Color(0.12, 0.10, 0.16, 0.88), COLOR_OUTLINE, 3, 10)
		)
	if _finish_card != null:
		_finish_card.add_theme_stylebox_override(
			"panel",
			_make_cartoon_box(Color(0.16, 0.12, 0.21, 0.98), Color(1.0, 0.82, 0.30, 1.0), 5, 18)
		)
	if _rematch_button != null:
		_rematch_button.add_theme_stylebox_override("normal", _make_cartoon_box(Color(0.22, 0.66, 0.38, 1.0), COLOR_OUTLINE, 4, 14))
		_rematch_button.add_theme_stylebox_override("hover", _make_cartoon_box(Color(0.28, 0.76, 0.44, 1.0), COLOR_LOCKED_BORDER, 4, 14))
		_rematch_button.add_theme_stylebox_override("pressed", _make_cartoon_box(Color(0.18, 0.54, 0.30, 1.0), COLOR_LOCKED_BORDER, 5, 14))
		_rematch_button.add_theme_stylebox_override("focus", _make_cartoon_box(Color(0.28, 0.76, 0.44, 1.0), COLOR_LOCKED_BORDER, 4, 14))
	if _finish_menu_button != null:
		_finish_menu_button.add_theme_stylebox_override("normal", _make_cartoon_box(Color(0.26, 0.22, 0.38, 1.0), COLOR_OUTLINE, 4, 14))
		_finish_menu_button.add_theme_stylebox_override("hover", _make_cartoon_box(Color(0.36, 0.30, 0.52, 1.0), COLOR_LOCKED_BORDER, 4, 14))
		_finish_menu_button.add_theme_stylebox_override("pressed", _make_cartoon_box(Color(0.20, 0.16, 0.30, 1.0), COLOR_LOCKED_BORDER, 5, 14))
		_finish_menu_button.add_theme_stylebox_override("focus", _make_cartoon_box(Color(0.36, 0.30, 0.52, 1.0), COLOR_LOCKED_BORDER, 4, 14))
	if _retirement_button != null:
		_retirement_button.add_theme_stylebox_override("normal", _make_cartoon_box(Color(0.84, 0.56, 0.16, 1.0), COLOR_OUTLINE, 4, 14))
		_retirement_button.add_theme_stylebox_override("hover", _make_cartoon_box(Color(0.94, 0.66, 0.22, 1.0), COLOR_LOCKED_BORDER, 4, 14))
		_retirement_button.add_theme_stylebox_override("pressed", _make_cartoon_box(Color(0.72, 0.46, 0.12, 1.0), COLOR_LOCKED_BORDER, 5, 14))
		_retirement_button.add_theme_stylebox_override("focus", _make_cartoon_box(Color(0.94, 0.66, 0.22, 1.0), COLOR_LOCKED_BORDER, 4, 14))
	if _new_dwarf_button != null:
		_new_dwarf_button.add_theme_stylebox_override("normal", _make_cartoon_box(Color(0.32, 0.28, 0.52, 1.0), COLOR_OUTLINE, 4, 14))
		_new_dwarf_button.add_theme_stylebox_override("hover", _make_cartoon_box(Color(0.42, 0.36, 0.66, 1.0), COLOR_LOCKED_BORDER, 4, 14))
		_new_dwarf_button.add_theme_stylebox_override("pressed", _make_cartoon_box(Color(0.24, 0.20, 0.42, 1.0), COLOR_LOCKED_BORDER, 5, 14))
		_new_dwarf_button.add_theme_stylebox_override("focus", _make_cartoon_box(Color(0.42, 0.36, 0.66, 1.0), COLOR_LOCKED_BORDER, 4, 14))

	_style_progress_bar(_player_hp_bar, Color(0.26, 0.74, 0.38, 1.0))
	_style_progress_bar(_opponent_hp_bar, Color(0.86, 0.28, 0.26, 1.0))
	_style_progress_bar(_player_sp_bar, Color(0.94, 0.70, 0.18, 1.0))
	_style_progress_bar(_opponent_sp_bar, Color(0.94, 0.70, 0.18, 1.0))

	if _timer_bar != null:
		var bg: StyleBoxFlat = _make_cartoon_box(Color(0.10, 0.08, 0.14, 1.0), COLOR_OUTLINE, 3, 8)
		_timer_fill_style = _make_cartoon_box(Color(0.26, 0.78, 0.48, 1.0), Color.TRANSPARENT, 0, 6)
		_timer_bar.add_theme_stylebox_override("background", bg)
		_timer_bar.add_theme_stylebox_override("fill", _timer_fill_style)


func _style_ability_chip(btn: Button, bg: Color) -> void:
	btn.add_theme_stylebox_override("normal", _make_passive_chip_box(bg, COLOR_OUTLINE))
	btn.add_theme_stylebox_override("hover", _make_passive_chip_box(bg.lightened(0.14), COLOR_LOCKED_BORDER))
	btn.add_theme_stylebox_override("pressed", _make_passive_chip_box(bg.darkened(0.10), COLOR_LOCKED_BORDER))


func _style_progress_bar(bar: ProgressBar, fill_color: Color) -> void:
	if bar == null:
		return
	var bg: StyleBoxFlat = _make_cartoon_box(Color(0.09, 0.07, 0.12, 1.0), COLOR_OUTLINE, 2, 6)
	var fill: StyleBoxFlat = _make_cartoon_box(fill_color, Color.TRANSPARENT, 0, 5)
	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fill)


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
	box.content_margin_left = 10.0
	box.content_margin_right = 10.0
	box.content_margin_top = 5.0
	box.content_margin_bottom = 5.0
	return box


func _make_passive_chip_box(bg_color: Color, border_color: Color) -> StyleBoxFlat:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = bg_color
	box.border_color = border_color
	box.set_border_width_all(2)
	box.set_corner_radius_all(6)
	box.content_margin_left = 6.0
	box.content_margin_right = 6.0
	box.content_margin_top = 2.0
	box.content_margin_bottom = 2.0
	return box


func _connect_ui_signals() -> void:
	if _strike_button != null:
		var _e1: Error = _strike_button.pressed.connect(_on_strike_pressed)
	if _guard_button != null:
		var _e2: Error = _guard_button.pressed.connect(_on_guard_pressed)
	if _taunt_button != null:
		var _e3: Error = _taunt_button.pressed.connect(_on_taunt_pressed)
	if _ability_button != null:
		var _e4: Error = _ability_button.pressed.connect(_on_ability_pressed)
	if _rematch_button != null:
		var _e5: Error = _rematch_button.pressed.connect(_on_rematch_pressed)
	if _finish_menu_button != null:
		var _e5a: Error = _finish_menu_button.pressed.connect(_on_finish_menu_pressed)
	if _retirement_button != null:
		var _e5b: Error = _retirement_button.pressed.connect(_on_retirement_pressed)
	if _new_dwarf_button != null:
		var _e6: Error = _new_dwarf_button.pressed.connect(_on_new_dwarf_pressed)
	if _header_reroll_button != null:
		var _e7: Error = _header_reroll_button.pressed.connect(_on_new_dwarf_pressed)
	if _rules_button != null:
		var _e7b: Error = _rules_button.pressed.connect(_on_rules_pressed)
	if _sound_button != null:
		var _e7c: Error = _sound_button.pressed.connect(_on_sound_pressed)
	if _music_button != null:
		var _e7ca: Error = _music_button.pressed.connect(_on_music_pressed)
	if _menu_button != null:
		var _e7d: Error = _menu_button.pressed.connect(_on_menu_pressed)
	if _player_ability_chip != null:
		var _e8: Error = _player_ability_chip.pressed.connect(func() -> void: _on_ability_chip_pressed(true))
	if _opponent_ability_chip != null:
		var _e9: Error = _opponent_ability_chip.pressed.connect(func() -> void: _on_ability_chip_pressed(false))
	if _arena_section != null:
		var _e10: Error = _arena_section.resized.connect(_layout_arena_dwarves)


func _apply_safe_area_margins() -> void:
	if _safe_margin == null:
		return
	var left_pad: int = BASE_MARGIN_PX
	var right_pad: int = BASE_MARGIN_PX
	var top_pad: int = BASE_MARGIN_PX
	var bottom_pad: int = BASE_MARGIN_PX

	# DisplayServer.get_display_safe_area() возвращает безопасную зону экрана только на мобильных ОС;
	# на desktop это область рабочего стола монитора, а не вырез внутри окна.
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
			var safe_left: int = clampi(int(roundf(float(safe_area.position.x - win_pos.x) * scale_x)), 0, max_pad_x)
			var safe_top: int = clampi(int(roundf(float(safe_area.position.y - win_pos.y) * scale_y)), 0, max_pad_y)
			var safe_right: int = clampi(int(roundf(float(win_end.x - safe_area.end.x) * scale_x)), 0, max_pad_x)
			var safe_bottom: int = clampi(int(roundf(float(win_end.y - safe_area.end.y) * scale_y)), 0, max_pad_y)
			left_pad += safe_left
			top_pad += safe_top
			right_pad += safe_right
			bottom_pad += safe_bottom

	_safe_margin.add_theme_constant_override("margin_left", left_pad)
	_safe_margin.add_theme_constant_override("margin_right", right_pad)
	_safe_margin.add_theme_constant_override("margin_top", top_pad)
	_safe_margin.add_theme_constant_override("margin_bottom", bottom_pad)


func _layout_arena_dwarves() -> void:
	if _arena_section == null:
		return
	var arena_size: Vector2 = _arena_section.size
	if arena_size.x <= 1.0 or arena_size.y <= 1.0:
		return

	var ground_y: float = arena_size.y - 84.0
	if _arena_background != null and _arena_background.visible and size.x > 1.0 and size.y > 1.0:
		var tex_size: Vector2 = Vector2(720.0, 1280.0)
		if _arena_background.texture != null:
			var raw_tex: Vector2 = _arena_background.texture.get_size()
			if raw_tex.x > 1.0 and raw_tex.y > 1.0:
				tex_size = raw_tex
		var cover_scale: float = maxf(size.x / tex_size.x, size.y / tex_size.y)
		var drawn_h: float = tex_size.y * cover_scale
		var bg_top_y: float = (size.y - drawn_h) * 0.5
		var floor_screen_y: float = bg_top_y + drawn_h * ARENA_FLOOR_Y_RATIO
		var arena_offset_y: float = _arena_section.global_position.y - global_position.y
		# Привязываем ноги к линии пола фона (y~740..960 в 720x1280), не наезжая на HistoryPanel.
		ground_y = clampf(floor_screen_y - arena_offset_y, arena_size.y * 0.54, arena_size.y - 68.0)

	var dwarf_scale: float = clampf(minf(arena_size.x / 1040.0, (arena_size.y - 150.0) / 510.0), 0.42, 0.72)

	if _arena_floor != null:
		var floor_top: float = ground_y - 32.0
		_arena_floor.position = Vector2(0.0, floor_top)
		_arena_floor.size = Vector2(arena_size.x, arena_size.y - floor_top)
	if _arena_floor_line != null:
		_arena_floor_line.position = Vector2(0.0, ground_y - 36.0)
		_arena_floor_line.size = Vector2(arena_size.x, 6.0)

	var center_x: float = arena_size.x * 0.5
	var spread_x: float = minf(arena_size.x * 0.25, 210.0)
	var dist_local: float = (spread_x * 2.0) / maxf(0.1, dwarf_scale)

	if _player_dwarf != null:
		_player_dwarf.position = Vector2(center_x - spread_x, ground_y)
		_player_dwarf.scale = Vector2(dwarf_scale, dwarf_scale)
		_player_dwarf.set_target_distance(dist_local)
	if _opponent_dwarf != null:
		_opponent_dwarf.position = Vector2(center_x + spread_x, ground_y)
		_opponent_dwarf.scale = Vector2(dwarf_scale, dwarf_scale)
		_opponent_dwarf.set_target_distance(dist_local)


func _resolve_ability_def(fighter: CombatantState) -> AbilityDefinition:
	if fighter == null:
		return null
	if fighter.profile != null and fighter.profile.ability != null:
		return fighter.profile.ability
	if _config != null and fighter.ability_id != &"":
		return _config.get_ability_definition(fighter.ability_id)
	return null


func _format_ability_cost(ab_def: AbilityDefinition) -> String:
	if ab_def == null:
		return "0 SP"
	if ab_def.self_damage_hp > 0 and ab_def.stamina_cost > 0:
		return "%d SP, %d HP" % [ab_def.stamina_cost, ab_def.self_damage_hp]
	if ab_def.self_damage_hp > 0:
		return "%d HP" % ab_def.self_damage_hp
	return "%d SP" % ab_def.stamina_cost


func _ability_color(ability_id: StringName) -> Color:
	match ability_id:
		CombatActions.THROWING_AXE:
			return COLOR_ABILITY_AXE
		CombatActions.ALE_GULP:
			return COLOR_ABILITY_ALE
		CombatActions.STONE_STANCE:
			return COLOR_ABILITY_STONE
		CombatActions.HEADBUTT:
			return COLOR_ABILITY_HEADBUTT
		CombatActions.ANCESTRAL_ROAST:
			return COLOR_ABILITY_ROAST
		_:
			return Color(0.45, 0.45, 0.62, 1.0)


func _kill_presentation_tween() -> void:
	if _presentation_tween != null and _presentation_tween.is_valid():
		_presentation_tween.kill()
	_presentation_tween = null


func _kill_banner_tween() -> void:
	if _banner_tween != null and _banner_tween.is_valid():
		_banner_tween.kill()
	_banner_tween = null


func _short_action_name(action_id: StringName) -> String:
	return L10n.action_name(action_id)


func _action_to_icon(action_id: StringName) -> StringName:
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
