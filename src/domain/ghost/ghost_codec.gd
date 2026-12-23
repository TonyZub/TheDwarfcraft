class_name GhostCodec
extends RefCounted
## Кодек 21-байтного бинарного формата DC1-<Base64URL> + CRC-16/CCITT-FALSE (Этап 5A).
## Без зависимостей от Node, FileAccess, DisplayServer, JavaScriptBridge и TranslationServer.

const CODE_PREFIX: String = "DC1-"
const CANONICAL_PAYLOAD_BYTES: int = 21
const CUSTOM_NAME_SENTINEL: int = 255
const MAX_CUSTOM_NAME_BYTES: int = 40

const ERR_NONE: StringName = &""
const ERR_EMPTY_INPUT: StringName = &"empty_input"
const ERR_INVALID_FORMAT: StringName = &"invalid_format"
const ERR_UNSUPPORTED_VERSION: StringName = &"unsupported_version"
const ERR_BAD_CHECKSUM: StringName = &"bad_checksum"
const ERR_UNKNOWN_PART: StringName = &"unknown_part"
const ERR_CATALOG_INCOMPLETE: StringName = &"catalog_incomplete"

# Канонические таблицы индексов (§2.2 stage5a-ghost-duels-contract.md).
# Порядок существующих элементов фиксирован; новые элементы разрешается только дописывать в конец.
const HEAD_PART_IDS: Array[StringName] = [
	&"head_bucket",
	&"head_bard",
	&"head_horned",
	&"head_miner",
	&"head_crown",
]

const TORSO_PART_IDS: Array[StringName] = [
	&"torso_blacksmith",
	&"torso_brewer",
	&"torso_bouncer",
	&"torso_berserker",
	&"torso_skald",
]

const LEGS_PART_IDS: Array[StringName] = [
	&"legs_iron_boots",
	&"legs_slippers",
	&"legs_pegleg",
	&"legs_spring_boots",
	&"legs_kilt",
]

const OUTCOME_IDS: Array[StringName] = [
	GhostChallenge.OUTCOME_ACTIVE,
	GhostChallenge.OUTCOME_CHAMPION,
	GhostChallenge.OUTCOME_RETIRED,
]

const TITLE_IDS: Array[StringName] = [
	&"",
	CareerEvaluator.TITLE_UNDEFEATED_CHAMPION,
	CareerEvaluator.TITLE_LAST_STAND,
	CareerEvaluator.TITLE_STUBBORN_DUELIST,
	CareerEvaluator.TITLE_CHAMPION_TORSO,
	CareerEvaluator.TITLE_CHAMPION_HEAD,
	CareerEvaluator.TITLE_CHAMPION_LEGS,
	CareerEvaluator.TITLE_BITTER_ZERO,
	CareerEvaluator.TITLE_CLOSE_RETIREMENT,
	CareerEvaluator.TITLE_RETIRED_TORSO,
	CareerEvaluator.TITLE_RETIRED_HEAD,
	CareerEvaluator.TITLE_RETIRED_LEGS,
]

const FIRST_NAMES: Array[String] = [
	"Торвальд", "Брин", "Гримнир", "Дургин",
	"Хальвор", "Борин", "Снорри", "Ульфрик",
	"Рагнар", "Кнуд", "Фрости", "Бруни",
	"Трод", "Харальд", "Скильд", "Гуннар",
	"Дварф",
]

const EPITHETS: Array[String] = [
	"",
	"Ведроголовый", "Медный Лоб",
	"Острослов", "Краснобай",
	"Рогатый", "Твёрдолоб",
	"Костолом", "Железный Кулак",
	"Пивовар", "Хмельной",
	"Вышибала", "Бочкопуз",
	"Железнопят", "Тяжелоступ",
	"В Тапках", "Домосед",
	"Деревяшка", "Одноногий",
	# Stage 5B (индексы 19..30, append-only)
	"Буян", "Цепной Кулак",
	"Горлопан", "Трубач",
	"Рудокоп", "Копчёный",
	"Самозванец", "Король Кабака",
	"Попрыгун", "Пружина",
	"Горец", "Килтоносец",
]


class DecodeResult extends RefCounted:
	var ok: bool = false
	var error_code: StringName = ERR_NONE
	var challenge: GhostChallenge = null
	var profile: DwarfProfile = null
	var extracted_code: String = ""

	static func make_error(code: StringName, extracted: String = "") -> DecodeResult:
		var res: DecodeResult = DecodeResult.new()
		res.ok = false
		res.error_code = code
		res.extracted_code = extracted
		return res


