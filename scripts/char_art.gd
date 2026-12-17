class_name CharArt
## Vẽ nhân vật tinh linh nước bằng hình khối, dùng chung cho trận đấu, sảnh, phòng chờ, cửa hàng.
## Toạ độ cục bộ: tâm thân (0,0), bán kính thân 16 (cỡ chuẩn 44px), mắt ở y = 0.
## xf: phép biến đổi đặt nhân vật lên CanvasItem (vị trí, xoay, phóng to).

static func _ellipse(ci: CanvasItem, xf: Transform2D, c: Vector2, rx: float, ry: float, col: Color) -> void:
	ci.draw_set_transform_matrix(xf * Transform2D(0, Vector2(rx, ry), 0, c))
	ci.draw_circle(Vector2.ZERO, 1.0, col)
	ci.draw_set_transform_matrix(xf)

const DIR_ROW := {"down": 0, "left": 1, "right": 2, "up": 3}

## opts: dir, moving, walk, state ("ALIVE"/"TRAPPED"/"DEAD"), alpha, zombie, mood ("happy")
static func draw_body(ci: CanvasItem, xf: Transform2D, char_id: String, opts := {}) -> void:
	var oid := orig_id(char_id, opts)
	if oid != "":
		_draw_orig(ci, xf, oid, opts)
		return
	var ch := Chars.by_id(char_id)
	var alpha: float = opts.get("alpha", 1.0)
	var dir: String = opts.get("dir", "down")
	var state: String = opts.get("state", "ALIVE")
	var moving: bool = opts.get("moving", false)
	var walk: float = opts.get("walk", 0.0)
	var tex: Texture2D = Shop.tex(ch.get("sprite", ""))
	if tex != null and tex.get_width() >= 100:
		var fw := floori(tex.get_width() / 5.0)
		var fh := floori(tex.get_height() / 4.0)
		var row: int = DIR_ROW.get(dir, 0)
		var col: int = int(walk * 7.7) % 4 if moving else 0
		var dh: float = opts.get("dh", 44.0)
		var dw := float(fw) / maxf(1.0, float(fh)) * dh
		var mod := Color(1, 1, 1, alpha)
		if opts.get("zombie", false):
			mod = Color(0.65, 1.0, 0.45, alpha)
		elif state == "DEAD":
			mod.a *= 0.45
		ci.draw_set_transform_matrix(xf)
		var top_y := -dh + 27.0 if dh >= 55.0 else -dh * 0.52
		ci.draw_texture_rect_region(tex, Rect2(-dw * 0.5, top_y, dw, dh), Rect2(col * fw, row * fh, fw, fh), mod)
		ci.draw_set_transform_matrix(Transform2D.IDENTITY)
		return
	var body := Color(ch.color)
	if opts.get("zombie", false): body = body.lerp(Color("#65a30d"), 0.65)
	body.a = alpha
	var dark := body.darkened(0.4)
	ci.draw_set_transform_matrix(xf)
	var step := sin(walk * 14) * 3 if moving else 0.0
	_ellipse(ci, xf, Vector2(-7, 15 + step * 0.3), 5, 3.5, dark)
	_ellipse(ci, xf, Vector2(7, 15 - step * 0.3), 5, 3.5, dark)
	ci.draw_circle(Vector2.ZERO, 16, dark)
	ci.draw_circle(Vector2(0, -0.5), 14.5, body)
	ci.draw_circle(Vector2(-5, -6), 4.5, Color(1, 1, 1, 0.45 * alpha))
	_draw_deco(ci, ch.deco, alpha)
	var dead := state == "DEAD"
	if dir != "up" or dead:
		var ox := -3.0 if dir == "left" else (3.0 if dir == "right" else 0.0)
		var pupil := Color(0.12, 0.1, 0.3, alpha)
		if dead:
			for sx in [-5.0, 5.0]:
				ci.draw_line(Vector2(sx + ox - 2.5, -2.5), Vector2(sx + ox + 2.5, 2.5), pupil, 1.8)
				ci.draw_line(Vector2(sx + ox - 2.5, 2.5), Vector2(sx + ox + 2.5, -2.5), pupil, 1.8)
		elif opts.get("mood", "") == "happy":
			for sx in [-5.0, 5.0]: ci.draw_arc(Vector2(sx + ox, 1), 3, PI + 0.3, TAU - 0.3, 8, pupil, 1.8)
		else:
			for sx in [-5.0, 5.0]:
				ci.draw_circle(Vector2(sx + ox, 0), 3.4, Color(1, 1, 1, alpha))
				ci.draw_circle(Vector2(sx + ox * 1.3, 0.6), 1.8, pupil)
		ci.draw_circle(Vector2(-9 + ox, 5), 2.2, Color(1, 0.55, 0.65, 0.6 * alpha))
		ci.draw_circle(Vector2(9 + ox, 5), 2.2, Color(1, 0.55, 0.65, 0.6 * alpha))
		if state == "TRAPPED": ci.draw_circle(Vector2(ox, 7), 2.0, pupil)
		else: ci.draw_arc(Vector2(ox, 4.5), 3, 0.3, PI - 0.3, 8, pupil, 1.4)
	if opts.get("zombie", false): ci.draw_rect(Rect2(6, -8, 12, 3), Color(0.4, 0.63, 0.05, alpha))
	ci.draw_set_transform_matrix(Transform2D.IDENTITY)

