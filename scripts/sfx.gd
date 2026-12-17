class_name Sfx
extends Node
## Hiệu ứng âm thanh tự tạo bằng code (chuyển từ js/audio.js).
## Nhạc nền là nhạc gốc Survivor Boom (res://boomviet/audio/bgm, chép bằng tools/boomviet/build_level_music.py).
## Mỗi tiếng là các "giọng" (sóng sine/tam giác/vuông/răng cưa hoặc tiếng ồn) có độ to giảm dần, được tổng hợp sẵn thành đoạn WAV lúc mở game rồi phát lại.

const RATE := 22050.0
const BGM_DIR := "res://boomviet/audio/bgm/"
## nhạc theo chủ đề bản đồ (tên bản nhạc gốc)
const THEME_BGM := {"village": "village", "beach": "desert", "forest": "forest", "ice": "ice", "ship": "ocean",
	"candy": "cookie", "factory": "factory", "camp": "camp", "grave": "cemetery", "space": "space", "toy": "pangland",
	"sea": "aqua", "temple": "tomb", "sewer": "mine", "patrit": "patrit"}
const SETTINGS := "user://settings.json"

static var inst: Sfx
static var music_on := true
static var sfx_on := true

var pool := []          # các AudioStreamPlayer dùng xoay vòng
var next := 0
var cache := {}         # tên tiếng → AudioStreamWAV đã tổng hợp sẵn
var voices := []        # giọng của tiếng đang được tổng hợp
var bgm: AudioStreamPlayer     # nhạc nền (lặp)
var jingle_pl: AudioStreamPlayer   # nhạc thắng/thua/hoà (một lần)
var bgm_name := ""             # bản đang/được chọn phát (vẫn nhớ khi tắt nhạc)

## gọi một lần khi game khởi động
static func init(host: Node) -> void:
	var s = SaveData._read(SETTINGS, {})
	music_on = s.get("music", true)
	sfx_on = s.get("sfx", true)
	inst = Sfx.new()
	host.add_child(inst)

static func save_settings() -> void:
	var s: Dictionary = SaveData._read(SETTINGS, {})   # giữ các cài đặt khác (vd. FPS)
	s.merge({"music": music_on, "sfx": sfx_on}, true)
	SaveData._write(SETTINGS, s)

static func toggle_music() -> void:
	music_on = not music_on; save_settings()
	if inst == null: return
	if music_on: inst._start_bgm()
	else: inst.bgm.stop(); inst.jingle_pl.stop()

## chọn nhạc nền theo tên bản gốc (stagelogin, stagesquare, prepare, village…); cùng bản thì phát tiếp
static func music(name: String) -> void:
	if inst == null or name == inst.bgm_name and (inst.bgm.playing or not music_on): return
	inst.bgm_name = name
	inst._start_bgm()

## nhạc nền của chủ đề bản đồ
static func music_theme(theme_id: String) -> void:
	music(THEME_BGM.get(theme_id, "village"))

## nhạc kết quả trận (win / lose / draw): tắt nhạc nền, phát ntc_* của game gốc
static func jingle(kind: String) -> void:
	if inst == null: return
	inst.bgm.stop(); inst.bgm_name = ""
	if not music_on: return
	var st := _load_bgm("ntc_" + kind, false)
	if st == null: return
	inst.jingle_pl.stream = st
	inst.jingle_pl.play()

static func _load_bgm(name: String, loop: bool) -> AudioStream:
	var path := BGM_DIR + name + ".ogg"
	if not ResourceLoader.exists(path): return null
	var st: AudioStream = load(path)
	if st is AudioStreamOggVorbis: st.loop = loop
	return st

func _start_bgm() -> void:
	bgm.stop()
	if not music_on or bgm_name == "": return
	jingle_pl.stop()
	var st := _load_bgm(bgm_name, true)
	if st == null: return
	bgm.stream = st
	bgm.play()
static func toggle_sfx() -> void: sfx_on = not sfx_on; save_settings()

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in 14:
		var pl := AudioStreamPlayer.new()
		pl.volume_db = -2
		add_child(pl)
		pool.append(pl)
	# tổng hợp sẵn mọi tiếng một lần (vài chục ms lúc mở game) để lúc chơi chỉ phát lại
	for n in ["place", "explode", "pickup", "trapped", "pop", "rescue", "shield", "tick", "go", "win", "lose", "click", "buy", "error", "whoosh"]:
		cache[n] = _render(n)
	bgm = AudioStreamPlayer.new()
	bgm.volume_db = -8
	add_child(bgm)
	jingle_pl = AudioStreamPlayer.new()
	jingle_pl.volume_db = -4
	add_child(jingle_pl)