static func encode(challenge: GhostChallenge) -> String:
	if challenge == null:
		return ""
	var head_idx: int = HEAD_PART_IDS.find(challenge.head_part_id)
	var torso_idx: int = TORSO_PART_IDS.find(challenge.torso_part_id)
	var legs_idx: int = LEGS_PART_IDS.find(challenge.legs_part_id)
	if head_idx < 0 or torso_idx < 0 or legs_idx < 0:
		return ""

	var outcome_idx: int = OUTCOME_IDS.find(challenge.outcome)
	if outcome_idx < 0:
		outcome_idx = 0

	var title_idx: int = TITLE_IDS.find(challenge.title_id)
	if title_idx < 0:
		title_idx = 0

	var gen: int = clampi(challenge.generation, 1, 65535)
	var name_encoded: Dictionary = _encode_display_name(challenge.display_name)
	var first_idx: int = int(name_encoded["first_idx"])
	var epithet_idx: int = int(name_encoded["epithet_idx"])
	var custom_bytes: PackedByteArray = name_encoded["custom_bytes"] as PackedByteArray

	var payload: PackedByteArray = PackedByteArray()
	payload.append(GhostChallenge.SCHEMA_VERSION & 0xFF)
	payload.append(head_idx & 0xFF)
	payload.append(torso_idx & 0xFF)
	payload.append(legs_idx & 0xFF)
	payload.append((gen >> 8) & 0xFF)
	payload.append(gen & 0xFF)
	payload.append(clampi(challenge.wins, 0, 255) & 0xFF)
	payload.append(clampi(challenge.losses, 0, 255) & 0xFF)
	payload.append(clampi(challenge.draws, 0, 255) & 0xFF)
	payload.append(outcome_idx & 0xFF)
	payload.append(title_idx & 0xFF)
	payload.append(first_idx & 0xFF)
	payload.append(epithet_idx & 0xFF)
	payload.append(clampi(challenge.strike_pct, 0, 100) & 0xFF)
	payload.append(clampi(challenge.guard_pct, 0, 100) & 0xFF)
	payload.append(clampi(challenge.taunt_pct, 0, 100) & 0xFF)
	payload.append(clampi(challenge.ability_pct, 0, 100) & 0xFF)
	payload.append(clampi(challenge.block_skill_pct, 0, 100) & 0xFF)
	payload.append(clampi(challenge.taunt_skill_pct, 0, 100) & 0xFF)

	if first_idx == CUSTOM_NAME_SENTINEL or epithet_idx == CUSTOM_NAME_SENTINEL:
		payload.append(custom_bytes.size() & 0xFF)
		payload.append_array(custom_bytes)

	var crc: int = crc16_ccitt(payload)
	payload.append((crc >> 8) & 0xFF)
	payload.append(crc & 0xFF)

	return CODE_PREFIX + _encode_base64url(payload)


static func encode_from_career(career: CareerState) -> String:
	var challenge: GhostChallenge = GhostChallenge.from_career(career)
	return encode(challenge) if challenge != null else ""


static func encode_from_ancestor(record: AncestorRecord) -> String:
	var challenge: GhostChallenge = GhostChallenge.from_ancestor(record)
	return encode(challenge) if challenge != null else ""


