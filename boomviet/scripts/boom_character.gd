@tool
class_name BoomCharacter
extends Node2D
## Nhân vật Survivor Boom vẽ theo đúng cách của game gốc:
##  - các lớp vẽ chồng theo thứ tự của Survivor Boom.exe, lớp màu đội (Adjust) nằm dưới lớp Static,
##  - nhân vật mặc được đồ (C02, C06...) ghép đồ avatar theo luật chèn lớp A/B/C của game,
##  - màu đội đổi bằng shader (không tạo ảnh riêng cho từng màu như game gốc).
## Gốc toạ độ của node = điểm neo (chân nhân vật). 1 đơn vị = 1 điểm ảnh bản thường (sd).
##
## Đừng đặt modulate của node thành màu khác trắng: màu đỉnh mang tham số màu đội.
## Muốn mờ dần thì dùng thuộc tính opacity.

signal animation_finished(anim: String)

## Mã nhân vật, vd "C01". Xem BoomDB.index().
@export var char_id := "C01":
	set(v): char_id = v; _reload()
## true = dùng thân avatar (lớp A/B/C) để mặc đồ; chỉ có ở C02, C06, C08...
@export var avatar := false:
	set(v): avatar = v; _reload()
## Mã đồ avatar đang mặc, vd ["A02_41_0001", "A02_20_0003"].
@export var items: PackedStringArray = []:
	set(v): items = v; _rebuild_order(); queue_redraw()
## Màu đội 0..7 (xem BoomTeam.NAMES).
@export_range(0, 7) var team := 0:
	set(v): team = v; queue_redraw()
## Dùng màu tuỳ ý thay cho bảng màu đội: (xoay sắc độ°, % bão hoà, % sáng).
@export var use_custom_color := false:
	set(v): use_custom_color = v; queue_redraw()
@export var custom_color := Vector3(0, 0, 0):
	set(v): custom_color = v; queue_redraw()
## Tên động tác: WalkDown, WalkUp, WalkLeft, WalkRight, Blink, Hurrah, Die, Faint, Ride*, Start, Throw...
@export var anim := "WalkDown":
	set(v):
		if v != anim:
			anim = v; _seq_pos = 0; _tick_acc = 0.0; _rebuild_order(); queue_redraw()
@export var playing := true
@export var loop := true
## Ảnh HD (gấp đôi) — nét hơn khi phóng to/chạy độ phân giải cao.
@export var hd := true:
	set(v): hd = v; _reload()
@export_range(0.0, 1.0) var opacity := 1.0:
	set(v): opacity = v; queue_redraw()
## Số tick mỗi giây. delay trong dữ liệu tính theo tick: Survivor Boom.exe dùng 30 tick/giây.
@export var ticks_per_second := 30.0
@export var speed_scale := 1.0

var _body := {}          # BoomDB.character(...)
var _seq_pos := 0
var _tick_acc := 0.0
var _order: Array = []   # danh sách lớp cần vẽ (luật ghép của game gốc)

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	material = BoomDB.material()
	_reload()

func _reload() -> void:
	if not is_inside_tree():
		return
	var res := "hd" if hd else "sd"
	_body = BoomDB.character("avatar" if avatar else "chars", char_id, res)
	if _body.is_empty() and avatar:
		_body = BoomDB.character("chars", char_id, res)
	if not _body.is_empty() and not _body.data.anims.has(anim):
		anim = _body.data.anims.keys()[0]
	_seq_pos = 0
	_tick_acc = 0.0
	_rebuild_order()
	queue_redraw()

## Các động tác có của nhân vật này.
func animations() -> PackedStringArray:
	return PackedStringArray(_body.data.anims.keys()) if not _body.is_empty() else PackedStringArray()

func play(name: String, from_start := true) -> void:
	anim = name
	if from_start:
		_seq_pos = 0
		_tick_acc = 0.0
	playing = true

func current_frame() -> int:
	var a := _anim_data()
	if a.is_empty() or a.seq.is_empty():
		return 0
	return int(a.seq[min(_seq_pos, a.seq.size() - 1)][0])

func _anim_data() -> Dictionary:
	if _body.is_empty():
		return {}
	return _body.data.anims.get(anim, {})

