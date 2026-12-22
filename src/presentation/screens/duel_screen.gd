class_name DuelScreen
extends Control
## Вертикальный экран дуэли Core Lab (Portrait 9:16 720x1280, 1-тап ввод + хоткеи 1/2/3).
## Контракт: docs/architecture/core-lab-contract.md (§6), DEC-001, DEC-002, DEC-004, DEC-005.
## Не содержит боевой логики: читает только снимки DuelState, RoundResult, DuelEvent и BalanceConfig.

signal rematch_requested

const BASE_MARGIN_PX: int = 14
const MAX_HISTORY_CHIPS: int = 5
const PRESENTATION_DURATION_SEC: float = 0.78

const COLOR_OUTLINE: Color = Color(0.08, 0.06, 0.10, 1.0)
const COLOR_PANEL_BG: Color = Color(0.15, 0.12, 0.18, 0.94)
const COLOR_CARD_BG: Color = Color(0.18, 0.14, 0.22, 0.96)
const COLOR_STRIKE: Color = Color(0.84, 0.27, 0.20, 1.0)
const COLOR_GUARD: Color = Color(0.20, 0.50, 0.78, 1.0)
const COLOR_TAUNT: Color = Color(0.60, 0.28, 0.74, 1.0)
const COLOR_DISABLED: Color = Color(0.26, 0.24, 0.30, 0.85)
const COLOR_LOCKED_BORDER: Color = Color(1.0, 0.86, 0.30, 1.0)
const COLOR_PHYS_DMG: Color = Color(1.0, 0.42, 0.30, 1.0)
const COLOR_MENTAL_DMG: Color = Color(0.88, 0.54, 1.0, 1.0)
const COLOR_SP_GAIN: Color = Color(1.0, 0.86, 0.34, 1.0)

@onready var _safe_margin: MarginContainer = $SafeAreaMargin
@onready var _round_badge_panel: PanelContainer = %RoundBadgePanel
@onready var _round_label: Label = %RoundLabel
@onready var _rage_badge_panel: PanelContainer = %RageBadgePanel
@onready var _rage_icon_slot: CenterContainer = %RageIconSlot
@onready var _rage_label: Label = %RageLabel
@onready var _phase_label: Label = %PhaseLabel

@onready var _timer_bar: ProgressBar = %TimerBar
@onready var _timer_label: Label = %TimerLabel

@onready var _player_card: PanelContainer = %PlayerCard
@onready var _player_name_label: Label = %PlayerNameLabel
@onready var _player_hp_bar: ProgressBar = %PlayerHPBar
@onready var _player_hp_label: Label = %PlayerHPLabel
@onready var _player_sp_bar: ProgressBar = %PlayerSPBar
@onready var _player_sp_label: Label = %PlayerSPLabel
@onready var _player_stats_label: Label = %PlayerStatsLabel

@onready var _opponent_card: PanelContainer = %OpponentCard
@onready var _opponent_name_label: Label = %OpponentNameLabel
@onready var _opponent_ready_label: Label = %OpponentReadyLabel
@onready var _opponent_hp_bar: ProgressBar = %OpponentHPBar
@onready var _opponent_hp_label: Label = %OpponentHPLabel
@onready var _opponent_sp_bar: ProgressBar = %OpponentSPBar
@onready var _opponent_sp_label: Label = %OpponentSPLabel
@onready var _opponent_stats_label: Label = %OpponentStatsLabel

@onready var _arena_section: Control = %ArenaSection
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

@onready var _finish_overlay: ColorRect = %FinishOverlay
@onready var _finish_card: PanelContainer = %FinishCard
@onready var _finish_title_label: Label = %FinishTitleLabel
@onready var _finish_reason_label: Label = %FinishReasonLabel
@onready var _finish_summary_label: Label = %FinishSummaryLabel
@onready var _rematch_button: Button = %RematchButton

var _controller: DuelController = null
var _config: BalanceConfig = null
var _last_state: DuelState = null
var _available_actions: Array[StringName] = []
var _locked_action: StringName = &""
var _input_open: bool = false
var _presentation_tween: Tween = null
var _banner_tween: Tween = null
var _timer_fill_style: StyleBoxFlat = null


