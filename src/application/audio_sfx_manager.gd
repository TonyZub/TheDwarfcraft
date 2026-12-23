class_name AudioSfxManager
extends Node
## Процедурный генератор и проигрыватель 12 коротких SFX (16-bit mono PCM AudioStreamWAV в памяти).
## Ноль внешних звуковых файлов (0 КБ в Web/APK .pck), разблокировка Web Autoplay по первому вводу,
## безопасная работа в headless-тестах и анти-каша приоритет для событий раунда (матрица 9x9).
## Контракты: docs/architecture/stage4-pve-mvp-contract.md (§3), docs/gdd/stage4-pve-mvp.md (§5),
## docs/gdd/stage5b-content-expansion.md, docs/architecture/stage5b-expansion-notes.md.

const SFX_UI_TAP: StringName = &"ui_tap"
const SFX_STRIKE_HIT: StringName = &"strike_hit"
const SFX_STRIKE_CLASH: StringName = &"strike_clash"
const SFX_GUARD_BLOCK: StringName = &"guard_block"
const SFX_TAUNT_HIT: StringName = &"taunt_hit"
const SFX_THROWING_AXE: StringName = &"throwing_axe"
const SFX_ALE_GULP: StringName = &"ale_gulp"
const SFX_STONE_STANCE: StringName = &"stone_stance"
const SFX_HEADBUTT: StringName = &"headbutt"
const SFX_ANCESTRAL_ROAST: StringName = &"ancestral_roast"
const SFX_VICTORY: StringName = &"victory"
const SFX_DEFEAT: StringName = &"defeat"

const ALL_SFX_IDS: Array[StringName] = [
	SFX_UI_TAP,
	SFX_STRIKE_HIT,
	SFX_STRIKE_CLASH,
	SFX_GUARD_BLOCK,
	SFX_TAUNT_HIT,
	SFX_THROWING_AXE,
	SFX_ALE_GULP,
	SFX_STONE_STANCE,
	SFX_HEADBUTT,
	SFX_ANCESTRAL_ROAST,
	SFX_VICTORY,
	SFX_DEFEAT,
]

const MIX_RATE: int = 22050
const PLAYER_POOL_SIZE: int = 4

const BGM_MENU: StringName = &"bgm_menu"
const BGM_BRAWL_TAVERN: StringName = &"bgm_brawl_tavern"
const BGM_BRAWL_STONE: StringName = &"bgm_brawl_stone"

const ALL_BGM_IDS: Array[StringName] = [
	BGM_MENU,
	BGM_BRAWL_TAVERN,
	BGM_BRAWL_STONE,
]

const BGM_TRACK_PATHS: Dictionary = {
	BGM_MENU: "res://assets/audio/music/bgm_menu.ogg",
	BGM_BRAWL_TAVERN: "res://assets/audio/music/bgm_brawl_tavern.ogg",
	BGM_BRAWL_STONE: "res://assets/audio/music/bgm_brawl_stone.ogg",
}

const MUSIC_CROSSFADE_SEC: float = 0.6
const MUSIC_SILENT_DB: float = -80.0

## Позволяет юнит-тестам детерминированно проверять ветку Web Autoplay policy в headless.
static var test_simulate_web_autoplay: bool = false

var _enabled: bool = true
var _volume_linear: float = 0.8
var _audio_unlocked: bool = false
var _streams: Dictionary = {}
var _players: Array[AudioStreamPlayer] = []
var _next_player_index: int = 0
var _last_played_sfx: StringName = &""

var _music_enabled: bool = SettingsStore.DEFAULT_MUSIC_ENABLED
var _music_volume_linear: float = SettingsStore.DEFAULT_MUSIC_VOLUME
var _music_players: Array[AudioStreamPlayer] = []
var _active_music_player_idx: int = 0
var _music_tween: Tween = null
var _music_streams: Dictionary = {}
var _current_music_track: StringName = &""
var _pending_music_track: StringName = &""
var _music_start_count: int = 0


func _ready() -> void:
	_init_player_pool()
	_init_music_players()


func _input(event: InputEvent) -> void:
	if _audio_unlocked or event == null:
		return
	if event is InputEventMouseButton:
		if (event as InputEventMouseButton).pressed:
			unlock_audio()
	elif event is InputEventScreenTouch:
		if (event as InputEventScreenTouch).pressed:
			unlock_audio()
	elif event is InputEventKey:
		var key_ev: InputEventKey = event as InputEventKey
		if key_ev.pressed and not key_ev.echo:
			unlock_audio()


func set_enabled(enabled: bool) -> void:
	_enabled = enabled
	if not _enabled:
		for player: AudioStreamPlayer in _players:
			if is_instance_valid(player) and player.playing:
				player.stop()


func is_enabled() -> bool:
	return _enabled


func set_volume_linear(volume: float) -> void:
	_volume_linear = clampf(volume, 0.0, 1.0)
	_apply_volume_to_pool()


func get_volume_linear() -> float:
	return _volume_linear


