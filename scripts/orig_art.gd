class_name OrigArt
## Vẽ bằng ảnh gốc của Survivor Boom (dữ liệu do E:/bomviet_tools/build_orig_assets.py và build_godot_data.py sinh ra,
## nằm trong res://boomviet/data). Dùng chung cho trận đấu, sảnh, cửa hàng.
##
## Quy ước toạ độ: mỗi khung [trang, x, y, w, h, dx, dy] — (dx, dy) là góc trên-trái của khung so với góc
## trên-trái ô 40×40 nơi vật đứng (đúng cách game gốc neo vật vào ô). Thời gian tính theo tick: 30 tick/giây như Survivor Boom.exe
## (hàm chọn khung ở 0x4c6160 lấy giây × 30.0; delay thiếu = 5 tick, delay ≤ 0 hoặc -1 = 1 tick).
##
## Màu đội của nhân vật: game gốc tô lại lớp "Adjust" trên CPU và giữ một ảnh riêng cho mỗi màu. Ở đây việc tô
## chạy trên GPU một lần (shader boom_team, đúng thuật toán của Survivor Boom.exe) rồi lưu ảnh kết quả, nên mọi chỗ vẽ
## sau đó chỉ là vẽ ảnh thường — không cần material riêng, gộp lô vẽ được, dùng được trong mọi CanvasItem.

const ROOT := "res://boomviet/data/orig/"
const TPS := 30.0
const RES := "hd"           # ảnh nhân vật: hd (gấp đôi) cho nét khi phóng to

## đội của bom-godot (Modes.TEAMS: đỏ, xanh, vàng, lá, cam, ngọc, tím, hồng) → bảng màu gốc (BoomTeam.PARAMS)
const TEAM_MAP := [0, 5, 1, 3, 2, 4, 6, 7]

static var _sets := {}
static var _baked := {}
static var _bake_shader: Shader
static var _map_index := {}
static var _outlines := {}

## Viền trắng của một khung sprite (để vẽ viền chớp quanh vật phẩm như game gốc).
## Trả {tex, off}: ảnh viền (trắng, dày w px) và độ lệch so với góc khung. Tạo một lần rồi giữ lại.
static func outline(path: String, name: String, fi: int, w := 2) -> Dictionary:
	var key := "%s/%s/%d/%d" % [path, name, fi, w]
	if _outlines.has(key): return _outlines[key]
	var st := sprite_set(path)
	var sp: Dictionary = st.get("sprites", {}).get(name, {})
	if sp.is_empty() or fi >= sp.f.size(): return {}
	var f: Array = sp.f[fi]
	var o := outline_of(st.tex[int(f[0])], Rect2i(int(f[1]), int(f[2]), int(f[3]), int(f[4])), w)
	if not o.is_empty(): o = {"tex": o.tex, "off": Vector2(f[5] - w, f[6] - w)}
	_outlines[key] = o
	return o

## viền trắng dày w px quanh vùng rect của ảnh tex → {tex, off (= -w,-w so với góc vùng)}
## fit: thu ảnh về cỡ này trước khi tạo viền (ảnh lớn vẽ thu nhỏ) — viền và off tính theo cỡ fit
static func outline_of(tex: Texture2D, rect: Rect2i, w := 2, fit := Vector2i.ZERO) -> Dictionary:
	if tex == null: return {}
	var key := "%d/%s/%d/%s" % [tex.get_instance_id(), rect, w, fit]
	if _outlines.has(key): return _outlines[key]
	_outlines[key] = {}
	var src := tex.get_image()
	if src == null: return {}
	if src.is_compressed(): src.decompress()
	src = src.get_region(rect)
	if fit.x > 0 and fit.y > 0 and fit != rect.size:
		src.convert(Image.FORMAT_RGBA8)
		src.resize(fit.x, fit.y, Image.INTERPOLATE_BILINEAR)
	var fw := src.get_width()
	var fh := src.get_height()
	var solid := func(x: int, y: int) -> bool: return x >= 0 and y >= 0 and x < fw and y < fh and src.get_pixel(x, y).a > 0.4
	var img := Image.create(fw + w * 2, fh + w * 2, false, Image.FORMAT_RGBA8)
	for y in img.get_height():
		for x in img.get_width():
			if solid.call(x - w, y - w): continue
			var hit := false
			for dy in range(-w, w + 1):
				for dx in range(-w, w + 1):
					if dx * dx + dy * dy <= w * w + 1 and solid.call(x - w + dx, y - w + dy):
						hit = true; break
				if hit: break
			if hit: img.set_pixel(x, y, Color.WHITE)
	_outlines[key] = {"tex": ImageTexture.create_from_image(img), "off": Vector2(-w, -w)}
	return _outlines[key]

# ================================================================ bộ sprite (fx, skin bóng, bộ ô bản đồ)

static func _read(path: String):
	if not FileAccess.file_exists(path): return null
	return JSON.parse_string(FileAccess.get_file_as_string(path))

## path: "fx", "bombdeco", "map/Tile00" → {sprites, tex} hoặc {} nếu chưa có dữ liệu
static func sprite_set(path: String) -> Dictionary:
	if not _sets.has(path):
		var d = _read(ROOT + path + ".json")
		if not (d is Dictionary):
			_sets[path] = {}
		else:
			var tex: Array[Texture2D] = []
			for i in int(d.pages):
				var p := "%s%s_%d.png" % [ROOT, path, i]
				tex.append(load(p) if ResourceLoader.exists(p) else null)
			_sets[path] = {"sprites": d.sprites, "tex": tex}
	return _sets[path]

