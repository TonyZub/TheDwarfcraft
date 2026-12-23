class_name DuelTransport
extends RefCounted
## Минимальный транспортный интерфейс дуэли (Этап 5A: LocalBotTransport; Этап 5B: WebSocketDuelTransport).
## Не зависит от UI; отделяет DuelController от источника ходов соперника и сетевого слоя.
## Контракт: docs/architecture/stage5a-ghost-duels-contract.md (§4.1).

## Эмитится транспортом, когда ход соперника на указанный раунд готов
## (синхронно для локального бота/призрака или асинхронно из сети).
signal opponent_action_ready(round_index: int, action_id: StringName)

## Эмитится при транспортной ошибке или обрыве соединения (актуально для сетевого транспорта 5B).
signal transport_error(error_code: StringName, message: String)


func get_transport_id() -> StringName:
	return &"base"


func is_remote() -> bool:
	return false


func get_opponent_strategy_id() -> StringName:
	return &""


func get_opponent_display_name() -> String:
	return ""


func on_duel_started(
	_initial_state: DuelState,
	_config: BalanceConfig,
	_opponent_actor_id: StringName
) -> void:
	pass


func request_opponent_action(_state: DuelState, _config: BalanceConfig) -> void:
	pass


func send_player_action(_command: ActionCommand) -> void:
	pass


func poll(_delta: float) -> void:
	pass


func close() -> void:
	pass
