extends TestCase
## Юнит-тесты GhostChallenge и GhostCodec (DC1- 21B Base64URL + CRC-16, URL/мессенджер, 0 BP античит).

var _config: BalanceConfig = null
var _catalog: DwarfPartCatalog = null


func before_each() -> void:
	_config = BalanceConfig.new()
	_config.ruleset_version = "0.3-variation"
	_catalog = DwarfPartCatalog.create_default_stage2_catalog(_config)


func _build_raw_code(bytes_without_crc: PackedByteArray) -> String:
	var buf: PackedByteArray = bytes_without_crc.duplicate()
	var crc: int = GhostCodec.crc16_ccitt(buf)
	buf.append((crc >> 8) & 0xFF)
	buf.append(crc & 0xFF)
	var b64: String = Marshalls.raw_to_base64(buf).replace("+", "-").replace("/", "_")
	while b64.ends_with("="):
		b64 = b64.left(b64.length() - 1)
	return GhostCodec.CODE_PREFIX + b64


func test_crc16_ccitt_false_standard_check_vector() -> void:
	# Стандартный эталон CRC-16/CCITT-FALSE для ASCII "123456789" == 0x29B1.
	var data: PackedByteArray = "123456789".to_utf8_buffer()
	assert_eq(GhostCodec.crc16_ccitt(data), 0x29B1)
	# Проверка параметра length
	var extended: PackedByteArray = data.duplicate()
	extended.append(0xFF)
	extended.append(0xAA)
	assert_eq(GhostCodec.crc16_ccitt(extended, 9), 0x29B1)


func test_encode_decode_roundtrip_from_career_is_32_chars_and_rebuilds_0bp_profile() -> void:
	var profile: DwarfProfile = DwarfGenerator.build_profile(
		_catalog.find_part(&"head_bard"),
		_catalog.find_part(&"torso_blacksmith"),
		_catalog.find_part(&"legs_pegleg"),
		_config,
		"Торвальд Железный Кулак",
		42
	)
	profile.generation = 7
	var career: CareerState = CareerService.create_career(profile, "career_g7_1")
	career.outcome = CareerState.Outcome.CHAMPION
	career.stats.wins = 3
	career.stats.losses = 1
	career.stats.draws = 2
	career.stats.total_rounds = 30
	career.stats.strike_uses = 12
	career.stats.guard_uses = 9
	career.stats.taunt_uses = 9
	career.stats.ability_uses = 6
	career.stats.successful_blocks = 5
	career.stats.successful_taunts = 4
	career.stats.min_win_hp = 18
	CareerService.refresh_summary(career)

	var challenge: GhostChallenge = GhostChallenge.from_career(career)
	assert_not_null(challenge)
	assert_eq(challenge.strike_pct + challenge.guard_pct + challenge.taunt_pct, 100)
	assert_eq(challenge.strike_pct, 40)
	assert_eq(challenge.guard_pct, 30)
	assert_eq(challenge.taunt_pct, 30)
	assert_eq(challenge.ability_pct, 20)
	assert_eq(challenge.block_skill_pct, 56)
	assert_eq(challenge.taunt_skill_pct, 44)
	assert_eq(challenge.get_dominant_style_code(), CareerEvaluator.REASON_STYLE_TORSO)

	var code: String = GhostCodec.encode(challenge)
	assert_eq(code, GhostCodec.encode_from_career(career))
	assert_true(code.begins_with("DC1-"))
	assert_eq(code.length(), 32, "Canonical DC1 code must be exactly 32 chars (21 bytes)")
	assert_false(code.contains("+"))
	assert_false(code.contains("/"))
	assert_false(code.contains("="))

	var res: GhostCodec.DecodeResult = GhostCodec.decode(code, _catalog, _config)
	assert_true(res.ok, "Valid code must decode cleanly")
	assert_eq(res.error_code, GhostCodec.ERR_NONE)
	assert_eq(res.extracted_code, code)
	assert_not_null(res.challenge)
	assert_not_null(res.profile)

	assert_eq(res.challenge.head_part_id, &"head_bard")
	assert_eq(res.challenge.torso_part_id, &"torso_blacksmith")
	assert_eq(res.challenge.legs_part_id, &"legs_pegleg")
	assert_eq(res.challenge.generation, 7)
	assert_eq(res.challenge.wins, 3)
	assert_eq(res.challenge.losses, 1)
	assert_eq(res.challenge.draws, 2)
	assert_eq(res.challenge.outcome, GhostChallenge.OUTCOME_CHAMPION)
	assert_eq(res.challenge.title_id, CareerEvaluator.TITLE_STUBBORN_DUELIST)
	assert_eq(res.challenge.display_name, "Торвальд Железный Кулак")
	assert_eq(res.challenge.strike_pct, 40)
	assert_eq(res.challenge.guard_pct, 30)
	assert_eq(res.challenge.taunt_pct, 30)
	assert_eq(res.challenge.ability_pct, 20)
	assert_eq(res.challenge.block_skill_pct, 56)
	assert_eq(res.challenge.taunt_skill_pct, 44)

	# Античит 0 BP: профиль пересобран локально из каталога и BalanceConfig.
	assert_eq(res.profile.stats.max_hp, profile.stats.max_hp)
	assert_eq(res.profile.stats.strength, profile.stats.strength)
	assert_eq(res.profile.stats.charisma, profile.stats.charisma)
	assert_eq(res.profile.stats.max_stamina, profile.stats.max_stamina)
	assert_eq(res.profile.ability_id, CombatActions.THROWING_AXE)
	assert_eq(res.profile.generation, 7)

	# При изменении локального BalanceConfig пересборка использует локальный баланс (невозможно зашить статы в код).
	var patched_cfg: BalanceConfig = BalanceConfig.new()
	patched_cfg.fixed_max_hp = 99
	var res_patched: GhostCodec.DecodeResult = GhostCodec.decode(code, _catalog, patched_cfg)
	assert_true(res_patched.ok)
	assert_eq(res_patched.profile.stats.max_hp, profile.stats.max_hp + 24)