static func sprite(path: String, name: String) -> Dictionary:
	var s := sprite_set(path)
	return s.sprites.get(name, {}) if not s.is_empty() else {}

static func has_sprite(path: String, name: String) -> bool:
	return not sprite(path, name).is_empty()

## khung đang hiện của chuỗi seq [[khung, tick], ...] tại thời điểm t (giây)
static func seq_frame(seq: Array, t: float, loop := true) -> int:
	if seq.is_empty(): return 0
	var total := 0
	for e in seq: total += maxi(1, int(e[1]))
	var tk := int(t * TPS)
	tk = posmod(tk, total) if loop else mini(tk, total - 1)
	for e in seq:
		tk -= maxi(1, int(e[1]))
		if tk < 0: return int(e[0])
	return int(seq[-1][0])

static func seq_time(seq: Array) -> float:
	var total := 0
	for e in seq: total += maxi(1, int(e[1]))
	return total / TPS

## vẽ khung fi của sprite; pos = góc trên-trái ô (đơn vị: điểm ảnh gốc × s)
static func draw(ci: CanvasItem, path: String, name: String, fi: int, pos: Vector2, mod := Color.WHITE, s := 1.0) -> bool:
	var st := sprite_set(path)
	if st.is_empty(): return false
	var sp: Dictionary = st.sprites.get(name, {})
	if sp.is_empty(): return false
	var frames: Array = sp.f
	if fi < 0 or fi >= frames.size(): return false
	var f: Array = frames[fi]
	var tex: Texture2D = st.tex[int(f[0])]
	if tex == null: return false
	ci.draw_texture_rect_region(tex, Rect2(pos.x + f[5] * s, pos.y + f[6] * s, f[3] * s, f[4] * s), Rect2(f[1], f[2], f[3], f[4]), mod)
	return true

## vẽ khung có chỉ số theo bảng gốc (fx giữ "map": chỉ số khung gốc → khung đã cắt)
static func draw_fx(ci: CanvasItem, name: String, orig_frame: int, pos: Vector2, mod := Color.WHITE, s := 1.0) -> bool:
	var sp := sprite("fx", name)
	if sp.is_empty(): return false
	var m: Array = sp.get("map", [])
	var fi: int = int(m[orig_frame]) if orig_frame < m.size() else orig_frame
	return draw(ci, "fx", name, fi, pos, mod, s)

## vẽ sprite fx chạy theo nhịp gốc của nó
static func draw_fx_anim(ci: CanvasItem, name: String, t: float, pos: Vector2, mod := Color.WHITE, s := 1.0, loop := true) -> bool:
	var sp := sprite("fx", name)
	if sp.is_empty(): return false
	return draw(ci, "fx", name, seq_frame(sp.seq, t, loop) if sp.has("seq") else 0, pos, mod, s)

## khiên bảo vệ: hoạt cảnh gốc Item/ShieldOn (8 khung 66×93, neo 13,92, mỗi khung 4 tick) quanh người đang bật khiên.
## center = tâm ô của nhân vật; left = số giây khiên còn lại (sắp hết thì nhấp nháy)
const SHIELD_PNG := "res://assets/ui/fx/shield_on.png"
static var _shield_tex: Texture2D
static func draw_shield(ci: CanvasItem, xf: Transform2D, center: Vector2, t: float, left: float) -> void:
	if _shield_tex == null: _shield_tex = load(SHIELD_PNG)
	var a := 0.35 if left < 0.5 and int(t * 12.0) % 2 else 1.0
	# nền bong bóng mờ để thấy khiên cả lúc vòng sáng gốc đang ở nhịp mảnh
	ci.draw_set_transform_matrix(xf * Transform2D(0, Vector2(1.0, 1.15), 0, center + Vector2(0, -12)))
	ci.draw_circle(Vector2.ZERO, 30, Color(0.35, 0.8, 1.0, 0.2 * a))
	ci.draw_arc(Vector2.ZERO, 30, 0, TAU, 40, Color(0.75, 0.95, 1.0, 0.7 * a), 2.0)
	ci.draw_set_transform_matrix(xf)
	var f := int(t * TPS / 4.0) % 8
	ci.draw_texture_rect_region(_shield_tex, Rect2(center + Vector2(-33, -72), Vector2(66, 93)), Rect2(1 + 68 * f, 1, 66, 93), Color(1, 1, 1, a))

## tỉ lệ co dãn của khung bóng nước đang hiện so với khung 0 (bóng bẹp ra → >1 theo chiều ngang)
static func bomb_squash(skin: String, t: float) -> Vector2:
	var sp := sprite("bombdeco", skin) if skin != "" else {}
	if sp.is_empty(): sp = sprite("fx", "Bomb/Bomb00")
	if sp.is_empty() or not sp.has("seq"): return Vector2.ONE
	var f: Array = sp.f[seq_frame(sp.seq, t)]
	var f0: Array = sp.f[0]
	return Vector2(float(f[3]) / maxf(1.0, f0[3]), float(f[4]) / maxf(1.0, f0[4]))

