class_name MatchView
extends Node2D
## Màn trận đấu: vẽ bản đồ bằng _draw() (chuyển từ phần canvas của js/game.js), nhận phím, cột thông tin bên phải.

signal exit_requested
signal restart_requested
## main gán: res → {"text": dòng thưởng, "rows": {id người chơi: {exp, coins}}}
var reward_fn: Callable
var bag_fn: Callable     # (mã) → trừ 1 món trong túi đồ khi người chơi dùng ở thanh vật phẩm
var bag_gain_fn: Callable   # (mã) → cộng 1 món vào túi đồ khi người chơi nhặt món túi đồ dưới sàn
var kill_reward_fn: Callable   # (n) → cộng n 💧 ngay khi người chơi hạ được một đối thủ

const T := MatchEngine.T
const W := Maps.COLS * T
const H := Maps.ROWS * T
const A := "res://assets/"
# khung trái bóng trong dải ảnh: 0 bè ngang, 1 dài ra, 2 tròn — nhịp đều 455ms/khung
const ITEM_IMG := {
	"bomb": "items/bubble.png", "fire": "items/damage.png", "speed": "items/item_050.png", "maxfire": "items/item_056.png",
	"needle": "modes/item_push_pin.webp", "shield": "items/item_shield.webp", "cure": "modes/item_antidote.webp",
	"ultra_potion": "tpoison/gremlin.webp", "red_devil": "tpoison/devil.webp",
	"mount_slow_turtle": "tpoison/Gift8.webp", "mount_turtle": "tpoison/pirateTurtle.webp",
	"mount_owl": "tpoison/Gift7.webp", "mount_ufo": "tpoison/Gift9.webp",
	"punch": "items/item_051.png", "scanner": "ui/bagitems/scanner.png", "dart": "ui/bagitems/dart.png", "spring": "ui/bagitems/spring.png",
}
const ITEM_SHEET := {
	"mount_slow_turtle": [3, 1], "mount_turtle": [3, 1], "mount_owl": [3, 1], "mount_ufo": [3, 1],
}
const MOUNT_SPR := {
	"slow_turtle": {"src": "tpoison/SlowTurtle.webp", "cols": 2, "rows": 4, "down": 0, "left": 1, "right": 2, "up": 3, "size": 38.0},
	"turtle": {"src": "tpoison/MountTurtle.webp", "cols": 2, "rows": 4, "down": 0, "left": 1, "right": 2, "up": 3, "size": 40.0},
	"owl": {"src": "tpoison/Owl.webp", "cols": 2, "rows": 4, "down": 0, "left": 1, "right": 2, "up": 3, "size": 35.0},
	"ufo": {"src": "tpoison/FastUFO.webp", "cols": 2, "rows": 4, "down": 0, "left": 1, "right": 2, "up": 3, "size": 42.0},
}
# quái: ảnh 4×4 khung; hướng → [hàng, lật ngang]
const MONSTER_SPR := {
	"slime": {"src": "monsters/minion_slime_tier1_a.png", "down": [0, false], "up": [1, false], "right": [2, false], "left": [2, true], "hurt": [3, false], "size": 58.0, "ms": 180.0, "foot": 0.90},
	"bat": {"src": "monsters/minion_bat.png", "down": [0, false], "up": [1, false], "right": [2, false], "left": [2, true], "hurt": [3, false], "size": 52.0, "ms": 110.0, "foot": 0.88},
	"crab": {"src": "monsters/minion_starfish_pink.png", "down": [1, false], "up": [1, false], "right": [0, false], "left": [0, true], "hurt": [2, false], "size": 46.0, "ms": 200.0, "foot": 0.84},
	"boss": {"src": "monsters/boss_octopus_move.png", "down": [0, false], "up": [1, false], "right": [2, false], "left": [3, false], "size": 96.0, "ms": 160.0, "foot": 0.85},
}
## thú cưỡi → ảnh gốc Ship/ShipXX-<Hướng>
const ORIG_SHIP := {"ufo": "Ship00", "owl": "Ship01", "turtle": "Ship02", "slow_turtle": "Ship02"}
## đầu trận (đếm ngược): nhân vật diễn động tác Start gốc (xoay một vòng rồi chớp chớp) rồi mới vào trận
const COUNTDOWN := 3.2
## nhân vật đang diễn biểu cảm gốc → opts cho CharArt
func _emote_anim(p: Dictionary) -> Dictionary:
	var e: Dictionary = emotes.get(p.id, {})
	if not e.has("key") or p.state != "ALIVE" or p.moving or eng.phase == "countdown": return {}
	return {"emote": {"key": e.key, "t": e.age}}

func _start_anim() -> Dictionary:
	if eng.phase != "countdown": return {}
	return {"anim": "Start", "anim_t": COUNTDOWN - eng.countdown, "loop": false}

## bóng đổ gốc Shadow/Shadow khung 0 (32×15, nằm sát đáy ô); c = tâm ô, k = tỉ lệ
const FOOT_Y := 17.0
## khung bóng gốc theo vật: 0 nhân vật, 4 quả bóng nước (lệch trái), 7 vật phẩm (nhỏ, giữa ô)
const SHADOW_BOMB := 4
const SHADOW_ITEM := 7
## vẽ khung bóng gốc đúng điểm neo gốc của nó trong ô (pos = góc trên-trái ô)
## k: co dãn quanh tâm bóng (theo nhịp nhún của bóng nước / độ nảy của vật phẩm)
func _shadow_f(pos: Vector2, frame: int, alpha := 1.0, k := Vector2.ONE) -> void:
	var sp := OrigArt.sprite("fx", "Shadow/Shadow")
	if sp.is_empty() or frame >= sp.f.size():
		ellipse(pos + Vector2(20, 33), 14 * k.x, 5 * k.y, Color(0, 0, 0, 0.3 * alpha)); return
	var f: Array = sp.f[frame]
	var mid := pos + Vector2(f[5] + f[3] * 0.5, f[6] + f[4] * 0.5)
	draw_set_transform(mid, 0, k)
	OrigArt.draw(self, "fx", "Shadow/Shadow", frame, -Vector2(f[5] + f[3] * 0.5, f[6] + f[4] * 0.5), Color(1, 1, 1, SHADOW_A * alpha))
	draw_set_transform_matrix(Transform2D.IDENTITY)

## ảnh bóng gốc là khối đen đặc; game gốc vẽ bán trong suốt
const SHADOW_A := 0.35
func _shadow(c: Vector2, k: float, alpha: float) -> void:
	if OrigArt.has_sprite("fx", "Shadow/Shadow"):
		var f: Array = OrigArt.sprite("fx", "Shadow/Shadow").f[0]
		var mid := Vector2(f[5] + f[3] * 0.5, f[6] + f[4] * 0.5)   # tâm bóng trong ô 40×40
		OrigArt.draw(self, "fx", "Shadow/Shadow", 0, c + (mid - Vector2(20, 20)) - mid * k, Color(1, 1, 1, SHADOW_A * alpha), k)
	else:
		ellipse(c + Vector2(0, 13), 15 * k, 6 * k, Color(0, 0, 0, 0.3 * alpha))

## mũi tên đỏ lớn đầu trận: suốt lúc đếm ngược + 2 giây đầu, mờ dần 0,4 giây cuối
const ARROW_CELL := Vector2(68, 101)   # ô mỗi khung của start_indicator.png (điểm ảnh gốc; ảnh là bản HD ×2)
const ARROW_SCALE := 0.8
const ARROW_FRAME := 0.066             # giây mỗi khung (dữ liệu gốc ghi delay 0 → game tự điều nhịp)
const ARROW_PLAY := 2.0
## mũi tên lớn trên đầu: xanh dương = mình, xanh lá = đồng đội. tip = mũi nhọn (chĩa xuống), nhún nhẹ
const HEAD_ME := Color("#3b82f6")
const HEAD_MATE := Color("#22c55e")
## up = true: mũi tên nằm dưới chân chĩa lên (nhân vật sát mép trên, không còn chỗ trên đầu)
static func draw_head_arrow(ci: CanvasItem, tip: Vector2, col: Color, now_ms: float, s := 1.0, up := false) -> void:
	var fy := -1.0 if up else 1.0
	tip.y -= absf(sin(now_ms / 260.0)) * 4.0 * s * fy
	var pts := PackedVector2Array([Vector2(0, 0), Vector2(-11, -11), Vector2(-5, -11), Vector2(-5, -22), Vector2(5, -22), Vector2(5, -11), Vector2(11, -11)])
	for i in pts.size(): pts[i] = tip + Vector2(pts[i].x, pts[i].y * fy) * s
	ci.draw_colored_polygon(pts, col)
	var ol := pts.duplicate()
	ol.append(pts[0])
	ci.draw_polyline(ol, Color(0.05, 0.08, 0.2, 0.95), 2.0 * s, true)
	# vệt sáng bên trái thân cho có khối
	ci.draw_line(tip + Vector2(-3, -20 * fy) * s, tip + Vector2(-3, -12 * fy) * s, col.lerp(Color.WHITE, 0.55), 1.6 * s)
	ci.draw_line(tip + Vector2(-8, -10 * fy) * s, tip + Vector2(-2, -4 * fy) * s, col.lerp(Color.WHITE, 0.55), 1.6 * s)

func _big_arrow_alpha() -> float:
	if eng.phase == "countdown": return 1.0
	if eng.phase != "play": return 0.0
	return clampf((ARROW_PLAY - eng.elapsed) / 0.4, 0.0, 1.0)

## Bubble00: 4 tick mỗi khung (theo dữ liệu gốc)
const BUBBLE_FRAME := 4.0 / OrigArt.TPS

## thời điểm ẩn nhân vật đã vỡ bóng: hết động tác Die gốc (≈3 giây), nhân vật cũ 1.4 giây
func _dead_hide_time(p: Dictionary) -> float:
	var oid := CharArt.orig_id(p.char, {"zombie": p.zombie})
	return maxf(1.4, OrigArt.anim_length(oid, "Die")) if oid != "" else 1.4

const FLAME_ANG := {"down": 0.0, "left": PI / 2, "up": PI, "right": -PI / 2}
const KEY_DIR := {KEY_UP: "up", KEY_W: "up", KEY_DOWN: "down", KEY_S: "down", KEY_LEFT: "left", KEY_A: "left", KEY_RIGHT: "right", KEY_D: "right"}

var eng: MatchEngine
var config: Dictionary
var me_id := 0
var theme: Dictionary
var tiles: Dictionary
var otiles: Dictionary      # ảnh gốc Survivor Boom của chủ đề (Maps.ORIG), {} = dùng ảnh cũ
var oset := ""              # "map/TileXX"
var breaking := []          # hộp gốc đang chạy hoạt cảnh vỡ: {c, r, name, t}
var pets := {}              # id người chơi → thú cưng đi theo {pid, pos, dir, moving, trail}
var pet_win := []           # các đội thắng (thú cưng diễn Win khi hết trận)
var trails := []            # dấu vệt sàn (FloorEffect) đang mờ dần {bid, dir, pos, t}
var trail_run := {}         # id người chơi → {cell: ô đang đứng, n: bộ đếm dấu sàn}
var font: Font
var paused := false
var menu_btn: Button
var pad: TouchPad          # joystick + nút đặt bóng + 3 ô vật phẩm
var fx := []          # hạt nước, mảnh hộp
var floats := []      # chữ bay
var banner := {"text": "", "t": 0.0, "img": null}
var held_dirs := []   # hướng đang giữ, phím bấm sau được ưu tiên
var _tex := {}
var hud: Control
var hud_labels := {}
var log_lines := []
var result_panel: Control

## sự kiện trận → tiếng (nhặt đồ chỉ kêu khi là người chơi)
const SOUND := {"place": "place", "explode": "explode", "bigboom": "explode", "pickup": "pickup", "trapped": "trapped", "pop": "pop",
	"rescue": "rescue", "needle": "rescue", "shield": "shield", "tick": "tick", "go": "go", "respawn": "pickup", "stageclear": "win", "levelup": "rescue",
	"bag": "whoosh", "trapstep": "trapped"}

## Siêu Cấp: {round, score[đỏ, xanh]}; null với chế độ khác
var series = null

func setup(cfg: Dictionary, f: Font) -> void:
	config = cfg
	font = f
	if cfg.mode == "super_cup": series = {"round": 1, "score": [0, 0]}
	_new_round()
	_build_hud()
	hud.visible = false   # bảng thông tin ẩn, bấm nút ☰ (hoặc phím Tab) để mở như popup bên phải
	menu_btn = Button.new()
	menu_btn.text = "☰"
	menu_btn.focus_mode = Control.FOCUS_NONE
	menu_btn.theme = UI.make_theme()
	menu_btn.size = Vector2(40, 34)
	menu_btn.add_theme_font_size_override("font_size", 20)
	menu_btn.tooltip_text = Lang.t("Scoreboard (Tab)")
	menu_btn.pressed.connect(toggle_hud)
	add_child(menu_btn)
	pad = TouchPad.new(self)
	pad.size = Vector2(W, H)
	pad.map_w = W
	add_child(pad)
	move_child(pad, hud.get_index())   # popup và nút ☰ nằm trên nút điều khiển
	alt_layer = Control.new()   # bảng vật phẩm (Alt) vẽ trên các nút cảm ứng
	alt_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	alt_layer.draw.connect(func(): if alt_board.open: _draw_alt_board(Time.get_ticks_msec()))
	add_child(alt_layer)
	move_child(alt_layer, hud.get_index())
	add_log(Lang.t("Welcome to %s! Press Enter to chat.") % eng.mode.title)

## tạo trận mới (hiệp sau của Siêu Cấp đổi bản đồ ngẫu nhiên)
func _new_round() -> void:
	var cfg := config.duplicate()
	if series != null and series.round > 1: cfg.map_id = Maps.MAPS.pick_random().id
	eng = MatchEngine.new(cfg)
	emotes.clear()
	pets.clear(); pet_win = []; trails.clear(); trail_run.clear()
	_set_theme()
	if series != null and series.round > 1:
		show_banner(Lang.t("ROUND %d") % series.round, 2)
		add_log(Lang.t("⚔️ Round %d — %s") % [series.round, eng.map.name])

func _set_theme() -> void:
	theme = Maps.theme_by_id(eng.map.theme)
	tiles = Maps.tileset(theme.id)
	otiles = Maps.orig_tiles(theme.id)
	oset = "map/" + otiles.set if not otiles.is_empty() else ""
	if eng.mode.id == "boss_hunt" and eng.stage == 3: Sfx.music("boss")   # màn Đại Boss
	else: Sfx.music_theme(theme.id)
	breaking.clear()
	pushing.clear()