func _ready() -> void:
	_setup_icons()
	_setup_dwarf_palettes()
	_apply_visual_styles()
	_connect_ui_signals()
	_apply_safe_area_margins()
	_layout_arena_dwarves()
	if _finish_overlay != null:
		_finish_overlay.visible = false
	if _rage_badge_panel != null:
		_rage_badge_panel.visible = false
	_update_action_buttons()


func _exit_tree() -> void:
	_kill_presentation_tween()
	_kill_banner_tween()
	_unbind_controller()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_apply_safe_area_margins()
		_layout_arena_dwarves()


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key_event: InputEventKey = event as InputEventKey
	if not key_event.pressed or key_event.echo:
		return

	if _finish_overlay != null and _finish_overlay.visible:
		if key_event.keycode == KEY_ENTER or key_event.keycode == KEY_KP_ENTER or key_event.keycode == KEY_SPACE:
			_on_rematch_pressed()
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

	if _finish_overlay != null:
		_finish_overlay.visible = false
	if _player_dwarf != null:
		_player_dwarf.reset_to_idle()
	if _opponent_dwarf != null:
		_opponent_dwarf.reset_to_idle()

	_refresh_hud_from_state(state)
	_refresh_history(state)
	_update_action_button_descriptions()
	_update_action_buttons()
	_set_outcome_banner(
		"Бой начался! Выберите действие",
		"Удар > Насмешка > Защита > Удар",
		Color(0.95, 0.80, 0.36, 1.0)
	)


func _on_phase_changed(new_phase: DuelController.Phase, _old_phase: DuelController.Phase) -> void:
	if _phase_label == null:
		return
	match new_phase:
		DuelController.Phase.SELECTING:
			_phase_label.text = "ВАШ ХОД"
			_phase_label.add_theme_color_override("font_color", Color(0.56, 0.94, 0.62, 1.0))
		DuelController.Phase.RESOLVING, DuelController.Phase.PRESENTING:
			_phase_label.text = "ОБМЕН ХОДАМИ"
			_phase_label.add_theme_color_override("font_color", Color(1.0, 0.82, 0.38, 1.0))
		DuelController.Phase.FINISHED:
			_phase_label.text = "БОЙ ОКОНЧЕН"
			_phase_label.add_theme_color_override("font_color", Color(0.96, 0.56, 0.56, 1.0))
		_:
			_phase_label.text = "ПОДГОТОВКА"
			_phase_label.add_theme_color_override("font_color", Color(0.82, 0.80, 0.86, 1.0))


func _on_round_opened(round_index: int, available_player_actions: Array[StringName], duration_sec: float) -> void:
	_available_actions = available_player_actions.duplicate()
	_locked_action = &""
	_input_open = true

	if _last_state != null:
		_update_round_and_rage(round_index, _last_state.rage_bonus_damage)
	else:
		_update_round_and_rage(round_index, 0)

	_update_timer_display(duration_sec, duration_sec)
	if _opponent_ready_label != null:
		_opponent_ready_label.text = "ГОТОВ"
		_opponent_ready_label.add_theme_color_override("font_color", Color(1.0, 0.82, 0.42, 1.0))

	_update_action_button_descriptions()
	_update_action_buttons()

	if round_index > 1:
		var rage_now: int = _last_state.rage_bonus_damage if _last_state != null else 0
		if rage_now > 0:
			_set_outcome_banner(
				"Раунд %d — ЯРОСТЬ +%d урона!" % [round_index, rage_now],
				"Нажмите действие (1 / 2 / 3) — ввод в 1 касание",
				Color(1.0, 0.48, 0.22, 1.0)
			)
		else:
			_set_outcome_banner(
				"Раунд %d — выберите действие!" % round_index,
				"Нажмите действие (1 / 2 / 3) — ввод в 1 касание",
				Color(0.76, 0.82, 0.94, 1.0)
			)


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

	# Важно (GDD §8.2, core-lab-contract §6): HP, SP и история обновляются немедленно,
	# не дожидаясь окончания анимации. Номер раунда в шапке сохраняем текущим (resolved_round_index)
	# до открытия следующего раунда.
	_refresh_hud_from_state(result.next_state, result.resolved_round_index)
	_refresh_history(result.next_state)
	if _opponent_ready_label != null:
		_opponent_ready_label.text = _short_action_name(result.action_b.action_id)
		_opponent_ready_label.add_theme_color_override("font_color", Color(0.86, 0.82, 0.94, 1.0))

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


