class_name L10n
extends RefCounted
## Централизованный хелпер локализации ENG / RUS поверх нативного TranslationServer Godot 4.8.
## Без DirAccess на res:// (Web/APK ready), с безопасным fallback пока strings.csv не импортирован,
## и с ID-резолверами для .tres/domain без изменения формата сохранений schema_version = 1.
## Контракт и реестр ключей: docs/architecture/l10n-contract.md.

const LOCALE_AUTO: String = "auto"
const LOCALE_RU: String = "ru"
const LOCALE_EN: String = "en"
const SUPPORTED_LOCALES: Array[String] = ["ru", "en"]
const TRANSLATION_PATHS: Array[String] = [
	"res://content/l10n/strings.ru.translation",
	"res://content/l10n/strings.en.translation",
]

const FIRST_NAME_KEYS: Dictionary = {
	"Торвальд": &"NAME_FIRST_TORVALD",
	"Брин": &"NAME_FIRST_BRIN",
	"Гримнир": &"NAME_FIRST_GRIMNIR",
	"Дургин": &"NAME_FIRST_DURGIN",
	"Хальвор": &"NAME_FIRST_HALVOR",
	"Борин": &"NAME_FIRST_BORIN",
	"Снорри": &"NAME_FIRST_SNORRI",
	"Ульфрик": &"NAME_FIRST_ULFRIK",
	"Рагнар": &"NAME_FIRST_RAGNAR",
	"Кнуд": &"NAME_FIRST_KNUD",
	"Фрости": &"NAME_FIRST_FROSTI",
	"Бруни": &"NAME_FIRST_BRUNI",
	"Трод": &"NAME_FIRST_TROD",
	"Харальд": &"NAME_FIRST_HARALD",
	"Скильд": &"NAME_FIRST_SKILD",
	"Гуннар": &"NAME_FIRST_GUNNAR",
	"Дварф": &"NAME_FIRST_DWARF",
}

const EPITHET_KEYS: Dictionary = {
	"Ведроголовый": &"NAME_EPITHET_BUCKETHEAD",
	"Медный Лоб": &"NAME_EPITHET_COPPERBROW",
	"Острослов": &"NAME_EPITHET_SHARPTONGUE",
	"Краснобай": &"NAME_EPITHET_SILVERBARD",
	"Рогатый": &"NAME_EPITHET_HORNED",
	"Твёрдолоб": &"NAME_EPITHET_HARDSKULL",
	"Костолом": &"NAME_EPITHET_BONEBREAKER",
	"Железный Кулак": &"NAME_EPITHET_IRON_FIST",
	"Пивовар": &"NAME_EPITHET_BREWER",
	"Хмельной": &"NAME_EPITHET_TIPSY",
	"Вышибала": &"NAME_EPITHET_BOUNCER",
	"Бочкопуз": &"NAME_EPITHET_BARRELBELLY",
	"Железнопят": &"NAME_EPITHET_IRONHEEL",
	"Тяжелоступ": &"NAME_EPITHET_HEAVYSTEP",
	"В Тапках": &"NAME_EPITHET_SLIPPERED",
	"Домосед": &"NAME_EPITHET_HOMEBODY",
	"Деревяшка": &"NAME_EPITHET_PEGLEG",
	"Одноногий": &"NAME_EPITHET_ONELEG",
	# Stage 5B (5x5x5, append-only)
	"Буян": &"NAME_EPITHET_BRUISER",
	"Цепной Кулак": &"NAME_EPITHET_CHAINFIST",
	"Горлопан": &"NAME_EPITHET_LOUDMOUTH",
	"Трубач": &"NAME_EPITHET_HORNBLOWER",
	"Рудокоп": &"NAME_EPITHET_DIGGER",
	"Копчёный": &"NAME_EPITHET_SOOTBEARD",
	"Самозванец": &"NAME_EPITHET_PRETENDER",
	"Король Кабака": &"NAME_EPITHET_TAVERN_KING",
	"Попрыгун": &"NAME_EPITHET_SPRINGHEEL",
	"Пружина": &"NAME_EPITHET_COILSPRING",
	"Горец": &"NAME_EPITHET_HIGHLANDER",
	"Килтоносец": &"NAME_EPITHET_KILTED",
}