static func decode(
	raw_input: String,
	catalog: DwarfPartCatalog,
	config: BalanceConfig = null
) -> DecodeResult:
	if catalog == null or not catalog.is_complete():
		return DecodeResult.make_error(ERR_CATALOG_INCOMPLETE)

	if raw_input.strip_edges().is_empty():
		return DecodeResult.make_error(ERR_EMPTY_INPUT)

	var extracted: String = extract_code_from_input(raw_input)
	if extracted.is_empty():
		return DecodeResult.make_error(ERR_INVALID_FORMAT)

	var b64_part: String = extracted.substr(CODE_PREFIX.length())
	var bytes: PackedByteArray = _decode_base64url(b64_part)
	if bytes.size() < CANONICAL_PAYLOAD_BYTES:
		return DecodeResult.make_error(ERR_INVALID_FORMAT, extracted)

	# Проверка CRC-16/CCITT-FALSE по всем байтам кроме последних двух.
	var data_len: int = bytes.size() - 2
	var expected_crc: int = (int(bytes[data_len]) << 8) | int(bytes[data_len + 1])
	var actual_crc: int = crc16_ccitt(bytes, data_len)
	if actual_crc != expected_crc:
		return DecodeResult.make_error(ERR_BAD_CHECKSUM, extracted)

	var version: int = int(bytes[0])
	if version != GhostChallenge.SCHEMA_VERSION:
		return DecodeResult.make_error(ERR_UNSUPPORTED_VERSION, extracted)

	var head_idx: int = int(bytes[1])
	var torso_idx: int = int(bytes[2])
	var legs_idx: int = int(bytes[3])
	if head_idx >= HEAD_PART_IDS.size() or torso_idx >= TORSO_PART_IDS.size() or legs_idx >= LEGS_PART_IDS.size():
		return DecodeResult.make_error(ERR_UNKNOWN_PART, extracted)

	var generation: int = (int(bytes[4]) << 8) | int(bytes[5])
	if generation < 1:
		return DecodeResult.make_error(ERR_INVALID_FORMAT, extracted)

	var wins: int = int(bytes[6])
	var losses: int = int(bytes[7])
	var draws: int = int(bytes[8])
	var outcome_idx: int = int(bytes[9])
	var title_idx: int = int(bytes[10])
	var first_idx: int = int(bytes[11])
	var epithet_idx: int = int(bytes[12])
	var strike_pct: int = int(bytes[13])
	var guard_pct: int = int(bytes[14])
	var taunt_pct: int = int(bytes[15])
	var ability_pct: int = int(bytes[16])
	var block_skill_pct: int = int(bytes[17])
	var taunt_skill_pct: int = int(bytes[18])

	if outcome_idx >= OUTCOME_IDS.size() or title_idx >= TITLE_IDS.size():
		return DecodeResult.make_error(ERR_INVALID_FORMAT, extracted)
	if strike_pct > 100 or guard_pct > 100 or taunt_pct > 100:
		return DecodeResult.make_error(ERR_INVALID_FORMAT, extracted)
	if ability_pct > 100 or block_skill_pct > 100 or taunt_skill_pct > 100:
		return DecodeResult.make_error(ERR_INVALID_FORMAT, extracted)

	var decoded_name: String = ""
	if first_idx == CUSTOM_NAME_SENTINEL or epithet_idx == CUSTOM_NAME_SENTINEL:
		if bytes.size() < CANONICAL_PAYLOAD_BYTES + 1:
			return DecodeResult.make_error(ERR_INVALID_FORMAT, extracted)
		var name_len: int = int(bytes[19])
		if name_len > MAX_CUSTOM_NAME_BYTES or bytes.size() != CANONICAL_PAYLOAD_BYTES + 1 + name_len:
			return DecodeResult.make_error(ERR_INVALID_FORMAT, extracted)
		var raw_name_bytes: PackedByteArray = bytes.slice(20, 20 + name_len)
		decoded_name = _sanitize_display_name(raw_name_bytes.get_string_from_utf8())
	else:
		if bytes.size() != CANONICAL_PAYLOAD_BYTES:
			return DecodeResult.make_error(ERR_INVALID_FORMAT, extracted)
		if first_idx >= FIRST_NAMES.size() or epithet_idx >= EPITHETS.size():
			return DecodeResult.make_error(ERR_INVALID_FORMAT, extracted)
		var first_str: String = FIRST_NAMES[first_idx]
		var epithet_str: String = EPITHETS[epithet_idx]
		decoded_name = first_str if epithet_str.is_empty() else ("%s %s" % [first_str, epithet_str])

	var challenge: GhostChallenge = GhostChallenge.new()
	challenge.schema_version = version
	challenge.head_part_id = HEAD_PART_IDS[head_idx]
	challenge.torso_part_id = TORSO_PART_IDS[torso_idx]
	challenge.legs_part_id = LEGS_PART_IDS[legs_idx]
	challenge.generation = generation
	challenge.wins = wins
	challenge.losses = losses
	challenge.draws = draws
	challenge.outcome = OUTCOME_IDS[outcome_idx]
	challenge.title_id = TITLE_IDS[title_idx]
	challenge.display_name = decoded_name
	challenge.strike_pct = strike_pct
	challenge.guard_pct = guard_pct
	challenge.taunt_pct = taunt_pct
	challenge.ability_pct = ability_pct
	challenge.block_skill_pct = block_skill_pct
	challenge.taunt_skill_pct = taunt_skill_pct

	# Античит: пересобираем боевой профиль строго локально из каталога (0 BP).
	var profile: DwarfProfile = challenge.build_dwarf_profile(catalog, config)
	if profile == null:
		return DecodeResult.make_error(ERR_UNKNOWN_PART, extracted)

	var ok_res: DecodeResult = DecodeResult.new()
	ok_res.ok = true
	ok_res.error_code = ERR_NONE
	ok_res.challenge = challenge
	ok_res.profile = profile
	ok_res.extracted_code = extracted
	return ok_res