static func frame_size(path: String, name: String, fi := 0) -> Vector2:
	var sp := sprite(path, name)
	if sp.is_empty() or fi >= sp.f.size(): return Vector2.ZERO
	return Vector2(sp.f[fi][3], sp.f[fi][4])

# ================================================================ bộ ô bản đồ

static func map_index() -> Dictionary:
	if _map_index.is_empty():
		var d = _read(ROOT + "map/index.json")
		_map_index = d if d is Dictionary else {"_": {}}
	return _map_index

static func has_map(tileset: String) -> bool:
	return map_index().has(tileset)

# ================================================================ nhân vật

static func char_data(id: String, res := RES) -> Dictionary:
	return BoomDB.character("chars", id, res)

static func has_char(id: String) -> bool:
	return id != "" and not char_data(id).is_empty()

static func orig_team(team_index: int) -> int:
	return TEAM_MAP[posmod(team_index, TEAM_MAP.size())]

## ảnh atlas của nhân vật đã tô màu đội (team theo bảng gốc 0..7). Lần đầu trả ảnh gốc và tô nền ở GPU.
static func char_textures(id: String, team: int, res := RES) -> Array:
	return _team_textures("chars", id, team, res)

## như char_textures cho thân avatar (lớp A/B/C mặc được đồ) hoặc đồ gốc ("items")
static func _team_textures(kind: String, id: String, team: int, res: String) -> Array:
	var src := _bake_source(kind, id, res)
	if src.is_empty(): return []
	if team <= 0: return src.textures
	var key := "%s/%s/%s/%d" % [kind, res, id, team]
	if _baked.has(key):
		return _baked[key] if _baked[key] != null else src.textures
	_baked[key] = null
	_bake.call_deferred(kind, id, team, key, res)
	return src.textures

## {textures, rects (mỗi trang: Rect2i → có tô màu đội)}
static func _bake_source(kind: String, id: String, res: String) -> Dictionary:
	if kind == "emote":
		var et := emote_texture(id)
		var ea: Dictionary = emote_index().get("anims", {}).get(id, {})
		if et == null or ea.is_empty(): return {}
		var er := {}
		for l in ea.l:
			for f in l[1]:
				if f is Array: er[Rect2i(int(f[0]), int(f[1]), int(f[2]), int(f[3]))] = int(l[0]) == 1
		return {"textures": [et], "rects": [er]}
	if kind == "deco":
		var dt := deco_texture(id)
		var de := deco(id)
		if dt == null or de.is_empty(): return {}
		var dr := {}
		for layers in de.dirs.values():
			for l in layers:
				for f in l[1]:
					if f is Array: dr[Rect2i(int(f[0]), int(f[1]), int(f[2]), int(f[3]))] = int(l[0]) == 1
		return {"textures": [dt], "rects": [dr]}
	if kind == "items":
		var t := BoomDB.item_texture(id, res)
		var it := BoomDB.item(id)
		if t == null or it.is_empty(): return {}
		var k := 2 if res == "hd" else 1
		var d := {}
		for key in ["S", "A"]:
			for f in it[key]:
				if f is Array: d[Rect2i(int(f[0]) * k, int(f[1]) * k, int(f[2]) * k, int(f[3]) * k)] = key == "A"
		return {"textures": [t], "rects": [d]}
	var body := BoomDB.character(kind, id, res)
	if body.is_empty(): return {}
	return {"textures": body.textures, "rects": _piece_rects(body)}

## các vùng Static / Adjust trên từng trang atlas
static func _piece_rects(body: Dictionary) -> Array:
	var pages := []
	for i in body.textures.size(): pages.append({})
	for a in body.data.anims.values():
		for fr in a.frames:
			for p in fr:
				var r := Rect2i(int(p[1]), int(p[2]), int(p[3]), int(p[4]))
				var d: Dictionary = pages[int(p[0])]
				# trùng ảnh giữa mảnh thường và mảnh màu đội (hiếm) → giữ nguyên bản
				d[r] = int(p[7]) == 1 and (not d.has(r) or d[r])
	return pages

static func _bake(kind: String, id: String, team: int, key: String, res: String) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var src := _bake_source(kind, id, res)
	if tree == null or src.is_empty(): return
	if _bake_shader == null:
		_bake_shader = Shader.new()
		# vẽ lên nền trong suốt: blend premul giữ nguyên màu + độ trong của điểm ảnh gốc
		_bake_shader.code = (load("res://boomviet/shaders/boom_team.gdshader") as Shader).code.replace(
			"shader_type canvas_item;", "shader_type canvas_item;\nrender_mode blend_premul_alpha;")
	var mat := ShaderMaterial.new()
	mat.shader = _bake_shader
	var col := BoomTeam.encode(BoomTeam.params_of(team))
	var vps: Array[SubViewport] = []
	for pi in src.textures.size():
		var tex: Texture2D = src.textures[pi]
		var vp := SubViewport.new()
		vp.size = tex.get_size()
		vp.transparent_bg = true
		vp.disable_3d = true
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		var painter := _Painter.new()
		painter.tex = tex
		painter.rects = src.rects[pi]
		painter.col = col
		painter.material = mat
		painter.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		vp.add_child(painter)
		tree.root.add_child(vp)
		vps.append(vp)
	await RenderingServer.frame_post_draw
	var out: Array[Texture2D] = []
	for vp in vps:
		out.append(ImageTexture.create_from_image(vp.get_texture().get_image()))
		vp.queue_free()
	_baked[key] = out