func unlock_audio() -> void:
	var was_unlocked: bool = _audio_unlocked
	_audio_unlocked = true
	if not was_unlocked and _music_enabled and _pending_music_track != &"":
		var pending: StringName = _pending_music_track
		_pending_music_track = &""
		_start_music_crossfade(pending, MUSIC_CROSSFADE_SEC)


func is_audio_unlocked() -> bool:
	return _audio_unlocked


func get_last_played_sfx() -> StringName:
	return _last_played_sfx


func set_music_enabled(enabled: bool) -> void:
	if _music_enabled == enabled:
		return
	_music_enabled = enabled
	if not _music_enabled:
		_pending_music_track = &""
		_stop_music_players_immediately()
		return
	if _current_music_track != &"":
		if _is_web_autoplay_locked():
			_pending_music_track = _current_music_track
		else:
			_start_music_crossfade(_current_music_track, MUSIC_CROSSFADE_SEC)


func is_music_enabled() -> bool:
	return _music_enabled


func set_music_volume(volume: float) -> void:
	_music_volume_linear = clampf(volume, 0.0, 1.0)
	_apply_music_volume()


func get_music_volume() -> float:
	return _music_volume_linear


func get_current_music_track() -> StringName:
	return _current_music_track


func get_pending_music_track() -> StringName:
	return _pending_music_track


func get_music_start_count() -> int:
	return _music_start_count


func has_music_asset(track_id: StringName) -> bool:
	if not ALL_BGM_IDS.has(track_id):
		return false
	if _music_streams.has(track_id) and _music_streams[track_id] != null:
		return true
	var path: String = str(BGM_TRACK_PATHS.get(track_id, ""))
	return not path.is_empty() and ResourceLoader.exists(path)


func register_music_stream(track_id: StringName, stream: AudioStream) -> void:
	if not ALL_BGM_IDS.has(track_id):
		return
	if stream == null:
		var _erased: bool = _music_streams.erase(track_id)
		return
	_configure_stream_loop(stream)
	_music_streams[track_id] = stream


func get_or_load_music_stream(track_id: StringName) -> AudioStream:
	if not ALL_BGM_IDS.has(track_id):
		return null
	if _music_streams.has(track_id):
		return _music_streams[track_id] as AudioStream
	var path: String = str(BGM_TRACK_PATHS.get(track_id, ""))
	if path.is_empty() or not ResourceLoader.exists(path):
		return null
	var loaded: Resource = ResourceLoader.load(path)
	if not (loaded is AudioStream):
		return null
	var stream: AudioStream = loaded as AudioStream
	_configure_stream_loop(stream)
	_music_streams[track_id] = stream
	return stream


func play_music(track_id: StringName, fade_sec: float = MUSIC_CROSSFADE_SEC) -> bool:
	if not ALL_BGM_IDS.has(track_id):
		return false

	# Не перезапускаем петлю, если этот же трек уже активен и играет (или не ждёт разблокировки).
	if _current_music_track == track_id:
		if not _music_enabled:
			return false
		if _is_web_autoplay_locked():
			_pending_music_track = track_id
			return false
		if _pending_music_track == &"" and _music_start_count > 0:
			return true

	_current_music_track = track_id
	if not _music_enabled:
		_pending_music_track = &""
		return false

	if _is_web_autoplay_locked():
		_pending_music_track = track_id
		return false

	_pending_music_track = &""
	_start_music_crossfade(track_id, maxf(0.0, fade_sec))
	return true


func stop_music(fade_sec: float = 0.35) -> void:
	_current_music_track = &""
	_pending_music_track = &""
	if _is_headless() or not is_inside_tree():
		return
	_kill_music_tween()
	var dur: float = maxf(0.0, fade_sec)
	if dur <= 0.0:
		_stop_music_players_immediately()
		return
	var any_playing: bool = false
	for player: AudioStreamPlayer in _music_players:
		if is_instance_valid(player) and player.playing:
			any_playing = true
			break
	if not any_playing:
		return
	_music_tween = create_tween()
	var _par: Tween = _music_tween.set_parallel(true)
	for player: AudioStreamPlayer in _music_players:
		if is_instance_valid(player) and player.playing:
			var _tw: PropertyTweener = _music_tween.tween_property(player, "volume_db", MUSIC_SILENT_DB, dur)
	var _fin: Error = _music_tween.finished.connect(_stop_music_players_immediately, CONNECT_ONE_SHOT)


static func resolve_duel_music_track(arena_path: String) -> StringName:
	var lower: String = arena_path.to_lower()
	if lower.contains("courtyard") or lower.contains("mountain_bridge"):
		return BGM_BRAWL_STONE
	return BGM_BRAWL_TAVERN