func _on_rematch_pressed() -> void:
	if _finish_overlay != null:
		_finish_overlay.visible = false
	rematch_requested.emit()


func _present_round_outcome(result: RoundResult) -> void:
	var state: DuelState = result.next_state
	var id_a: StringName = state.fighter_a.actor_id
	var id_b: StringName = state.fighter_b.actor_id
	var act_a: StringName = result.action_a.action_id
	var act_b: StringName = result.action_b.action_id

	var took_phys_a: bool = false
	var took_mental_a: bool = false
	var interrupted_a: bool = false
	var took_phys_b: bool = false
	var took_mental_b: bool = false
	var interrupted_b: bool = false

	var popups_a: int = 0
	var popups_b: int = 0
	var rage_in_round: int = 0
	var guard_bonus_actor: StringName = &""
	var guard_bonus_total: int = 0

	if _player_dwarf != null:
		_player_dwarf.show_action_badge(act_a)
	if _opponent_dwarf != null:
		_opponent_dwarf.show_action_badge(act_b)

	for ev: DuelEvent in result.events:
		match ev.type:
			DuelEvent.TYPE_STATUS_APPLIED:
				if ev.reason == DuelEvent.REASON_RAGE:
					rage_in_round = ev.value
			DuelEvent.TYPE_ACTION_INTERRUPTED:
				if ev.target_id == id_a:
					interrupted_a = true
				elif ev.target_id == id_b:
					interrupted_b = true
			DuelEvent.TYPE_DAMAGE_DEALT:
				var is_mental: bool = ev.damage_type == DuelEvent.DAMAGE_MENTAL
				var dmg_color: Color = COLOR_MENTAL_DMG if is_mental else COLOR_PHYS_DMG
				var dmg_icon: StringName = ActionIcon.ICON_MENTAL if is_mental else ActionIcon.ICON_PHYSICAL
				var dmg_text: String = "-%d" % ev.value
				if ev.target_id == id_a:
					if is_mental:
						took_mental_a = true
					else:
						took_phys_a = true
					if _player_dwarf != null:
						_player_dwarf.show_floating_popup(dmg_text, dmg_color, dmg_icon, popups_a)
						popups_a += 1
				elif ev.target_id == id_b:
					if is_mental:
						took_mental_b = true
					else:
						took_phys_b = true
					if _opponent_dwarf != null:
						_opponent_dwarf.show_floating_popup(dmg_text, dmg_color, dmg_icon, popups_b)
						popups_b += 1
			DuelEvent.TYPE_ATTACK_BLOCKED:
				if ev.actor_id == id_a and _player_dwarf != null:
					_player_dwarf.show_floating_popup("БЛОК!", Color(0.48, 0.82, 1.0, 1.0), ActionIcon.ICON_GUARD, popups_a)
					popups_a += 1
				elif ev.actor_id == id_b and _opponent_dwarf != null:
					_opponent_dwarf.show_floating_popup("БЛОК!", Color(0.48, 0.82, 1.0, 1.0), ActionIcon.ICON_GUARD, popups_b)
					popups_b += 1
			DuelEvent.TYPE_STAMINA_RESTORED:
				if ev.reason == DuelEvent.REASON_GUARD_BONUS and ev.value > 0:
					guard_bonus_actor = ev.target_id
					guard_bonus_total = ev.value
					if ev.target_id == id_a and _player_dwarf != null:
						_player_dwarf.show_floating_popup("+%d SP" % ev.value, COLOR_SP_GAIN, ActionIcon.ICON_STAMINA, popups_a)
						popups_a += 1
					elif ev.target_id == id_b and _opponent_dwarf != null:
						_opponent_dwarf.show_floating_popup("+%d SP" % ev.value, COLOR_SP_GAIN, ActionIcon.ICON_STAMINA, popups_b)
						popups_b += 1
			_:
				pass

	if _player_dwarf != null:
		var _dur_a: float = _player_dwarf.play_round_exchange(act_a, took_phys_a, took_mental_a, interrupted_a)
	if _opponent_dwarf != null:
		var _dur_b: float = _opponent_dwarf.play_round_exchange(act_b, took_phys_b, took_mental_b, interrupted_b)

	var banner_data: Dictionary = _build_outcome_banner_text(
		result,
		rage_in_round,
		guard_bonus_actor,
		guard_bonus_total
	)
	var title_text: String = str(banner_data.get("title", "Раунд завершён"))
	var detail_text: String = str(banner_data.get("detail", ""))
	var accent_col: Color = banner_data.get("color", Color(0.95, 0.82, 0.38, 1.0)) as Color
	_set_outcome_banner(title_text, detail_text, accent_col)