## Перекрывает системную локаль ОС во время автотестов (например "ru_RU", "en_US", "de_DE").
static var test_system_locale_override: String = ""

static var _loaded_paths: Dictionary = {}
static var _setting_locale: String = LOCALE_AUTO
static var _active_locale: String = ""


static func ensure_loaded() -> void:
	for path: String in TRANSLATION_PATHS:
		if _loaded_paths.has(path):
			continue
		if not ResourceLoader.exists(path):
			continue
		var loaded: Resource = ResourceLoader.load(path)
		if loaded is Translation:
			TranslationServer.add_translation(loaded as Translation)
			_loaded_paths[path] = true


static func register_translation(translation: Translation) -> void:
	if translation == null:
		return
	TranslationServer.add_translation(translation)


static func unregister_translation(translation: Translation) -> void:
	if translation == null:
		return
	TranslationServer.remove_translation(translation)


static func normalize_setting_locale(code: String) -> String:
	return SettingsStore.normalize_locale(code)


static func resolve_effective_locale(setting_locale: String) -> String:
	var norm: String = normalize_setting_locale(setting_locale)
	if norm == LOCALE_RU or norm == LOCALE_EN:
		return norm

	var raw_sys: String = test_system_locale_override.strip_edges()
	if raw_sys.is_empty():
		raw_sys = OS.get_locale_language()
	var lower: String = raw_sys.to_lower().replace("-", "_")
	var lang: String = ""
	if not lower.is_empty():
		var parts: PackedStringArray = lower.split("_", false)
		lang = parts[0] if not parts.is_empty() else ""
	return LOCALE_RU if lang == LOCALE_RU else LOCALE_EN


static func set_locale(code: String) -> String:
	ensure_loaded()
	_setting_locale = normalize_setting_locale(code)
	_active_locale = resolve_effective_locale(_setting_locale)
	TranslationServer.set_locale(_active_locale)
	return _active_locale


static func get_active_locale() -> String:
	if _active_locale == LOCALE_RU or _active_locale == LOCALE_EN:
		return _active_locale
	var server_locale: String = TranslationServer.get_locale().to_lower().replace("-", "_")
	if server_locale.begins_with(LOCALE_RU):
		return LOCALE_RU
	return LOCALE_EN


static func get_setting_locale() -> String:
	return _setting_locale


static func toggle_locale() -> String:
	var next_code: String = LOCALE_EN if get_active_locale() == LOCALE_RU else LOCALE_RU
	return set_locale(next_code)


static func t(key: StringName, fallback: String = "") -> String:
	ensure_loaded()
	var key_str: String = String(key)
	if key_str.is_empty():
		return fallback

	var active: String = get_active_locale()
	var active_translations: Array[Translation] = TranslationServer.find_translations(active, false)
	for tr_res: Translation in active_translations:
		if tr_res == null:
			continue
		var exact_val: String = String(tr_res.get_message(key))
		if not exact_val.is_empty():
			return exact_val

	if not fallback.is_empty():
		return fallback

	var translated: String = String(TranslationServer.translate(key))
	if not translated.is_empty() and translated != key_str:
		return translated
	return key_str


static func tf(key: StringName, args: Array, fallback: String = "") -> String:
	var pattern: String = t(key, fallback)
	if args.is_empty():
		return pattern
	return pattern % args


static func part_name(part: DwarfPartDefinition) -> String:
	if part == null:
		return "—"
	return part_name_by_id(part.part_id, null, part.display_name)


static func part_name_by_id(
	part_id: StringName,
	catalog: DwarfPartCatalog = null,
	fallback: String = ""
) -> String:
	if part_id == &"":
		return fallback if not fallback.is_empty() else "—"
	var fb: String = fallback
	if fb.is_empty() and catalog != null:
		var part: DwarfPartDefinition = catalog.find_part(part_id)
		if part != null and not part.display_name.is_empty():
			fb = part.display_name
	if fb.is_empty():
		fb = String(part_id)
	var key: StringName = StringName("PART_%s_NAME" % String(part_id).to_upper())
	return t(key, fb)