func play_sfx(sfx_id: StringName) -> bool:
	if not _enabled:
		return false
	if not ALL_SFX_IDS.has(sfx_id):
		return false
	if _is_web_autoplay_locked():
		return false

	var stream: AudioStreamWAV = get_or_build_stream(sfx_id)
	if stream == null:
		return false

	_last_played_sfx = sfx_id

	if _is_headless() or not is_inside_tree():
		return true

	if _players.is_empty():
		_init_player_pool()
	if _players.is_empty():
		return true

	var player: AudioStreamPlayer = _players[_next_player_index]
	_next_player_index = (_next_player_index + 1) % _players.size()
	if is_instance_valid(player):
		player.stream = stream
		player.volume_db = _compute_volume_db()
		player.play()
	return true


func play_for_round_result(result: RoundResult) -> StringName:
	var sfx_id: StringName = resolve_round_sfx_id(result)
	if sfx_id != &"":
		var _played: bool = play_sfx(sfx_id)
	return sfx_id


func play_for_duel_outcome(outcome: DuelState.Outcome) -> StringName:
	var sfx_id: StringName = resolve_duel_outcome_sfx_id(outcome)
	if sfx_id != &"":
		var _played: bool = play_sfx(sfx_id)
	return sfx_id


func get_or_build_stream(sfx_id: StringName) -> AudioStreamWAV:
	if not ALL_SFX_IDS.has(sfx_id):
		return null
	if _streams.has(sfx_id):
		return _streams[sfx_id] as AudioStreamWAV
	var stream: AudioStreamWAV = _synthesize_stream(sfx_id)
	if stream != null:
		_streams[sfx_id] = stream
	return stream


static func resolve_round_sfx_id(result: RoundResult) -> StringName:
	if result == null or not result.ok:
		return &""

	var has_stone_block: bool = false
	var has_stone_wasted: bool = false
	var has_headbutt_success: bool = false
	var has_roast_success: bool = false
	var has_axe_clash: bool = false
	var has_axe_success: bool = false
	var has_ale_success: bool = false
	var has_guard_block: bool = false
	var has_strike_clash: bool = false
	var has_strike_hit: bool = false
	var has_taunt_hit: bool = false

	for ev: DuelEvent in result.events:
		if ev == null:
			continue
		match ev.type:
			DuelEvent.TYPE_ATTACK_BLOCKED:
				if (
					ev.reason == DuelEvent.REASON_STONE_STANCE_BLOCKS_STRIKE
					or ev.reason == DuelEvent.REASON_STONE_STANCE_BLOCKS_TAUNT
					or ev.reason == DuelEvent.REASON_STONE_STANCE_BLOCKS_AXE
					or ev.reason == DuelEvent.REASON_STONE_STANCE_BLOCKS_HEADBUTT
				):
					has_stone_block = true
				elif ev.reason == DuelEvent.REASON_ALE_IGNORES_TAUNT or ev.reason == DuelEvent.REASON_ALE_IGNORES_ROAST:
					has_ale_success = true
				elif ev.reason == DuelEvent.REASON_GUARD_BLOCKS_STRIKE or ev.reason == DuelEvent.REASON_GUARD_BLOCKS_HEADBUTT:
					has_guard_block = true
			DuelEvent.TYPE_STATUS_APPLIED:
				if ev.reason == DuelEvent.REASON_STONE_STANCE_WASTED:
					has_stone_wasted = true
			DuelEvent.TYPE_HP_RESTORED:
				if ev.reason == DuelEvent.REASON_ALE_GULP_HEAL and ev.value > 0:
					has_ale_success = true
			DuelEvent.TYPE_STAMINA_RESTORED:
				if ev.reason == DuelEvent.REASON_ALE_GULP_SP and ev.value > 0:
					has_ale_success = true
			DuelEvent.TYPE_DAMAGE_DEALT:
				match ev.reason:
					DuelEvent.REASON_HEADBUTT_HIT, \
					DuelEvent.REASON_HEADBUTT_OVERPOWERS_STRIKE, \
					DuelEvent.REASON_HEADBUTT_INTERRUPTS_TAUNT, \
					DuelEvent.REASON_HEADBUTT_INTERRUPTS_AXE, \
					DuelEvent.REASON_HEADBUTT_INTERRUPTS_ALE, \
					DuelEvent.REASON_HEADBUTT_INTERRUPTS_ROAST, \
					DuelEvent.REASON_HEADBUTT_CLASH:
						has_headbutt_success = true
					DuelEvent.REASON_ROAST_HIT, \
					DuelEvent.REASON_ROAST_PIERCES_GUARD, \
					DuelEvent.REASON_ROAST_PIERCES_STONE_STANCE, \
					DuelEvent.REASON_ROAST_INTERRUPTS_TAUNT, \
					DuelEvent.REASON_ROAST_CLASH:
						has_roast_success = true
					DuelEvent.REASON_THROWING_AXE_CLASH:
						has_axe_clash = true
					DuelEvent.REASON_THROWING_AXE_HIT, \
					DuelEvent.REASON_THROWING_AXE_PIERCES_GUARD, \
					DuelEvent.REASON_THROWING_AXE_INTERRUPTS_TAUNT, \
					DuelEvent.REASON_THROWING_AXE_INTERRUPTS_ALE, \
					DuelEvent.REASON_THROWING_AXE_INTERRUPTS_ROAST:
						has_axe_success = true
					DuelEvent.REASON_GUARD_COUNTER:
						has_guard_block = true
					DuelEvent.REASON_STRIKE_CLASH:
						has_strike_clash = true
					DuelEvent.REASON_STRIKE_HIT, \
					DuelEvent.REASON_STRIKE_INTERRUPTS_TAUNT, \
					DuelEvent.REASON_STRIKE_INTERRUPTS_AXE, \
					DuelEvent.REASON_STRIKE_INTERRUPTS_ALE, \
					DuelEvent.REASON_STRIKE_INTERRUPTS_ROAST:
						has_strike_hit = true
					DuelEvent.REASON_TAUNT_HIT, DuelEvent.REASON_TAUNT_CLASH:
						has_taunt_hit = true

	# Приоритет анти-каши (stage4-pve-mvp.md §5.2 + stage5b-content-expansion.md):
	# 1. Активки: stone_stance (блок) > headbutt > ancestral_roast > axe_clash/axe > ale_gulp > stone_wasted.
	if has_stone_block:
		return SFX_STONE_STANCE
	if has_headbutt_success:
		return SFX_HEADBUTT
	if has_roast_success:
		return SFX_ANCESTRAL_ROAST
	if has_axe_clash:
		return SFX_STRIKE_CLASH
	if has_axe_success:
		return SFX_THROWING_AXE
	if has_ale_success:
		return SFX_ALE_GULP
	if has_stone_wasted:
		return SFX_STONE_STANCE
	# 2. Блок и контратака Защиты (против Удара или Удара головой).
	if has_guard_block:
		return SFX_GUARD_BLOCK
	# 3. Столкновение Ударов.
	if has_strike_clash:
		return SFX_STRIKE_CLASH
	# 4. Попадание Ударом (включая прерывание).
	if has_strike_hit:
		return SFX_STRIKE_HIT
	# 5. Попадание Насмешкой.
	if has_taunt_hit:
		return SFX_TAUNT_HIT
	# 6. Пустой раунд — тишина.
	return &""