func test_from_ancestor_profiles_and_recommended_slot_shift() -> void:
	var rec: AncestorRecord = AncestorRecord.new()
	rec.dwarf_id = "anc_1"
	rec.display_name = "Гуннар В Тапках"
	rec.generation = 12
	rec.head_part_id = &"head_horned"
	rec.torso_part_id = &"torso_bouncer"
	rec.legs_part_id = &"legs_slippers"
	rec.outcome = &"retired"
	rec.wins = 2
	rec.losses = 3
	rec.draws = 1
	rec.title_id = CareerEvaluator.TITLE_CLOSE_RETIREMENT
	rec.favorite_action = CombatActions.GUARD
	rec.recommended_slot = DwarfSlots.HEAD # отличается от LEGS -> мягкий сдвиг +8 к taunt

	var ch: GhostChallenge = GhostChallenge.from_ancestor(rec)
	assert_not_null(ch)
	assert_eq(ch.strike_pct, 20, "24 - 4 = 20")
	assert_eq(ch.guard_pct, 48, "52 - 4 = 48")
	assert_eq(ch.taunt_pct, 32, "24 + 8 = 32")
	assert_eq(ch.strike_pct + ch.guard_pct + ch.taunt_pct, 100)
	assert_eq(ch.block_skill_pct, 65)
	assert_eq(ch.taunt_skill_pct, 35)
	assert_eq(ch.get_dominant_style_code(), CareerEvaluator.REASON_STYLE_LEGS)

	var code: String = GhostCodec.encode_from_ancestor(rec)
	assert_eq(code.length(), 32)
	var dec: GhostCodec.DecodeResult = GhostCodec.decode(code, _catalog, _config)
	assert_true(dec.ok)
	assert_eq(dec.challenge.display_name, "Гуннар В Тапках")
	assert_eq(dec.challenge.generation, 12)
	assert_eq(dec.challenge.outcome, GhostChallenge.OUTCOME_RETIRED)
	assert_eq(dec.challenge.title_id, CareerEvaluator.TITLE_CLOSE_RETIREMENT)

	# Проверка ветки favorite_action = ability -> dominant style torso
	rec.favorite_action = &"ability"
	rec.recommended_slot = DwarfSlots.TORSO
	var ch_ab: GhostChallenge = GhostChallenge.from_ancestor(rec)
	assert_eq(ch_ab.ability_pct, 65)
	assert_eq(ch_ab.get_dominant_style_code(), CareerEvaluator.REASON_STYLE_TORSO)

	# Проверка ветки PASS -> style_default
	rec.favorite_action = CombatActions.PASS
	rec.recommended_slot = &""
	var ch_pass: GhostChallenge = GhostChallenge.from_ancestor(rec)
	assert_eq(ch_pass.strike_pct, 34)
	assert_eq(ch_pass.guard_pct, 33)
	assert_eq(ch_pass.taunt_pct, 33)
	assert_eq(ch_pass.get_dominant_style_code(), CareerEvaluator.REASON_STYLE_DEFAULT)