static func part_desc(part: DwarfPartDefinition) -> String:
	if part == null or part.part_id == &"":
		return ""
	var key: StringName = StringName("PART_%s_DESC" % String(part.part_id).to_upper())
	return t(key, part.description)


static func ability_name(ability: AbilityDefinition) -> String:
	if ability == null:
		return ""
	return ability_name_by_id(ability.ability_id, ability.display_name)


static func ability_name_by_id(ability_id: StringName, fallback: String = "") -> String:
	if ability_id == &"":
		return fallback
	var fb: String = fallback
	if fb.is_empty():
		match ability_id:
			CombatActions.THROWING_AXE:
				fb = "Метательный топор"
			CombatActions.ALE_GULP:
				fb = "Глоток эля"
			CombatActions.STONE_STANCE:
				fb = "Каменная стойка"
			CombatActions.HEADBUTT:
				fb = "Удар головой"
			CombatActions.ANCESTRAL_ROAST:
				fb = "Проклятие предков"
			_:
				fb = String(ability_id)
	var key: StringName = StringName("ABILITY_%s_NAME" % String(ability_id).to_upper())
	return t(key, fb)


static func ability_short_name(ability_id: StringName, fallback: String = "") -> String:
	if ability_id == &"":
		return fallback
	var fb: String = fallback
	if fb.is_empty():
		match ability_id:
			CombatActions.THROWING_AXE:
				fb = "Топор"
			CombatActions.ALE_GULP:
				fb = "Глоток эля"
			CombatActions.STONE_STANCE:
				fb = "Кам. стойка"
			CombatActions.HEADBUTT:
				fb = "Таран"
			CombatActions.ANCESTRAL_ROAST:
				fb = "Проклятие"
			_:
				fb = String(ability_id)
	var key: StringName = StringName("ABILITY_%s_SHORT" % String(ability_id).to_upper())
	return t(key, fb)


static func ability_desc(ability: AbilityDefinition) -> String:
	if ability == null:
		return ""
	return ability_desc_by_id(ability.ability_id, ability.short_description)


static func ability_desc_by_id(ability_id: StringName, fallback: String = "") -> String:
	if ability_id == &"":
		return fallback
	var fb: String = fallback
	if fb.is_empty():
		match ability_id:
			CombatActions.THROWING_AXE:
				fb = "12 урона, пробивает блок"
			CombatActions.ALE_GULP:
				fb = "+8 HP, +25 SP, игнор насм."
			CombatActions.STONE_STANCE:
				fb = "Блок всего +10 SP"
			CombatActions.HEADBUTT:
				fb = "24 ур. за 8 HP, бьёт сквозь Удар"
			CombatActions.ANCESTRAL_ROAST:
				fb = "18 мент. и -15 SP, бьёт Стойку"
			_:
				fb = String(ability_id)
	var key: StringName = StringName("ABILITY_%s_DESC" % String(ability_id).to_upper())
	return t(key, fb)


static func passive_name(part: DwarfPartDefinition) -> String:
	if part == null or part.passive_id == &"":
		return ""
	return passive_name_by_id(part.passive_id, part.passive_name)


static func passive_name_by_id(passive_id: StringName, fallback: String = "") -> String:
	if passive_id == &"":
		return fallback
	var fb: String = fallback
	if fb.is_empty():
		match passive_id:
			CombatPassives.THICK_SKULL:
				fb = "Толстолобый"
			CombatPassives.HECKLER_MOMENTUM:
				fb = "Кураж заводилы"
			CombatPassives.RAM_CLASH:
				fb = "Лоб в лоб"
			CombatPassives.IRON_STANCE:
				fb = "Железная стойка"
			CombatPassives.SECOND_WIND:
				fb = "Лёгкий шаг"
			CombatPassives.STEADY_PEG:
				fb = "Упор на деревяшку"
			CombatPassives.CANDLE_FOCUS:
				fb = "Свет свечи"
			CombatPassives.ROYAL_BOAST:
				fb = "Царский гонор"
			CombatPassives.OPENING_LUNGE:
				fb = "Первый выпад"
			CombatPassives.GRIT_GUARD:
				fb = "Упрямый норов"
			_:
				fb = String(passive_id)
	var key: StringName = StringName("PASSIVE_%s_NAME" % String(passive_id).to_upper())
	return t(key, fb)