class _Painter extends Node2D:
	var tex: Texture2D
	var rects: Dictionary
	var col: Color
	func _draw() -> void:
		for r in rects:
			draw_texture_rect_region(tex, Rect2(r), Rect2(r), col if rects[r] else Color.WHITE)

## vẽ nhân vật. xf: phép biến đổi tới điểm neo của nhân vật (góc dưới-trái ô 40×40 nó đứng), 1 đơn vị = 1 px gốc.
## opts: frame (khung cố định), loop (mặc định true), alpha, res ("hd"/"sd")
static func draw_char(ci: CanvasItem, xf: Transform2D, id: String, team: int, anim: String, t: float, opts := {}) -> bool:
	var res: String = opts.get("res", RES)
	var body := char_data(id, res)
	if body.is_empty(): return false
	var anims: Dictionary = body.data.anims
	if not anims.has(anim):
		anim = "WalkDown" if anims.has("WalkDown") else anims.keys()[0]
	var a: Dictionary = anims[anim]
	var fi: int = opts.frame if opts.has("frame") else seq_frame(a.seq, t, opts.get("loop", true))
	if fi < 0 or fi >= a.frames.size(): return false
	var items: Array = opts.get("items", [])
	if not items.is_empty() and _draw_avatar(ci, xf, id, team, anim, fi, items, res, Color(1, 1, 1, opts.get("alpha", 1.0))): return true
	var tex := char_textures(id, team, res)
	var inv := 1.0 / float(body.data.scale)
	var mod := Color(1, 1, 1, opts.get("alpha", 1.0))
	ci.draw_set_transform_matrix(xf)
	for p in a.frames[fi]:
		ci.draw_texture_rect_region(tex[int(p[0])], Rect2(p[5] * inv, p[6] * inv, p[3] * inv, p[4] * inv), Rect2(p[1], p[2], p[3], p[4]), mod)
	ci.draw_set_transform_matrix(Transform2D.IDENTITY)
	return true

## Nhân vật mặc đồ gốc: thân avatar (lớp A đầu/mặt, B thân, C tóc) + đồ chèn lớp theo luật của Survivor Boom.exe:
##   10 → thay A | 20/21 → thay B | 22 → bộ đồ thay B và bỏ C | 40/41 → thay C
##   50 → chồng sau A (kính) | 60 → chồng sau C (trang trí đầu) | 30 → sau lưng (quay lưng thì vẽ sau cùng)
static func _draw_avatar(ci: CanvasItem, xf: Transform2D, id: String, team: int, anim: String, fi: int, items: Array, res: String, mod: Color) -> bool:
	var av := BoomDB.character("avatar", id, res)
	if av.is_empty() or not av.data.anims.has(anim): return false
	var frames: Array = av.data.anims[anim].frames
	if fi >= frames.size(): return false
	var lay: Dictionary = BoomDB.items().lay
	if not lay.has(anim) or fi >= lay[anim].size(): return false
	var li := int(lay[anim][fi])
	var slot := {"A": "", "B": "", "C": ""}
	var full := false
	var o30 := []
	var o50 := []
	var o60 := []
	for code in items:
		var it := BoomDB.item(code)
		if it.is_empty(): continue
		match String(it.type):
			"10": slot.A = code
			"20", "21":
				if not full: slot.B = code
			"22": slot.B = code; full = true
			"40", "41": slot.C = code
			"30": o30.append(code)
			"50": o50.append(code)
			"60": o60.append(code)
	var order := []
	var away := anim.contains("Up")
	if not away: order.append_array(o30)
	order.append(slot.A if slot.A != "" else "#A")
	order.append_array(o50)
	order.append(slot.B if slot.B != "" else "#B")
	if not full: order.append(slot.C if slot.C != "" else "#C")
	order.append_array(o60)
	if away: order.append_array(o30)
	var btex := _team_textures("avatar", id, team, res)
	var inv := 1.0 / float(av.data.scale)
	var k := 2.0 if res == "hd" else 1.0
	ci.draw_set_transform_matrix(xf)
	for layer in order:
		if layer.begins_with("#"):
			var want: String = layer.substr(1)
			for p in frames[fi]:
				if p[8] == want:
					ci.draw_texture_rect_region(btex[int(p[0])], Rect2(p[5] * inv, p[6] * inv, p[3] * inv, p[4] * inv), Rect2(p[1], p[2], p[3], p[4]), mod)
			continue
		var it := BoomDB.item(layer)
		var tx := _team_textures("items", layer, team, res)
		if tx.is_empty(): continue
		for key in ["A", "S"]:   # lớp màu đội nằm dưới lớp thường
			var arr: Array = it[key]
			if li >= arr.size() or not (arr[li] is Array): continue
			var f: Array = arr[li]
			ci.draw_texture_rect_region(tx[0], Rect2(f[4], f[5], f[2], f[3]), Rect2(f[0] * k, f[1] * k, f[2] * k, f[3] * k), mod)
	ci.draw_set_transform_matrix(Transform2D.IDENTITY)
	return true