## mã nhân vật gốc Survivor Boom dùng để vẽ (xác sống → Z01), "" nếu không có dữ liệu
static func orig_id(char_id: String, opts := {}) -> String:
	if opts.get("zombie", false) and OrigArt.char_exists("Z01"): return "Z01"
	var o: String = Chars.by_id(char_id).get("orig", "")
	return o if OrigArt.char_exists(o) else ""

const ORIG_DIR := {"down": "Down", "up": "Up", "left": "Left", "right": "Right"}
## Đi/cưỡi: dữ liệu gốc ghi delay = 0 (game gốc tự điều khiển khung theo bước đi, chưa dò ra nhịp chính xác)
## → giữ 0.1 giây mỗi khung như trước. Các động tác có seq (Blink, Faint, Die, Hurrah…) chạy đúng 30 tick/giây.
const WALK_FRAME := 0.1
## động tác Ride* của mọi nhân vật gốc cao hơn Walk* đúng 24 px
const RIDE_LIFT := 24.0

## vẽ nhân vật bằng ảnh gốc. Cỡ chuẩn dh = 60 ứng với 1:1 điểm ảnh gốc; neo (chân, góc dưới-trái ô 40px)
## đặt sao cho đáy nhân vật trùng đáy hình khối cũ (y = +21 trong toạ độ cục bộ).
## opts thêm: team (chỉ số đội Modes.TEAMS), now (ms), anim/anim_t/loop (ép động tác), dead_t, ride
static func _draw_orig(ci: CanvasItem, xf: Transform2D, oid: String, opts: Dictionary) -> void:
	var dh: float = opts.get("dh", 44.0)
	var s := dh / 60.0
	var dir: String = opts.get("dir", "down")
	var state: String = opts.get("state", "ALIVE")
	var d: String = ORIG_DIR.get(dir, "Down")
	var t: float = float(opts.get("now", Time.get_ticks_msec())) / 1000.0
	var o := {"alpha": opts.get("alpha", 1.0), "res": "hd" if dh * xf.get_scale().y >= 50.0 else "sd", "items": opts.get("oitems", [])}
	var anim := "Walk" + d
	if opts.has("anim"):
		anim = opts.anim
		t = opts.get("anim_t", t)
		o.loop = opts.get("loop", true)
	elif state == "DEAD":
		anim = "Die"; t = opts.get("dead_t", 0.0); o.loop = false
	elif state == "TRAPPED":
		anim = "Faint"
	elif opts.get("ride", false):
		anim = "Ride" + d
		o.frame = _walk_frame(oid, anim, t, o.res) if opts.get("moving", false) else 0
	elif opts.get("mood", "") == "happy":
		anim = "Hurrah"
	elif not opts.get("moving", false):
		if dir == "down": anim = "Blink"
		else: o.frame = 0
	else:
		o.frame = _walk_frame(oid, anim, t, o.res)
	var team := OrigArt.orig_team(int(opts.get("team", 0)))
	var axf := xf * Transform2D(0, Vector2(s, s), 0, Vector2(-20 * s, 21 + 5 * s))
	# biểu cảm gốc: cả nhân vật diễn bằng ngoại hình mặc định, đồ đang mặc ẩn đi (như game gốc)
	var em: Dictionary = opts.get("emote", {})
	if not em.is_empty() and OrigArt.draw_emote(ci, axf.translated_local(Vector2(0, -40)), em.key, team, em.t, em.get("loop", false), Color(1, 1, 1, o.alpha)):
		return
	# đồ trang trí gốc (deco): món z < 0 vẽ sau lưng, còn lại vẽ đè lên nhân vật; ẩn khi đã vỡ bóng
	var decos: Array = opts.get("deco", []) if state != "DEAD" else []
	var dd := d if anim.begins_with("Walk") or anim.begins_with("Ride") else "Down"
	var dxf := axf.translated_local(Vector2(0, -RIDE_LIFT)) if anim.begins_with("Ride") else axf
	var dmod := Color(1, 1, 1, o.alpha)
	var now_s := float(opts.get("now", Time.get_ticks_msec())) / 1000.0
	for c in decos:
		if OrigArt.deco_behind(c, dd): OrigArt.draw_deco(ci, dxf, c, team, dd, now_s, dmod)
	OrigArt.draw_char(ci, axf, oid, team, anim, t, o)
	for c in decos:
		if not OrigArt.deco_behind(c, dd): OrigArt.draw_deco(ci, dxf, c, team, dd, now_s, dmod)