static func resolve_duel_outcome_sfx_id(outcome: DuelState.Outcome) -> StringName:
	match outcome:
		DuelState.Outcome.WINNER_A:
			return SFX_VICTORY
		DuelState.Outcome.WINNER_B:
			return SFX_DEFEAT
		_:
			return &""


func _init_player_pool() -> void:
	if not _players.is_empty():
		return
	for idx: int in range(PLAYER_POOL_SIZE):
		var player: AudioStreamPlayer = AudioStreamPlayer.new()
		player.name = "SfxPlayer_%d" % idx
		player.volume_db = _compute_volume_db()
		add_child(player)
		_players.append(player)


func _init_music_players() -> void:
	if not _music_players.is_empty():
		return
	for idx: int in range(2):
		var player: AudioStreamPlayer = AudioStreamPlayer.new()
		player.name = "MusicPlayer_%d" % idx
		player.volume_db = MUSIC_SILENT_DB
		add_child(player)
		_music_players.append(player)


func _start_music_crossfade(track_id: StringName, fade_sec: float) -> void:
	_music_start_count += 1
	var stream: AudioStream = get_or_load_music_stream(track_id)
	if _is_headless() or not is_inside_tree():
		return
	if stream == null:
		# Безопасный silent fallback, если .ogg трек ещё не добавлен в assets/audio/music/.
		_stop_music_players_immediately()
		return

	if _music_players.is_empty():
		_init_music_players()
	if _music_players.size() < 2:
		return

	_kill_music_tween()

	var old_player: AudioStreamPlayer = _music_players[_active_music_player_idx]
	var next_idx: int = 1 - _active_music_player_idx
	var new_player: AudioStreamPlayer = _music_players[next_idx]
	_active_music_player_idx = next_idx

	var target_db: float = _compute_music_volume_db()
	var dur: float = maxf(0.0, fade_sec)

	if is_instance_valid(new_player):
		new_player.stream = stream
		new_player.volume_db = MUSIC_SILENT_DB if dur > 0.0 else target_db
		new_player.play()

	if dur <= 0.0:
		if is_instance_valid(old_player) and old_player.playing:
			old_player.stop()
		return

	_music_tween = create_tween()
	var _par: Tween = _music_tween.set_parallel(true)
	if is_instance_valid(new_player):
		var _tw_in: PropertyTweener = _music_tween.tween_property(new_player, "volume_db", target_db, dur)
	if is_instance_valid(old_player) and old_player.playing:
		var _tw_out: PropertyTweener = _music_tween.tween_property(old_player, "volume_db", MUSIC_SILENT_DB, dur)
		var captured_old: AudioStreamPlayer = old_player
		var _fin: Error = _music_tween.finished.connect(func() -> void:
			if is_instance_valid(captured_old) and captured_old != _music_players[_active_music_player_idx]:
				captured_old.stop()
		, CONNECT_ONE_SHOT)