func _process(delta: float) -> void:
	if not playing or _body.is_empty():
		return
	var a := _anim_data()
	if a.is_empty() or a.seq.size() < 2:
		return
	_tick_acc += delta * ticks_per_second * speed_scale
	var changed := false
	while true:
		var ticks := maxf(1.0, float(a.seq[_seq_pos][1]))
		if _tick_acc < ticks:
			break
		_tick_acc -= ticks
		_seq_pos += 1
		changed = true
		if _seq_pos >= a.seq.size():
			if loop:
				_seq_pos = 0
			else:
				_seq_pos = a.seq.size() - 1
				playing = false
				animation_finished.emit(anim)
				break
	if changed:
		queue_redraw()

# ------------------------------------------------------------------ luật ghép đồ

## Dựng thứ tự lớp như Survivor Boom.exe (hàm ~0x687a00):
##  10 -> thay lớp A (mặt) | 20, 21 -> thay lớp B (áo) nếu không mặc bộ liền
##  40, 41 -> thay lớp C (tóc/mũ trùm) | 22 -> bộ liền: thay B và bỏ lớp C
##  50 -> chồng sau A (kính) | 60 -> chồng sau C (nón)
##  30 -> sau lưng (vẽ đầu tiên), riêng động tác quay lưng (tên có "Up") thì vẽ cuối cùng
## Thứ tự: [30] A [50] B [C] [60] [30 nếu quay lưng]
func _rebuild_order() -> void:
	_order.clear()
	if _body.is_empty():
		return
	if _body.data.kind != "avatar":
		_order.append({"body": ""})
		return
	var slot := {"A": {"body": "A"}, "B": {"body": "B"}, "C": {"body": "C"}}
	var full_set := false
	var over50: Array = []
	var over60: Array = []
	var over30: Array = []
	for code in items:
		var it := BoomDB.item(code)
		if it.is_empty():
			continue
		match String(it.type):
			"10": slot["A"] = {"item": code}
			"20", "21":
				if not full_set: slot["B"] = {"item": code}
			"40", "41": slot["C"] = {"item": code}
			"22":
				slot["B"] = {"item": code}
				full_set = true
			"50": over50.append({"item": code})
			"60": over60.append({"item": code})
			"30": over30.append({"item": code})
	var facing_away := anim.contains("Up")
	if not facing_away: _order.append_array(over30)
	_order.append(slot["A"])
	_order.append_array(over50)
	_order.append(slot["B"])
	if not full_set: _order.append(slot["C"])
	_order.append_array(over60)
	if facing_away: _order.append_array(over30)

# ------------------------------------------------------------------ vẽ

func _team_color() -> Color:
	var p := custom_color if use_custom_color else BoomTeam.params_of(team)
	return BoomTeam.encode(p, opacity)

func _draw() -> void:
	var a := _anim_data()
	if a.is_empty():
		return
	var frame := current_frame()
	var frames: Array = a.frames
	if frame >= frames.size():
		return
	var inv := 1.0 / float(_body.data.scale)
	var adj_col := _team_color()
	var st_col := BoomTeam.static_color(opacity)
	var textures: Array = _body.textures
	var pieces: Array = frames[frame]
	for layer in _order:
		if layer.has("body"):
			var want: String = layer.body
			for p in pieces:
				if p[8] != want:
					continue
				draw_texture_rect_region(textures[int(p[0])],
					Rect2(p[5] * inv, p[6] * inv, p[3] * inv, p[4] * inv),
					Rect2(p[1], p[2], p[3], p[4]),
					adj_col if int(p[7]) == 1 else st_col)
		else:
			_draw_item(layer.item, frame, adj_col, st_col)

func _draw_item(code: String, frame: int, adj_col: Color, st_col: Color) -> void:
	var lay: Dictionary = BoomDB.items().lay
	if not lay.has(anim):
		return
	var idxs: Array = lay[anim]
	if frame >= idxs.size():
		return
	var li := int(idxs[frame])
	var it := BoomDB.item(code)
	var res := "hd" if hd else "sd"
	var tex := BoomDB.item_texture(code, res)
	if tex == null:
		return
	var s := 2.0 if hd else 1.0
	for key in ["A", "S"]:          # Adjust nằm dưới Static
		var arr: Array = it[key]
		if li >= arr.size() or not (arr[li] is Array):
			continue
		var f: Array = arr[li]
		draw_texture_rect_region(tex,
			Rect2(f[4], f[5], f[2], f[3]),
			Rect2(f[0] * s, f[1] * s, f[2] * s, f[3] * s),
			adj_col if key == "A" else st_col)