## tiếng đơn: kind sine/triangle/square/saw; slide = đổi tần số (Hz) trong suốt tiếng
func tone(f: float, dur: float, kind := "sine", vol := 0.12, slide := 0.0, delay := 0.0) -> void:
	voices.append({"kind": kind, "f": f, "f2": max(30.0, f + slide), "dur": dur, "vol": vol, "delay": delay})

## tiếng ồn qua bộ lọc thấp (nổ, vỡ bóng); freq càng cao càng "xè"
func noise(dur: float, vol := 0.25, freq := 900.0, delay := 0.0) -> void:
	voices.append({"kind": "noise", "f": freq, "f2": 120.0, "dur": dur, "vol": vol, "delay": delay})

## phát một hiệu ứng theo tên (giống bản web)
## tiếng của biểu cảm gốc (boomviet/audio/emote/<mã>.ogg, do build_emote.py chép sang)
static func play_emote(code: String) -> void:
	var p := "res://boomviet/audio/emote/%s.ogg" % code
	if inst == null or not sfx_on or not ResourceLoader.exists(p): return
	inst._play_stream(load(p))

static func play(name: String) -> void:
	if inst == null or not sfx_on or not inst.cache.has(name): return
	inst._play_stream(inst.cache[name])

func _play_stream(st: AudioStream) -> void:
	var pl: AudioStreamPlayer = pool[next]
	next = (next + 1) % pool.size()
	pl.stream = st
	pl.play()

## công thức của từng tiếng (giữ như js/audio.js)
func _render(name: String) -> AudioStreamWAV:
	voices = []
	match name:
		"place": tone(260, 0.12, "triangle", 0.18, -120)
		"explode": noise(0.45, 0.3, 1400); tone(140, 0.25, "sine", 0.2, -80)
		"pickup": tone(660, 0.07, "square", 0.06); tone(990, 0.1, "square", 0.06, 0, 0.07)
		"trapped": tone(500, 0.35, "sine", 0.14, 400)
		"pop": noise(0.15, 0.25, 3000); tone(900, 0.12, "triangle", 0.12, -600)
		"rescue":
			for i in 3: tone([523, 659, 784][i], 0.12, "triangle", 0.12, 0, i * 0.07)
		"shield": tone(300, 0.3, "saw", 0.06, 500)
		"tick": tone(880, 0.08, "square", 0.07)
		"go": tone(1175, 0.3, "square", 0.08)
		"win":
			var n := [523, 659, 784, 1047, 784, 1047]
			for i in n.size(): tone(n[i], 0.18, "triangle", 0.13, 0, i * 0.12)
		"lose":
			var n := [392, 349, 311, 262]
			for i in n.size(): tone(n[i], 0.25, "triangle", 0.12, 0, i * 0.18)
		"click": tone(700, 0.05, "sine", 0.08)
		"buy": tone(880, 0.08, "triangle", 0.1); tone(1175, 0.1, "triangle", 0.1, 0, 0.09)
		"error": tone(180, 0.18, "square", 0.08)
		"whoosh": noise(0.4, 0.12, 2400); tone(300, 0.35, "sine", 0.06, 500)
	return _bake()

## trộn các giọng hiện có thành một đoạn WAV 16-bit mono
func _bake() -> AudioStreamWAV:
	var total := 0.0
	for vo in voices: total = max(total, vo.delay + vo.dur)
	var n := int(total * RATE) + 1
	var mix := PackedFloat32Array()
	mix.resize(n)
	for vo in voices:
		var start := int(vo.delay * RATE)
		var cnt := int(vo.dur * RATE)
		var phase := 0.0
		var lp := 0.0
		var f0: float = vo.f
		var ratio: float = vo.f2 / vo.f
		var vol: float = vo.vol
		var decay := 0.0001 / vol
		var kind: String = vo.kind
		for i in cnt:
			var k := float(i) / cnt
			var f := f0 * pow(ratio, k)          # trượt tần số kiểu hàm mũ
			var env := vol * pow(decay, k)       # nhỏ dần về 0
			var x := 0.0
			if kind == "noise":
				var a: float = min(1.0, f / RATE * TAU)   # bộ lọc thấp một cực
				lp += (randf() * 2.0 - 1.0 - lp) * a
				x = lp * 1.6
			else:
				if kind == "sine": x = sin(phase * TAU)
				elif kind == "triangle": x = 4.0 * abs(phase - 0.5) - 1.0
				elif kind == "square": x = 1.0 if phase < 0.5 else -1.0
				else: x = 2.0 * phase - 1.0
				phase = fmod(phase + f / RATE, 1.0)
			mix[start + i] += x * env
	var bytes := PackedByteArray()
	bytes.resize(n * 2)
	for i in n: bytes.encode_s16(i * 2, int(clamp(mix[i], -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = int(RATE)
	w.stereo = false
	w.data = bytes
	return w