static func passive_desc(part: DwarfPartDefinition) -> String:
	if part == null or part.passive_id == &"":
		return ""
	return passive_desc_by_id(part.passive_id, part.passive_description)


static func passive_desc_by_id(passive_id: StringName, fallback: String = "") -> String:
	if passive_id == &"":
		return fallback
	var fb: String = fallback
	if fb.is_empty():
		match passive_id:
			CombatPassives.CANDLE_FOCUS:
				fb = "+3 SP в конце раунда, начатого при < 20 SP"
			CombatPassives.ROYAL_BOAST:
				fb = "+2 к любому урону в раундах Ярости"
			CombatPassives.OPENING_LUNGE:
				fb = "+5 к физическому урону в 1-м раунде"
			CombatPassives.GRIT_GUARD:
				fb = "+3 физ. урона, когда Удар прерывает ход врага"
			_:
				fb = String(passive_id)
	var key: StringName = StringName("PASSIVE_%s_DESC" % String(passive_id).to_upper())
	return t(key, fb)


static func passive_short(passive_id: StringName, fallback: String = "") -> String:
	if passive_id == &"":
		return fallback
	var fb: String = fallback
	if fb.is_empty():
		match passive_id:
			CombatPassives.THICK_SKULL:
				fb = "-2 мент. ур."
			CombatPassives.HECKLER_MOMENTUM:
				fb = "+5 SP за насм."
			CombatPassives.RAM_CLASH:
				fb = "+3 в размене"
			CombatPassives.IRON_STANCE:
				fb = "+2 контр."
			CombatPassives.SECOND_WIND:
				fb = "+10 старт SP"
			CombatPassives.STEADY_PEG:
				fb = "+4 SP блок"
			CombatPassives.CANDLE_FOCUS:
				fb = "+3 SP при <20"
			CombatPassives.ROYAL_BOAST:
				fb = "+2 в Ярости"
			CombatPassives.OPENING_LUNGE:
				fb = "+5 физ. Р1"
			CombatPassives.GRIT_GUARD:
				fb = "+3 прерыв."
			_:
				fb = String(passive_id)
	var key: StringName = StringName("PASSIVE_%s_SHORT" % String(passive_id).to_upper())
	return t(key, fb)


static func bot_name(profile_id: StringName, fallback: String = "") -> String:
	var raw: String = String(profile_id).strip_edges().to_lower()
	if raw.is_empty():
		return t(&"BOT_GENERIC_NAME", fallback if not fallback.is_empty() else "БОТ")
	if raw == "random_bot" or raw == "random":
		return t(&"BOT_RANDOM_NAME", fallback if not fallback.is_empty() else "Случайный")
	if raw == "ghost_bot" or raw == "ghost":
		return t(&"BOT_GHOST_NAME", fallback if not fallback.is_empty() else "Призрак")

	var clean: String = raw.trim_prefix("bot_")
	var key: StringName = StringName("BOT_%s_NAME" % clean.to_upper())
	var fb: String = fallback
	if fb.is_empty():
		match clean:
			"aggressor":
				fb = "Агрессор"
			"defender":
				fb = "Защитник"
			"provoker":
				fb = "Провокатор"
			_:
				fb = String(profile_id)
	return t(key, fb)


