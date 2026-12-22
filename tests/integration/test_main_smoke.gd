extends TestCase
## Smoke-тест главной сцены приложения (res://src/main.tscn).

const MAIN_SCENE_PATH: String = "res://src/main.tscn"


func test_main_scene_resource_exists_and_loads() -> void:
	assert_true(
		ResourceLoader.exists(MAIN_SCENE_PATH),
		"Main scene must exist at %s" % MAIN_SCENE_PATH
	)
	var loaded: Resource = ResourceLoader.load(MAIN_SCENE_PATH)
	assert_not_null(loaded, "Main scene resource must load without error")
	assert_true(loaded is PackedScene, "Main scene resource must be a PackedScene")
	if loaded is PackedScene:
		var packed: PackedScene = loaded
		assert_true(packed.can_instantiate(), "Main PackedScene must be instantiable")


func test_main_scene_instantiates_and_enters_tree() -> void:
	var loaded: Resource = ResourceLoader.load(MAIN_SCENE_PATH)
	assert_true(loaded is PackedScene, "Main scene must load as PackedScene")
	if not (loaded is PackedScene):
		return

	var packed: PackedScene = loaded
	var instance: Node = packed.instantiate()
	assert_not_null(instance, "Main scene must instantiate cleanly")
	if instance == null:
		return

	assert_true(instance is Control, "Main scene root node must be a Control")
	assert_not_null(instance.get_script(), "Main scene root must have an attached script")

	add_child_auto_free(instance)
	assert_true(instance.is_inside_tree(), "Main scene must enter SceneTree and run _ready()")