func _build_outcome_banner_text(
	result: RoundResult,
	rage_in_round: int,
	guard_bonus_actor: StringName,
	guard_bonus_total: int
) -> Dictionary:
	var state: DuelState = result.next_state
	var name_a: String = state.fighter_a.display_name
	var name_b: String = state.fighter_b.display_name
	var act_a: StringName = result.action_a.action_id
	var act_b: StringName = result.action_b.action_id
	var summary_code: StringName = &""
	if not state.history.is_empty():
		summary_code = state.history[state.history.size() - 1].summary_code

	var title: String = "Итог раунда %d" % result.resolved_round_index
	var accent: Color = Color(0.95, 0.82, 0.38, 1.0)

	match summary_code:
		CombatResolver.SUMMARY_STRIKE_INTERRUPTS_TAUNT:
			var attacker: String = name_a if act_a == CombatActions.STRIKE else name_b
			title = "%s: удар прервал насмешку!" % attacker
			accent = COLOR_PHYS_DMG
		CombatResolver.SUMMARY_GUARD_COUNTER:
			var defender: String = name_a if act_a == CombatActions.GUARD else name_b
			title = "%s: блок и контратака!" % defender
			accent = Color(0.45, 0.80, 1.0, 1.0)
		CombatResolver.SUMMARY_TAUNT_HIT:
			var taunter: String = name_a if act_a == CombatActions.TAUNT else name_b
			title = "%s: насмешка пробила защиту!" % taunter
			accent = COLOR_MENTAL_DMG
		CombatResolver.SUMMARY_STRIKE_CLASH:
			title = "Размен ударами!"
			accent = COLOR_PHYS_DMG
		CombatResolver.SUMMARY_TAUNT_CLASH:
			title = "Обмен насмешками!"
			accent = COLOR_MENTAL_DMG
		CombatResolver.SUMMARY_GUARD_STALEMATE:
			title = "Оба в защите — передышка"
			accent = Color(0.56, 0.78, 0.96, 1.0)
		CombatResolver.SUMMARY_STRIKE_VS_PASS:
			var striker: String = name_a if act_a == CombatActions.STRIKE else name_b
			title = "%s ударил по пропуску хода!" % striker
			accent = COLOR_PHYS_DMG
		CombatResolver.SUMMARY_TAUNT_VS_PASS:
			var mocker: String = name_a if act_a == CombatActions.TAUNT else name_b
			title = "%s высмеял пропуск хода!" % mocker
			accent = COLOR_MENTAL_DMG
		CombatResolver.SUMMARY_GUARD_VS_PASS:
			title = "Защита против пропуска хода"
			accent = Color(0.72, 0.74, 0.82, 1.0)
		CombatResolver.SUMMARY_DOUBLE_PASS:
			title = "Оба пропустили ход"
			accent = Color(0.70, 0.70, 0.76, 1.0)
		_:
			title = "Раунд %d завершён" % result.resolved_round_index

	var detail_parts: Array[String] = [
		"%s: %s  vs  %s: %s" % [
			name_a,
			_short_action_name(act_a),
			name_b,
			_short_action_name(act_b),
		],
	]
	if guard_bonus_total > 0 and guard_bonus_actor != &"":
		var bonus_name: String = name_a if guard_bonus_actor == state.fighter_a.actor_id else name_b
		detail_parts.append("%s: +%d SP за блок" % [bonus_name, guard_bonus_total])
	if rage_in_round > 0:
		detail_parts.append("Ярость +%d урона" % rage_in_round)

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
			_player_name_label,
			_player_hp_bar,
			_player_hp_label,
			_player_sp_bar,
			_player_sp_label,
			_player_stats_label
		)
	if state.fighter_b != null:
		_update_fighter_card(
			state.fighter_b,
			false,
			_opponent_name_label,
			_opponent_hp_bar,
			_opponent_hp_label,
			_opponent_sp_bar,
			_opponent_sp_label,
			_opponent_stats_label
		)