## vẽ riêng một món đồ gốc (không có thân nhân vật), canh giữa và phóng vừa khung rect — dùng cho ô hàng Siêu Thị.
## Lấy khung đứng quay mặt (WalkDown khung 0); món không hiện khi quay mặt (vd. đồ sau lưng) thì lấy WalkUp.
static func draw_item(ci: CanvasItem, rect: Rect2, code: String, team := 0, res := "hd", max_k := 3.0) -> bool:
	var it := BoomDB.item(code)
	if it.is_empty(): return false
	var tx := _team_textures("items", code, team, res)
	if tx.is_empty(): return false
	var lay: Dictionary = BoomDB.items().lay
	var k := 2.0 if res == "hd" else 1.0
	for anim in ["WalkDown", "WalkUp"]:
		if not lay.has(anim) or lay[anim].is_empty(): continue
		var li := int(lay[anim][0])
		var parts := []
		var box := Rect2()
		for key in ["A", "S"]:   # lớp màu đội nằm dưới lớp thường
			var arr: Array = it.get(key, [])
			if li >= arr.size() or not (arr[li] is Array): continue
			var f: Array = arr[li]
			var r := Rect2(f[4], f[5], f[2], f[3])
			box = r if parts.is_empty() else box.merge(r)
			parts.append(f)
		if parts.is_empty(): continue
		var s := minf(max_k, minf(rect.size.x / box.size.x, rect.size.y / box.size.y))
		var off := rect.position + (rect.size - box.size * s) / 2 - box.position * s
		ci.draw_set_transform(off, 0, Vector2(s, s))
		for f in parts:
			ci.draw_texture_rect_region(tx[0], Rect2(f[4], f[5], f[2], f[3]), Rect2(f[0] * k, f[1] * k, f[2] * k, f[3] * k))
		ci.draw_set_transform_matrix(Transform2D.IDENTITY)
		return true
	return false

# ================================================================ đồ trang trí nhân vật (deco) — nhóm "Trang Phục" gốc
## dữ liệu do tools/boomviet/build_deco.py sinh ra ở res://boomviet/data/deco (xem chú thích trong tệp đó)
const DECO_DIR := "res://boomviet/data/deco/"
const DECO_SLOTS := ["dhead", "dtop", "dbody", "dback", "dfx"]
static var _deco_index := {}
static var _deco_tex := {}
static var _deco_icons := []

static func deco_index() -> Dictionary:
	if _deco_index.is_empty():
		var f := FileAccess.open(DECO_DIR + "index.json", FileAccess.READ)
		if f != null:
			var d = JSON.parse_string(f.get_as_text())
			if d is Dictionary: _deco_index = d
	return _deco_index

static func deco(code: String) -> Dictionary:
	return deco_index().get(code, {})

static func deco_texture(code: String) -> Texture2D:
	if not _deco_tex.has(code):
		var p := DECO_DIR + code + ".png"
		_deco_tex[code] = load(p) if ResourceLoader.exists(p) else null
	return _deco_tex[code]

## món có vẽ sau lưng nhân vật ở hướng d không (z < 0, trừ khi quay lưng)
static func deco_behind(code: String, d: String) -> bool:
	return int(deco(code).get("z", 0)) < 0 and d != "Up"

## vẽ món deco gắn lên nhân vật. axf: phép biến đổi tới điểm neo nhân vật (góc dưới-trái ô 40×40), 1 đơn vị = 1 px gốc.
## d: Down/Left/Right/Up; t: giây (nhịp 30 tick/giây)
static func draw_deco(ci: CanvasItem, axf: Transform2D, code: String, team: int, d: String, t: float, mod := Color.WHITE) -> bool:
	var e := deco(code)
	if e.is_empty(): return false
	var dirs: Dictionary = e.dirs
	var key: String = d if dirs.has(d) else ("*" if dirs.has("*") else ("Down" if dirs.has("Down") else String(dirs.keys()[0])))
	var layers: Array = dirs[key]
	var st: Dictionary = e.get("st", {})
	var seq: Array = st.get(key, st.get("*", st.get("Down", [])))
	var n := 0
	for l in layers: n = maxi(n, l[1].size())
	if n == 0: return false
	var fi := seq_frame(seq, t) if not seq.is_empty() else int(t * TPS / 5.0) % n
	var tx := _team_textures("deco", code, team, "hd")
	if tx.is_empty(): return false
	ci.draw_set_transform_matrix(axf)
	for l in layers:   # lớp màu đội đứng trước trong danh sách → nằm dưới
		var fr: Array = l[1]
		if fi >= fr.size() or not (fr[fi] is Array): continue
		var f: Array = fr[fi]
		ci.draw_texture_rect_region(tx[0], Rect2(f[4], f[5], f[2] / 2.0, f[3] / 2.0), Rect2(f[0], f[1], f[2], f[3]), mod)
	ci.draw_set_transform_matrix(Transform2D.IDENTITY)
	return true

## icon ô hàng của món deco, canh giữa và phóng vừa rect
static func draw_deco_icon(ci: CanvasItem, rect: Rect2, code: String, max_k := 2.0) -> bool:
	var ic = deco(code).get("icon")
	if not (ic is Array): return false
	while _deco_icons.size() <= int(ic[0]):
		var p := DECO_DIR + "icons_%d.png" % _deco_icons.size()
		_deco_icons.append(load(p) if ResourceLoader.exists(p) else null)
	var t: Texture2D = _deco_icons[int(ic[0])]
	if t == null: return false
	var sz := Vector2(ic[3], ic[4])
	var k := minf(max_k, minf(rect.size.x / sz.x, rect.size.y / sz.y))
	ci.draw_texture_rect_region(t, Rect2(rect.position + (rect.size - sz * k) / 2, sz * k), Rect2(ic[1], ic[2], ic[3], ic[4]))
	return true