static func slot_name(slot: StringName, uppercase: bool = false) -> String:
	if uppercase:
		match slot:
			DwarfSlots.HEAD:
				return t(&"UI_SLOT_HEAD_UPPER", "ГОЛОВА")
			DwarfSlots.TORSO:
				return t(&"UI_SLOT_TORSO_UPPER", "ТОРС")
			DwarfSlots.LEGS:
				return t(&"UI_SLOT_LEGS_UPPER", "НОГИ")
			_:
				return String(slot).to_upper()
	match slot:
		DwarfSlots.HEAD:
			return t(&"UI_SLOT_HEAD", "Голова")
		DwarfSlots.TORSO:
			return t(&"UI_SLOT_TORSO", "Торс")
		DwarfSlots.LEGS:
			return t(&"UI_SLOT_LEGS", "Ноги")
		_:
			return String(slot)


static func action_name(action_id: StringName) -> String:
	match action_id:
		CombatActions.STRIKE:
			return t(&"UI_ACTION_STRIKE", "Удар")
		CombatActions.GUARD:
			return t(&"UI_ACTION_GUARD", "Защита")
		CombatActions.TAUNT:
			return t(&"UI_ACTION_TAUNT", "Насмешка")
		&"ability":
			return t(&"UI_ACTION_ABILITY", "Спецприём")
		CombatActions.PASS:
			return t(&"UI_ACTION_PASS", "Пропуск")
		CombatActions.THROWING_AXE, \
		CombatActions.ALE_GULP, \
		CombatActions.STONE_STANCE, \
		CombatActions.HEADBUTT, \
		CombatActions.ANCESTRAL_ROAST:
			return ability_short_name(action_id)
		_:
			return String(action_id) if action_id != &"" else "—"


static func action_callout(action_id: StringName) -> String:
	match action_id:
		CombatActions.STRIKE:
			return t(&"UI_CALLOUT_STRIKE", "УДАР")
		CombatActions.GUARD:
			return t(&"UI_CALLOUT_GUARD", "ЗАЩИТА")
		CombatActions.TAUNT:
			return t(&"UI_CALLOUT_TAUNT", "НАСМЕШКА")
		CombatActions.THROWING_AXE:
			return t(&"UI_CALLOUT_THROWING_AXE", "ТОПОР")
		CombatActions.ALE_GULP:
			return t(&"UI_CALLOUT_ALE_GULP", "ЭЛЬ")
		CombatActions.STONE_STANCE:
			return t(&"UI_CALLOUT_STONE_STANCE", "СТОЙКА")
		CombatActions.HEADBUTT:
			return t(&"UI_CALLOUT_HEADBUTT", "ТАРАН")
		CombatActions.ANCESTRAL_ROAST:
			return t(&"UI_CALLOUT_ANCESTRAL_ROAST", "ПРОКЛЯТИЕ")
		CombatActions.PASS:
			return t(&"UI_CALLOUT_PASS", "ПРОПУСК")
		_:
			return String(action_id).to_upper()


static func ability_unavailable_text(reason_code: StringName, param: int = 0) -> String:
	match reason_code:
		RoundResult.ERR_INSUFFICIENT_HP:
			return tf(&"UI_DUEL_BTN_NO_HP", [param], "Мало HP (нужно > %d HP)")
		RoundResult.ERR_INSUFFICIENT_STAMINA:
			return tf(&"UI_DUEL_BTN_NO_SP", [param], "Нет выносливости (нужно %d SP)")
		RoundResult.ERR_NO_ABILITY_CHARGES:
			return tf(&"UI_DUEL_BTN_ABILITY_NO_CHARGES", [param], "Заряды исчерпаны (0/%d)")
		RoundResult.ERR_ABILITY_ON_COOLDOWN:
			return tf(&"UI_DUEL_BTN_ABILITY_COOLDOWN", [param], "Перезарядка: ещё %d р.")
		_:
			return ""


static func title_text(title_id: StringName, fallback: String = "") -> String:
	if title_id == &"":
		return t(&"TITLE_VETERAN_FALLBACK", fallback if not fallback.is_empty() else "Ветеран Таверны")
	var clean: String = String(title_id).to_lower().trim_prefix("title_").to_upper()
	var key: StringName = StringName("TITLE_%s" % clean)
	var fb: String = fallback if not fallback.is_empty() else String(title_id)
	return t(key, fb)