func _update_round_and_rage(round_index: int, rage_bonus: int) -> void:
	if _round_label != null:
		var max_r: int = _config.max_rounds if _config != null else 0
		if max_r > 0:
			_round_label.text = "РАУНД %d / %d" % [round_index, max_r]
		else:
			_round_label.text = "РАУНД %d" % round_index

	if _rage_badge_panel != null and _rage_label != null:
		_rage_badge_panel.visible = rage_bonus > 0
		if rage_bonus > 0:
			_rage_label.text = "ЯРОСТЬ +%d" % rage_bonus


func _update_fighter_card(
	fighter: CombatantState,
	is_player: bool,
	name_lbl: Label,
	hp_bar: ProgressBar,
	hp_lbl: Label,
	sp_bar: ProgressBar,
	sp_lbl: Label,
	stats_lbl: Label
) -> void:
	if name_lbl != null:
		name_lbl.text = "%s (%s)" % [fighter.display_name, "ВЫ" if is_player else "БОТ"]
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
		stats_lbl.text = "СИЛ %d   ·   ХАР %d" % [fighter.stats.strength, fighter.stats.charisma]


func _update_timer_display(time_left_sec: float, duration_sec: float) -> void:
	var safe_duration: float = maxf(0.01, duration_sec)
	var clamped_left: float = clampf(time_left_sec, 0.0, safe_duration)
	var ratio: float = clamped_left / safe_duration

	if _timer_bar != null:
		_timer_bar.max_value = safe_duration
		_timer_bar.value = clamped_left
	if _timer_label != null:
		_timer_label.text = "%.1f с" % clamped_left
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
		empty_lbl.text = "История раундов появится после 1-го хода"
		empty_lbl.add_theme_font_size_override("font_size", 16)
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
	num_lbl.text = "Р%d" % entry.round_index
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
		_strike_title_label.text = "[1] УДАР"
	if _strike_cost_label != null:
		_strike_cost_label.text = "%d SP" % strike_cost
	if _strike_desc_label != null:
		var strike_allowed: bool = _available_actions.has(CombatActions.STRIKE) or not _input_open
		if not strike_allowed and _input_open:
			_strike_desc_label.text = "Недостаточно выносливости (нужно %d SP)" % strike_cost
		else:
			_strike_desc_label.text = "%d физ. урона · прерывает Насмешку · слаб к Защите" % player_str

	if _guard_title_label != null:
		_guard_title_label.text = "[2] ЗАЩИТА"
	if _guard_cost_label != null:
		_guard_cost_label.text = "0 SP"
	if _guard_desc_label != null:
		_guard_desc_label.text = "Блок Удара: контр %d и +%d SP · уязвима к Насмешке" % [counter_dmg, total_block_sp]

	if _taunt_title_label != null:
		_taunt_title_label.text = "[3] НАСМЕШКА"
	if _taunt_cost_label != null:
		_taunt_cost_label.text = "%d SP" % taunt_cost
	if _taunt_desc_label != null:
		_taunt_desc_label.text = "%d мент. урона · пробивает Защиту · слаба к Удару" % player_cha


func _update_action_buttons() -> void:
	_apply_single_button_state(_strike_button, CombatActions.STRIKE, COLOR_STRIKE)
	_apply_single_button_state(_guard_button, CombatActions.GUARD, COLOR_GUARD)
	_apply_single_button_state(_taunt_button, CombatActions.TAUNT, COLOR_TAUNT)