func _stop_music_players_immediately() -> void:
	_kill_music_tween()
	for player: AudioStreamPlayer in _music_players:
		if is_instance_valid(player) and player.playing:
			player.stop()
			player.volume_db = MUSIC_SILENT_DB


func _kill_music_tween() -> void:
	if _music_tween != null and _music_tween.is_valid():
		_music_tween.kill()
	_music_tween = null


func _apply_music_volume() -> void:
	if _music_players.is_empty():
		return
	var active: AudioStreamPlayer = _music_players[_active_music_player_idx]
	if is_instance_valid(active) and active.playing:
		active.volume_db = _compute_music_volume_db()


func _compute_music_volume_db() -> float:
	if _music_volume_linear <= 0.0001:
		return MUSIC_SILENT_DB
	return linear_to_db(_music_volume_linear)


func _configure_stream_loop(stream: AudioStream) -> void:
	if stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = true
	elif stream is AudioStreamMP3:
		(stream as AudioStreamMP3).loop = true


func _is_web_autoplay_locked() -> bool:
	return (OS.has_feature("web") or test_simulate_web_autoplay) and not _audio_unlocked


func _apply_volume_to_pool() -> void:
	var db: float = _compute_volume_db()
	for player: AudioStreamPlayer in _players:
		if is_instance_valid(player):
			player.volume_db = db


func _compute_volume_db() -> float:
	if _volume_linear <= 0.0001:
		return -80.0
	return linear_to_db(_volume_linear)


func _is_headless() -> bool:
	return DisplayServer.get_name() == "headless" or OS.has_feature("headless")


func _synthesize_stream(sfx_id: StringName) -> AudioStreamWAV:
	var samples: PackedFloat32Array = PackedFloat32Array()
	match sfx_id:
		SFX_UI_TAP:
			samples = _gen_ui_tap()
		SFX_STRIKE_HIT:
			samples = _gen_strike_hit()
		SFX_STRIKE_CLASH:
			samples = _gen_strike_clash()
		SFX_GUARD_BLOCK:
			samples = _gen_guard_block()
		SFX_TAUNT_HIT:
			samples = _gen_taunt_hit()
		SFX_THROWING_AXE:
			samples = _gen_throwing_axe()
		SFX_ALE_GULP:
			samples = _gen_ale_gulp()
		SFX_STONE_STANCE:
			samples = _gen_stone_stance()
		SFX_HEADBUTT:
			samples = _gen_headbutt()
		SFX_ANCESTRAL_ROAST:
			samples = _gen_ancestral_roast()
		SFX_VICTORY:
			samples = _gen_victory()
		SFX_DEFEAT:
			samples = _gen_defeat()
		_:
			return null

	return _build_wav_from_samples(samples)


func _build_wav_from_samples(samples: PackedFloat32Array) -> AudioStreamWAV:
	var count: int = samples.size()
	var pcm_bytes: PackedByteArray = PackedByteArray()
	pcm_bytes.resize(count * 2)
	for i: int in range(count):
		var clamped: float = clampf(samples[i], -1.0, 1.0)
		var pcm_val: int = clampi(int(round(clamped * 32767.0)), -32768, 32767)
		pcm_bytes.encode_s16(i * 2, pcm_val)

	var wav: AudioStreamWAV = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.stereo = false
	wav.mix_rate = MIX_RATE
	wav.loop_mode = AudioStreamWAV.LOOP_DISABLED
	wav.data = pcm_bytes
	return wav


func _sample_count(duration_sec: float) -> int:
	return maxi(1, int(round(duration_sec * float(MIX_RATE))))


func _tri_wave(phase: float) -> float:
	var p: float = fposmod(phase, 1.0)
	return 4.0 * absf(p - 0.5) - 1.0


func _soft_square(phase: float) -> float:
	var s: float = sin(TAU * phase)
	return clampf(s * 1.8, -1.0, 1.0)


func _envelope_attack_decay(t: float, duration: float, attack: float) -> float:
	if t < 0.0 or t >= duration:
		return 0.0
	var a: float = minf(1.0, t / maxf(0.001, attack))
	var tail_frac: float = clampf(1.0 - t / maxf(0.001, duration), 0.0, 1.0)
	return a * tail_frac * tail_frac


func _gen_ui_tap() -> PackedFloat32Array:
	var dur: float = 0.055
	var n: int = _sample_count(dur)
	var out: PackedFloat32Array = PackedFloat32Array()
	out.resize(n)
	var phase: float = 0.0
	for i: int in range(n):
		var t: float = float(i) / float(MIX_RATE)
		var u: float = t / dur
		var freq: float = lerpf(680.0, 420.0, u)
		phase += freq / float(MIX_RATE)
		var env: float = _envelope_attack_decay(t, dur, 0.004)
		out[i] = (0.65 * sin(TAU * phase) + 0.35 * _tri_wave(phase)) * env * 0.55
	return out


