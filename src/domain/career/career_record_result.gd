class_name CareerRecordResult
extends RefCounted
## Итог вызова CareerService.record_duel().

const ERR_NONE: StringName = &""
const ERR_INVALID_INPUT: StringName = &"invalid_input"
const ERR_DUEL_NOT_FINISHED: StringName = &"duel_not_finished"
const ERR_EMPTY_DUEL_ID: StringName = &"empty_duel_id"
const ERR_DUPLICATE_DUEL_ID: StringName = &"duplicate_duel_id"
const ERR_CAREER_ALREADY_FINISHED: StringName = &"career_already_finished"

var ok: bool = false
var error_code: StringName = ERR_NONE
var career: CareerState = null
var just_finished: bool = false


static func make_error(p_error_code: StringName) -> CareerRecordResult:
	var res: CareerRecordResult = CareerRecordResult.new()
	res.ok = false
	res.error_code = p_error_code
	res.career = null
	res.just_finished = false
	return res


static func make_ok(p_career: CareerState, p_just_finished: bool) -> CareerRecordResult:
	var res: CareerRecordResult = CareerRecordResult.new()
	res.ok = true
	res.error_code = ERR_NONE
	res.career = p_career
	res.just_finished = p_just_finished
	return res
