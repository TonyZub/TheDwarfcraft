class_name Main
extends Control
## Корневая сцена приложения (Этап 0: Bootstrap).
## В Этапе 1 будет собирать DuelController и активный экран из src/presentation/.

@onready var _status_label: Label = %StatusLabel


func _ready() -> void:
	var viewport_size: Vector2 = get_viewport_rect().size
	_status_label.text = "Stage 0: Bootstrap\nGodot %s | GL Compatibility\nViewport: %dx%d" % [
		Engine.get_version_info().get("string", "4.8"),
		int(viewport_size.x),
		int(viewport_size.y),
	]