# ================================================================ trang trí ô người chơi (Slot/*)
## dữ liệu do tools/boomviet/build_slot.py sinh ra. Nhóm: sbg nền ô, sprop đồ trang trí ô, sfx hiệu ứng ô,
## slvl bảng cấp, sname viền tên, slad viền đẳng, sfan pháo mừng. Nhịp theo bảng riêng trong Survivor Boom.exe.
const SLOT_DIR := "res://boomviet/data/slot/"
static var _slot_index := {}
static var _slot_tex := {}
static var _slot_icons: Texture2D

static func slot_index() -> Dictionary:
	if _slot_index.is_empty():
		var f := FileAccess.open(SLOT_DIR + "index.json", FileAccess.READ)
		if f != null:
			var d = JSON.parse_string(f.get_as_text())
			if d is Dictionary: _slot_index = d
	return _slot_index

static func slot_item(name: String) -> Dictionary:
	return slot_index().get("items", {}).get(name, {})

## vẽ món trang trí ô: khung gốc (w×h px gốc) được kéo vào rect (có thể kéo dãn không đều)
static func draw_slot(ci: CanvasItem, rect: Rect2, name: String, t: float, mod := Color.WHITE) -> bool:
	var e := slot_item(name)
	if e.is_empty(): return false
	var fr: Array = e.f
	var fi := seq_frame(e.seq, t)
	if fi < 0 or fi >= fr.size() or not (fr[fi] is Array): return false
	if not _slot_tex.has(name):
		var p := SLOT_DIR + name + ".png"
		_slot_tex[name] = load(p) if ResourceLoader.exists(p) else null
	var tx: Texture2D = _slot_tex[name]
	if tx == null: return false
	var k := rect.size / Vector2(e.w, e.h)
	var f: Array = fr[fi]
	ci.draw_texture_rect_region(tx, Rect2(rect.position + Vector2(f[4], f[5]) * k, Vector2(f[2], f[3]) / 2.0 * k), Rect2(f[0], f[1], f[2], f[3]), mod)
	return true

## icon ô hàng của Viền tên (IDDeco_C####icon), canh giữa rect
static func draw_slot_icon(ci: CanvasItem, rect: Rect2, name: String, max_k := 1.5) -> bool:
	var ic = slot_index().get("icons", {}).get(name)
	if not (ic is Array): return false
	if _slot_icons == null and ResourceLoader.exists(SLOT_DIR + "icons.png"): _slot_icons = load(SLOT_DIR + "icons.png")
	if _slot_icons == null: return false
	var sz := Vector2(ic[2], ic[3])
	var k := minf(max_k, minf(rect.size.x / sz.x, rect.size.y / sz.y))
	ci.draw_texture_rect_region(_slot_icons, Rect2(rect.position + (rect.size - sz * k) / 2, sz * k), Rect2(ic[0], ic[1], ic[2], ic[3]))
	return true

# ================================================================ biểu cảm gốc (Emotion/*)
## dữ liệu do tools/boomviet/build_emote.py sinh ra. Biểu cảm = cả nhân vật diễn hoạt cảnh bằng ngoại hình
## mặc định (đồ đang mặc ẩn đi), lớp Adjust tô màu đội. Survivor Boom.exe (0x46e300) chọn ảnh của chính nhân vật,
## thiếu thì C9999 (bộ dùng chung) rồi lần lượt C00…C07.
const EMOTE_DIR := "res://boomviet/data/emote/"
const EMOTE_FALLBACK := ["C9999", "C00", "C01", "C02", "C03", "C04", "C05", "C06", "C07"]
static var _emote_index := {}
static var _emote_tex := {}
static var _emote_icons: Texture2D

static func emote_index() -> Dictionary:
	if _emote_index.is_empty():
		var f := FileAccess.open(EMOTE_DIR + "index.json", FileAccess.READ)
		if f != null:
			var d = JSON.parse_string(f.get_as_text())
			if d is Dictionary: _emote_index = d
	return _emote_index

## khoá hoạt cảnh "Cxx-mã" cho nhân vật gốc oid diễn biểu cảm code ("" nếu không có)
static func emote_key(oid: String, code: String) -> String:
	var an: Dictionary = emote_index().get("anims", {})
	for c in [oid] + EMOTE_FALLBACK:
		if an.has(c + "-" + code): return c + "-" + code
	return ""

## nhân vật oid có hoạt cảnh riêng cho biểu cảm này không (hay mượn của nhân vật khác)
static func emote_own(oid: String, code: String) -> bool:
	return emote_index().get("anims", {}).has(oid + "-" + code)

static func emote_len(key: String) -> float:
	var a: Dictionary = emote_index().get("anims", {}).get(key, {})
	return seq_time(a.get("seq", [])) if not a.is_empty() else 0.0

static func emote_has_sound(code: String) -> bool:
	return emote_index().get("sound", []).has(code)

static func emote_texture(key: String) -> Texture2D:
	if not _emote_tex.has(key):
		var p := EMOTE_DIR + key + ".png"
		_emote_tex[key] = load(p) if ResourceLoader.exists(p) else null
	return _emote_tex[key]