static func _walk_frame(oid: String, anim: String, t: float, res: String) -> int:
	var n := OrigArt.anim_frames(oid, anim, res)
	return int(t / WALK_FRAME) % n if n > 0 else 0

static func _draw_deco(ci: CanvasItem, kind: String, alpha: float) -> void:
	match kind:
		"drop":
			ci.draw_colored_polygon(PackedVector2Array([Vector2(0, -26), Vector2(-4, -17), Vector2(4, -17)]), Color(0.49, 0.83, 0.99, alpha))
			ci.draw_circle(Vector2(0, -16.5), 4.2, Color(0.49, 0.83, 0.99, alpha))
			ci.draw_circle(Vector2(-1.3, -17.5), 1.3, Color(1, 1, 1, alpha))
		"cloud":
			for q in [Vector2(-7, -14), Vector2(0, -18), Vector2(7, -14)]: ci.draw_circle(q, 5.5, Color(0.97, 0.97, 1, alpha))
		"flame":
			ci.draw_colored_polygon(PackedVector2Array([Vector2(-6, -12), Vector2(-4, -22), Vector2(-1, -17), Vector2(1, -27), Vector2(4, -18), Vector2(6, -21), Vector2(7, -12)]), Color(1, 0.55, 0.1, alpha))
			ci.draw_colored_polygon(PackedVector2Array([Vector2(-3, -12), Vector2(0, -20), Vector2(3, -12)]), Color(1, 0.9, 0.3, alpha))
		"leaf":
			ci.draw_line(Vector2(0, -13), Vector2(1, -19), Color(0.2, 0.5, 0.2, alpha), 2)
			ci.draw_colored_polygon(PackedVector2Array([Vector2(1, -19), Vector2(5, -25), Vector2(11, -26), Vector2(8, -20)]), Color(0.3, 0.8, 0.35, alpha))
			ci.draw_colored_polygon(PackedVector2Array([Vector2(1, -19), Vector2(-4, -23), Vector2(-9, -22), Vector2(-5, -18)]), Color(0.25, 0.7, 0.3, alpha))
		"star":
			var pts := PackedVector2Array()
			for i in 10:
				var a := -PI / 2 + i * PI / 5
				var rr := 7.0 if i % 2 == 0 else 3.2
				pts.append(Vector2(cos(a) * rr, -19 + sin(a) * rr))
			ci.draw_colored_polygon(pts, Color(1, 0.85, 0.2, alpha))
		"bow":
			ci.draw_colored_polygon(PackedVector2Array([Vector2(0, -16), Vector2(-9, -21), Vector2(-9, -11)]), Color(0.93, 0.25, 0.48, alpha))
			ci.draw_colored_polygon(PackedVector2Array([Vector2(0, -16), Vector2(9, -21), Vector2(9, -11)]), Color(0.93, 0.25, 0.48, alpha))
			ci.draw_circle(Vector2(0, -16), 2.6, Color(1, 0.6, 0.75, alpha))

