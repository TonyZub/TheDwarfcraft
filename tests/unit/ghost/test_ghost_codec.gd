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


func test_5x5x5_all_125_builds_new_epithets_and_backward_compatibility() -> void:
	# 1. Инвариант append-only: старые индексы 0..2 и эпитеты 1..18 не сдвинуты.
	assert_eq(GhostCodec.HEAD_PART_IDS[0], &"head_bucket")
	assert_eq(GhostCodec.HEAD_PART_IDS[1], &"head_bard")
	assert_eq(GhostCodec.HEAD_PART_IDS[2], &"head_horned")
	assert_eq(GhostCodec.HEAD_PART_IDS[3], &"head_miner")
	assert_eq(GhostCodec.HEAD_PART_IDS[4], &"head_crown")

	assert_eq(GhostCodec.TORSO_PART_IDS[0], &"torso_blacksmith")
	assert_eq(GhostCodec.TORSO_PART_IDS[1], &"torso_brewer")
	assert_eq(GhostCodec.TORSO_PART_IDS[2], &"torso_bouncer")
	assert_eq(GhostCodec.TORSO_PART_IDS[3], &"torso_berserker")
	assert_eq(GhostCodec.TORSO_PART_IDS[4], &"torso_skald")

	assert_eq(GhostCodec.LEGS_PART_IDS[0], &"legs_iron_boots")
	assert_eq(GhostCodec.LEGS_PART_IDS[1], &"legs_slippers")
	assert_eq(GhostCodec.LEGS_PART_IDS[2], &"legs_pegleg")
	assert_eq(GhostCodec.LEGS_PART_IDS[3], &"legs_spring_boots")
	assert_eq(GhostCodec.LEGS_PART_IDS[4], &"legs_kilt")
	assert_eq(GhostCodec.EPITHETS.size(), 31, "Index 0 empty + 18 Stage 2 + 12 Stage 5B = 31 entries")

	var cfg5: BalanceConfig = BalanceConfig.new()
	cfg5.ruleset_version = "0.7-expansion"
	var cat5: DwarfPartCatalog = DwarfPartCatalog.create_default_5x5x5_catalog(cfg5)

	# 2. Обратная совместимость: старый бинарный код (индексы 0..2, эпитет 5) декодируется в 5x5x5 каталоге 1-в-1.
	var legacy_bytes: PackedByteArray = PackedByteArray([
		1, 1, 2, 0, 0, 3, 3, 1, 0, 1, 2, 4, 5, 40, 35, 25, 30, 55, 45
	])
	var legacy_code: String = _build_raw_code(legacy_bytes)
	var dec_legacy: GhostCodec.DecodeResult = GhostCodec.decode(legacy_code, cat5, cfg5)
	assert_true(dec_legacy.ok, "Legacy DC1 code must decode cleanly with 5x5x5 catalog")
	assert_eq(dec_legacy.challenge.head_part_id, &"head_bard")
	assert_eq(dec_legacy.challenge.torso_part_id, &"torso_bouncer")
	assert_eq(dec_legacy.challenge.legs_part_id, &"legs_iron_boots")
	assert_eq(dec_legacy.challenge.display_name, "%s %s" % [GhostCodec.FIRST_NAMES[4], GhostCodec.EPITHETS[5]])

	# 3. Все 125 сборок и все 12 новых эпитетов (19..30) кодируются ровно в 32 символа и roundtrip-ятся без потерь.
	var combos: Array[DwarfProfile] = DwarfGenerator.generate_all_combinations(cat5, cfg5)
	assert_eq(combos.size(), 125)
	for i: int in range(combos.size()):
		var prof: DwarfProfile = combos[i]
		var ch: GhostChallenge = GhostChallenge.new()
		ch.head_part_id = prof.head.part_id
		ch.torso_part_id = prof.torso.part_id
		ch.legs_part_id = prof.legs.part_id
		ch.generation = (i % 20) + 1
		ch.title_id = GhostCodec.TITLE_IDS[i % GhostCodec.TITLE_IDS.size()]
		var ep_idx: int = 19 + (i % 12)
		ch.display_name = "%s %s" % [GhostCodec.FIRST_NAMES[i % GhostCodec.FIRST_NAMES.size()], GhostCodec.EPITHETS[ep_idx]]

		var code: String = GhostCodec.encode(ch)
		assert_eq(code.length(), 32, "Canonical 5x5x5 code must remain 32 chars")
		var dec: GhostCodec.DecodeResult = GhostCodec.decode(code, cat5, cfg5)
		assert_true(dec.ok, "5x5x5 build %d must decode cleanly" % i)
		assert_eq(dec.challenge.head_part_id, ch.head_part_id)
		assert_eq(dec.challenge.torso_part_id, ch.torso_part_id)
		assert_eq(dec.challenge.legs_part_id, ch.legs_part_id)
		assert_eq(dec.challenge.display_name, ch.display_name)
		assert_eq(dec.profile.stats.max_hp, prof.stats.max_hp)
		assert_eq(dec.profile.ability_id, prof.ability_id)

	# 4. Безопасный отказ при декодировании 5x5x5-части в старом 3x3x3 каталоге.
	var new_part_ch: GhostChallenge = GhostChallenge.new()
	new_part_ch.head_part_id = &"head_miner"
	new_part_ch.torso_part_id = &"torso_berserker"
	new_part_ch.legs_part_id = &"legs_kilt"
	new_part_ch.display_name = "Торвальд Рудокоп"
	var new_code: String = GhostCodec.encode(new_part_ch)
	var dec_old_cat: GhostCodec.DecodeResult = GhostCodec.decode(new_code, _catalog, _config)
	assert_false(dec_old_cat.ok)
	assert_eq(dec_old_cat.error_code, GhostCodec.ERR_UNKNOWN_PART)