## vẽ biểu cảm đã diễn được t giây; xf tới góc trên-trái ô 40×40 nhân vật đứng (1 đơn vị = 1 px gốc).
## Trả false khi đã diễn xong (loop = false) hoặc không có ảnh.
static func draw_emote(ci: CanvasItem, xf: Transform2D, key: String, team: int, t: float, loop := false, mod := Color.WHITE) -> bool:
	var a: Dictionary = emote_index().get("anims", {}).get(key, {})
	if a.is_empty(): return false
	if not loop and t >= seq_time(a.seq): return false
	var fi := seq_frame(a.seq, t, loop)
	var tx := _team_textures("emote", key, team, "hd")
	if tx.is_empty(): return false
	ci.draw_set_transform_matrix(xf)
	for l in a.l:   # lớp màu đội đứng trước → nằm dưới
		var fr: Array = l[1]
		if fi >= fr.size() or not (fr[fi] is Array): continue
		var f: Array = fr[fi]
		ci.draw_texture_rect_region(tx[0], Rect2(f[4], f[5], f[2] / 2.0, f[3] / 2.0), Rect2(f[0], f[1], f[2], f[3]), mod)
	ci.draw_set_transform_matrix(Transform2D.IDENTITY)
	return true

## icon gốc của biểu cảm, canh giữa và phóng vừa rect
static func draw_emote_icon(ci: CanvasItem, rect: Rect2, code: String, mod := Color.WHITE, max_k := 1.0) -> bool:
	var ic = emote_index().get("icons", {}).get(code)
	if not (ic is Array): return false
	if _emote_icons == null and ResourceLoader.exists(EMOTE_DIR + "icons.png"): _emote_icons = load(EMOTE_DIR + "icons.png")
	if _emote_icons == null: return false
	var sz := Vector2(ic[2], ic[3])
	var k := minf(max_k, minf(rect.size.x / sz.x, rect.size.y / sz.y))
	ci.draw_texture_rect_region(_emote_icons, Rect2(rect.position + (rect.size - sz * k) / 2, sz * k), Rect2(ic[0], ic[1], ic[2], ic[3]), mod)
	return true

# ================================================================ thú cưng (Pet001…Pet094)
## dữ liệu do tools/boomviet/build_pet.py sinh ra ở res://boomviet/data/pet
const PET_DIR := "res://boomviet/data/pet/"
static var _pet_index := {}
static var _pet_tex := {}

static func pet_index() -> Dictionary:
	if _pet_index.is_empty():
		var f := FileAccess.open(PET_DIR + "index.json", FileAccess.READ)
		if f != null:
			var d = JSON.parse_string(f.get_as_text())
			if d is Dictionary: _pet_index = d
	return _pet_index

## thời lượng (giây) của một động tác thú cưng
static func pet_anim_len(pid: String, anim: String) -> float:
	var a: Dictionary = pet_index().get(pid, {}).get(anim, {})
	return seq_time(a.get("seq", [])) if not a.is_empty() else 0.0

## vẽ thú cưng. xf: phép biến đổi tới góc trên-trái ô 40×40 mà con thú đứng (1 đơn vị = 1 px gốc).
## anim: WalkingDown/Left/Right/Up, Blink, Start, Win, Fluster, Out. frame >= 0: ép khung.
static func draw_pet(ci: CanvasItem, xf: Transform2D, pid: String, anim: String, t: float, loop := true, mod := Color.WHITE, frame := -1) -> bool:
	var e: Dictionary = pet_index().get(pid, {})
	if e.is_empty(): return false
	if not e.has(anim): anim = "Blink"
	var a: Dictionary = e[anim]
	var fr: Array = a.f
	var fi := frame if frame >= 0 else seq_frame(a.seq, t, loop)
	if fi < 0 or fi >= fr.size() or not (fr[fi] is Array): return false
	if not _pet_tex.has(pid):
		var p := PET_DIR + pid + ".png"
		_pet_tex[pid] = load(p) if ResourceLoader.exists(p) else null
	var tx: Texture2D = _pet_tex[pid]
	if tx == null: return false
	var f: Array = fr[fi]
	ci.draw_set_transform_matrix(xf)
	ci.draw_texture_rect_region(tx, Rect2(f[4], f[5], f[2] / 2.0, f[3] / 2.0), Rect2(f[0], f[1], f[2], f[3]), mod)
	ci.draw_set_transform_matrix(Transform2D.IDENTITY)
	return true

# ================================================================ vệt chạy (Blur/*)
## dữ liệu do tools/boomviet/build_blur.py sinh ra (tâm khung ở tâm ô)
## Survivor Boom.exe (0x447b50) vẽ MỘT hình vệt lặp vòng gắn sau lưng nhân vật, góc khung đặt tại
## vị trí nhân vật + bảng lệch theo hướng (x: -24/-32/-116/-32, y: -44/-31/-44/-126 cho Left/Up/Right/Down,
## trừ thêm 10, 9) → quy về lệch so với khung đặt giữa ô:
const BLUR_DIR := "res://boomviet/data/blur/"
const BLUR_SHIFT := {"Right": Vector2(-44.5, -10), "Left": Vector2(47.5, -10), "Up": Vector2(1, 41.5), "Down": Vector2(1, -53.5)}
const BLUR_MIN_SPEED := 6     # exe chỉ vẽ vệt khi tốc độ ≥ 5.99
const FLOOR_LIFE := 0.51      # dấu FloorEffect mờ dần: alpha = 255 - 15 × nhịp 30 ms, xoá sau 510 ms
const FLOOR_MAX := 10         # mỗi người tối đa 10 dấu sàn cùng lúc