func _gen_strike_hit() -> PackedFloat32Array:
	var dur: float = 0.165
	var n: int = _sample_count(dur)
	var out: PackedFloat32Array = PackedFloat32Array()
	out.resize(n)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 1001
	var phase: float = 0.0
	var noise_lp: float = 0.0
	for i: int in range(n):
		var t: float = float(i) / float(MIX_RATE)
		var u: float = t / dur
		var freq: float = lerpf(175.0, 52.0, sqrt(u))
		phase += freq / float(MIX_RATE)
		var body: float = sin(TAU * phase) * _envelope_attack_decay(t, dur, 0.004)
		noise_lp = lerpf(noise_lp, rng.randf_range(-1.0, 1.0), 0.35)
		var slap_env: float = _envelope_attack_decay(t, 0.045, 0.002)
		out[i] = clampf(body * 0.78 + noise_lp * slap_env * 0.45, -1.0, 1.0)
	return out


func _gen_strike_clash() -> PackedFloat32Array:
	var dur: float = 0.190
	var n: int = _sample_count(dur)
	var out: PackedFloat32Array = PackedFloat32Array()
	out.resize(n)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 1002
	var phase_low: float = 0.0
	var phase_hi1: float = 0.0
	var phase_hi2: float = 0.0
	for i: int in range(n):
		var t: float = float(i) / float(MIX_RATE)
		var u: float = t / dur
		phase_low += lerpf(155.0, 68.0, u) / float(MIX_RATE)
		phase_hi1 += 920.0 / float(MIX_RATE)
		phase_hi2 += 1380.0 / float(MIX_RATE)
		var low_env: float = _envelope_attack_decay(t, 0.13, 0.003)
		var ring_env: float = _envelope_attack_decay(t, dur, 0.002)
		var spark_env: float = _envelope_attack_decay(t, 0.04, 0.002)
		var sig: float = (
			sin(TAU * phase_low) * low_env * 0.55
			+ (sin(TAU * phase_hi1) * 0.28 + sin(TAU * phase_hi2) * 0.20) * ring_env
			+ rng.randf_range(-1.0, 1.0) * spark_env * 0.25
		)
		out[i] = clampf(sig, -1.0, 1.0)
	return out


func _gen_guard_block() -> PackedFloat32Array:
	var dur: float = 0.175
	var n: int = _sample_count(dur)
	var out: PackedFloat32Array = PackedFloat32Array()
	out.resize(n)
	var phase_thud: float = 0.0
	var phase_counter: float = 0.0
	for i: int in range(n):
		var t: float = float(i) / float(MIX_RATE)
		phase_thud += lerpf(320.0, 220.0, clampf(t / 0.10, 0.0, 1.0)) / float(MIX_RATE)
		var thud: float = _tri_wave(phase_thud) * _envelope_attack_decay(t, 0.11, 0.003) * 0.65
		var counter: float = 0.0
		if t >= 0.045:
			var ct: float = t - 0.045
			var cdur: float = dur - 0.045
			phase_counter += lerpf(520.0, 780.0, clampf(ct / cdur, 0.0, 1.0)) / float(MIX_RATE)
			counter = sin(TAU * phase_counter) * _envelope_attack_decay(ct, cdur, 0.004) * 0.45
		out[i] = clampf(thud + counter, -1.0, 1.0)
	return out


func _gen_taunt_hit() -> PackedFloat32Array:
	var dur: float = 0.215
	var n: int = _sample_count(dur)
	var out: PackedFloat32Array = PackedFloat32Array()
	out.resize(n)
	var phase: float = 0.0
	for i: int in range(n):
		var t: float = float(i) / float(MIX_RATE)
		var u: float = t / dur
		var freq: float = 560.0
		if u < 0.42:
			freq = lerpf(560.0, 410.0, u / 0.42)
		else:
			freq = lerpf(430.0, 320.0, (u - 0.42) / 0.58)
		phase += freq / float(MIX_RATE)
		var env: float = _envelope_attack_decay(t, dur, 0.008)
		out[i] = (_tri_wave(phase) * 0.55 + _soft_square(phase) * 0.25) * env * 0.72
	return out


func _gen_throwing_axe() -> PackedFloat32Array:
	var dur: float = 0.235
	var n: int = _sample_count(dur)
	var out: PackedFloat32Array = PackedFloat32Array()
	out.resize(n)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 1006
	var phase_whoosh: float = 0.0
	var phase_thunk: float = 0.0
	var phase_ring: float = 0.0
	var noise_lp: float = 0.0
	for i: int in range(n):
		var t: float = float(i) / float(MIX_RATE)
		var sig: float = 0.0
		# Первые 100 мс: свист вращающегося топора.
		if t < 0.11:
			var wu: float = t / 0.11
			var whoosh_freq: float = lerpf(1080.0, 380.0, wu)
			phase_whoosh += whoosh_freq / float(MIX_RATE)
			noise_lp = lerpf(noise_lp, rng.randf_range(-1.0, 1.0), 0.28)
			var spin_mod: float = 0.55 + 0.45 * sin(TAU * t * 24.0)
			var w_env: float = sin(PI * wu)
			sig += (sin(TAU * phase_whoosh) * 0.25 + noise_lp * 0.35) * w_env * spin_mod
		# С 95 мс: сочный деревянно-стальной «втык».
		if t >= 0.095:
			var it: float = t - 0.095
			var idur: float = dur - 0.095
			var iu: float = clampf(it / idur, 0.0, 1.0)
			phase_thunk += lerpf(240.0, 78.0, sqrt(iu)) / float(MIX_RATE)
			phase_ring += 1100.0 / float(MIX_RATE)
			var thunk_env: float = _envelope_attack_decay(it, idur, 0.003)
			var ring_env: float = _envelope_attack_decay(it, 0.085, 0.002)
			sig += sin(TAU * phase_thunk) * thunk_env * 0.72 + sin(TAU * phase_ring) * ring_env * 0.25
		out[i] = clampf(sig, -1.0, 1.0)
	return out