func _apply_single_button_state(btn: Button, action_id: StringName, base_color: Color) -> void:
	if btn == null:
		return
	var is_available: bool = _input_open and _available_actions.has(action_id)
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


func _show_finish_overlay(
	final_state: DuelState,
	outcome: DuelState.Outcome,
	end_reason: DuelState.EndReason
) -> void:
	if _finish_overlay == null:
		return
	_finish_overlay.visible = true

	var title_text: String = "НИЧЬЯ"
	var title_color: Color = Color(0.84, 0.88, 0.96, 1.0)
	match outcome:
		DuelState.Outcome.WINNER_A:
			title_text = "ПОБЕДА!"
			title_color = Color(1.0, 0.86, 0.30, 1.0)
		DuelState.Outcome.WINNER_B:
			title_text = "ПОРАЖЕНИЕ"
			title_color = Color(1.0, 0.40, 0.34, 1.0)
		_:
			title_text = "НИЧЬЯ"
			title_color = Color(0.82, 0.86, 0.95, 1.0)

	if _finish_title_label != null:
		_finish_title_label.text = title_text
		_finish_title_label.add_theme_color_override("font_color", title_color)

	if _finish_reason_label != null:
		match end_reason:
			DuelState.EndReason.KO:
				_finish_reason_label.text = "Нокаут!"
			DuelState.EndReason.DOUBLE_KO:
				_finish_reason_label.text = "Обоюдный нокаут!"
			DuelState.EndReason.ROUND_LIMIT_HP_RATIO:
				_finish_reason_label.text = "Лимит раундов — победа по доле HP"
			DuelState.EndReason.ROUND_LIMIT_DRAW:
				_finish_reason_label.text = "Лимит раундов — равная доля HP"
			_:
				_finish_reason_label.text = "Дуэль завершена"

	if _finish_summary_label != null and final_state != null and final_state.fighter_a != null and final_state.fighter_b != null:
		var rounds_played: int = final_state.history.size()
		_finish_summary_label.text = "%s: %d/%d HP   |   %s: %d/%d HP\nСыграно раундов: %d" % [
			final_state.fighter_a.display_name,
			final_state.fighter_a.hp,
			final_state.fighter_a.stats.max_hp,
			final_state.fighter_b.display_name,
			final_state.fighter_b.hp,
			final_state.fighter_b.stats.max_hp,
			rounds_played,
		]

	if _rematch_button != null:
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
		_rage_icon_slot.add_child(ActionIcon.create_for_kind(ActionIcon.ICON_RAGE, Vector2(22.0, 22.0)))
	if _strike_icon_slot != null:
		_strike_icon_slot.add_child(ActionIcon.create_for_kind(ActionIcon.ICON_STRIKE, Vector2(46.0, 46.0)))
	if _guard_icon_slot != null:
		_guard_icon_slot.add_child(ActionIcon.create_for_kind(ActionIcon.ICON_GUARD, Vector2(46.0, 46.0)))
	if _taunt_icon_slot != null:
		_taunt_icon_slot.add_child(ActionIcon.create_for_kind(ActionIcon.ICON_TAUNT, Vector2(46.0, 46.0)))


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
	if _rage_badge_panel != null:
		_rage_badge_panel.add_theme_stylebox_override(
			"panel",
			_make_cartoon_box(Color(0.58, 0.16, 0.10, 0.96), Color(1.0, 0.58, 0.18, 1.0), 3, 10)
		)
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
		_rematch_button.add_theme_stylebox_override(
			"normal",
			_make_cartoon_box(Color(0.22, 0.66, 0.38, 1.0), COLOR_OUTLINE, 4, 14)
		)
		_rematch_button.add_theme_stylebox_override(
			"hover",
			_make_cartoon_box(Color(0.28, 0.76, 0.44, 1.0), COLOR_LOCKED_BORDER, 4, 14)
		)
		_rematch_button.add_theme_stylebox_override(
			"pressed",
			_make_cartoon_box(Color(0.18, 0.54, 0.30, 1.0), COLOR_LOCKED_BORDER, 5, 14)
		)
		_rematch_button.add_theme_stylebox_override(
			"focus",
			_make_cartoon_box(Color(0.28, 0.76, 0.44, 1.0), COLOR_LOCKED_BORDER, 4, 14)
		)

	_style_progress_bar(_player_hp_bar, Color(0.26, 0.74, 0.38, 1.0))
	_style_progress_bar(_opponent_hp_bar, Color(0.86, 0.28, 0.26, 1.0))
	_style_progress_bar(_player_sp_bar, Color(0.94, 0.70, 0.18, 1.0))
	_style_progress_bar(_opponent_sp_bar, Color(0.94, 0.70, 0.18, 1.0))

	if _timer_bar != null:
		var bg: StyleBoxFlat = _make_cartoon_box(Color(0.10, 0.08, 0.14, 1.0), COLOR_OUTLINE, 3, 8)
		_timer_fill_style = _make_cartoon_box(Color(0.26, 0.78, 0.48, 1.0), Color.TRANSPARENT, 0, 6)
		_timer_bar.add_theme_stylebox_override("background", bg)
		_timer_bar.add_theme_stylebox_override("fill", _timer_fill_style)

	if _legend_label != null:
		_legend_label.text = "Удар > Насмешка > Защита > Удар   ·   Клавиши 1 / 2 / 3"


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
	box.content_margin_top = 6.0
	box.content_margin_bottom = 6.0
	return box


