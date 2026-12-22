class_name BalanceConfig
extends Resource
## Параметры баланса и таймингов Core Lab (read-only во время боя).
## Стартовые значения соответствуют DEC-005 (v0.2-core-lab).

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