## hết một hiệp: chưa đủ 2 thắng thì nghỉ 3 giây rồi sang hiệp sau
func _round_over(res: Dictionary) -> void:
	if series == null: return _show_result(res)
	var drawn: bool = res.get("draw", false) or res.get("winners", []).is_empty()
	if not drawn: series.score[res.winners[0]] += 1
	var a: int = series.score[0]
	var b: int = series.score[1]
	if a >= 2 or b >= 2 or series.round >= 3:
		var fin := {"draw": true, "winners": [], "reason": Lang.t("FINAL DRAW %d - %d") % [a, b]} if a == b else \
			{"winners": [0 if a > b else 1], "reason": Lang.t("%s WINS THE MATCH %d - %d") % [Lang.t("RED TEAM") if a > b else Lang.t("BLUE TEAM"), max(a, b), min(a, b)]}
		return _show_result(fin)
	Sfx.jingle("draw" if drawn else ("win" if res.winners.has(me().team) else "lose"))
	add_log(Lang.t("🏁 End of round %d: %s (Red %d - %d Blue)") % [series.round, res.get("reason", ""), a, b])
	round_card = {"t": 3.0, "title": Lang.t("END OF ROUND %d") % series.round, "reason": res.get("reason", ""), "score": [a, b]}
	var r = series
	get_tree().create_timer(3.0).timeout.connect(func():
		if not is_instance_valid(self) or not is_same(series, r): return
		round_card = {}
		series.round += 1
		_new_round())

var round_card := {}

# ---------------------------------------------------------------- biểu cảm + chat
static var BOT_TALK := ["Hehe ✌️", "Dodge!", "Save me 😭", "Don't run!", "Nice balloon!", "GG", "Come here 😎", "Ui da!"]
var emotes := {}            # id người chơi → {id biểu cảm, t còn lại, key hoạt cảnh gốc, age đã diễn}
var chat_box: LineEdit

## biểu cảm: nhân vật gốc diễn hoạt cảnh gốc (đứng yên mới diễn, chạy là dừng); thiếu ảnh gốc thì hiện bong bóng icon
func set_emote(p: Dictionary, id: String, sec := 2.2) -> void:
	if p.state == "DEAD": return
	var oid := CharArt.orig_id(p.char, {"zombie": p.zombie}) if id != Emotes.CHAT else ""
	var key := OrigArt.emote_key(oid, id) if oid != "" else ""
	if key != "" and p.state == "ALIVE":
		emotes[p.id] = {"id": id, "t": OrigArt.emote_len(key), "key": key, "age": 0.0}
		if OrigArt.emote_has_sound(id): Sfx.play_emote(id)
	else:
		emotes[p.id] = {"id": id, "t": sec}

## biểu cảm dành cho phím 9 / nút ★ (món Biểu Cảm đang dùng trong bộ đồ)
func _bought_emote(p: Dictionary) -> String: return Shop.emote_of(p.get("outfit", {}))

func _update_emotes(dt: float) -> void:
	for q in eng.players:
		if not emotes.has(q.id): continue
		var e: Dictionary = emotes[q.id]
		e.t -= dt
		e.age = e.get("age", 0.0) + dt
		# đang diễn mà chạy / bị nhốt / vỡ bóng → thôi diễn
		if e.t <= 0 or (e.has("key") and (q.moving or q.state != "ALIVE")): emotes.erase(q.id)
	if eng.phase != "playing": return
	for b in eng.players:   # máy thỉnh thoảng biểu cảm cho vui
		if b.bot and b.state == "ALIVE" and not b.moving and randf() < dt * 0.03:
			var pool: Array = Emotes.LIST.map(func(x): return x.id)
			if _bought_emote(b) != "": pool.append(_bought_emote(b))
			set_emote(b, pool.pick_random())

func _draw_emotes() -> void:
	for p in eng.players:
		if not emotes.has(p.id) or (p.state == "DEAD" and p.dead_timer > _dead_hide_time(p)): continue
		var e: Dictionary = emotes[p.id]
		if e.has("key"): continue   # nhân vật đang tự diễn, không cần bong bóng
		var a: float = min(1.0, e.t * 3.0)
		var c := Vector2(min(p.x + 22, W - 22), max(p.y - 62, 18.0))
		draw_style_box(UI.style(Color(1, 1, 1, 0.95 * a), Color(0.2, 0.4, 0.8, a), 12, 2, 0), Rect2(c - Vector2(19, 17), Vector2(38, 34)))
		draw_colored_polygon(PackedVector2Array([c + Vector2(-10, 15), c + Vector2(-2, 15), c + Vector2(-14, 25)]), Color(1, 1, 1, 0.95 * a))
		Emotes.draw(self, e.id, c, 13, a)

func open_chat() -> void:
	held_dirs.clear()
	if not hud.visible: toggle_hud()
	chat_box.grab_focus()

func _send_chat(t: String) -> void:
	chat_box.text = ""
	chat_box.release_focus()
	t = t.strip_edges()
	if t == "": return
	add_log("💬 %s: %s" % [me().name, t])
	set_emote(me(), Emotes.CHAT, 1.5)
	var bots := eng.players.filter(func(q): return q.bot and q.state != "DEAD")
	if not bots.is_empty() and randf() < 0.6:
		get_tree().create_timer(randf_range(0.6, 1.5)).timeout.connect(func():
			if not is_instance_valid(self): return
			var b: Dictionary = bots.pick_random()
			add_log("💬 %s: %s" % [b.name, BOT_TALK.pick_random()])
			set_emote(b, Emotes.CHAT, 1.5))

func tex(path: String) -> Texture2D:
	if not _tex.has(path):
		_tex[path] = load(A + path) if ResourceLoader.exists(A + path) else null
	return _tex[path]

func me() -> Dictionary: return eng.players[me_id]

# ================================================================ bảng vật phẩm (Alt) — như game gốc
## lưới 5×5 (ảnh V/Etc/ItemBox: 5 khung 224×224, ô 36px bước 40 từ 14), ô giữa = X (đóng)
## ô 1–4 vòng trong (trên, trái, dưới, phải), ô 5–8 vòng ngoài; 4 khối góc = ô mở rộng 9–24
## phím: mũi tên chọn ô · Enter/Alt chọn (làm món Ctrl) · Ctrl/Space chọn + dùng · Esc đóng
const ALT_MAIN := [Vector2i(2, 1), Vector2i(1, 2), Vector2i(2, 3), Vector2i(3, 2), Vector2i(2, 0), Vector2i(0, 2), Vector2i(2, 4), Vector2i(4, 2)]
const ALT_BLOCK := [Vector2i(0, 0), Vector2i(3, 0), Vector2i(0, 3), Vector2i(3, 3)]
const ALT_SCALE := 0.8
var debug_cells := Rect2i()   # bài test: vẽ khung ô để so vị trí
var alt_layer: Control
var alt_board := {"open": false, "cur": Vector2i(2, 2), "anchor": null}   # anchor: tâm bảng (toạ độ bản đồ) khi bật từ ô vàng
const ALT_BG_ALPHA := 0.6   # nền bảng hơi trong suốt

## khối mở rộng đã mở (hồ sơ người chơi gửi vào trận)
func _alt_ext_open(b: int) -> bool:
	var ext: Array = me().get("ext_blocks", [])
	return ext.has(b) or ext.has(float(b))

## ô lưới → chỉ số ô vật phẩm (-1 = ô X giữa, -2 = ô khoá)
func alt_slot_at(g: Vector2i) -> int:
	if g == Vector2i(2, 2): return -1
	var m := ALT_MAIN.find(g)
	if m >= 0: return m
	for b in 4:
		var d: Vector2i = g - ALT_BLOCK[b]
		if d.x >= 0 and d.x < 2 and d.y >= 0 and d.y < 2:
			return BagItems.BAR_SIZE + b * BagItems.EXT_PER_BLOCK + d.y * 2 + d.x if _alt_ext_open(b) else -2
	return -2

func alt_cell_of(i: int) -> Vector2i:
	if i < BagItems.BAR_SIZE: return ALT_MAIN[i]
	var b := BagItems.block_of(i)
	var j: int = (i - BagItems.BAR_SIZE) % BagItems.EXT_PER_BLOCK
	return ALT_BLOCK[b] + Vector2i(j % 2, j / 2)

func alt_open() -> void:
	if eng.phase == "over": return
	var p := me()
	alt_board.open = true
	alt_board.anchor = null
	alt_board.cur = alt_cell_of(eng.sel_slot(p)) if not p.bar.is_empty() else Vector2i(2, 2)
	held_dirs.clear()
	Sfx.play("click")

func alt_close() -> void: alt_board.open = false

## bản điện thoại: bảng bật ra từ ô vàng (tâm bảng = ô X nằm ngay dưới ngón tay)
func alt_open_at(center: Vector2) -> void:
	alt_open()
	alt_board.anchor = center
	alt_board.cur = Vector2i(2, 2)

## ngón tay đang kéo trên bảng: con trỏ theo ô dưới ngón (ô khoá thì giữ nguyên); trả về ô hay -3 nếu ngoài bảng
func alt_hover(map_pos: Vector2) -> int:
	for y in 5:
		for x in 5:
			var g := Vector2i(x, y)
			if alt_cell_rect(g).grow(4 * ALT_SCALE).has_point(map_pos):
				var i := alt_slot_at(g)
				if i != -2 and g != alt_board.cur: alt_board.cur = g; Sfx.play("click")
				return i
	return -3

## Alt bắt ở _input (trước giao diện) để nút đang giữ focus / hệ điều hành không nuốt mất phím:
## bảng đóng → mở; bảng mở → chọn ô dưới con trỏ (như game gốc "Enter/Alt chọn")
func _input(event: InputEvent) -> void:
	if not (event is InputEventKey) or event.echo or not event.pressed: return
	if event.keycode != KEY_ALT and event.physical_keycode != KEY_ALT: return
	if paused or eng.phase == "over" or (chat_box != null and chat_box.has_focus()): return
	alt_toggle()
	get_viewport().set_input_as_handled()

func alt_toggle() -> void:
	if alt_board.open: alt_pick(false)
	else: alt_open()

## chọn ô dưới con trỏ: làm món Ctrl (use = dùng luôn); ô X thì chỉ đóng
func alt_pick(use: bool) -> void:
	var i := alt_slot_at(alt_board.cur)
	alt_close()
	if i < 0: return
	var p := me()
	if eng.bag_count(p, p.bar[i]) <= 0: Sfx.play("error"); return
	p.sel = i
	if use: p.input.bag = i
	Sfx.play("click")

## phím khi bảng đang mở; true = đã xử lý
func _alt_key(k: int, pressed: bool) -> bool:
	if KEY_DIR.has(k):
		held_dirs.erase(KEY_DIR[k])
		if not pressed: return true
		var d: Vector2i = MatchEngine.DIRS[KEY_DIR[k]]
		var g: Vector2i = alt_board.cur
		for step in 4:   # bỏ qua ô khoá, đi tiếp theo hướng
			g += d
			if g.x < 0 or g.y < 0 or g.x > 4 or g.y > 4: return true
			if alt_slot_at(g) != -2: alt_board.cur = g; Sfx.play("click"); return true
		return true
	if not pressed: return false
	match k:
		KEY_ENTER, KEY_KP_ENTER: alt_pick(false); return true
		KEY_CTRL, KEY_SPACE: alt_pick(true); return true
		KEY_ESCAPE: alt_close(); return true
	return false

## khung bảng: phía trên nhân vật của mình, không ra khỏi bản đồ
func alt_rect() -> Rect2:
	var p := me()
	var s := 224.0 * ALT_SCALE
	if alt_board.anchor != null:   # bật từ ô vàng: canh giữa ô vàng, không ra khỏi màn hình
		var a: Vector2 = alt_board.anchor - Vector2(s, s) / 2
		if pad != null:
			a.x = clampf(a.x, pad.position.x + 4, pad.position.x + pad.size.x - s - 4)
			a.y = clampf(a.y, pad.position.y + 22, pad.position.y + pad.size.y - s - 18)
		return Rect2(a, Vector2(s, s))
	var pos := Vector2(p.x - s / 2, p.y - s - 40)
	if pos.y < 0: pos.y = p.y + 30
	pos.x = clampf(pos.x, 0, Maps.COLS * T - s)
	pos.y = clampf(pos.y, 0, Maps.ROWS * T - s)
	return Rect2(pos, Vector2(s, s))

func alt_cell_rect(g: Vector2i) -> Rect2:
	var r := alt_rect()
	return Rect2(r.position + Vector2(14 + 40 * g.x, 14 + 40 * g.y) * ALT_SCALE, Vector2(36, 36) * ALT_SCALE)

## chạm/bấm (toạ độ bản đồ): ô → chọn làm món Ctrl; ngoài bảng → đóng
func alt_touch(map_pos: Vector2) -> void:
	for y in 5:
		for x in 5:
			var g := Vector2i(x, y)
			if alt_cell_rect(g).grow(2).has_point(map_pos):
				if alt_slot_at(g) == -2: return
				alt_board.cur = g; alt_pick(false); return
	alt_close()

