class_name DwarfSlots
extends RefCounted
## Идентификаторы 3 игровых модульных слотов дварфа (DEC-002).

const HEAD: StringName = &"head"
const TORSO: StringName = &"torso"
const LEGS: StringName = &"legs"

const ALL_SLOTS: Array[StringName] = [HEAD, TORSO, LEGS]


static func is_valid_slot(slot: StringName) -> bool:
	return slot == HEAD or slot == TORSO or slot == LEGS