func _connect_ui_signals() -> void:
	if _strike_button != null:
		var _e1: Error = _strike_button.pressed.connect(_on_strike_pressed)
	if _guard_button != null:
		var _e2: Error = _guard_button.pressed.connect(_on_guard_pressed)
	if _taunt_button != null:
		var _e3: Error = _taunt_button.pressed.connect(_on_taunt_pressed)
	if _rematch_button != null:
		var _e4: Error = _rematch_button.pressed.connect(_on_rematch_pressed)
	if _arena_section != null:
		var _e5: Error = _arena_section.resized.connect(_layout_arena_dwarves)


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

	var ground_y: float = arena_size.y - 100.0
	var dwarf_scale: float = clampf(minf(arena_size.x / 1060.0, (arena_size.y - 170.0) / 560.0), 0.42, 0.72)

	if _arena_floor != null:
		var floor_top: float = ground_y - 34.0
		_arena_floor.position = Vector2(0.0, floor_top)
		_arena_floor.size = Vector2(arena_size.x, arena_size.y - floor_top)
	if _arena_floor_line != null:
		_arena_floor_line.position = Vector2(0.0, ground_y - 38.0)
		_arena_floor_line.size = Vector2(arena_size.x, 6.0)

	var center_x: float = arena_size.x * 0.5
	var spread_x: float = minf(arena_size.x * 0.25, 210.0)

	if _player_dwarf != null:
		_player_dwarf.position = Vector2(center_x - spread_x, ground_y)
		_player_dwarf.scale = Vector2(dwarf_scale, dwarf_scale)
	if _opponent_dwarf != null:
		_opponent_dwarf.position = Vector2(center_x + spread_x, ground_y)
		_opponent_dwarf.scale = Vector2(dwarf_scale, dwarf_scale)


func _kill_presentation_tween() -> void:
	if _presentation_tween != null and _presentation_tween.is_valid():
		_presentation_tween.kill()
	_presentation_tween = null


func _kill_banner_tween() -> void:
	if _banner_tween != null and _banner_tween.is_valid():
		_banner_tween.kill()
	_banner_tween = null


func _short_action_name(action_id: StringName) -> String:
	match action_id:
		CombatActions.STRIKE:
			return "Удар"
		CombatActions.GUARD:
			return "Защита"
		CombatActions.TAUNT:
			return "Насмешка"
		CombatActions.PASS:
			return "Пропуск"
		_:
			return String(action_id)


func _action_to_icon(action_id: StringName) -> StringName:
	match action_id:
		CombatActions.STRIKE:
			return ActionIcon.ICON_STRIKE
		CombatActions.GUARD:
			return ActionIcon.ICON_GUARD
		CombatActions.TAUNT:
			return ActionIcon.ICON_TAUNT
		_:
			return ActionIcon.ICON_PASS