## nhân vật + đồ đang mặc (sắp lớp theo hướng nhìn)
static func draw_outfitted(ci: CanvasItem, xf: Transform2D, char_id: String, eq: Dictionary, now: float, opts := {}) -> void:
	var dir: String = opts.get("dir", "down")
	var a: float = opts.get("alpha", 1.0)
	var dh: float = opts.get("dh", 44.0)
	var back := dir == "up"
	var oid := orig_id(char_id, opts)
	if oid != "":
		# nhân vật gốc: đồ gốc (mặt, áo, tóc, kính…) ghép thẳng vào thân theo luật game gốc; cánh cửa hàng vẽ thêm.
		# Khi cưỡi thú, động tác Ride* nâng nhân vật lên 24 px gốc → cánh nâng theo.
		var wxf := xf.translated_local(Vector2(0, -RIDE_LIFT * dh / 60.0)) if opts.get("ride", false) else xf
		var acting: bool = opts.has("emote")   # đang diễn biểu cảm: không vẽ cánh cửa hàng
		if not back and not acting: Shop.draw_accessory(ci, wxf, eq.get("wing"), now, dir, a, dh)
		draw_body(ci, xf, char_id, opts.merged({"oitems": Shop.orig_items(eq, oid), "deco": Shop.deco_items(eq)}))
		if back and not acting: Shop.draw_accessory(ci, wxf, eq.get("wing"), now, dir, a, dh)
		ci.draw_set_transform_matrix(Transform2D.IDENTITY)
		return
	if not back: Shop.draw_accessory(ci, xf, eq.get("wing"), now, dir, a, dh)
	else: Shop.draw_accessory(ci, xf, eq.get("face"), now, dir, a, dh)
	draw_body(ci, xf, char_id, opts)
	Shop.draw_accessory(ci, xf, eq.get("skin"), now, dir, a, dh)
	if not back: Shop.draw_accessory(ci, xf, eq.get("face"), now, dir, a, dh)
	Shop.draw_accessory(ci, xf, eq.get("hat"), now, dir, a, dh)
	if back: Shop.draw_accessory(ci, xf, eq.get("wing"), now, dir, a, dh)
	ci.draw_set_transform_matrix(Transform2D.IDENTITY)

## một Control nhỏ vẽ bằng hàm tuỳ ý (ảnh nhân vật, khung xem trước, ô hàng)
class Art extends Control:
	var fn: Callable
	var animated := false
	func _init(draw_fn: Callable, min_size := Vector2(64, 64), anim := false) -> void:
		fn = draw_fn
		custom_minimum_size = min_size
		animated = anim
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _process(_d: float) -> void:
		if animated and is_visible_in_tree(): queue_redraw()
	func _draw() -> void:
		fn.call(self, float(Time.get_ticks_msec()))

## ảnh chân dung nhân vật vừa khung size (dùng trong giao diện)
static func portrait(char_id_fn: Callable, size := Vector2(64, 64), eq_fn := Callable(), anim := true) -> Art:
	return Art.new(func(ci: Control, now: float):
		var k := ci.size.y / 60.0
		var eq: Dictionary = eq_fn.call() if eq_fn.is_valid() else {}
		draw_outfitted(ci, Transform2D(0, Vector2(k, k), 0, Vector2(ci.size.x / 2, ci.size.y * 0.58 + sin(now / 400) * 1.5 * k)),
			char_id_fn.call(), eq, now, {"mood": "happy"}), size, anim)
