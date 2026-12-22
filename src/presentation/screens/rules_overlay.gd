class_name RulesOverlay
extends Control
## 1-экранная памятка правил тавернской драки (Этап 4 PvE MVP, Portrait 9:16 720x1280).
## Контракт: docs/architecture/stage4-pve-mvp-contract.md (§5.4) и docs/gdd/stage4-pve-mvp.md (§3).

signal closed

const COLOR_OUTLINE: Color = Color(0.08, 0.06, 0.10, 1.0)
const COLOR_GOLD: Color = Color(1.0, 0.84, 0.28, 1.0)

@onready var _backdrop: Button = %Backdrop
@onready var _rules_card: PanelContainer = %RulesCard
@onready var _close_button: Button = %CloseButton

@onready var _icon_slot_1: CenterContainer = %RuleIcon1
@onready var _icon_slot_2: CenterContainer = %RuleIcon2
@onready var _icon_slot_3: CenterContainer = %RuleIcon3
@onready var _icon_slot_4: CenterContainer = %RuleIcon4
@onready var _icon_slot_5: CenterContainer = %RuleIcon5

@onready var _block_1: PanelContainer = %RuleBlock1
@onready var _block_2: PanelContainer = %RuleBlock2
@onready var _block_3: PanelContainer = %RuleBlock3
@onready var _block_4: PanelContainer = %RuleBlock4
@onready var _block_5: PanelContainer = %RuleBlock5


func _ready() -> void:
	_setup_icons()
	_apply_styles()
	if _backdrop != null:
		var _e1: Error = _backdrop.pressed.connect(_on_close_triggered)
	if _close_button != null:
		var _e2: Error = _close_button.pressed.connect(_on_close_triggered)


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if not (event is InputEventKey):
		return
	var key_event: InputEventKey = event as InputEventKey
	if not key_event.pressed or key_event.echo:
		return
	if key_event.keycode == KEY_ESCAPE or key_event.keycode == KEY_ENTER or key_event.keycode == KEY_KP_ENTER or key_event.keycode == KEY_SPACE:
		_on_close_triggered()
		get_viewport().set_input_as_handled()


func open_overlay() -> void:
	visible = true
	if _close_button != null and is_inside_tree():
		_close_button.grab_focus()


func close_overlay() -> void:
	visible = false


func _on_close_triggered() -> void:
	if not visible:
		return
	close_overlay()
	closed.emit()


func _setup_icons() -> void:
	if _icon_slot_1 != null:
		_icon_slot_1.add_child(ActionIcon.create_for_kind(ActionIcon.ICON_STRIKE, Vector2(36.0, 36.0)))
	if _icon_slot_2 != null:
		_icon_slot_2.add_child(ActionIcon.create_for_kind(ActionIcon.ICON_STAMINA, Vector2(36.0, 36.0)))
	if _icon_slot_3 != null:
		_icon_slot_3.add_child(ActionIcon.create_for_kind(ActionIcon.ICON_RAGE, Vector2(36.0, 36.0)))
	if _icon_slot_4 != null:
		_icon_slot_4.add_child(ActionIcon.create_for_kind(ActionIcon.ICON_THROWING_AXE, Vector2(36.0, 36.0)))
	if _icon_slot_5 != null:
		_icon_slot_5.add_child(ActionIcon.create_for_kind(ActionIcon.ICON_PASSIVE, Vector2(36.0, 36.0)))


func _apply_styles() -> void:
	if _backdrop != null:
		var dim: StyleBoxFlat = StyleBoxFlat.new()
		dim.bg_color = Color(0.03, 0.02, 0.05, 0.80)
		_backdrop.add_theme_stylebox_override("normal", dim)
		_backdrop.add_theme_stylebox_override("hover", dim)
		_backdrop.add_theme_stylebox_override("pressed", dim)
		_backdrop.add_theme_stylebox_override("focus", dim)

	if _rules_card != null:
		_rules_card.add_theme_stylebox_override(
			"panel",
			_make_box(Color(0.15, 0.12, 0.20, 0.98), COLOR_GOLD, 4, 18)
		)

	var blocks: Array[PanelContainer] = [_block_1, _block_2, _block_3, _block_4, _block_5]
	var accents: Array[Color] = [
		Color(0.88, 0.34, 0.26, 1.0),
		Color(0.32, 0.68, 0.94, 1.0),
		Color(0.98, 0.46, 0.18, 1.0),
		Color(0.92, 0.60, 0.22, 1.0),
		Color(1.0, 0.84, 0.30, 1.0),
	]
	for idx: int in range(blocks.size()):
		if blocks[idx] != null:
			blocks[idx].add_theme_stylebox_override(
				"panel",
				_make_box(Color(0.11, 0.09, 0.16, 0.96), accents[idx], 3, 12)
			)

	if _close_button != null:
		_close_button.add_theme_stylebox_override("normal", _make_box(Color(0.22, 0.66, 0.38, 1.0), COLOR_OUTLINE, 4, 14))
		_close_button.add_theme_stylebox_override("hover", _make_box(Color(0.28, 0.76, 0.44, 1.0), COLOR_GOLD, 4, 14))
		_close_button.add_theme_stylebox_override("pressed", _make_box(Color(0.18, 0.54, 0.30, 1.0), COLOR_GOLD, 5, 14))
		_close_button.add_theme_stylebox_override("focus", _make_box(Color(0.28, 0.76, 0.44, 1.0), COLOR_GOLD, 4, 14))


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