func _gen_ale_gulp() -> PackedFloat32Array:
	var dur: float = 0.270
	var n: int = _sample_count(dur)
	var out: PackedFloat32Array = PackedFloat32Array()
	out.resize(n)
	var starts: Array[float] = [0.0, 0.085, 0.170]
	var f0s: Array[float] = [260.0, 320.0, 380.0]
	var f1s: Array[float] = [440.0, 540.0, 640.0]
	var phases: Array[float] = [0.0, 0.0, 0.0]
	var bloop_dur: float = 0.085
	for i: int in range(n):
		var t: float = float(i) / float(MIX_RATE)
		var sig: float = 0.0
		for b: int in range(3):
			var bt: float = t - starts[b]
			if bt >= 0.0 and bt < bloop_dur:
				var bu: float = bt / bloop_dur
				var freq: float = lerpf(f0s[b], f1s[b], bu * bu)
				phases[b] += freq / float(MIX_RATE)
				var env: float = sin(PI * bu)
				sig += sin(TAU * phases[b]) * env * 0.62
		out[i] = clampf(sig, -1.0, 1.0)
	return out


func _gen_stone_stance() -> PackedFloat32Array:
	var dur: float = 0.255
	var n: int = _sample_count(dur)
	var out: PackedFloat32Array = PackedFloat32Array()
	out.resize(n)
	var phase_sub: float = 0.0
	var phase_res1: float = 0.0
	var phase_res2: float = 0.0
	for i: int in range(n):
		var t: float = float(i) / float(MIX_RATE)
		var u: float = t / dur
		phase_sub += lerpf(115.0, 48.0, sqrt(u)) / float(MIX_RATE)
		phase_res1 += 280.0 / float(MIX_RATE)
		phase_res2 += 420.0 / float(MIX_RATE)
		var sub_env: float = _envelope_attack_decay(t, dur, 0.005)
		var res_env: float = _envelope_attack_decay(t, 0.18, 0.004)
		var sig: float = (
			sin(TAU * phase_sub) * sub_env * 0.78
			+ (_tri_wave(phase_res1) * 0.24 + sin(TAU * phase_res2) * 0.16) * res_env
		)
		out[i] = clampf(sig, -1.0, 1.0)
	return out


func _gen_headbutt() -> PackedFloat32Array:
	var dur: float = 0.245
	var n: int = _sample_count(dur)
	var out: PackedFloat32Array = PackedFloat32Array()
	out.resize(n)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 1009
	var phase_thud: float = 0.0
	var phase_knock: float = 0.0
	var phase_bell1: float = 0.0
	var phase_bell2: float = 0.0
	var noise_lp: float = 0.0
	for i: int in range(n):
		var t: float = float(i) / float(MIX_RATE)
		var sig: float = 0.0
		# Тяжёлый глухой удар лбом + короткий хруст столкновения.
		if t < 0.14:
			var u: float = t / 0.14
			phase_thud += lerpf(162.0, 42.0, sqrt(u)) / float(MIX_RATE)
			phase_knock += lerpf(310.0, 170.0, u) / float(MIX_RATE)
			var thud_env: float = _envelope_attack_decay(t, 0.14, 0.003)
			var knock_env: float = _envelope_attack_decay(t, 0.065, 0.002)
			noise_lp = lerpf(noise_lp, rng.randf_range(-1.0, 1.0), 0.32)
			var slap_env: float = _envelope_attack_decay(t, 0.038, 0.002)
			sig += sin(TAU * phase_thud) * thud_env * 0.80
			sig += _tri_wave(phase_knock) * knock_env * 0.35
			sig += noise_lp * slap_env * 0.40
		# Комичный звон в голове после тарана.
		if t >= 0.045:
			var bt: float = t - 0.045
			var bdur: float = dur - 0.045
			phase_bell1 += 760.0 / float(MIX_RATE)
			phase_bell2 += 1145.0 / float(MIX_RATE)
			var bell_env: float = _envelope_attack_decay(bt, bdur, 0.005)
			sig += (sin(TAU * phase_bell1) * 0.24 + sin(TAU * phase_bell2) * 0.16) * bell_env
		out[i] = clampf(sig, -1.0, 1.0)
	return out