func test_all_27_builds_all_11_titles_and_canonical_names_roundtrip() -> void:
	var combos: Array[DwarfProfile] = DwarfGenerator.generate_all_combinations(_catalog, _config)
	assert_eq(combos.size(), 27)
	for i: int in range(combos.size()):
		var prof: DwarfProfile = combos[i]
		var ch: GhostChallenge = GhostChallenge.new()
		ch.head_part_id = prof.head.part_id
		ch.torso_part_id = prof.torso.part_id
		ch.legs_part_id = prof.legs.part_id
		ch.generation = i + 1
		ch.title_id = GhostCodec.TITLE_IDS[i % GhostCodec.TITLE_IDS.size()]
		ch.display_name = "%s %s" % [
			GhostCodec.FIRST_NAMES[i % GhostCodec.FIRST_NAMES.size()],
			GhostCodec.EPITHETS[1 + (i % (GhostCodec.EPITHETS.size() - 1))],
		]
		var code: String = GhostCodec.encode(ch)
		assert_eq(code.length(), 32, "Every canonical build/name must encode to 32 chars")
		var dec: GhostCodec.DecodeResult = GhostCodec.decode(code, _catalog, _config)
		assert_true(dec.ok)
		assert_eq(dec.challenge.head_part_id, ch.head_part_id)
		assert_eq(dec.challenge.torso_part_id, ch.torso_part_id)
		assert_eq(dec.challenge.legs_part_id, ch.legs_part_id)
		assert_eq(dec.challenge.title_id, ch.title_id)
		assert_eq(dec.challenge.display_name, ch.display_name)


func test_custom_utf8_name_sanitization_truncation_and_roundtrip() -> void:
	var ch: GhostChallenge = GhostChallenge.new()
	ch.head_part_id = &"head_bucket"
	ch.torso_part_id = &"torso_brewer"
	ch.legs_part_id = &"legs_iron_boots"
	ch.display_name = "\tСупер\nДварф Из Очень Длинной Таверны На Краю Света\r"

	var code: String = GhostCodec.encode(ch)
	assert_true(code.begins_with("DC1-"))
	assert_true(code.length() > 32, "Custom name appends UTF-8 payload")
	var dec: GhostCodec.DecodeResult = GhostCodec.decode(code, _catalog, _config)
	assert_true(dec.ok)
	assert_false(dec.challenge.display_name.contains("\n"))
	assert_false(dec.challenge.display_name.contains("\t"))
	assert_true(dec.challenge.display_name.to_utf8_buffer().size() <= GhostCodec.MAX_CUSTOM_NAME_BYTES)
	assert_true(dec.challenge.display_name.begins_with("СуперДварф"))


func test_extract_and_decode_from_urls_and_messenger_text() -> void:
	var ch: GhostChallenge = GhostChallenge.new()
	ch.head_part_id = &"head_bucket"
	ch.torso_part_id = &"torso_bouncer"
	ch.legs_part_id = &"legs_pegleg"
	ch.generation = 4
	ch.wins = 3
	ch.losses = 0
	ch.outcome = GhostChallenge.OUTCOME_CHAMPION
	ch.title_id = CareerEvaluator.TITLE_UNDEFEATED_CHAMPION
	ch.display_name = "Снорри Медный Лоб"
	var code: String = GhostCodec.encode(ch)

	var variants: Array[String] = [
		"   \"%s\"\n" % code,
		"https://tonyzub.github.io/TheDwarfcraft/?ghost=%s&ref=tg" % code,
		"https://example.itch.io/dwarfcraft#ghost=%s" % code,
		"Побей моего чемпиона (код формата DC1-...) тут: https://example.com/?ghost=%s — удачи!" % code,
	]
	for raw: String in variants:
		assert_eq(GhostCodec.extract_code_from_input(raw), code)
		var dec: GhostCodec.DecodeResult = GhostCodec.decode(raw, _catalog, _config)
		assert_true(dec.ok, "Must decode variant: %s" % raw)
		assert_eq(dec.extracted_code, code)
		assert_eq(dec.challenge.display_name, "Снорри Медный Лоб")
		assert_eq(dec.challenge.generation, 4)