static func extract_code_from_input(raw_input: String) -> String:
	if raw_input.is_empty():
		return ""
	var fallback_token: String = ""
	var search_from: int = 0
	var prefix_len: int = CODE_PREFIX.length()
	var total_len: int = raw_input.length()

	while search_from < total_len:
		var pos: int = raw_input.find(CODE_PREFIX, search_from)
		if pos < 0:
			break
		var cursor: int = pos + prefix_len
		while cursor < total_len and _is_base64url_char(raw_input.unicode_at(cursor)):
			cursor += 1
		var payload_len: int = cursor - (pos + prefix_len)
		var candidate: String = raw_input.substr(pos, cursor - pos)
		if payload_len >= 28:
			return candidate
		if fallback_token.is_empty() and payload_len > 0:
			fallback_token = candidate
		search_from = maxi(cursor, pos + prefix_len)

	return fallback_token


static func crc16_ccitt(bytes: PackedByteArray, length: int = -1) -> int:
	var count: int = bytes.size() if length < 0 else mini(length, bytes.size())
	var crc: int = 0xFFFF
	for i: int in range(count):
		crc ^= (int(bytes[i]) & 0xFF) << 8
		for _bit: int in range(8):
			if (crc & 0x8000) != 0:
				crc = ((crc << 1) ^ 0x1021) & 0xFFFF
			else:
				crc = (crc << 1) & 0xFFFF
	return crc


static func _encode_display_name(raw_name: String) -> Dictionary:
	var clean: String = _sanitize_display_name(raw_name)
	if clean.is_empty():
		return {
			"first_idx": 16, # "Дварф"
			"epithet_idx": 0,
			"custom_bytes": PackedByteArray(),
		}

	var space_idx: int = clean.find(" ")
	if space_idx < 0:
		var solo_idx: int = FIRST_NAMES.find(clean)
		if solo_idx >= 0:
			return {
				"first_idx": solo_idx,
				"epithet_idx": 0,
				"custom_bytes": PackedByteArray(),
			}
	else:
		var first_part: String = clean.substr(0, space_idx)
		var epithet_part: String = clean.substr(space_idx + 1).strip_edges()
		var f_idx: int = FIRST_NAMES.find(first_part)
		var e_idx: int = EPITHETS.find(epithet_part)
		if f_idx >= 0 and e_idx > 0:
			return {
				"first_idx": f_idx,
				"epithet_idx": e_idx,
				"custom_bytes": PackedByteArray(),
			}

	var custom_bytes: PackedByteArray = _truncate_utf8(clean, MAX_CUSTOM_NAME_BYTES)
	return {
		"first_idx": CUSTOM_NAME_SENTINEL,
		"epithet_idx": CUSTOM_NAME_SENTINEL,
		"custom_bytes": custom_bytes,
	}


static func _sanitize_display_name(raw_name: String) -> String:
	var out: String = ""
	for i: int in range(raw_name.length()):
		var cp: int = raw_name.unicode_at(i)
		if cp >= 0x20 and cp != 0x7F:
			out += String.chr(cp)
	return out.strip_edges()


static func _truncate_utf8(text: String, max_bytes: int) -> PackedByteArray:
	var full: PackedByteArray = text.to_utf8_buffer()
	if full.size() <= max_bytes:
		return full
	var truncated: String = ""
	var current_bytes: int = 0
	for i: int in range(text.length()):
		var ch: String = text.substr(i, 1)
		var ch_bytes: int = ch.to_utf8_buffer().size()
		if current_bytes + ch_bytes > max_bytes:
			break
		truncated += ch
		current_bytes += ch_bytes
	return truncated.to_utf8_buffer()


static func _encode_base64url(bytes: PackedByteArray) -> String:
	var b64: String = Marshalls.raw_to_base64(bytes)
	b64 = b64.replace("+", "-").replace("/", "_")
	while b64.ends_with("="):
		b64 = b64.left(b64.length() - 1)
	return b64


static func _decode_base64url(b64url: String) -> PackedByteArray:
	if b64url.is_empty():
		return PackedByteArray()
	var len_mod: int = b64url.length() % 4
	if len_mod == 1:
		return PackedByteArray()
	for i: int in range(b64url.length()):
		if not _is_base64url_char(b64url.unicode_at(i)):
			return PackedByteArray()

	var std: String = b64url.replace("-", "+").replace("_", "/")
	if len_mod == 2:
		std += "=="
	elif len_mod == 3:
		std += "="
	return Marshalls.base64_to_raw(std)


static func _is_base64url_char(cp: int) -> bool:
	return (
		(cp >= 0x41 and cp <= 0x5A) # A-Z
		or (cp >= 0x61 and cp <= 0x7A) # a-z
		or (cp >= 0x30 and cp <= 0x39) # 0-9
		or cp == 0x2D # -
		or cp == 0x5F # _
	)
