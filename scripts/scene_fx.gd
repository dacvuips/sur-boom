class_name SceneFx
extends Control
## Chuyển cảnh kiểu bong bóng nước (giống js/transition.js): bong bóng phủ kín → màn che có linh vật,
## và nhãn (không vẽ nhân vật của người chơi) → đổi màn (swap) → bong bóng tan ra.

static var KINDS := {
	"battle": ["BATTLE!", Color("#1d4ed8"), Color("#f59e0b")],
	"lobby": ["BACK TO LOBBY", Color("#0e7490"), Color("#22d3ee")],
	"room": ["ENTERING ROOM", Color("#6d28d9"), Color("#f472b6")],
	"result": ["MATCH OVER", Color("#9a3412"), Color("#fbbf24")],
}
const COVER := 0.45
const HOLD := 0.6
const REVEAL := 0.5

static var busy := false

var kind := "battle"
var swap: Callable
var char_id := "giot"
var equip := {}            # đồ đang mặc (hồ sơ người chơi) để màn che vẽ đúng hình player
var t := 0.0
var swapped := false
var blobs := []

## chạy chuyển cảnh trên host (thường là node gốc của game); swap được gọi khi màn hình đã bị che kín
static func play(host: Node, k: String, swap_fn: Callable, ch := "giot", eq := {}) -> void:
	if busy or host == null or not host.is_inside_tree():
		swap_fn.call(); return
	var fx := SceneFx.new()
	fx.kind = k
	fx.swap = swap_fn
	fx.char_id = ch
	fx.equip = eq
	host.add_child(fx)

func _ready() -> void:
	busy = true
	Sfx.play("whoosh")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 100
	var vs := get_viewport_rect().size
	for i in 26:
		blobs.append({"p": Vector2(randf() * vs.x, randf() * vs.y), "r": vs.length() * randf_range(0.16, 0.3), "d": randf() * 0.18})

func _process(dt: float) -> void:
	t += dt
	if not swapped and t >= COVER:
		swapped = true
		swap.call()
		move_to_front()
	if t >= COVER + HOLD + REVEAL:
		busy = false
		queue_free()
	queue_redraw()

func _draw() -> void:
	var vs := get_viewport_rect().size
	var info: Array = KINDS.get(kind, KINDS.battle)
	var c1: Color = info[1]
	var c2: Color = info[2]
	# độ phủ 0 → 1 → 0
	var k := 1.0
	if t < COVER: k = t / COVER
	elif t > COVER + HOLD: k = 1.0 - (t - COVER - HOLD) / REVEAL
	k = clamp(k, 0.0, 1.0)
	for b in blobs:
		var e: float = clamp((k * (1.0 + b.d) - b.d), 0.0, 1.0)
		e = e * e * (3 - 2 * e)
		if e <= 0: continue
		draw_circle(b.p, b.r * e, c1.lerp(c2, 0.15))
		draw_circle(b.p + Vector2(-b.r * 0.3, -b.r * 0.3) * e, b.r * 0.25 * e, Color(1, 1, 1, 0.12))
	if k < 0.98: return
	# màn che: linh vật + nhân vật + nhãn
	var now := float(Time.get_ticks_msec())
	var ht := t - COVER
	draw_rect(Rect2(Vector2.ZERO, vs), c1)
	for i in 14:
		var y := fmod(i * 97.0 + ht * 120.0 * (1 + i % 3), vs.y + 60) - 30
		draw_circle(Vector2(fmod(i * 173.0, vs.x), vs.y - y), 6 + i % 5 * 3, Color(1, 1, 1, 0.12))
	var mascot := Shop.tex("ui/login/login_mascot_waterbomb.webp")
	var bounce = -abs(sin(ht * 7)) * 14
	if mascot:
		var h := vs.y * 0.42
		var w = h * mascot.get_width() / mascot.get_height()
		draw_texture_rect(mascot, Rect2(vs.x / 2 - w / 2, vs.y * 0.22 + bounce, w, h), false)   # không vẽ player: linh vật đứng giữa
	var props := ["bomb", "star", "bell", "paw"]
	for i in props.size():
		var pt := Shop.tex("ui/transition/transition_prop_%s.webp" % props[i])
		if pt == null: continue
		var a := ht * 1.6 + i * TAU / 4
		var pos := Vector2(vs.x / 2, vs.y * 0.45) + Vector2(cos(a) * vs.x * 0.33, sin(a) * vs.y * 0.3)
		draw_texture_rect(pt, Rect2(pos - Vector2(36, 36), Vector2(72, 72)), false)
	# nhãn
	var font := get_theme_default_font()
	var label: String = info[0]
	var fs := 46
	var tw := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var r := Rect2(vs.x / 2 - tw / 2 - 40, vs.y * 0.76, tw + 80, 74)
	var sb := UI.style(c2, Color.WHITE, 37, 4, 0)
	draw_style_box(sb, r)
	draw_string_outline(font, Vector2(r.position.x + 40, r.position.y + 54), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 8, c1.darkened(0.4))
	draw_string(font, Vector2(r.position.x + 40, r.position.y + 54), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)
	if now < 0: pass