func test_all_decode_error_codes_and_tamper_detection() -> void:
	var ch: GhostChallenge = GhostChallenge.new()
	ch.head_part_id = &"head_bucket"
	ch.torso_part_id = &"torso_blacksmith"
	ch.legs_part_id = &"legs_iron_boots"
	ch.display_name = "Брин Костолом"
	var valid_code: String = GhostCodec.encode(ch)

	# 1. ERR_CATALOG_INCOMPLETE
	assert_eq(GhostCodec.decode(valid_code, null, _config).error_code, GhostCodec.ERR_CATALOG_INCOMPLETE)
	assert_eq(GhostCodec.decode(valid_code, DwarfPartCatalog.new(), _config).error_code, GhostCodec.ERR_CATALOG_INCOMPLETE)

	# 2. ERR_EMPTY_INPUT
	assert_eq(GhostCodec.decode("   \t\n ", _catalog, _config).error_code, GhostCodec.ERR_EMPTY_INPUT)

	# 3. ERR_INVALID_FORMAT (мусор и обрезанный код)
	assert_eq(GhostCodec.decode("hello world", _catalog, _config).error_code, GhostCodec.ERR_INVALID_FORMAT)
	assert_eq(GhostCodec.decode("DC1-short", _catalog, _config).error_code, GhostCodec.ERR_INVALID_FORMAT)

	# 4. ERR_BAD_CHECKSUM (подмена 1 символа в валидном коде)
	var last_ch: String = valid_code.right(1)
	var flipped_ch: String = "A" if last_ch != "A" else "B"
	var tampered_code: String = valid_code.left(valid_code.length() - 1) + flipped_ch
	var res_crc: GhostCodec.DecodeResult = GhostCodec.decode(tampered_code, _catalog, _config)
	assert_false(res_crc.ok)
	assert_eq(res_crc.error_code, GhostCodec.ERR_BAD_CHECKSUM)

	# 5. ERR_UNSUPPORTED_VERSION (валидный CRC-16, но version = 2)
	var v2_bytes: PackedByteArray = PackedByteArray([
		2, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 1, 34, 33, 33, 35, 40, 40
	])
	var res_ver: GhostCodec.DecodeResult = GhostCodec.decode(_build_raw_code(v2_bytes), _catalog, _config)
	assert_false(res_ver.ok)
	assert_eq(res_ver.error_code, GhostCodec.ERR_UNSUPPORTED_VERSION)

	# 6. ERR_UNKNOWN_PART (валидный CRC-16, но head_idx = 99)
	var bad_part_bytes: PackedByteArray = PackedByteArray([
		1, 99, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 1, 34, 33, 33, 35, 40, 40
	])
	var res_part: GhostCodec.DecodeResult = GhostCodec.decode(_build_raw_code(bad_part_bytes), _catalog, _config)
	assert_false(res_part.ok)
	assert_eq(res_part.error_code, GhostCodec.ERR_UNKNOWN_PART)

	# 7. ERR_INVALID_FORMAT при невалидных процентах (>100) или generation == 0 даже с валидным CRC-16
	var bad_pct_bytes: PackedByteArray = PackedByteArray([
		1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 1, 101, 33, 33, 35, 40, 40
	])
	assert_eq(GhostCodec.decode(_build_raw_code(bad_pct_bytes), _catalog, _config).error_code, GhostCodec.ERR_INVALID_FORMAT)

	var bad_gen_bytes: PackedByteArray = PackedByteArray([
		1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 34, 33, 33, 35, 40, 40
	])
	assert_eq(GhostCodec.decode(_build_raw_code(bad_gen_bytes), _catalog, _config).error_code, GhostCodec.ERR_INVALID_FORMAT)