func _draw_alt_board(now: float) -> void:
	var ci := alt_layer
	var p := me()
	var r := alt_rect()
	var sheet := tex("ui/altboard/ItemBox.png")
	if sheet != null:
		var bg := Color(1, 1, 1, ALT_BG_ALPHA)
		ci.draw_texture_rect_region(sheet, r, Rect2(0, 0, 224, 224), bg)   # khung 0: chỉ ô chữ thập sáng
		for b in 4:   # khối đã mở: lấy ô sáng từ khung 4
			if not _alt_ext_open(b): continue
			var o: Vector2i = ALT_BLOCK[b]
			var src := Rect2(Vector2(10 + 40 * o.x, 10 + 40 * o.y), Vector2(84, 84))
			ci.draw_texture_rect_region(sheet, Rect2(r.position + src.position * ALT_SCALE, src.size * ALT_SCALE), Rect2(src.position + Vector2(896, 0), src.size), bg)
	var f := UI.font("black")
	for y in 5:
		for x in 5:
			var g := Vector2i(x, y)
			var i := alt_slot_at(g)
			var cr := alt_cell_rect(g)
			if i == -1:
				_text_on(ci, cr.get_center() + Vector2(0, 5), "X", 14, Color("#e5e7eb"))
				continue
			if i < 0: continue
			var k: String = p.bar[i] if i < p.bar.size() else ""
			var n: int = eng.bag_count(p, k)
			if k != "":
				var t := tex(BagItems.icon_path(k))
				if t != null:
					var q := minf((cr.size.x - 2) / t.get_width(), (cr.size.y - 2) / t.get_height())
					var isz := t.get_size() * q
					ci.draw_texture_rect(t, Rect2(cr.get_center() - isz / 2, isz), false, Color(1, 1, 1, 1.0 if n > 0 else 0.35))
			if i < BagItems.BAR_SIZE:
				ci.draw_string_outline(f, cr.position + Vector2(1, 8), str(i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 8, 2, Color("#1f2937"))
				ci.draw_string(f, cr.position + Vector2(1, 8), str(i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color.WHITE)
			if n > 0:
				ci.draw_string_outline(f, cr.end - Vector2(7, 1), str(n), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, 2, Color.BLACK)
				ci.draw_string(f, cr.end - Vector2(7, 1), str(n), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UI.YELLOW)
	# con trỏ nhấp nháy (ItemBoxCursor: 2 khung 44×44)
	var cur := tex("ui/altboard/ItemBoxCursor.png")
	var cc := alt_cell_rect(alt_board.cur)
	if cur != null:
		var fr := int(now / 250.0) % 2
		ci.draw_texture_rect_region(cur, Rect2(cc.position - Vector2(4, 4) * ALT_SCALE, Vector2(44, 44) * ALT_SCALE), Rect2(fr * 44, 0, 44, 44))
	else: ci.draw_rect(cc.grow(2), UI.YELLOW, false, 2.0)
	# tên món dưới con trỏ + hướng dẫn phím
	var csl := alt_slot_at(alt_board.cur)
	var nm := Lang.t("Close") if csl == -1 else (BagItems.item_name(p.bar[csl]) if csl >= 0 and p.bar[csl] != "" else Lang.t("Empty slot"))
	_text_on(ci, Vector2(r.get_center().x, r.position.y - 4), nm, 12, UI.YELLOW)
	var hint := Lang.t("Drag to a slot and lift to select · drop on X to cancel") if alt_board.anchor != null else Lang.t("Arrows pick a slot · Enter/Alt select · Ctrl/Space select + use")
	_text_on(ci, Vector2(r.get_center().x, r.end.y + 12), hint, 9, Color("#e0f2fe"))

func _text_on(ci: CanvasItem, pos: Vector2, t: String, size: int, col: Color) -> void:
	var w := 600.0
	var q := Vector2(pos.x - w / 2, pos.y + size * 0.35)
	ci.draw_string_outline(font, q, t, HORIZONTAL_ALIGNMENT_CENTER, w, size, 4, Color(0, 0, 0, 0.75 * col.a))
	ci.draw_string(font, q, t, HORIZONTAL_ALIGNMENT_CENTER, w, size, col)

# ================================================================ điều khiển
func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or event.echo: return
	var k: int = event.keycode
	if alt_board.open and _alt_key(k, event.pressed): get_viewport().set_input_as_handled(); return
	if KEY_DIR.has(k):
		var d: String = KEY_DIR[k]
		held_dirs.erase(d)
		if event.pressed: held_dirs.append(d)
		get_viewport().set_input_as_handled()
		return
	if not event.pressed: return
	if k == KEY_ENTER or k == KEY_KP_ENTER:
		open_chat(); get_viewport().set_input_as_handled(); return
	# phím 1–8: 8 ô vật phẩm túi đồ (như game gốc); biểu cảm chuyển sang F1–F8, F9
	if k >= KEY_1 and k <= KEY_8 and eng.phase != "over" and not paused:   # (Hồi sinh dùng được cả khi đã vỡ bóng)
		me().input.bag = k - KEY_1; get_viewport().set_input_as_handled(); return
	if k >= KEY_F1 and k <= KEY_F8 and eng.phase != "over":
		set_emote(me(), Emotes.LIST[k - KEY_F1].id); return
	if k == KEY_F9 and eng.phase != "over" and _bought_emote(me()) != "":
		set_emote(me(), _bought_emote(me())); return
	if k == KEY_TAB:
		toggle_hud(); get_viewport().set_input_as_handled(); return
	if k == KEY_ESCAPE or k == KEY_P:
		if eng.phase != "over": paused = not paused
		return
	if paused: return
	var p := me()
	if k == KEY_SPACE: p.input.bomb = true
	elif k == KEY_E:
		if eng.mode.id == "hero": p.input.skill = true
		else: p.input.item = true
	elif k == KEY_SHIFT or k == KEY_Q: p.input.item = true
	elif k == KEY_CTRL: p.input.ctrl = true    # như game gốc: Ctrl dùng vật phẩm đang chọn
      # Alt đổi vật phẩm đang chọn
	get_viewport().set_input_as_handled()

func _process(delta: float) -> void:
	if not paused:
		me().input.dir = pad.dir if pad != null and pad.dir != "" else (held_dirs.back() if not held_dirs.is_empty() else "")
		if alt_board.open: me().input.dir = ""   # mũi tên đang dùng để chọn ô trên bảng Alt
		eng.update(min(delta, 0.05))
		_handle_events()
		_update_fx(delta)
		_update_emotes(delta)
		_update_pets(delta)
		_update_trails(delta)
	position = Vector2(10, 10)   # không rung màn hình (game gốc không rung)
	_layout_popup()
	_update_hud()
	queue_redraw()

# ================================================================ sự kiện → hiệu ứng
func _handle_events() -> void:
	for e in eng.events:
		var P = e.get("p")
		if SOUND.has(e.type) and (e.type != "pickup" or not P.bot) : Sfx.play(SOUND[e.type])
		match e.type:
			"go": show_banner(Lang.t("START!"), 1.0); add_log(Lang.t("Match started!"))
			"explode": splash(e.c * T + T / 2, e.r * T + T / 2, 14, _blast_color(e.c, e.r))
			"bigboom": splash(e.x, e.y, 40, Color("#fdba74"))
			"push": pushing["%d,%d" % [e.nc, e.nr]] = {"fc": e.c, "fr": e.r, "t": 0.0}
			"box":
				var bn := _orig_block_name(e.c, e.r, e.get("v", 2))
				var bsp := OrigArt.sprite(oset, bn) if bn != "" else {}
				if bsp.has("brk"): breaking.append({"c": e.c, "r": e.r, "name": bn, "t": 0.0, "len": OrigArt.seq_time(bsp.brk)})
				elif bn != "": breaking.append({"c": e.c, "r": e.r, "name": bn, "t": 0.0, "len": 0.25})
				else: debris(e.c * T + T / 2, e.r * T + T / 2)
			"pickup":
				if MatchEngine.COINS.has(e.item):
					float_text(P.x, P.y - 30, MatchEngine.ITEMS[e.item].name, Color(CoinIcon.COLOR))
					if e.p == me(): _coin_flash = Time.get_ticks_msec() + 800.0
				else: float_text(P.x, P.y - 30, MatchEngine.ITEMS[e.item].name, Color("#fde047"))
				if e.p == me() and WorldScreen.ITEM_TIP.has(e.item): add_log(Lang.t(WorldScreen.ITEM_TIP[e.item]))
			"mount_break": splash(P.x, P.y, 12, Color("#fde047")); float_text(P.x, P.y - 34, Lang.t("MOUNT BROKEN!"), Color("#fb923c"))
			"trapped": float_text(P.x, P.y - 34, Lang.t("TRAPPED!"), Color("#7dd3fc"))
			"pop":
				splash(P.x, P.y, 22, Color("#e0f2fe"))
				var k = e.killer
				add_log(Lang.t("💥 %s popped%s") % [P.name, (Lang.t(" by ") + k.name) if k != null and not is_same(k, P) else ""])
				# mình hạ được đối thủ → cộng ngay 1 💧
				if k != null and is_same(k, me()) and not is_same(k, P) and eng.is_enemy(k, P):
					if kill_reward_fn.is_valid(): kill_reward_fn.call(1)
					float_text(P.x, P.y - 46, "+1 💧", Color(CoinIcon.COLOR))
					_coin_flash = Time.get_ticks_msec() + 800.0
			"rescue": float_text(e.t.x, e.t.y - 34, Lang.t("RESCUE!"), Color("#4ade80")); add_log(Lang.t("🤝 %s rescued %s") % [P.name, e.t.name])
			"needle": splash(P.x, P.y, 10, Color("#e0f2fe")); float_text(P.x, P.y - 34, Lang.t("NEEDLE!"), Color("#f9a8d4"))
			"shield": float_text(P.x, P.y - 34, Lang.t("SHIELD!"), Color("#fcd34d"))
			"bag":   # dùng món ở thanh vật phẩm túi đồ
				if e.key != "needle" and e.key != "shield": float_text(P.x, P.y - 48, e.text, Color("#bae6fd"))
				if not P.bot and bag_fn.is_valid(): bag_fn.call(e.key)
			"bag_gain":   # nhặt món túi đồ dưới sàn → cộng vào Túi Đồ
				if not P.bot and bag_gain_fn.is_valid(): bag_gain_fn.call(e.key)
			"throw":   # Găng ném bóng qua tường
				Sfx.play("whoosh"); splash(e.c * T + T / 2, e.r * T + T / 2, 8, Color("#e0f2fe"))
			"trapstep": splash(P.x, P.y, 10, Color("#fde68a")); float_text(P.x, P.y - 34, Lang.t("TRAPPED!"), Color("#fca5a5"))
			"respawn": float_text(P.x, P.y - 34, Lang.t("REVIVE"), Color("#a7f3d0"))
			"stunned": float_text(P.x, P.y - 34, Lang.t("STUNNED 2.8s") if P.zombie else Lang.t("STUNNED!"), Color("#fde047"))
			"infected": float_text(P.x, P.y - 34, Lang.t("POISONED!"), Color("#a3e635")); add_log(Lang.t("🧪 %s is poisoned — find an Antidote!") % P.name)
			"zombified":
				float_text(P.x, P.y - 34, Lang.t("ZOMBIFIED!"), Color("#84cc16")); add_log(Lang.t("🧟 %s turned into a zombie") % P.name)
				if not P.bot: show_banner(Lang.t("You became a ZOMBIE — Space/E to sprint!"), 3)
			"cured": float_text(P.x, P.y - 34, Lang.t("CURED"), Color("#4ade80"))
			"boost": float_text(P.x, P.y - 34, Lang.t("SPEED UP!"), Color("#bef264"))
			"passbomb": float_text(e.to.x, e.to.y - 40, Lang.t("GOT THE BOMB!"), Color("#fb923c"))
			"skill":
				float_text(P.x, P.y - 40, e.text, Color("#c4b5fd"))
				if P.role == "warrior": splash(P.x, P.y, 26, Color("#d6d3d1"))
			"levelup": float_text(P.x, P.y - 44, Lang.t("LEVEL UP Lv.%d!") % P.hero_level, Color("#fde047"))
			"monsterhit": splash(e.m.x, e.m.y, 8, Color("#c4b5fd"))
			"monsterdie":
				splash(e.m.x, e.m.y, 60 if e.boss else 16, Color("#f0abfc") if e.boss else Color("#bbf7d0"))
				if e.boss: show_banner(Lang.t("BIG BOSS DEFEATED!"), 2)
			"bossattack": float_text(e.m.x, e.m.y - 50, Lang.t("ENRAGED!"), Color("#f472b6"))
			"stageclear": show_banner(Lang.t("STAGE %d CLEAR!") % e.stage, 2.4); add_log(Lang.t("🏁 Stage %d/3 complete") % e.stage)
			"stage":
				_set_theme()
				show_banner(Lang.t("STAGE 3 — BIG BOSS!") if e.stage == 3 else Lang.t("STAGE %d") % e.stage, 2)
			"notice": show_banner(e.text, 2.2); add_log(e.text)
			"over":
				var res: Dictionary = e.result
				var drawn: bool = res.get("draw", false) or res.get("winners", []).is_empty()
				var word := "Game/Draw" if drawn else ("Game/Win" if res.winners.has(me().team) else "Game/Lose")
				banner = {"text": "", "t": 2.5, "img": null, "age": 0.0, "word": word}
				pet_win = [] if drawn else res.winners
				_round_over(res)

func show_banner(text: String, sec: float) -> void:
	var img_path := ""
	if text == Lang.t("START!"): img_path = "ui/title/bat_dau.webp"
	elif text == Lang.t("STAGE 3 — BIG BOSS!"): img_path = "ui/title/man_3.webp"
	for n in range(1, 4):
		if text == Lang.t("STAGE %d CLEAR!") % n: img_path = "ui/title/qua_man_%d.webp" % n
		elif text == Lang.t("STAGE %d") % n: img_path = "ui/title/man_%d.webp" % n
	img_path = Lang.img(img_path)
	banner = {"text": text, "t": sec, "img": tex(img_path) if img_path != "" else null, "age": 0.0,
		"word": "Game/Start" if text == Lang.t("START!") else ""}

func splash(x: float, y: float, n: int, color: Color) -> void:
	for i in n:
		var a := randf() * TAU
		var s := 40 + randf() * 110
		fx.append({"x": x, "y": y, "vx": cos(a) * s, "vy": sin(a) * s - 40, "life": 0.6, "t": 0.0, "r": 2 + randf() * 3, "color": color, "g": 220.0, "square": false})

func debris(x: float, y: float) -> void:
	for i in 8:
		var a := randf() * TAU
		var s := 60 + randf() * 90
		fx.append({"x": x, "y": y, "vx": cos(a) * s, "vy": sin(a) * s - 80, "life": 0.7, "t": 0.0, "r": 3 + randf() * 3, "color": Color(theme.box), "g": 300.0, "square": true})

func float_text(x: float, y: float, text: String, color: Color) -> void:
	floats.append({"x": x, "y": y, "text": text, "color": color, "t": 0.0})

func _update_fx(dt: float) -> void:
	for f in fx:
		f.t += dt; f.x += f.vx * dt; f.y += f.vy * dt; f.vy += f.g * dt
	fx = fx.filter(func(f): return f.t < f.life)
	for f in floats: f.t += dt; f.y -= 22 * dt
	floats = floats.filter(func(f): return f.t < 1.2)
	banner.t -= dt
	banner.age = banner.get("age", 0.0) + dt
	for b in breaking: b.t += dt
	for k in pushing.keys():
		pushing[k].t += dt
		if pushing[k].t >= PUSH_SLIDE: pushing.erase(k)
	breaking = breaking.filter(func(b): return b.t < b.len)

# ================================================================ vẽ
func _draw() -> void:
	var now := float(Time.get_ticks_msec())
	_draw_floor(now)
	_draw_conveyors(now)
	for f in eng.flames:   # thân tia trước, ô giữa vẽ đè lên trên
		if f.part != "center": _draw_flame(f, now)
	for f in eng.flames:
		if f.part == "center": _draw_flame(f, now)
	for tr in trails:   # dấu vệt sàn mờ dần
		var al := maxf(0.0, 255.0 - 15.0 * floorf(tr.t / 0.03)) / 255.0
		OrigArt.draw_blur(self, Transform2D(0, tr.pos - Vector2(T / 2, T / 2)), tr.bid, tr.dir, 0.0, true, Color(1, 1, 1, al), tr.frame)
	for p in eng.players:   # vệt chạy gốc: một hình lặp vòng gắn sau lưng, chỉ khi đang chạy nhanh
		var bid := _trail_of(p)
		if bid != "" and not OrigArt.blur_is_floor(bid):
			OrigArt.draw_blur(self, Transform2D(0, Vector2(p.x, p.y) - Vector2(T / 2, T / 2)), bid, CharArt.ORIG_DIR.get(p.dir, "Down"), now / 1000.0, true)
	var list := []   # vẽ theo thứ tự y để vật ở dưới che vật ở trên
	# vật phẩm gốc lơ lửng cao lên ô phía trên → vẽ theo hàng để khối hàng trên không đè lên nó
	for it in eng.items:
		if not (it.drop > 0): list.append([it.r * T + T - 2, 5, it])
	for r in Maps.ROWS:
		for c in Maps.COLS:
			var v: int = eng.grid[r][c]
			if v == 1 or v == 2 or v == 4:
				# khối đang bị đẩy: trượt từ ô cũ sang ô mới, xếp lớp theo vị trí đang trượt
				var off := _push_offset(c, r)
				list.append([r * T + T + minf(0.0, off.y), 0, [c, r, v, off]])
	for b in breaking: list.append([b.r * T + T, 4, b])
	for t in eng.traps: _draw_trap(t)
	var seer := me()
	for b in eng.bombs:
		if b.get("hidden", false) and b.owner != seer.id and seer.radar <= 0: continue   # bóng tàng hình
		list.append([b.r * T + T - 1, 1, b])
	for m in eng.monsters: list.append([m.y + T / 2 + 0.3, 2, m])
	for p in eng.players:
		if p.get("cloak", 0.0) > 0 and p.id != seer.id and seer.radar <= 0: continue   # tàng hình
		list.append([p.y + T / 2 + 0.5, 3, p])
	for id in pets: list.append([pets[id].pos.y + T / 2 + 0.4, 6, pets[id]])
	list.sort_custom(func(a, b): return a[0] < b[0])
	for e in list:
		match e[1]:
			0: _draw_block(e[2][0], e[2][1], e[2][2], e[2][3])
			1: _draw_bomb(e[2], now)
			2: _draw_monster(e[2], now)
			3: _draw_player(e[2], now)
			4: _draw_breaking(e[2])
			5: _draw_item(e[2], now)
			6: _draw_pet(e[2], now)
	for it in eng.items:
		if it.drop > 0: _draw_item(it, now)
	if seer.scan > 0: _draw_scan()
	for f in fx:
		var c: Color = f.color
		c.a = 1.0 - f.t / f.life
		if f.square: draw_rect(Rect2(f.x - f.r, f.y - f.r, f.r * 2, f.r * 2), c)
		else: draw_circle(Vector2(f.x, f.y), f.r, c)
	for f in floats:
		var c: Color = f.color
		c.a = clamp(1.6 - f.t * 1.4, 0.0, 1.0)
		text_c(Vector2(f.x, f.y), f.text, 13, c)
	_draw_emotes()
	_draw_overlay(now)
	if eng.mode.id == "boss_hunt": _draw_wallet(now)
	if alt_layer != null: alt_layer.queue_redraw()
	for dy in debug_cells.size.y:
		for dx in debug_cells.size.x:
			draw_rect(Rect2((debug_cells.position.x + dx) * T, (debug_cells.position.y + dy) * T, T, T), Color.RED, false, 1.0)

## còn đồng đội đang đứng được để cứu không (chỉ khi đó mới kêu "HELP!")
func _has_rescuer(p: Dictionary) -> bool:
	for q in eng.players:
		if q.id != p.id and q.team == p.team and q.state == "ALIVE" and not q.zombie: return true
	return false

## chữ "HELP!" kiểu game gốc trên đầu người bị nhốt: chữ vàng cam viền nâu đậm, từng chữ nhún lệch nhịp
const HELP_TEXT := "HELP!"
func _draw_help(x: float, y: float, now: float) -> void:
	var f := UI.font("head")
	var sz := 17
	var widths: Array = []
	var total := 0.0
	for ch in HELP_TEXT:
		var w := f.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x - 1.0
		widths.append(w); total += w
	var cx := x - total / 2
	for i in HELP_TEXT.length():
		var ch := HELP_TEXT[i]
		var bob := -absf(sin(now / 170.0 - i * 0.55)) * 3.0
		var rot := (i - 2) * 0.07   # hơi xoè như hình vòm
		var pos := Vector2(cx, y + bob + absf(i - 2) * 1.5)
		draw_set_transform(pos, rot, Vector2.ONE)
		draw_string_outline(f, Vector2.ZERO, ch, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, 7, Color("#4a1d00"))
		draw_string_outline(f, Vector2.ZERO, ch, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, 3, Color("#f97316"))
		draw_string(f, Vector2.ZERO, ch, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, Color("#ffd84a"))
		cx += widths[i]
	draw_set_transform_matrix(Transform2D.IDENTITY)

const COIN_KIND := {"coin_bronze": "b", "coin_silver": "s", "coin_gold": "g", "coin_pocket": "pocket"}
const COIN_FLY := 0.35   # giây: xu văng từ xác quái ra ô

## bộ đếm xu đã nhặt trong trận (góc trên bên trái, ngoài bản đồ)
func _draw_wallet(now: float) -> void:
	var m := me()
	if m.is_empty(): return
	var r := Rect2(-224, -60, 100, 30)
	draw_style_box(UI.grad(Color("#0b2550e6"), Color("#071a3ae6"), 15, 2, Color("#fbbf24")), r)
	var f := UI.font("black")
	var x := r.position.x + 10
	CoinIcon.draw_coin(self, "g", Rect2(x, r.position.y + 4, 22, 22), CoinIcon.frame_at(now / 1000.0) if _coin_flash > now else 0)
	var s := str(CoinIcon.xu_of(m.get("coin_b", 0), m.get("coin_s", 0), m.get("coin_g", 0)))
	draw_string_outline(f, Vector2(x + 27, r.position.y + 21), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 4, Color.BLACK)
	draw_string(f, Vector2(x + 27, r.position.y + 21), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(CoinIcon.COLOR))

var _coin_flash := 0.0   # thời điểm (ms) hết xoay trên bộ đếm (vừa nhặt)

## xu rớt từ quái: văng ra theo vòng cung rồi nằm xoay tại ô
func _draw_coin_item(it: Dictionary, now: float) -> void:
	var k: String = COIN_KIND[it.type]
	var sz := Vector2(36, 39) if k == "pocket" else Vector2(25, 25)
	var dst := Vector2(it.c * T + T / 2.0, it.r * T + T / 2.0 + 2)
	var fly: float = clampf(it.t / COIN_FLY, 0.0, 1.0)
	var hop: float = -absf(sin(now / 300.0 + it.c)) * 3.0
	var pos := dst
	if fly < 1.0:
		pos = Vector2(it.get("fx", dst.x), it.get("fy", dst.y)).lerp(dst, fly) + Vector2(0, -sin(fly * PI) * 26)
		hop = 0.0
	else:
		_shadow_f(Vector2(it.c * T, it.r * T), SHADOW_ITEM, 1.0 - 0.35 * absf(hop) / 3.0, Vector2.ONE * (1.0 - 0.1 * absf(hop) / 3.0))
	CoinIcon.draw_coin(self, k, Rect2(pos + Vector2(-sz.x / 2, -sz.y / 2 - 6 + hop), sz), CoinIcon.frame_at(now / 1000.0 + it.c * 0.13 + it.r * 0.07))

func ellipse(c: Vector2, rx: float, ry: float, col: Color) -> void:
	draw_set_transform(c, 0, Vector2(rx, ry))
	draw_circle(Vector2.ZERO, 1.0, col)
	draw_set_transform_matrix(Transform2D.IDENTITY)

## chữ căn giữa tại tâm, có viền tối
func text_c(pos: Vector2, s: String, size: int, col: Color, outline := 4, outline_col := Color(0, 0, 0, 0.75)) -> void:
	var w := 600.0
	var p := Vector2(pos.x - w / 2, pos.y + size * 0.35)
	outline_col.a *= col.a
	if outline > 0: draw_string_outline(font, p, s, HORIZONTAL_ALIGNMENT_CENTER, w, size, outline, outline_col)
	draw_string(font, p, s, HORIZONTAL_ALIGNMENT_CENTER, w, size, col)

## vật gốc ở ô (c, r): khung theo hoạt cảnh "def" của game gốc (nước chảy, cối xay…) hoặc khung tĩnh
func _odraw(name: String, c: int, r: int, now: float, set_path := "", off := Vector2.ZERO) -> bool:
	var sp_path := oset if set_path == "" else set_path
	var sp := OrigArt.sprite(sp_path, name)
	if sp.is_empty(): return false
	var fi := OrigArt.seq_frame(sp.def, now / 1000.0 + (c * 7 + r * 3) * 0.37) if sp.has("def") else 0
	return OrigArt.draw(self, sp_path, name, fi, Vector2(c * T, r * T) + off)

func _orig_floor_name(c: int, r: int) -> String:
	return Maps.orig_floor(otiles, c, r)

func _orig_block_name(c: int, r: int, v: int) -> String:
	return Maps.orig_block(otiles, c, r, v) if not otiles.is_empty() else ""

## băng chuyền (như bản web): 3 kiểu theo chủ đề — xem ConveyorArt
func _draw_conveyors(now: float) -> void:
	if eng.conveyors.is_empty(): return
	var img := tex("map/factory/conveyor.webp")
	var style := ConveyorArt.style_for(eng.map.get("theme", ""))
	for g in eng.conveyors:
		ConveyorArt.draw(self, Vector2(g.x * T + T / 2, g.y * T + T / 2), eng.conveyors[g], style, now, T, img, font)

func _draw_floor(now: float) -> void:
	if not otiles.is_empty():
		for r in Maps.ROWS:
			for c in Maps.COLS:
				if eng.grid[r][c] == MatchEngine.WATER:
					if not _odraw(Maps.ORIG_WATER.name, c, r, now, "map/" + Maps.ORIG_WATER.set):
						draw_rect(Rect2(c * T, r * T, T, T), Color("#0284c7"))
				else:
					_odraw(_orig_floor_name(c, r), c, r, now)
		_draw_floor_marks(now)
		return
	var fl := tex(tiles.floor)
	if fl != null:
		for r in range(0, Maps.ROWS, 2):
			for c in range(0, Maps.COLS, 2):
				# ô cuối hàng/cột lẻ chỉ vẽ nửa ảnh để nền không tràn ra ngoài bản đồ
				var cw: int = min(2, Maps.COLS - c)
				var rh: int = min(2, Maps.ROWS - r)
				var ts := fl.get_size()
				draw_texture_rect_region(fl, Rect2(c * T, r * T, T * cw, T * rh), Rect2(Vector2.ZERO, ts * Vector2(cw / 2.0, rh / 2.0)))
	for r in Maps.ROWS:
		for c in Maps.COLS:
			var x := c * T
			var y := r * T
			if eng.grid[r][c] == MatchEngine.WATER:
				draw_rect(Rect2(x, y, T, T), Color("#0ea5e9") if (c + r) % 2 else Color("#0284c7"))
				var o := sin(now / 400 + c + r) * 4
				draw_polyline([Vector2(x + 4, y + 16 + o), Vector2(x + 20, y + 11 + o), Vector2(x + 36, y + 16 + o)], Color(0.73, 0.9, 0.99, 0.55), 2)
				continue
			if fl == null: draw_rect(Rect2(x, y, T, T), Color(theme.floor[(c + r) % 2]))
	_draw_floor_marks(now)

## sơn màu (Tô Màu Sàn) + cảnh báo nước dâng (Sinh Tồn), vẽ đè lên nền
func _draw_floor_marks(now: float) -> void:
	for r in Maps.ROWS:
		for c in Maps.COLS:
			var x := c * T
			var y := r * T
			if eng.grid[r][c] == MatchEngine.WATER: continue
			if eng.paint[r][c] >= 0:
				var pc := Color(Modes.TEAMS[eng.paint[r][c] % Modes.TEAMS.size()].hex)
				pc.a = 0.47
				draw_rect(Rect2(x + 1, y + 1, T - 2, T - 2), pc)
			if eng.mode.id == "survival" and eng.flood.warn and MatchEngine.ring(c, r) == eng.flood.level and int(now / 250) % 2:
				draw_rect(Rect2(x, y, T, T), Color(0.94, 0.27, 0.27, 0.4))

## khối cao hơn một ô: rộng đúng 1 ô, đáy chạm đáy ô, phần dư nhô lên trên
## khối gỗ đang trượt sau khi bị đẩy: "c,r" (ô mới) → {fc, fr, t}
var pushing := {}
const PUSH_SLIDE := 0.2   # giây trượt hết một ô

## độ lệch (px) so với ô đích của khối đang trượt
func _push_offset(c: int, r: int) -> Vector2:
	var k := "%d,%d" % [c, r]
	if not pushing.has(k): return Vector2.ZERO
	var pu: Dictionary = pushing[k]
	var left := 1.0 - clampf(pu.t / PUSH_SLIDE, 0.0, 1.0)
	return Vector2(pu.fc - c, pu.fr - r) * T * left

func _draw_block(c: int, r: int, v: int, off := Vector2.ZERO) -> void:
	var on := _orig_block_name(c, r, v)
	if on != "" and _odraw(on, c, r, float(Time.get_ticks_msec()), "", off): return
	var t: Texture2D = tex(tiles.get("push", "tpoison/crate.webp")) if v == 4 else tex(Maps.tile_variant(tiles.solid if v == 1 else tiles.box, c, r))
	if t != null:
		var h := T * t.get_height() / t.get_width()
		draw_texture_rect(t, Rect2(c * T + off.x, r * T + T - h + off.y, T, h), false)
	else:
		draw_rect(Rect2(c * T + 1, r * T + 2, T - 2, T - 3), Color(theme.solid if v == 1 else theme.box_edge))
		draw_rect(Rect2(c * T + 3, r * T + 3, T - 6, T * 0.6), Color(theme.solid_top if v == 1 else theme.box))

## hộp gốc đang vỡ: hoạt cảnh "Broken" của game gốc, không có thì mờ dần
func _draw_breaking(b: Dictionary) -> void:
	var sp := OrigArt.sprite(oset, b.name)
	if sp.is_empty(): return
	if sp.has("brk"):
		OrigArt.draw(self, oset, b.name, OrigArt.seq_frame(sp.brk, b.t, false), Vector2(b.c * T, b.r * T))
	else:
		OrigArt.draw(self, oset, b.name, 0, Vector2(b.c * T, b.r * T), Color(1, 1, 1, 1.0 - b.t / b.len))

## ảnh nổ 934×42 (cùng bố cục với explosion_water): 3 khung ô giữa 42px, sau đó các khung thân/đầu tia 41px từ x=126
const BLAST := {"red": 10.0, "blue": 215.0, "green": 110.0, "purple": 285.0}
const BLAST_SPLASH := {"red": "#fca5a5", "blue": "#93c5fd", "green": "#86efac", "purple": "#e9d5ff", "water": "#bae6fd"}

## màu tia theo màu đội người đặt bóng (xác sống: xanh lá, tuyệt kỹ Pháp Sư: tím, quái/boss: nước)
func _blast_kind(f: Dictionary) -> String:
	if f.safe_team != null: return "purple"
	var p = eng.player_by_id(f.owner) if f.owner != null and f.owner >= 0 else null
	if p == null: return "water"
	if p.get("zombie", false): return "green"
	var c: Color = p.color
	if c.s < 0.25: return "blue"
	var h := c.h * 360.0
	var best := "blue"
	var bd := 999.0
	for kk in BLAST:
		var d: float = abs(fposmod(h - BLAST[kk] + 180.0, 360.0) - 180.0)
		if d < bd: bd = d; best = kk
	return best

## màu giọt bắn ra khi nổ, theo màu tia ở ô giữa
func _blast_color(c: int, r: int) -> Color:
	if OrigArt.has_sprite("fx", "Bomb/Fire00"): return Color(BLAST_SPLASH.water)   # tia gốc luôn là nước xanh
	for f in eng.flames:
		if f.c == c and f.r == r and f.part == "center": return Color(BLAST_SPLASH[_blast_kind(f)])
	return Color(BLAST_SPLASH.water)

## Bomb/Fire00 của game gốc (100 khung 42×42). Nhóm 4 khung theo hướng [trái, lên, phải, xuống]:
## 0-3 ô giữa | 4-15 đầu tia (3 nhịp) | 16-59 thân tia (11 nhịp) | 76-99 tia tan thành giọt nước
const FIRE_DIR := {"left": 0, "up": 1, "right": 2, "down": 3}
const FIRE_FADE := [76, 80, 84, 88, 92, 96]
const FIRE_LIVE := 0.72   # phần thời gian tia còn nguyên, sau đó tan

func _draw_flame_orig(f: Dictionary, now: float) -> bool:
	var k: float = 1.0 - f.timer / MatchEngine.FLAME_TIME
	var pos := Vector2(f.c * T, f.r * T)
	var tick: int = int(now / 1000.0 * OrigArt.TPS) + f.c + f.r   # Fire00 không ghi delay (-1) → game gốc chạy 1 tick/khung
	var fr: int
	if f.part == "center":
		fr = tick % 4
		var a := 1.0 if k < FIRE_LIVE else 1.0 - (k - FIRE_LIVE) / (1.0 - FIRE_LIVE)
		return OrigArt.draw_fx(self, "Bomb/Fire00", fr, pos, Color(1, 1, 1, a))
	var d: int = FIRE_DIR.get(f.part, 0)
	if k < FIRE_LIVE:
		fr = (4 + (tick % 3) * 4 + d) if f.end else (16 + (tick % 11) * 4 + d)
	else:
		var q := (k - FIRE_LIVE) / (1.0 - FIRE_LIVE)
		fr = FIRE_FADE[mini(int(q * FIRE_FADE.size()), FIRE_FADE.size() - 1)] + d
	return OrigArt.draw_fx(self, "Bomb/Fire00", fr, pos)

func _draw_flame(f: Dictionary, now: float) -> void:
	if _draw_flame_orig(f, now): return
	var t := tex("bomb/explosion_%s.png" % _blast_kind(f))
	if t == null: t = tex("bomb/explosion_water.png")
	if t == null: return
	var k = 1.0 - f.timer / MatchEngine.FLAME_TIME
	var grow: float = min(1.0, k * 6)
	var fade = 1.0 - (k - 0.7) / 0.3 if k > 0.7 else 1.0
	var mod := Color(1, 1, 1, fade)
	var pos := Vector2(f.c * T + T / 2, f.r * T + T / 2)
	if f.part == "center":
		var s := T * (0.7 + 0.3 * grow) + sin(now / 70) * 1.2
		var fr = [0, 42, 84][int(now / 70) % 3]
		draw_texture_rect_region(t, Rect2(pos.x - s / 2, pos.y - s / 2, s, s), Rect2(fr, 0, 42, 42), mod)
	else:
		draw_set_transform(pos, FLAME_ANG[f.part], Vector2.ONE)
		var frames: Array = [0, 1] if f.end else [4, 5, 6]
		var kk: int = frames[int((now + (f.c + f.r) * 40) / 80) % frames.size()]
		var w := T * (0.55 + 0.45 * grow)        # tia phình ra khi vừa nổ
		draw_texture_rect_region(t, Rect2(-w / 2, -T / 2 - 0.5, w, T + 1), Rect2(126 + kk * 41, 0, 41, 42), mod)
		draw_set_transform_matrix(Transform2D.IDENTITY)

## vật phẩm → ảnh gốc (Item/* là ảnh vật phẩm trên bản đồ, ItemUse/* là ảnh đồ dùng)
const ITEM_ORIG := {
	"bomb": "Item/ItemBomb", "fire": "Item/ItemFire", "speed": "Item/ItemRoller", "maxfire": "Item/ItemMaxPower",
	# kim xanh + quỷ đỏ: ảnh gói vng (bản Việt); rùa cướp biển đỏ: không có trong bản gốc — tools/boomviet/build_extra_items.py
	"needle": "V/Item/Niddle", "shield": "Item/ItemShield", "cure": "ItemUse/potion", "ultra_potion": "Item/ItemStrength",
	"red_devil": "V/Item/RedDevil", "mount_slow_turtle": "Item/ItemTurtle", "mount_turtle": "Item/ItemTurtleRed",
	"mount_owl": "Item/ItemOwl", "mount_ufo": "Item/ItemAirship",
	"kick": "Item/ItemShoe",   # exe gốc: patin (Roller) = chạy nhanh, giày (Shoe) = đá bom
	"remote": "Item/ItemRemote",   # máy kích nổ như ô túi đồ (gốc: Item/ItemMine)
	"punch": "Item/ItemPunch", "ghost": "Item/ItemHollow", "green_devil": "V/Item/GreenDevil",
	"scanner": "V/Item/Scanner", "dart": "V/Item/Dart", "spring": "V/Item/Spring",
}

## tâm ảnh vật phẩm trên nền so với góc trên-trái ô: trong ô, hơi cao để lộ bóng đổ ở đáy ô
const ITEM_CENTER := Vector2(20, 13)
## bóng đổ vật phẩm (khung gốc nằm ngay dưới chỗ vật phẩm cũ ở mép trên ô): dời xuống theo vật phẩm
const ITEM_SHADOW_OFF := Vector2(0, 13)

## vẽ khung 0 của sprite fx sao cho tâm khung nằm ở center
func _fx_centered(name: String, center: Vector2, mod := Color.WHITE, s := 1.0) -> bool:
	var sp := OrigArt.sprite("fx", name)
	if sp.is_empty(): return false
	var f: Array = sp.f[0]
	return OrigArt.draw(self, "fx", name, 0, center - Vector2(f[5] + f[3] * 0.5, f[6] + f[4] * 0.5) * s, mod, s)

## màu viền chớp của vật phẩm (game gốc: trắng ↔ đỏ nhạt, đổi mỗi 4 tick)
func _item_glow(now: float) -> Color:
	return Color.WHITE if int(now / 1000.0 * OrigArt.TPS / 4.0) % 2 == 0 else Color("#ffb3b3")

## viền chớp cho ảnh vật phẩm vẽ co giãn (src → dst): viền tạo ở cỡ gốc, dày ~2 px sau khi thu nhỏ
func _glow_rect(pic: Texture2D, src: Rect2i, dst: Rect2, now: float) -> void:
	var fit := Vector2i(roundi(dst.size.x), roundi(dst.size.y))
	var ol := OrigArt.outline_of(pic, src, 2, fit)
	if ol.is_empty(): return
	draw_texture(ol.tex, dst.position + ol.off, _item_glow(now))

func _draw_item(it: Dictionary, now: float) -> void:
	if COIN_KIND.has(it.type): return _draw_coin_item(it, now)
	var x = it.c * T + T / 2
	if it.drop > 0:   # hòm tiếp tế rơi dù
		var y: float = it.r * T + T / 2 - it.drop * 120
		ellipse(Vector2(x, it.r * T + T - 6), 10 * (1 - it.drop / 2), 3, Color(0, 0, 0, 0.3))
		var para := tex("items/supply_parachute.webp")
		if para != null: draw_texture_rect(para, Rect2(x - 24, y - 38, 48, 48), false)
		return
	var hop: float = -absf(sin(now / 300.0 + it.c)) * 3.0   # nảy nhẹ lên khỏi sàn rồi chạm lại
	var y = it.r * T + T / 2 + hop
	# bóng nhỏ ngay dưới vật phẩm (như game gốc); vật nảy lên cao thì bóng thu nhỏ và nhạt đi
	var up := absf(hop) / 3.0
	_shadow_f(Vector2(it.c * T, it.r * T) + ITEM_SHADOW_OFF, SHADOW_ITEM, 1.0 - 0.35 * up, Vector2.ONE * (1.0 - 0.3 * up))
	if ITEM_ORIG.has(it.type) and OrigArt.has_sprite("fx", ITEM_ORIG[it.type]):
		var ipos := Vector2(it.c * T, it.r * T + hop)
		# điểm neo gốc của ảnh khác nhau (Item/* tâm ở mép trên ô, ItemUse/* lệch trái + xuống):
		# dời để tâm ảnh luôn nằm giữa ô — đúng ô nhặt được
		var f0: Array = OrigArt.sprite("fx", ITEM_ORIG[it.type]).f[0]
		ipos += ITEM_CENTER - Vector2(f0[5] + f0[3] * 0.5, f0[6] + f0[4] * 0.5)
		# viền chớp quanh vật phẩm như game gốc: trắng ↔ đỏ nhạt, đổi mỗi 4 tick
		var ol := OrigArt.outline("fx", ITEM_ORIG[it.type], 0)
		if not ol.is_empty(): draw_texture(ol.tex, ipos + ol.off, _item_glow(now))
		OrigArt.draw_fx(self, ITEM_ORIG[it.type], 0, ipos)   # neo gốc của vật phẩm: đáy ô
		return
	var pic := tex(ITEM_IMG.get(it.type, ""))
	if pic != null:
		if ITEM_SHEET.has(it.type):
			var sh: Array = ITEM_SHEET[it.type]
			var fw := floori(pic.get_width() / float(sh[0]))
			var fh := floori(pic.get_height() / float(sh[1]))
			var k := 32.0 / maxf(fw, fh)
			var w := fw * k
			var h := fh * k
			_glow_rect(pic, Rect2i(0, 0, fw, fh), Rect2(x - w / 2, y - h / 2, w, h), now)
			draw_texture_rect_region(pic, Rect2(x - w / 2, y - h / 2, w, h), Rect2(0, 0, fw, fh))
		else:
			var k = 30.0 / max(pic.get_width(), pic.get_height())
			var w = pic.get_width() * k
			var h = pic.get_height() * k
			_glow_rect(pic, Rect2i(Vector2i.ZERO, pic.get_size()), Rect2(x - w / 2, y - h / 2, w, h), now)
			draw_texture_rect(pic, Rect2(x - w / 2, y - h / 2, w, h), false)
	else:
		draw_circle(Vector2(x, y), 13, Color("#7dd3fc"))

## bóng nước: chỉ dùng ảnh gốc (Bomb/Bomb00 hoặc skin BombDeco của người đặt), nhịp nhún theo dữ liệu gốc
## bẫy từ thanh vật phẩm: icon gốc nhỏ nằm trên sàn
func _draw_trap(t: Dictionary) -> void:
	var tx := tex(BagItems.icon_path(t.kind))
	if tx == null: return
	var k := (T * 0.7) / maxf(tx.get_width(), tx.get_height())
	var sz := tx.get_size() * k
	draw_texture_rect(tx, Rect2(Vector2(t.c * T + T / 2, t.r * T + T * 0.62) - sz / 2, sz), false, Color(1, 1, 1, 0.9))

## Kính soi: hiện vật phẩm giấu trong hộp (hộp vỡ ra đúng món này)
func _draw_scan() -> void:
	for key in eng.hidden:
		var cr: PackedStringArray = String(key).split(",")
		var c := int(cr[0]); var r := int(cr[1])
		if eng.grid[r][c] != 2 and eng.grid[r][c] != 4: continue
		var type: String = eng.hidden[key]
		draw_scan_icon(self, type, Vector2(c * T + T / 2, r * T + T / 2 - 6), tex(ITEM_IMG.get(type, "")))

## icon vật phẩm nhỏ, mờ trên hộp khi đang dùng Kính soi (dùng chung với WorldScreen); pic: ảnh dự phòng
static func draw_scan_icon(ci: CanvasItem, type: String, ctr: Vector2, pic: Texture2D) -> void:
	var col := Color(1, 1, 1, 0.9)
	ci.draw_circle(ctr, T * 0.36, Color(0.05, 0.15, 0.35, 0.55))
	if COIN_KIND.has(type):
		var sz := Vector2(20, 20)
		CoinIcon.draw_coin(ci, COIN_KIND[type], Rect2(ctr - sz / 2, sz), 0)
		return
	var name: String = ITEM_ORIG.get(type, "")
	if name != "" and OrigArt.has_sprite("fx", name):
		var f0: Array = OrigArt.sprite("fx", name).f[0]
		var s := (T * 0.6) / maxf(f0[3], f0[4])
		OrigArt.draw_fx(ci, name, 0, ctr - (Vector2(f0[5], f0[6]) + Vector2(f0[3], f0[4]) * 0.5) * s, col, s)
	elif pic != null:
		var k := (T * 0.55) / maxf(pic.get_width(), pic.get_height())
		var sz := pic.get_size() * k
		ci.draw_texture_rect(pic, Rect2(ctr - sz / 2, sz), false, col)

func _draw_bomb(b: Dictionary, now: float) -> void:
	var owner = eng.player_by_id(b.owner)
	var mod := Color.WHITE
	if b.skill: mod = Color(0.85, 0.7, 1.0)          # bóng tuyệt kỹ: ánh tím
	elif b.owner == -1: mod = Color(1.0, 0.6, 0.9)   # bóng của boss: ánh hồng
	var oskin: String = Shop.orig_bomb_key(owner.get("outfit")) if owner != null and not b.skill else ""
	var bt: float = now / 1000.0 + b.c * 0.13 + b.r * 0.29
	# bóng đổ co dãn theo khung nhún: quả bóng bẹp ra thì bóng đổ bè ngang, dẹt lại theo
	var sq := OrigArt.bomb_squash(oskin, bt)
	_shadow_f(Vector2(b.c * T, b.r * T), SHADOW_BOMB, 1.4, Vector2(sq.x, 1.0 / maxf(0.6, sq.y)) if sq != Vector2.ONE else Vector2.ONE)   # bóng gốc lệch trái-dưới
	OrigArt.draw_bomb(self, oskin, bt, Vector2(b.c * T, b.r * T), mod)

func _draw_monster(m: Dictionary, now: float) -> void:
	var x: float = m.x
	var y: float = m.y
	var boss: bool = m.type == "boss"
	var a := 0.55 if m.hurt > 0 else 1.0
	_shadow(Vector2(x, y), 2.4 if boss else 1.0, a)
	var spec: Dictionary = MONSTER_SPR[m.type]
	var sheet := tex(spec.src)
	if sheet != null:
		var cell := sheet.get_width() / 4.0
		var rf: Array = spec.hurt if m.hurt > 0 and spec.has("hurt") else spec.get(m.dir, spec.down)
		var col := int(now / spec.ms + m.phase) % 4      # lệch nhịp theo từng con, không theo toạ độ
		var s: float = spec.size
		var bob := sin(now / 200 + m.phase * 1.6) * 2
		# chân quái chạm sàn đúng chỗ bóng đổ (phần trong suốt dưới đáy ảnh được trừ ra); dơi bay thấp lơ lửng
		var pos := Vector2(x, y + FOOT_Y - s * (float(spec.get("foot", 0.9)) - 0.5) + (bob - 8 if m.type == "bat" else 0.0))
		draw_set_transform(pos, 0, Vector2(-1 if rf[1] else 1, 1))
		draw_texture_rect_region(sheet, Rect2(-s / 2, -s / 2, s, s), Rect2(col * cell, rf[0] * cell, cell, cell), Color(1, 1, 1, a))
		draw_set_transform_matrix(Transform2D.IDENTITY)
	if m.stun > 0: text_c(Vector2(x, y - 30), "★", 14, Color("#fde047"))
	if m.max_hp > 1:
		var w := 60.0 if boss else 26.0
		var top := y - (84.0 if boss else 28.0)
		draw_rect(Rect2(x - w / 2, top, w, 5), Color(0, 0, 0, 0.5))
		draw_rect(Rect2(x - w / 2, top, w * m.hp / m.max_hp, 5), Color("#f43f5e"))

# ================================================================ vệt chạy gốc
## vệt chạy đang hiện của người chơi ("" nếu không hiện).
## Vệt thường (gắn sau lưng): game gốc chỉ vẽ khi còn sống, đang chạy, tốc độ ≥ 6, không cưỡi.
## Dấu sàn FloorEffect: theo exe (0x6065a0) thì không xét tốc độ, chỉ cần đang di chuyển và không cưỡi.
func _trail_of(p: Dictionary) -> String:
	if p.state != "ALIVE" or not p.moving or eng.phase == "countdown" or p.get("mount", "") != "": return ""
	var bid := Shop.blur_of(p.get("outfit", {}))
	if bid == "": return ""
	if not OrigArt.blur_is_floor(bid) and int(p.speed) < OrigArt.BLUR_MIN_SPEED: return ""
	return bid

## Dấu sàn gốc: mỗi lần nhân vật sang ô mới (làm tròn x/40, y/40 đổi) thả MỘT dấu ở đúng chỗ đứng,
## hình theo hướng chạy, khung cố định = bộ đếm dấu (dấu sau lấy khung kế tiếp), sống 510 ms, tối đa 10 dấu / người.
func _update_trails(delta: float) -> void:
	for i in range(trails.size() - 1, -1, -1):
		trails[i].t += delta
		if trails[i].t >= OrigArt.FLOOR_LIFE: trails.remove_at(i)
	for p in eng.players:
		var o := Vector2(p.x, p.y)
		var cell := Vector2i(roundi(o.x / T), roundi(o.y / T))
		var r: Dictionary = trail_run.get(p.id, {"cell": cell, "n": 0})
		var bid := _trail_of(p)
		if bid != "" and OrigArt.blur_is_floor(bid) and cell != r.cell:
			var mine := trails.filter(func(m): return m.pid == p.id).size()
			if mine < OrigArt.FLOOR_MAX:
				var dir: String = CharArt.ORIG_DIR.get(p.dir, "Down")
				trails.append({"pid": p.id, "bid": bid, "dir": dir, "pos": o, "t": 0.0, "frame": r.n})
				r.n += 1
		r.cell = cell
		trail_run[p.id] = r

# ================================================================ thú cưng gốc đi theo chủ
const PET_FOLLOW := 30.0     # px: thú cưng đi sau chủ một khoảng trên đường chủ đã đi
const PET_SPEED := 420.0

func _update_pets(delta: float) -> void:
	for p in eng.players:
		var pid := Shop.pet_of(p.get("outfit", {}))
		if pid == "": continue
		var o := Vector2(p.x, p.y)
		if not pets.has(p.id):
			pets[p.id] = {"pid": pid, "p": p, "pos": o + Vector2(-PET_FOLLOW, 0), "dir": "down", "moving": false, "trail": [o]}
		var s: Dictionary = pets[p.id]
		var tr: Array = s.trail
		if s.pos.distance_to(o) > 150:   # chủ hồi sinh / dịch chuyển → thú cưng nhảy theo
			s.pos = o; tr.clear(); tr.append(o)
		if tr.is_empty() or o.distance_to(tr.back()) > 2.0:
			tr.append(o)
			if tr.size() > 120: tr.pop_front()
		# điểm trên đường chủ đã đi, cách chủ PET_FOLLOW px
		var target: Vector2 = tr[0]
		var acc := 0.0
		for i in range(tr.size() - 1, 0, -1):
			acc += tr[i].distance_to(tr[i - 1])
			if acc >= PET_FOLLOW: target = tr[i - 1]; break
		var np: Vector2 = s.pos.move_toward(target, PET_SPEED * delta)
		var mv: Vector2 = np - s.pos
		s.moving = mv.length() > 0.2
		if s.moving:
			s.dir = ("right" if mv.x > 0 else "left") if absf(mv.x) > absf(mv.y) else ("down" if mv.y > 0 else "up")
		s.pos = np

func _draw_pet(s: Dictionary, now: float) -> void:
	var p: Dictionary = s.p
	var anim := "Blink"
	var t := now / 1000.0
	var loop := true
	if eng.phase == "countdown":
		anim = "Start"; t = COUNTDOWN - eng.countdown; loop = false
	elif p.state == "DEAD":
		anim = "Out"; t = p.dead_timer; loop = false
		if t > OrigArt.pet_anim_len(s.pid, "Out") + 0.2: return   # thú cưng rời đi cùng chủ
	elif p.state == "TRAPPED": anim = "Fluster"
	elif eng.phase == "over" and pet_win.has(p.team): anim = "Win"
	elif s.moving: anim = "Walking" + CharArt.ORIG_DIR.get(s.dir, "Down")
	var pos: Vector2 = s.pos
	_shadow(pos, 0.8, 1.0)
	OrigArt.draw_pet(self, Transform2D(0, pos - Vector2(T / 2, T / 2)), s.pid, anim, t, loop)

## Quỷ Xanh: mặt quỷ xanh nhỏ lơ lửng trên đầu người đang bị đảo phím (sắp hết thì nháy). Dùng chung với WorldScreen
static func draw_curse_icon(ci: CanvasItem, head: Vector2, now: float, left: float) -> void:
	var name := "V/Item/GreenDevil"
	if not OrigArt.has_sprite("fx", name): return
	var f0: Array = OrigArt.sprite("fx", name).f[0]
	var s := 0.6
	var c := head + Vector2(0, sin(now / 180.0) * 2.0)
	var a := 0.4 if left < 1.5 and int(now / 120) % 2 else 1.0
	OrigArt.draw_fx(ci, name, 0, c - (Vector2(f0[5], f0[6]) + Vector2(f0[3], f0[4]) * 0.5) * s, Color(1, 1, 1, a), s)

## nhân vật tinh linh nước: thân tròn, mắt nhìn theo hướng, trang trí trên đầu tuỳ nhân vật
func _draw_player(p: Dictionary, now: float) -> void:
	var gone := _dead_hide_time(p)
	if p.state == "DEAD" and p.dead_timer > gone: return
	var x: float = p.x
	var y: float = p.y
	var alpha := 1.0
	if p.state == "DEAD": alpha = max(0.0, 1.0 - max(0.0, p.dead_timer - (gone - 0.6)) / 0.6)
	elif p.invuln > 0 and p.shield_timer <= 0 and int(now / 90) % 2: alpha = 0.45
	if p.get("cloak", 0.0) > 0: alpha = minf(alpha, 0.4)
	# Ma: nhân vật + mọi phụ kiện tàng hình (người khác không thấy, trừ khi có Ra đa); thú cưỡi vẫn hiện.
	# chính mình thấy mờ (sắp hết thì nháy)
	var ghost_on: bool = p.get("ghost", 0.0) > 0 and p.state == "ALIVE"
	var seer := me()
	var hide_body: bool = ghost_on and not seer.is_empty() and p.id != seer.id and seer.radar <= 0
	var body_a := alpha
	if ghost_on: body_a = 0.0 if hide_body else minf(alpha, 0.4 if p.ghost > 1.5 or int(now / 120) % 2 else 0.8)
	var team: Color = p.color
	if not (hide_body and p.get("mount", "") == ""): _shadow(Vector2(x, y), 1.0, alpha)   # bóng đổ gốc (Shadow/Shadow), chỉ màu đen
	var orig := CharArt.orig_id(p.char, {"zombie": p.zombie}) != ""
	var bob: float = -abs(sin(p.walk * 14)) * 4 if p.moving else sin(now / 400 + p.id) * 1.2
	var rot := sin(now / 160) * 0.12 if p.state == "TRAPPED" else 0.0
	if orig: bob = 0.0; rot = 0.0      # ảnh gốc tự có nhịp bước, không nhún/lắc thêm
	var acc_dir: String = p.dir if p.state == "ALIVE" else "down"
	var m_id: String = p.get("mount", "") if p.state == "ALIVE" else ""
	var ride_y := 0.0
	var ufo_front := {}
	var ship := ""
	if orig and m_id != "": ship = ORIG_SHIP.get(m_id, "") + "-" + CharArt.ORIG_DIR.get(acc_dir, "Down")
	if ship != "" and OrigArt.has_sprite("fx", "Ship/" + ship):
		# thú cưỡi gốc (Ship00 đĩa bay, Ship01 cú, Ship02 rùa) + nhân vật dùng động tác Ride*
		var sp := OrigArt.sprite("fx", "Ship/" + ship)
		var fi: int = int(now / 110.0) % sp.f.size() if (p.moving or m_id == "ufo") else 0
		OrigArt.draw(self, "fx", "Ship/" + ship, fi, Vector2(x - T / 2, y - T / 2), Color(1, 1, 1, alpha))
	elif m_id != "" and MOUNT_SPR.has(m_id):
		var ms: Dictionary = MOUNT_SPR[m_id]
		var mtex := tex(ms.src)
		if mtex != null:
			var fw := floori(mtex.get_width() / float(ms.cols))
			var fh := floori(mtex.get_height() / float(ms.rows))
			var row: int = ms.get(acc_dir, 0)
			var col: int = int(now / 140.0) % int(ms.cols) if (p.moving or m_id == "ufo") else 0
			var mw: float = ms.size
			var mh: float = mw * float(fh) / maxf(1.0, float(fw))
			var my := y + 18.0 - mh + bob * 0.4
			draw_texture_rect_region(mtex, Rect2(x - mw * 0.5, my, mw, mh), Rect2(col * fw, row * fh, fw, fh), Color(1, 1, 1, alpha))
			if m_id == "ufo":
				ride_y = -10.0
				ufo_front = {"tex": mtex, "rect": Rect2(x - mw * 0.5, my + mh * 0.48, mw, mh * 0.52), "src": Rect2(col * fw, row * fh + fh * 0.48, fw, fh * 0.52)}
			else:
				ride_y = -13.0
	# dính nước (bị nhốt / vỡ bóng): mọi phụ kiện, cánh, đồ mặc rơi hết → về hình mặc định như game gốc
	if not hide_body:
		CharArt.draw_outfitted(self, Transform2D(rot, Vector2(x, y - 6 + bob * (0.25 if m_id != "" else 1.0) + ride_y)), p.char, p.outfit if p.state == "ALIVE" else {}, now,
			{"dir": acc_dir, "moving": p.moving, "walk": p.walk, "state": p.state, "alpha": body_a, "zombie": p.zombie, "dh": 60.0,
			"team": p.team, "now": now, "ride": ship != "", "dead_t": p.get("dead_timer", 0.0)}.merged(_start_anim()).merged(_emote_anim(p)))
	if not ufo_front.is_empty():
		draw_texture_rect_region(ufo_front.tex, ufo_front.rect, ufo_front.src, Color(1, 1, 1, alpha))
	if hide_body: return   # tàng hình: không hiện tên, khiên, biểu tượng trên đầu
	# bong bóng nhốt người: ảnh gốc Bomb/Bubble00 (0-2 bóng hình thành, 6 quả bóng, 7 bóng sắp vỡ, 3-5 vỡ tung)
	var bub := Vector2(x - T / 2, y - T / 2)
	if orig and p.state == "TRAPPED" and OrigArt.has_sprite("fx", "Bomb/Bubble00"):
		var k: float = p.trapped_timer / MatchEngine.TRAP_TIME
		var since: float = MatchEngine.TRAP_TIME - p.trapped_timer
		var bf := 6
		if since < BUBBLE_FRAME * 3: bf = int(since / BUBBLE_FRAME)
		elif k < 0.3 and int(now / 120) % 2: bf = 7
		var bs := 1.0 + sin(now / 140) * 0.03
		# bóng nước đục phủ lên người như game gốc (người bên trong chỉ thấy lờ mờ, ngả xanh)
		OrigArt.draw_fx(self, "Bomb/Bubble00", bf, Vector2(x, y + 20) - Vector2(20, 40) * bs, Color(1, 1, 1, 0.74 if bf >= 6 else 0.95), bs)
		if bf >= 6: draw_circle(Vector2(x, y - 7), 19 * bs, Color(0.45, 0.8, 1.0, 0.2))
		if since >= BUBBLE_FRAME * 3 and _has_rescuer(p): _draw_help(x, y - 44 + ride_y * 0.5, now)
	elif p.state == "TRAPPED":
		var wob := sin(now / 120) * 1.5
		draw_circle(Vector2(x, y - 6), 25 + wob, Color(0.73, 0.9, 1.0, 0.35))
		draw_arc(Vector2(x, y - 6), 25 + wob, 0, TAU, 40, Color(1, 1, 1, 0.75), 2)
		ellipse(Vector2(x - 9, y - 18), 6, 3, Color(1, 1, 1, 0.7))
		if _has_rescuer(p): _draw_help(x, y - 44, now)
	if orig and p.state == "DEAD" and p.dead_timer < BUBBLE_FRAME * 3 and OrigArt.has_sprite("fx", "Bomb/Bubble00"):
		OrigArt.draw_fx(self, "Bomb/Bubble00", 3 + int(p.dead_timer / BUBBLE_FRAME), bub)
	elif p.state == "DEAD" and p.dead_timer < 0.45:   # bóng vỡ tung
		var r: float = 25 + p.dead_timer * 40
		draw_arc(Vector2(x, y - 6), r, 0, TAU, 40, Color(1, 1, 1, 1.0 - p.dead_timer / 0.45), 3)
	if p.shield_timer > 0:
		OrigArt.draw_shield(self, Transform2D.IDENTITY, Vector2(x, y), now / 1000.0, p.shield_timer)
	if p.get("curse", 0.0) > 0 and p.state == "ALIVE": draw_curse_icon(self, Vector2(x, y - 60 + ride_y), now, p.curse)
	if p.boost_timer > 0:
		var fl := -1.0 if p.dir == "left" else 1.0
		for i in 3: draw_line(Vector2(x - 20 * fl, y - 10 + i * 8), Vector2(x - 32 * fl, y - 10 + i * 8), Color(0.75, 0.95, 0.4, 0.55), 3)
	if p.stun > 0 and p.state == "ALIVE":
		for i in 3:
			var a := now / 200 + i * 2.1
			text_c(Vector2(x + cos(a) * 14, y - 30 + sin(a) * 4), "★", 11, Color("#fde047"), 2)
	if p.infect > 0:
		for i in 3: draw_circle(Vector2(x - 12 + i * 12, y - 20 - fmod(now / 8 + i * 20, 24)), 3, Color(0.64, 0.9, 0.21, 0.6))
	if p.holds_bomb:
		var bt := tex("modes/prop_time_bomb.webp")
		if bt != null: draw_texture_rect(bt, Rect2(x - 14, y - 62, 28, 28), false)
		text_c(Vector2(x + 12, y - 40), str(ceili(eng.time_bomb.timer)), 12, Color("#fecaca") if eng.time_bomb.timer < 3 else Color.WHITE)
	var self_arrow: bool = not p.bot and p.state != "DEAD" and orig and OrigArt.has_sprite("fx", "Game/SelfIndicator")
	var big_a := _big_arrow_alpha() if self_arrow else 0.0
	if big_a > 0.0:
		# đầu trận: mũi tên đỏ lớn gốc V/Game/StartIndicator (8 khung nhún) trên đầu nhân vật của mình
		var at := tex("ui/start_indicator.png")
		if at != null:
			var fi2: int = int(now / 1000.0 / ARROW_FRAME) % 8
			var cell := ARROW_CELL * ARROW_SCALE
			var top := Vector2(x - cell.x * 0.5, y - 38 + ride_y - 90.0 * ARROW_SCALE)   # đáy thấp nhất của mũi tên (y=90 gốc) chạm đỉnh đầu
			draw_texture_rect_region(at, Rect2(top, cell), Rect2(Vector2(2 + 140 * fi2, 2), ARROW_CELL * 2.0), Color(1, 1, 1, big_a))
	# hết mũi tên đỏ đầu trận: mũi tên xanh dương trên đầu mình, xanh lá trên đầu đồng đội (trên tên)
	var me_p: bool = not p.bot
	var mate := false
	if not me_p:
		for h in eng.players:
			if not h.bot and not is_same(h, p) and not eng.is_enemy(h, p): mate = true; break
	if p.state != "DEAD" and big_a < 0.5 and (me_p or mate):
		var ty: float = y - 58 + bob + ride_y
		if ty >= 24.0: draw_head_arrow(self, Vector2(x, ty), HEAD_ME if me_p else HEAD_MATE, now)
		else: draw_head_arrow(self, Vector2(x, y + 22), HEAD_ME if me_p else HEAD_MATE, now, 1.0, true)
	if p.state == "ALIVE" and big_a < 0.5:   # ẩn tên khi mũi tên đỏ lớn đang hiện, hoặc khi bị nhốt (chỗ đó hiện chữ HELP!)
		var label: String = p.name
		if p.captain: label = "🚩 " + label
		if eng.mode.id == "hero": label += " Lv.%d" % p.hero_level
		text_c(Vector2(x, maxf(12.0, y - 44 + bob + ride_y)), label, 11, team.lerp(Color.WHITE, 0.35), 4)

## chữ gốc của game (Game/Start "START!!", Win, Lose, Draw): từng chữ cái nảy vào lần lượt
func _draw_word(name: String, age: float, a: float) -> bool:
	var sp := OrigArt.sprite("fx", name)
	if sp.is_empty(): return false
	var total := 0.0
	for f in sp.f: total += f[3] + 2
	var s := minf(1.25, W * 0.9 / total)   # vừa khung bản đồ
	total = 0.0
	for f in sp.f: total += f[3] * s + 2
	var x := W / 2 - total / 2
	for i in sp.f.size():
		var f: Array = sp.f[i]
		var k: float = clamp((age - i * 0.06) / 0.18, 0.0, 1.0)
		if k > 0:
			var pop := 1.0 + (1.0 - k) * 0.8
			var c := Vector2(x + f[3] * s / 2, H * 0.32)
			OrigArt.draw(self, "fx", name, i, c - Vector2(f[3], f[4]) * s * pop / 2 - Vector2(f[5], f[6]) * s * pop, Color(1, 1, 1, a * k), s * pop)
		x += f[3] * s + 2
	return true

func _draw_overlay(now: float) -> void:
	if eng.phase == "countdown":
		draw_rect(Rect2(0, 0, W, H), Color(0, 0, 0, 0.25))
		text_c(Vector2(W / 2, H / 2 - 20), str(max(1, ceili(eng.countdown))), 96, Color("#fde047"), 10, Color("#1e3a8a"))
		text_c(Vector2(W / 2, H / 2 + 50), Lang.t("GET READY"), 24, Color.WHITE, 6)
		text_c(Vector2(W / 2, 40), eng.mode.title if series == null else Lang.t("%s • ROUND %d/3") % [eng.mode.title, series.round], 26, Color.WHITE, 6, Color("#1e3a8a"))
	if not round_card.is_empty():
		draw_rect(Rect2(0, 0, W, H), Color(0, 0, 0, 0.5))
		var box := Rect2(W / 2 - 230, H / 2 - 110, 460, 220)
		draw_style_box(UI.style(Color("#0b2a5c"), Color("#fbbf24"), 18, 4, 0), box)
		text_c(Vector2(W / 2, box.position.y + 50), round_card.title, 40, Color("#fde047"), 8, Color("#1e3a8a"))
		text_c(Vector2(W / 2, box.position.y + 92), round_card.reason, 16, Color.WHITE, 4)
		text_c(Vector2(W / 2 - 70, box.position.y + 150), Lang.t("Red %d") % round_card.score[0], 36, Color(Modes.TEAMS[0].hex), 6)
		text_c(Vector2(W / 2, box.position.y + 150), "-", 36, Color.WHITE, 6)
		text_c(Vector2(W / 2 + 80, box.position.y + 150), Lang.t("%d Blue") % round_card.score[1], 36, Color(Modes.TEAMS[1].hex), 6)
		text_c(Vector2(W / 2, box.position.y + 196), Lang.t("Round %d starts in a few seconds...") % (series.round + 1), 15, Color("#93c5fd"), 4)
	if banner.t > 0 and eng.phase != "countdown":
		var a: float = clamp(banner.t * 3, 0.0, 1.0)
		if banner.get("word", "") != "" and _draw_word(banner.word, banner.get("age", 0.0), a): pass
		elif banner.img != null:
			var bt: Texture2D = banner.img
			var bw = min(420.0, float(bt.get_width()))
			var bh = bw * bt.get_height() / bt.get_width()
			draw_texture_rect(bt, Rect2(W / 2 - bw / 2, H * 0.32 - bh / 2, bw, bh), false, Color(1, 1, 1, a))
		else:
			draw_rect(Rect2(0, H * 0.32 - 26, W, 52), Color(0.05, 0.1, 0.3, 0.6 * a))
			text_c(Vector2(W / 2, H * 0.32), banner.text, 24, Color(1, 0.95, 0.5, a), 6)
	if paused:
		draw_rect(Rect2(0, 0, W, H), Color(0, 0, 0, 0.5))
		text_c(Vector2(W / 2, H / 2), Lang.t("PAUSED"), 40, Color.WHITE, 8)
		text_c(Vector2(W / 2, H / 2 + 40), Lang.t("Press Esc to resume"), 16, Color(1, 1, 1, 0.85), 4)

## mở / đóng popup thông tin bên phải
func toggle_hud() -> void:
	hud.visible = not hud.visible
	menu_btn.text = "✕" if hud.visible else "☰"
	if not hud.visible and chat_box.has_focus(): chat_box.release_focus()

## popup bám mép phải màn hình (toạ độ cục bộ của trận đã phóng to), nút ☰ ở góc trên-phải
func _layout_popup() -> void:
	var inv := get_global_transform_with_canvas().affine_inverse()
	var vr := get_viewport_rect().size
	var tr: Vector2 = inv * Vector2(vr.x - 8, 8)
	hud.position = Vector2(tr.x - hud.size.x, 0)
	menu_btn.position = Vector2(tr.x - menu_btn.size.x - (hud.size.x + 6 if hud.visible else 0.0), maxf(0.0, tr.y))

# ================================================================ cột thông tin bên phải (giống #hud của bản web)
func _hud_box(parent: Node, bg := UI.DARK, edge := Color("#3fa9ff66"), pad := 5.0) -> VBoxContainer:
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", UI.grad(bg, bg, 10, 2 if edge.a > 0 else 0, edge, Color.TRANSPARENT, 0, Color.TRANSPARENT, pad))
	parent.add_child(pc)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	pc.add_child(v)
	return v

func _build_hud() -> void:
	hud = Control.new()
	hud.theme = UI.make_theme()
	hud.position = Vector2(W + 10, 0)
	hud.size = Vector2(350, H)
	add_child(hud)
	var bg := Panel.new()
	bg.size = hud.size
	bg.add_theme_stylebox_override("panel", UI.grad(UI.PANEL_TOP, UI.PANEL_BOT, 14, 3, UI.EDGE, Color.TRANSPARENT, 0, Color.TRANSPARENT, 0))
	hud.add_child(bg)
	var box := VBoxContainer.new()
	box.position = Vector2(10, 8)
	box.size = Vector2(330, H - 16)
	box.add_theme_constant_override("separation", 5)
	hud.add_child(box)
	# logo
	var logo := TextureRect.new()   # ảnh logo game (cùng ảnh logo của sảnh)
	logo.texture = Shop.tex("ui/lobby/logo.png")
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.custom_minimum_size = Vector2(0, 60)
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(logo)
	# thời gian + chế độ/bản đồ
	var top := UI.hbox(box, 5)
	var tb := _hud_box(top, UI.DARK, Color("#fde04799"), 3)
	tb.get_parent().custom_minimum_size = Vector2(108, 0)
	var tl := UI.label(tb, Lang.t("TIME"), 9, UI.MUTED, false, "black")
	tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hud_labels.time = UI.label(tb, "", 22, UI.YELLOW, false, "head")
	hud_labels.time.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var mb := _hud_box(top, UI.DARK, Color("#3fa9ff66"), 4)
	mb.get_parent().size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mb.alignment = BoxContainer.ALIGNMENT_CENTER
	var mh := UI.hbox(mb, 5)
	UI.label(mh, eng.mode.icon, 14)
	hud_labels.mode = UI.label(mh, eng.mode.short, 13, Color.WHITE, false, "black")
	hud_labels.map = UI.label(mb, eng.map.name, 11, UI.SKY)
	hud_labels.info = UI.label(mb, "", 11, UI.YELLOW, true, "black")
	# người chơi (nền trắng)
	var pp := PanelContainer.new()
	var ws := UI.grad(Color.WHITE, Color("#e0f2fe"), 10, 0, Color.TRANSPARENT, Color.TRANSPARENT, 0, Color.TRANSPARENT, 4)
	pp.add_theme_stylebox_override("panel", ws)
	box.add_child(pp)
	hud_labels.plist = VBoxContainer.new()
	hud_labels.plist.add_theme_constant_override("separation", 1)
	pp.add_child(hud_labels.plist)
	hud_labels.rows = []
	# vật phẩm + chỉ số
	var ib := UI.hbox(box, 5)
	var items := _hud_box(ib, UI.DARK, Color("#3fa9ff66"), 4)
	items.get_parent().custom_minimum_size = Vector2(108, 0)
	var ih := UI.label(items, Lang.t("ITEMS"), 9, UI.MUTED, false, "black")
	ih.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var irow := UI.hbox(items, 4)
	irow.alignment = BoxContainer.ALIGNMENT_CENTER
	hud_labels.items = CharArt.Art.new(_draw_items, Vector2(96, 30), false)
	irow.add_child(hud_labels.items)
	var keyp := UI.pill(items, Lang.t("SHIFT / E KEY"), UI.YELLOW, Color("#7a3a00"), 9)
	keyp.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var sb := _hud_box(ib, UI.DARK, Color("#3fa9ff66"), 5)
	sb.get_parent().size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hud_labels.bars = CharArt.Art.new(_draw_bars, Vector2(200, 50), false)
	sb.add_child(hud_labels.bars)
	# nhật ký
	var lb := _hud_box(box, Color("#061937cc"), Color.TRANSPARENT, 5)
	lb.get_parent().size_flags_vertical = Control.SIZE_EXPAND_FILL
	lb.get_parent().clip_contents = true
	hud_labels.log = UI.label(lb, "", 11, Color("#cbd5e1"), true, "bold")
	hud_labels.log.size_flags_vertical = Control.SIZE_EXPAND_FILL
	hud_labels.log.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	# biểu cảm (bấm chuột hoặc phím F1–F8)
	var emo := HBoxContainer.new()
	emo.add_theme_constant_override("separation", 3)
	box.add_child(emo)
	for i in Emotes.LIST.size():
		var eid: String = Emotes.LIST[i].id
		var eb := Button.new()
		eb.custom_minimum_size = Vector2(38, 32)
		eb.focus_mode = Control.FOCUS_NONE
		eb.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		eb.tooltip_text = Lang.t("%s (key %d)") % [Emotes.LIST[i].name, i + 1]
		eb.add_theme_stylebox_override("normal", UI.grad(UI.DARK, UI.DARK, 9, 2, Color("#3fa9ff55")))
		eb.add_theme_stylebox_override("hover", UI.grad(Color("#0b2550"), Color("#0b2550"), 9, 2, UI.YELLOW))
		eb.add_theme_stylebox_override("pressed", eb.get_theme_stylebox("hover"))
		eb.pressed.connect(func(): set_emote(me(), eid))
		eb.add_child(UI.fill(CharArt.Art.new(func(ci: Control, _n: float): Emotes.draw(ci, eid, ci.size / 2, 11), Vector2(38, 32))))
		emo.add_child(eb)
	var bought := _bought_emote(me())
	if bought != "":   # biểu cảm mua ở Siêu Thị (đang dùng) → phím 9
		var bb := Button.new()
		bb.custom_minimum_size = Vector2(38, 32)
		bb.focus_mode = Control.FOCUS_NONE
		bb.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		bb.tooltip_text = Lang.t("Emote %s (key 9)") % bought
		bb.add_theme_stylebox_override("normal", UI.grad(UI.DARK, UI.DARK, 9, 2, UI.YELLOW))
		bb.add_theme_stylebox_override("hover", UI.grad(Color("#0b2550"), Color("#0b2550"), 9, 2, UI.YELLOW))
		bb.add_theme_stylebox_override("pressed", bb.get_theme_stylebox("hover"))
		bb.pressed.connect(func(): set_emote(me(), bought))
		bb.add_child(UI.fill(CharArt.Art.new(func(ci: Control, _n: float): Emotes.draw(ci, bought, ci.size / 2, 11), Vector2(38, 32))))
		emo.add_child(bb)
	var ch := UI.hbox(box, 4)
	chat_box = UI.input(ch, Lang.t("Type a message... (Enter)"), 60)
	chat_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chat_box.text_submitted.connect(_send_chat)
	chat_box.focus_entered.connect(func(): held_dirs.clear())
	UI.button(ch, Lang.t("Send"), func(): _send_chat(chat_box.text), "blue", 12)
	# nút dưới cùng
	var row := UI.hbox(box, 4)
	var bm := UI.button(row, "🎵" if Sfx.music_on else "🔇", Callable(), "ghost", 13, Vector2(38, 0))
	bm.tooltip_text = Lang.t("Music")
	bm.pressed.connect(func(): Sfx.toggle_music(); bm.text = "🎵" if Sfx.music_on else "🔇")
	var bs := UI.button(row, "🔊" if Sfx.sfx_on else "🔈", Callable(), "ghost", 13, Vector2(38, 0))
	bs.tooltip_text = Lang.t("Sound")
	bs.pressed.connect(func(): Sfx.toggle_sfx(); bs.text = "🔊" if Sfx.sfx_on else "🔈")
	var bf := UI.button(row, "⛶", func():
		var w := get_window()
		w.mode = Window.MODE_WINDOWED if w.mode == Window.MODE_FULLSCREEN else Window.MODE_FULLSCREEN, "ghost", 13, Vector2(38, 0))
	bf.tooltip_text = Lang.t("Fullscreen")
	var bp := UI.button(row, "⏸", func(): if eng.phase != "over": paused = not paused, "ghost", 13, Vector2(38, 0))
	bp.tooltip_text = Lang.t("Pause (Esc)\nArrows/WASD move • Space balloon • Shift/Q picked-up Needle/Shield • 1–8 items • Ctrl use selected, Alt switch • E skill • F1–F8 emotes • Enter chat")
	var bx := UI.button(row, Lang.t("EXIT"), func(): exit_requested.emit(), "red", 14)
	bx.size_flags_horizontal = Control.SIZE_EXPAND_FILL

## một hàng người chơi: ảnh nhân vật, tên, chip hạ (đỏ), chip cứu (xanh), trạng thái
func _hud_rows() -> void:
	UI.clear(hud_labels.plist)
	hud_labels.rows = []
	for i in eng.players.size():
		var idx := i
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 4)
		h.custom_minimum_size = Vector2(0, 19)
		hud_labels.plist.add_child(h)
		var av := CharArt.Art.new(func(ci: Control, _n: float):
			if idx >= eng.players.size(): return
			var p: Dictionary = eng.players[idx]
			ci.draw_circle(Vector2(10, 10), 10, p.color)
			ci.draw_circle(Vector2(10, 10), 8.5, Color("#e0f2fe"))
			CharArt.draw_body(ci, Transform2D(0, Vector2(0.42, 0.42), 0, Vector2(10, 12)), p.char, {"zombie": p.zombie, "alpha": 1.0 if p.state != "DEAD" else 0.4}), Vector2(20, 20), false)
		h.add_child(av)
		var nm := UI.label(h, "", 12, UI.INK, false, "black")
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		nm.custom_minimum_size = Vector2(40, 0)
		var st := UI.label(h, "", 10, Color("#0284c7"), false, "black")
		var kp := UI.pill(h, "", Color("#ef4444"), Color.WHITE, 10)
		var rp := UI.pill(h, "", Color("#22c55e"), Color.WHITE, 10)
		hud_labels.rows.append({"av": av, "name": nm, "state": st, "kills": kp.get_child(0), "resc": rp.get_child(0)})

func _draw_items(ci: Control, _n: float) -> void:
	var m := me()
	for k in 2:
		var x := 6.0 + k * 48
		var t := tex(ITEM_IMG["needle" if k == 0 else "shield"])
		var n: int = m.needles if k == 0 else m.shields
		ci.draw_style_box(UI.grad(Color("#0b2550"), Color("#0b2550"), 8, 1.5, Color("#3fa9ff88") if n > 0 else Color("#33415588")), Rect2(x, 1, 38, 28))
		if t: ci.draw_texture_rect(t, Rect2(x + 7, 3, 24, 24), false, Color(1, 1, 1, 1.0 if n > 0 else 0.35))
		var f := UI.font("black")
		ci.draw_string_outline(f, Vector2(x + 26, 28), str(n), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, 4, Color.BLACK)
		ci.draw_string(f, Vector2(x + 26, 28), str(n), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, UI.YELLOW if n > 0 else Color("#94a3b8"))

## thanh chỉ số Boom / Độ dài / Chạy (giống .stat của bản web)
func _draw_bars(ci: Control, _n: float) -> void:
	var m := me()
	var f := UI.font("black")
	var rows := [["💧 Boom", m.bombs_max, m.max_bombs, Color("#38bdf8")], [Lang.t("🔥 Range"), m.power, m.max_power, Color("#fb923c")], [Lang.t("👟 Speed"), m.speed, m.max_speed, Color("#4ade80")]]
	for i in 3:
		var y := 2.0 + i * 16
		var r: Array = rows[i]
		ci.draw_string(f, Vector2(0, y + 11), r[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 10, UI.SKY)
		var bx := Rect2(62, y + 2, ci.size.x - 62 - 26, 9)
		ci.draw_style_box(UI.grad(Color("#ffffff1a"), Color("#ffffff1a"), 5), bx)
		var pct := clampf(float(r[1]) / maxf(1.0, float(r[2])), 0.0, 1.0)
		if pct > 0:
			var c: Color = r[3]
			ci.draw_style_box(UI.grad(c.lightened(0.25), c, 5), Rect2(bx.position, Vector2(maxf(9, bx.size.x * pct), 9)))
		ci.draw_string(f, Vector2(ci.size.x - 22, y + 11), "%d" % r[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, UI.YELLOW)

func _label(parent: Node, text: String, size: int, col: Color) -> Label:
	var l := UI.label(parent, text, size, col, true)
	return l

func add_log(s: String) -> void:
	log_lines.append(s)
	if log_lines.size() > 6: log_lines.pop_front()
	if hud_labels.has("log"): hud_labels.log.text = "\n".join(log_lines)

func _fmt(t: float) -> String:
	var s: int = max(0, ceili(t))
	return "%d:%02d" % [s / 60, s % 60]

func _update_hud() -> void:
	hud_labels.time.text = _fmt(eng.time)
	hud_labels.time.add_theme_color_override("font_color", Color("#f87171") if eng.time <= 30 else UI.YELLOW)
	hud_labels.mode.text = eng.mode.short
	hud_labels.map.text = eng.map.name
	var info := ""
	match eng.mode.id:
		"super_cup": info = Lang.t("ROUND %d/3 • Red %d - %d Blue") % [series.round, series.score[0], series.score[1]]
		"boss_hunt": info = Lang.t("Stage %d/3 • %d monsters left") % [eng.stage, eng.monsters.size()]
		"zombie":
			var z := eng.players.filter(func(p): return p.zombie).size()
			info = Lang.t("Humans %d • Zombies %d") % [eng.players.size() - z, z]
		"resurrection", "vip":
			var parts := []
			for t in eng._team_list(): parts.append("%s %d" % [Modes.TEAMS[t % 8].label, eng.team_kills.get(t, 0)])
			info = (Lang.t("Race to 10 kills • ") if eng.mode.id == "resurrection" else Lang.t("Protect the captain • ")) + ", ".join(parts)
		"paint":
			var cnt := eng.paint_count()
			var parts := []
			for t in eng._team_list(): parts.append(Lang.t("%s %d tiles") % [Modes.TEAMS[t % 8].label, cnt.get(t, 0)])
			info = ", ".join(parts)
		"survival": info = Lang.t("Water level %d/5%s") % [eng.flood.level, (Lang.t(" • rises in %ds") % max(0, ceili(eng.flood.next - eng.elapsed))) if eng.flood.level < 5 else ""]
		"time_bomb":
			var h = null
			for p in eng.players:
				if p.holds_bomb: h = p
			info = (Lang.t("Bomb on %s • %.1fs") % [h.name, eng.time_bomb.timer]) if h != null else Lang.t("New bomb in %.1fs") % max(0.0, eng.time_bomb.next)
		"hero": info = "%s Lv.%d" % [Lang.t("Warrior") if me().role == "warrior" else Lang.t("Mage"), me().hero_level]
	hud_labels.info.text = info
	if hud_labels.rows.size() != eng.players.size(): _hud_rows()
	for i in eng.players.size():
		var p: Dictionary = eng.players[i]
		var r: Dictionary = hud_labels.rows[i]
		r.name.text = p.name
		r.name.add_theme_color_override("font_color", Color("#b45309") if not p.bot else UI.INK)
		r.state.text = "🧟" if p.zombie else (Lang.t("trapped") if p.state == "TRAPPED" else (Lang.t("popped") if p.state == "DEAD" else ""))
		r.state.add_theme_color_override("font_color", Color("#0284c7") if p.state == "TRAPPED" else Color("#64748b"))
		r.kills.text = Lang.t("%d kills") % p.kills
		r.resc.text = Lang.t("%d rescues") % p.rescues
		r.av.queue_redraw()
	hud_labels.items.queue_redraw()
	hud_labels.bars.queue_redraw()

# ================================================================ kết quả
func _show_result(res: Dictionary) -> void:
	var my_team: int = me().team
	var kind := "draw"
	if not res.get("draw", false): kind = "win" if res.get("winners", []).has(my_team) else "lose"
	Sfx.jingle(kind)
	result_panel = Control.new()
	result_panel.size = Vector2(W, H)
	add_child(result_panel)
	result_panel.theme = UI.make_theme()
	var dim := ColorRect.new()
	dim.color = Color("#03203acc")
	dim.size = result_panel.size
	result_panel.add_child(dim)
	var center := CenterContainer.new()
	center.size = result_panel.size
	result_panel.add_child(center)
	var pc := PanelContainer.new()
	pc.custom_minimum_size = Vector2(520, 0)
	var pb := UI.grad(UI.PANEL_TOP, UI.PANEL_BOT, 20, 3, UI.YELLOW if kind == "win" else UI.EDGE, Color.TRANSPARENT, 3, UI.RING, 12)
	pb.glow = UI.YELLOW if kind == "win" else Color("#38bdf8")
	pc.add_theme_stylebox_override("panel", pb)
	center.add_child(pc)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	pc.add_child(box)
	var head := HBoxContainer.new()
	head.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(head)
	var crest := TextureRect.new()
	crest.texture = tex("ui/result/result_crest_%s.webp" % kind)
	crest.custom_minimum_size = Vector2(80, 80)
	crest.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	crest.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	head.add_child(crest)
	var title := TextureRect.new()
	title.texture = tex(Lang.img({"win": "ui/title/chien_thang.webp", "lose": "ui/title/that_bai.webp", "draw": "ui/title/hoa.webp"}[kind]))
	title.custom_minimum_size = Vector2(250, 64)
	title.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	title.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	head.add_child(title)
	if title.texture == null:   # chưa có ảnh chữ tiếng Anh: viết chữ
		title.queue_free()
		var tl := UI.label(head, {"win": Lang.t("VICTORY"), "lose": Lang.t("DEFEAT"), "draw": Lang.t("DRAW")}[kind], 44, Color("#fde047") if kind == "win" else Color.WHITE, true, "black")
		tl.custom_minimum_size = Vector2(250, 64)
		tl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var reason := UI.label(box, res.get("reason", ""), 15, Color.WHITE, true, "black")
	reason.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var rw: Dictionary = reward_fn.call(res) if reward_fn.is_valid() else {}
	if not rw.is_empty():
		var tp := PanelContainer.new()
		tp.add_theme_stylebox_override("panel", UI.dark_box(6))
		box.add_child(tp)
		var grid := GridContainer.new()
		grid.columns = 6
		grid.add_theme_constant_override("h_separation", 14)
		grid.add_theme_constant_override("v_separation", 3)
		tp.add_child(grid)
		for h in [Lang.t("Rank"), Lang.t("Player"), Lang.t("Kills"), Lang.t("Rescues"), "EXP", "💧"]:
			UI.label(grid, h, 11, UI.MUTED, false, "black")
		var rows := eng.players.duplicate()
		var winners: Array = res.get("winners", [])
		var drawn: bool = res.get("draw", false)
		rows.sort_custom(func(a, b):
			var wa: bool = not drawn and winners.has(a.team)
			var wb: bool = not drawn and winners.has(b.team)
			if wa != wb: return wa
			return a.kills * 2 + a.rescues > b.kills * 2 + b.rescues)
		for i in rows.size():
			var q: Dictionary = rows[i]
			var r: Dictionary = rw.rows.get(q.id, {"exp": 0, "coins": 0})
			var col := UI.YELLOW if not q.bot else Color("#e0f2fe")
			UI.label(grid, ["🥇", "🥈", "🥉"][i] if i < 3 else str(i + 1), 13, col, false, "black")
			var nh := HBoxContainer.new()
			nh.add_theme_constant_override("separation", 5)
			nh.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			grid.add_child(nh)
			var dot := ColorRect.new()
			dot.color = q.color
			dot.custom_minimum_size = Vector2(10, 10)
			dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			nh.add_child(dot)
			var fan: String = Shop.slot_decos(q.get("outfit", {})).get("sfan", "")
			if fan != "" and not drawn and winners.has(q.team):   # pháo mừng gốc (món "Pháo Mừng · khi thắng")
				nh.add_child(CharArt.Art.new(func(ci: Control, now: float):
					var e := OrigArt.slot_item(fan)
					var k := ci.size.y / 100.0
					var a: Array = e.get("a", [0, 0])
					OrigArt.draw_slot(ci, Rect2(-Vector2(a[0], a[1]) * k, Vector2(e.get("w", 100), e.get("h", 100)) * k), fan, now / 1000.0), Vector2(26, 26), true))
			UI.label(nh, q.name, 13, col, false, "black")
			UI.label(grid, str(q.kills), 13, Color("#fca5a5"), false, "black")
			UI.label(grid, str(q.rescues), 13, Color("#86efac"), false, "black")
			UI.label(grid, "+%d" % r.exp, 13, UI.SKY, false, "black")
			UI.label(grid, "+%d" % r.coins, 13, UI.YELLOW, false, "black")
		var line := UI.label(box, rw.text, 14, UI.YELLOW, true, "black")
		line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var row := UI.acts(box)
	row.add_theme_constant_override("separation", 12)
	UI.button(row, Lang.t("PLAY AGAIN"), func(): restart_requested.emit(), "gold", 16, Vector2(150, 42))
	UI.button(row, Lang.t("BACK TO ROOM"), func(): exit_requested.emit(), "blue", 16, Vector2(170, 42))
	add_log("🏁 " + res.get("reason", ""))