static func epitaph_text(title_id: StringName, fallback: String = "") -> String:
	if title_id == &"":
		return fallback
	var clean: String = String(title_id).to_lower().trim_prefix("title_").to_upper()
	var key: StringName = StringName("EPITAPH_%s" % clean)
	return t(key, fallback)


static func recommend_reason_text(reason_code: StringName, fallback: String = "") -> String:
	var fb: String = fallback
	if fb.is_empty():
		match reason_code:
			CareerService.REASON_STYLE_TORSO:
				fb = "★ Коронная часть: тащил силовыми ударами и спецприёмом"
			CareerService.REASON_STYLE_HEAD:
				fb = "★ Коронная часть: задавил соперников острым языком"
			CareerService.REASON_STYLE_LEGS:
				fb = "★ Коронная часть: выстоял в глухой защите и на блоках"
			_:
				fb = "★ Коронная часть: надёжный выбор для нового поколения"
	var clean: String = String(reason_code).to_upper() if reason_code != &"" else "STYLE_DEFAULT"
	var key: StringName = StringName("RECOMMEND_%s" % clean)
	return t(key, fb)


static func finish_reason_text(
	end_reason: DuelState.EndReason,
	_outcome: DuelState.Outcome = DuelState.Outcome.NONE
) -> String:
	match end_reason:
		DuelState.EndReason.KO:
			return t(&"REASON_KO", "Нокаут!")
		DuelState.EndReason.DOUBLE_KO:
			return t(&"REASON_DOUBLE_KO", "Обоюдный нокаут!")
		DuelState.EndReason.ROUND_LIMIT_HP_RATIO:
			return t(&"REASON_ROUND_LIMIT_WIN", "Лимит раундов — победа по доле HP")
		DuelState.EndReason.ROUND_LIMIT_DRAW:
			return t(&"REASON_ROUND_LIMIT_DRAW", "Лимит раундов — равная доля HP")
		_:
			return t(&"REASON_DUEL_FINISHED", "Дуэль завершена")


static func ghost_error_text(error_code: StringName) -> String:
	match error_code:
		GhostCodec.ERR_EMPTY_INPUT:
			return t(&"GHOST_ERR_EMPTY_INPUT", "Вставь код DC1-... или ссылку")
		GhostCodec.ERR_INVALID_FORMAT:
			return t(&"GHOST_ERR_INVALID_FORMAT", "Неверный формат кода (нужен DC1-...)")
		GhostCodec.ERR_UNSUPPORTED_VERSION:
			return t(&"GHOST_ERR_UNSUPPORTED_VERSION", "Код создан в другой версии игры")
		GhostCodec.ERR_BAD_CHECKSUM:
			return t(&"GHOST_ERR_BAD_CHECKSUM", "Код повреждён или скопирован не полностью")
		GhostCodec.ERR_UNKNOWN_PART:
			return t(&"GHOST_ERR_UNKNOWN_PART", "В коде указана неизвестная часть дварфа")
		GhostCodec.ERR_CATALOG_INCOMPLETE:
			return t(&"GHOST_ERR_CATALOG_INCOMPLETE", "Каталог частей не загружен")
		_:
			return ""


static func dwarf_display_name(raw_name: String) -> String:
	var trimmed: String = raw_name.strip_edges()
	if trimmed.is_empty():
		return ""

	var space_idx: int = trimmed.find(" ")
	if space_idx < 0:
		return _translate_first_name(trimmed)

	var first_word: String = trimmed.substr(0, space_idx)
	var rest: String = trimmed.substr(space_idx + 1).strip_edges()
	var tr_first: String = _translate_first_name(first_word)
	if rest.is_empty():
		return tr_first
	var tr_rest: String = _translate_epithet(rest)
	return "%s %s" % [tr_first, tr_rest]


static func _translate_first_name(word: String) -> String:
	if FIRST_NAME_KEYS.has(word):
		var key: StringName = FIRST_NAME_KEYS[word] as StringName
		return t(key, word)
	return word


static func _translate_epithet(epithet: String) -> String:
	if EPITHET_KEYS.has(epithet):
		var key: StringName = EPITHET_KEYS[epithet] as StringName
		return t(key, epithet)
	return epithet