## vệt dạng dấu thả trên sàn (FloorEffect1xx) thay vì hình gắn sau lưng
static func blur_is_floor(bid: String) -> bool: return bid.begins_with("FloorEffect")
static var _blur_index := {}
static var _blur_tex := {}

static func blur_index() -> Dictionary:
	if _blur_index.is_empty():
		var f := FileAccess.open(BLUR_DIR + "index.json", FileAccess.READ)
		if f != null:
			var d = JSON.parse_string(f.get_as_text())
			if d is Dictionary: _blur_index = d
	return _blur_index

## thời lượng (giây) một cụm hạt của vệt chạy
static func blur_len(bid: String, dir: String) -> float:
	var a: Dictionary = blur_index().get(bid, {}).get(dir, {})
	return seq_time(a.get("seq", [])) if not a.is_empty() else 0.0

## vẽ vệt chạy ở thời điểm t giây; xf tới góc trên-trái ô nhân vật (1 đơn vị = 1 px gốc)
## dir: Down/Up/Left/Right; vệt thường tự lệch ra sau lưng theo BLUR_SHIFT. Trả false khi hết hoạt cảnh (loop = false).
## frame ≥ 0: vẽ đúng một khung cố định (dấu sàn FloorEffect gốc không chạy hoạt cảnh, mỗi dấu lấy khung kế tiếp)
static func draw_blur(ci: CanvasItem, xf: Transform2D, bid: String, dir: String, t: float, loop := false, mod := Color.WHITE, frame := -1) -> bool:
	var a: Dictionary = blur_index().get(bid, {}).get(dir, {})
	if a.is_empty(): return false
	if frame < 0 and not loop and t >= seq_time(a.seq): return false
	var fi := seq_frame(a.seq, t, loop) if frame < 0 else posmod(frame, maxi(1, a.f.size()))
	if fi < 0 or fi >= a.f.size() or not (a.f[fi] is Array): return true
	if not _blur_tex.has(bid):
		var p := BLUR_DIR + bid + ".png"
		_blur_tex[bid] = load(p) if ResourceLoader.exists(p) else null
	var tx: Texture2D = _blur_tex[bid]
	if tx == null: return false
	var f: Array = a.f[fi]
	var sh: Vector2 = Vector2.ZERO if blur_is_floor(bid) else BLUR_SHIFT.get(dir, Vector2.ZERO)
	ci.draw_set_transform_matrix(xf)
	ci.draw_texture_rect_region(tx, Rect2(f[4] + sh.x, f[5] + sh.y, f[2] / 2.0, f[3] / 2.0), Rect2(f[0], f[1], f[2], f[3]), mod)
	ci.draw_set_transform_matrix(Transform2D.IDENTITY)
	return true

## mã nhân vật gốc của món đồ: "A08_21_0005" → "C08"
static func item_char(code: String) -> String:
	return "C" + code.substr(1, 2)

## số khung của động tác (0 nếu không có)
static func anim_frames(id: String, anim: String, res := RES) -> int:
	var body := char_data(id, res)
	if body.is_empty() or not body.data.anims.has(anim): return 0
	return body.data.anims[anim].frames.size()

static func anim_length(id: String, anim: String) -> float:
	var body := char_data(id)
	if body.is_empty() or not body.data.anims.has(anim): return 0.0
	return seq_time(body.data.anims[anim].seq)

## danh sách nhân vật gốc có đủ 4 hướng đi (chỉ đọc json, chưa nạp ảnh)
static func playable_ids() -> Array:
	var out := []
	for id in BoomDB.index().get("chars", []):
		var d = _read("%s/sd/chars/%s.json" % [BoomDB.ROOT, id])
		if not (d is Dictionary): continue
		var an: Dictionary = d.anims
		if an.has("WalkDown") and an.has("WalkUp") and an.has("WalkLeft") and an.has("WalkRight"):
			out.append(id)
	return out

## kiểm tra có dữ liệu mà không nạp ảnh
static func char_exists(id: String) -> bool:
	return id != "" and FileAccess.file_exists("%s/%s/chars/%s.json" % [BoomDB.ROOT, RES, id])

# ================================================================ skin bóng gốc (BombDeco)

static func bomb_skins() -> Array:
	var s := sprite_set("bombdeco")
	return s.sprites.keys() if not s.is_empty() else []

## vẽ quả bóng ở ô (góc trên-trái pos); skin "" = bóng thường Bomb00
static func draw_bomb(ci: CanvasItem, skin: String, t: float, pos: Vector2, mod := Color.WHITE, s := 1.0) -> bool:
	if skin != "":
		var sp := sprite("bombdeco", skin)
		if not sp.is_empty():
			return draw(ci, "bombdeco", skin, seq_frame(sp.seq, t), pos, mod, s)
	return draw_fx_anim(ci, "Bomb/Bomb00", t, pos, mod, s)

# ================================================================ cảnh nền

static func bg(name: String) -> Texture2D:
	var p := ROOT + "bg/" + name + ".jpg"
	return load(p) if ResourceLoader.exists(p) else null
