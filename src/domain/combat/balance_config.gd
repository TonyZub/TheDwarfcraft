class_name BalanceConfig
extends Resource
## Параметры баланса и таймингов (read-only во время боя).
## Дефолтные значения Core Lab соответствуют DEC-005 (v0.2-core-lab),
## поля Stage 2 — stage2-parts-catalog.md, поля Stage 5B — stage5b-content-expansion.md.

@export var ruleset_version: String = "0.2-core-lab"

@export_group("Fixed Fighter Stats")
@export var fixed_max_hp: int = 75
@export var fixed_strength: int = 20
@export var fixed_charisma: int = 15
@export var fixed_max_stamina: int = 60
@export var starting_stamina: int = 40

@export_group("Action Economy")
@export var strike_cost: int = 20
@export var taunt_cost: int = 0
@export var base_stamina_regen: int = 5
@export var guard_block_stamina_bonus: int = 10
@export var guard_counter_damage: int = 8

@export_group("Pacing & Rage")
@export var rage_start_round: int = 8
@export var rage_damage_per_round: int = 5
@export var max_rounds: int = 15

@export_group("Controller Timings")
@export var selection_duration_sec: float = 4.0
@export var presentation_timeout_sec: float = 1.5

@export_group("Stage 2 Abilities")
@export var abilities: Array[AbilityDefinition] = []
@export var throwing_axe_cost: int = 10
@export var throwing_axe_damage: int = 12
@export var throwing_axe_charges: int = 1
@export var throwing_axe_cooldown: int = 0
@export var ale_gulp_cost: int = 0
@export var ale_gulp_heal_hp: int = 8
@export var ale_gulp_restore_sp: int = 25
@export var ale_gulp_charges: int = 2
@export var ale_gulp_cooldown: int = 2
@export var stone_stance_cost: int = 0
@export var stone_stance_charges: int = 1
@export var stone_stance_cooldown: int = 0

@export_group("Stage 2 Passives")
@export var passive_thick_skull_reduction: int = 2
@export var passive_heckler_sp_bonus: int = 5
@export var passive_ram_clash_bonus: int = 3
@export var passive_iron_stance_bonus: int = 2
@export var passive_second_wind_sp_bonus: int = 10
@export var passive_steady_peg_sp_bonus: int = 4

@export_group("Stage 5B Expansion Abilities")
@export var headbutt_cost: int = 0
@export var headbutt_self_damage_hp: int = 8
@export var headbutt_damage: int = 24
@export var headbutt_charges: int = 1
@export var headbutt_cooldown: int = 0
@export var ancestral_roast_cost: int = 10
@export var ancestral_roast_damage: int = 18
@export var ancestral_roast_drain_sp: int = 15
@export var ancestral_roast_charges: int = 1
@export var ancestral_roast_cooldown: int = 0

@export_group("Stage 5B Expansion Passives")
@export var passive_candle_focus_sp_bonus: int = 3
@export var passive_royal_boast_bonus: int = 2
@export var passive_opening_lunge_bonus: int = 5
@export var passive_grit_guard_bonus: int = 3


func find_registered_ability(ability_id: StringName) -> AbilityDefinition:
	if ability_id == &"":
		return null
	for def: AbilityDefinition in abilities:
		if def != null and def.ability_id == ability_id:
			return def
	return null


func get_ability_definition(ability_id: StringName) -> AbilityDefinition:
	var registered: AbilityDefinition = find_registered_ability(ability_id)
	if registered != null:
		return registered
	match ability_id:
		CombatActions.THROWING_AXE:
			return AbilityDefinition.make(
				CombatActions.THROWING_AXE,
				"Метательный топор",
				"12 урона, пробивает блок",
				throwing_axe_cost,
				throwing_axe_charges,
				throwing_axe_cooldown,
				throwing_axe_damage,
				0,
				0
			)
		CombatActions.ALE_GULP:
			return AbilityDefinition.make(
				CombatActions.ALE_GULP,
				"Глоток эля",
				"+8 HP, +25 SP, игнор насм.",
				ale_gulp_cost,
				ale_gulp_charges,
				ale_gulp_cooldown,
				0,
				ale_gulp_heal_hp,
				ale_gulp_restore_sp
			)
		CombatActions.STONE_STANCE:
			return AbilityDefinition.make(
				CombatActions.STONE_STANCE,
				"Каменная стойка",
				"Блок всего +10 SP",
				stone_stance_cost,
				stone_stance_charges,
				stone_stance_cooldown,
				0,
				0,
				0
			)
		CombatActions.HEADBUTT:
			return AbilityDefinition.make(
				CombatActions.HEADBUTT,
				"Удар головой",
				"24 ур. за 8 HP, бьёт сквозь Удар",
				headbutt_cost,
				headbutt_charges,
				headbutt_cooldown,
				headbutt_damage,
				0,
				0,
				headbutt_self_damage_hp,
				0
			)
		CombatActions.ANCESTRAL_ROAST:
			return AbilityDefinition.make(
				CombatActions.ANCESTRAL_ROAST,
				"Проклятие предков",
				"18 мент. и -15 SP, бьёт Стойку",
				ancestral_roast_cost,
				ancestral_roast_charges,
				ancestral_roast_cooldown,
				ancestral_roast_damage,
				0,
				0,
				0,
				ancestral_roast_drain_sp
			)
		_:
			return null


func get_passive_value(passive_id: StringName) -> int:
	match passive_id:
		CombatPassives.THICK_SKULL:
			return passive_thick_skull_reduction
		CombatPassives.HECKLER_MOMENTUM:
			return passive_heckler_sp_bonus
		CombatPassives.RAM_CLASH:
			return passive_ram_clash_bonus
		CombatPassives.IRON_STANCE:
			return passive_iron_stance_bonus
		CombatPassives.SECOND_WIND:
			return passive_second_wind_sp_bonus
		CombatPassives.STEADY_PEG:
			return passive_steady_peg_sp_bonus
		CombatPassives.CANDLE_FOCUS:
			return passive_candle_focus_sp_bonus
		CombatPassives.ROYAL_BOAST:
			return passive_royal_boast_bonus
		CombatPassives.OPENING_LUNGE:
			return passive_opening_lunge_bonus
		CombatPassives.GRIT_GUARD:
			return passive_grit_guard_bonus
		_:
			return 0