func _gen_ancestral_roast() -> PackedFloat32Array:
	var dur: float = 0.340
	var n: int = _sample_count(dur)
	var out: PackedFloat32Array = PackedFloat32Array()
	out.resize(n)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 1010
	var drum_starts: Array[float] = [0.0, 0.036, 0.072]
	var phase_horn1: float = 0.0
	var phase_horn2: float = 0.0
	var phase_horn3: float = 0.0
	var noise_lp: float = 0.0
	for i: int in range(n):
		var t: float = float(i) / float(MIX_RATE)
		var sig: float = 0.0
		# Короткая комичная барабанная дробь перед рёвом рога.
		noise_lp = lerpf(noise_lp, rng.randf_range(-1.0, 1.0), 0.45)
		for k: int in range(3):
			var dt: float = t - drum_starts[k]
			if dt >= 0.0 and dt < 0.032:
				var denv: float = _envelope_attack_decay(dt, 0.032, 0.002)
				var pitch: float = 190.0 + float(k) * 28.0
				sig += (sin(TAU * dt * pitch) * 0.42 + noise_lp * 0.38) * denv
		# Густой тавернский рог прожарки предков с вибрато.
		if t >= 0.100:
			var ht: float = t - 0.100
			var hdur: float = dur - 0.100
			var hu: float = clampf(ht / hdur, 0.0, 1.0)
			var base_f: float = lerpf(205.0, 232.0, minf(1.0, hu * 2.4))
			if hu > 0.45:
				base_f = lerpf(232.0, 212.0, (hu - 0.45) / 0.55)
			base_f += sin(TAU * ht * 14.0) * 4.5
			phase_horn1 += base_f / float(MIX_RATE)
			phase_horn2 += (base_f * 1.5) / float(MIX_RATE)
			phase_horn3 += (base_f * 2.0) / float(MIX_RATE)
			var henv: float = _envelope_attack_decay(ht, hdur, 0.014)
			var horn: float = (
				_soft_square(phase_horn1) * 0.46
				+ _tri_wave(phase_horn2) * 0.28
				+ sin(TAU * phase_horn3) * 0.20
			)
			sig += horn * henv * 0.82
		out[i] = clampf(sig, -1.0, 1.0)
	return out


func _gen_victory() -> PackedFloat32Array:
	var dur: float = 0.480
	var n: int = _sample_count(dur)
	var out: PackedFloat32Array = PackedFloat32Array()
	out.resize(n)
	# Арпеджио C5 -> E5 -> G5, затем короткий мажорный аккорд C5+E5+G5+C6.
	var note_starts: Array[float] = [0.0, 0.085, 0.170]
	var note_freqs: Array[float] = [523.25, 659.25, 783.99]
	var chord_freqs: Array[float] = [523.25, 659.25, 783.99, 1046.50]
	for i: int in range(n):
		var t: float = float(i) / float(MIX_RATE)
		var sig: float = 0.0
		for k: int in range(3):
			var nt: float = t - note_starts[k]
			if nt >= 0.0 and nt < 0.11:
				var env: float = _envelope_attack_decay(nt, 0.11, 0.006)
				sig += (_tri_wave(nt * note_freqs[k]) * 0.65 + _soft_square(nt * note_freqs[k]) * 0.20) * env * 0.55
		if t >= 0.245:
			var ct: float = t - 0.245
			var cdur: float = dur - 0.245
			var cenv: float = _envelope_attack_decay(ct, cdur, 0.008)
			var chord_sum: float = 0.0
			for f: float in chord_freqs:
				chord_sum += _tri_wave(ct * f) * 0.24
			sig += chord_sum * cenv * 0.85
		out[i] = clampf(sig, -1.0, 1.0)
	return out


func _gen_defeat() -> PackedFloat32Array:
	var dur: float = 0.480
	var n: int = _sample_count(dur)
	var out: PackedFloat32Array = PackedFloat32Array()
	out.resize(n)
	# Комичный нисходящий «грустный тромбон»: G4 -> F#4 -> F4 -> E4 с лёгким вибрато в конце.
	var starts: Array[float] = [0.0, 0.105, 0.210, 0.315]
	var durs: Array[float] = [0.100, 0.100, 0.100, 0.165]
	var freqs: Array[float] = [392.00, 369.99, 349.23, 329.63]
	var phases: Array[float] = [0.0, 0.0, 0.0, 0.0]
	for i: int in range(n):
		var t: float = float(i) / float(MIX_RATE)
		var sig: float = 0.0
		for k: int in range(4):
			var nt: float = t - starts[k]
			if nt >= 0.0 and nt < durs[k]:
				var freq: float = freqs[k]
				if k == 3:
					freq += sin(TAU * nt * 6.0) * 7.5
				phases[k] += freq / float(MIX_RATE)
				var env: float = _envelope_attack_decay(nt, durs[k], 0.008)
				sig += (_tri_wave(phases[k]) * 0.55 + _soft_square(phases[k]) * 0.25) * env * 0.65
		out[i] = clampf(sig, -1.0, 1.0)
	return out
