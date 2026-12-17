class_name TouchPad
extends Control
## Nút điều khiển trên màn chơi (chuột hoặc cảm ứng):
## trái = joystick 4 hướng, phải = nút đặt bóng + 7 ô xếp đều theo vòng cung quanh nút bóng:
## giữa là ô VÀNG to (ô Ctrl của game gốc: "vật phẩm đang chọn", chạm để dùng),
## 3 ô trái + 3 ô phải = ô 1–6 của túi đồ (chạm để dùng ngay, món đó thành món đang chọn); ô 7–8 và ô mở rộng: phím / Ctrl.
## Khung nút phủ cả màn hình (toạ độ của MatchView): nếu hai bên bản đồ còn lề đủ rộng thì
## joystick nằm giữa lề trái, cụm nút nằm giữa lề phải — không đè lên ô chơi.

const DIR_DEAD := 12.0      # px: kéo ít hơn thì đứng yên
const JOY_R := 46.0         # bán kính vùng kéo núm
const KNOB := 64.0          # cỡ núm gấu
const BOMB_R := 46.0
const SLOT_R := 32.0
const MIN_SIDE := 150.0    # lề tối thiểu (toạ độ bản đồ) để đặt nút ra ngoài ô chơi
const GOLD_R := 46.0       # ô vàng (Ctrl) to hẳn hơn các ô bên
const RING_VIS := 1.15     # khung ô vẽ = bán kính × 2,3 → bán kính nhìn thấy = bán kính × 1,15
const GAP := 5.0           # khoảng hở giữa 2 ô kề nhau (px)
const BOMB_GAP := 10.0     # mép ô cách mép nút đặt bóng (px)
const BOMB_VIS := 1.05     # nút bóng vẽ cỡ BOMB_R × 2,1 → bán kính nhìn thấy = BOMB_R × 1,05
const RING_MID := -130.0   # góc của ô vàng (độ): chếch lên trái nút bóng
const RING_ORDER := [0, 1, -1, 2, 3]   # 2 ô mỗi bên ô vàng
const GOLD_IDX := 2
const CORNER := Vector2(132, 124)   # tâm nút bóng cách góc phải dưới
const SKILL_R := 28.0
const HOLD_MS := 350       # đè giữ ô vàng → bảng vật phẩm bật ra từ ô vàng
const DRAG_OPEN := 18.0    # hoặc kéo ngón ra khỏi tâm ô vàng quá chừng này (px)
const ALT_R := 16.0        # nút ALT nhỏ phía ngoài ô vàng (mở / chọn bảng vật phẩm)

var view                    # MatchView
var dir := ""               # hướng đang giữ ("" = không)
var knob := Vector2.ZERO    # độ lệch núm khỏi tâm
var _touch := {}            # chỉ số chạm → "joy" / tên nút
var _press := {}            # tên nút → thời điểm bấm (hiệu ứng lún)
var _tex := {}
var _gold_moved := false    # đã kéo ngón qua ô khác trên bảng bật từ ô vàng
var side := 0.0            # độ rộng lề trái/phải của bản đồ (0 = không có lề, nút nằm trong ô chơi)
var map_w := 0.0

func _init(v) -> void:
	view = v
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for n in ["bomb", "ring_gold", "ring_blue", "joy_base", "joy_arrow"]:
		_tex[n] = load("res://assets/ui/touch/%s.png" % n)

func joy_center() -> Vector2:
	if side >= MIN_SIDE: return Vector2(side * 0.5, size.y - 120)
	return Vector2(side + 84, size.y - 80)

## nút bóng: canh giữa lề phải (chừa chỗ cho vòng 7 ô quanh nó)
func bomb_center() -> Vector2:
	if side >= MIN_SIDE: return Vector2(size.x - CORNER.x, size.y - CORNER.y)   # góc dưới phải, vòng ô toả lên trái
	return Vector2(side + map_w - CORNER.x, size.y - CORNER.y)

## phủ khung lên cả màn hình (đơn vị toạ độ của bản đồ đã phóng to)
func _fit_screen() -> void:
	var par := get_parent() as CanvasItem
	if par == null: return
	var inv: Transform2D = par.get_global_transform_with_canvas().affine_inverse()
	var vr := get_viewport_rect()
	var tl: Vector2 = inv * vr.position
	var br: Vector2 = inv * vr.end
	if tl.x > 0: tl.x = 0
	position = tl
	size = br - tl
	side = -tl.x

## 7 ô quanh nút bóng: [tên chạm, tâm, bán kính, ô thanh (0..5) hoặc -1 = ô vàng]
## thứ tự theo vòng cung: ô 1, 2, VÀNG, 3, 4 (5 ô; ô 5–8 dùng bằng phím). Góc giữa 2 ô kề nhau tính theo cỡ thật của 2 ô
## → viền 2 ô luôn hở nhau đúng GAP px, không đè lên nhau (ô vàng to hơn thì cách xa hơn).
func ring_slots() -> Array:
	var b := bomb_center()
	var order := RING_ORDER
	var vis := []    # bán kính nhìn thấy của từng ô
	var dist := []   # tâm ô cách tâm nút bóng: mép ô cách mép nút bóng đúng BOMB_GAP px
	for i in order:
		var v: float = (GOLD_R if i < 0 else SLOT_R) * RING_VIS
		vis.append(v)
		dist.append(BOMB_R * BOMB_VIS + BOMB_GAP + v)
	var angs := [0.0]
	for j in range(1, order.size()):
		var c: float = vis[j - 1] + vis[j] + GAP          # 2 ô kề nhau hở đúng GAP px
		var d1: float = dist[j - 1]
		var d2: float = dist[j]
		angs.append(angs[j - 1] + acos(clampf((d1 * d1 + d2 * d2 - c * c) / (2.0 * d1 * d2), -1.0, 1.0)))
	var off: float = deg_to_rad(RING_MID) - angs[GOLD_IDX]   # ô vàng nằm đúng góc RING_MID
	var out := []
	for j in order.size():
		var i: int = order[j]
		out.append(["ctrl" if i < 0 else "bag%d" % i, b + Vector2.from_angle(angs[j] + off) * dist[j], GOLD_R if i < 0 else SLOT_R, i])
	return out

## nút Tuyệt kỹ (Anh Hùng / xác sống) hoặc Kích nổ (khi có bóng điều khiển): phía trên ô vàng
func skill_slot() -> Array:
	var p: Dictionary = view.me()
	var key := ""
	if view.eng.mode.id == "hero" or p.zombie: key = "skill"
	elif p.get("remote_bombs", false): key = "remote"
	if key == "": return []
	var g: Vector2 = ring_slots()[GOLD_IDX][1]
	var c := g + Vector2.from_angle(deg_to_rad(RING_MID)) * ((GOLD_R + SKILL_R) * RING_VIS + ALT_R * 2 + GAP * 2 + 6)   # ra ngoài nút ALT
	return [key, c]

## nút ALT: sát ô vàng, phía ngoài theo cùng đường chéo
func alt_btn_center() -> Vector2:
	var g: Vector2 = ring_slots()[GOLD_IDX][1]
	return g + Vector2.from_angle(deg_to_rad(RING_MID)) * (GOLD_R * RING_VIS + ALT_R + GAP)

func _input(event: InputEvent) -> void:
	if not visible or view.paused or view.eng.phase == "over": return
	var idx := -1
	var pos := Vector2.ZERO
	var down := false
	var drag := false
	if event is InputEventScreenTouch:
		idx = event.index; pos = event.position; down = event.pressed
	elif event is InputEventScreenDrag:
		idx = event.index; pos = event.position; drag = true
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		idx = 100; pos = event.position; down = event.pressed
	elif event is InputEventMouseMotion and _touch.has(100):
		idx = 100; pos = event.position; drag = true
	else:
		return
	var lp: Vector2 = get_global_transform_with_canvas().affine_inverse() * pos
	if down and _over_hud(pos): return   # bấm trong popup thông tin thì để popup xử lý
	if drag:
		var t: String = _touch.get(idx, "")
		if t == "joy": _joy(lp); get_viewport().set_input_as_handled()
		elif t == "ctrl" and lp.distance_to(_gold_center()) > DRAG_OPEN: _gold_board(idx)
		if _touch.get(idx, "") == "altdrag":
			if view.alt_hover(lp + position) != -1 or lp.distance_to(_gold_center()) > DRAG_OPEN: _gold_moved = true
			get_viewport().set_input_as_handled()
		return
	if not down:
		if _touch.get(idx, "") == "joy": dir = ""; knob = Vector2.ZERO
		if _touch.get(idx, "") == "ctrl":   # ô vàng chạm nhanh = dùng món đang chọn
			view.me().input.ctrl = true
		elif _touch.get(idx, "") == "altdrag":   # nhấc tay trên bảng bật từ ô vàng
			var i: int = view.alt_hover(lp + position)
			if i >= 0: view.alt_pick(false)
			elif _gold_moved: view.alt_close()   # thả ở X / ngoài bảng = huỷ
			# chỉ đè giữ rồi nhấc tại chỗ: bảng vẫn mở, chạm ô để chọn
		if _touch.has(idx): get_viewport().set_input_as_handled()
		_touch.erase(idx)
		return
	if view.alt_board.open and _hit(lp) != "alt":   # bảng Alt đang mở: chạm ô để chọn, chạm ngoài để đóng
		view.alt_touch(lp + position)
		_touch[idx] = "alt"
		get_viewport().set_input_as_handled()
		return
	var hit := _hit(lp)
	if hit == "": return
	_touch[idx] = hit
	get_viewport().set_input_as_handled()
	if hit == "joy": _joy(lp); return
	_press[hit] = Time.get_ticks_msec()
	var inp: Dictionary = view.me().input
	match hit:
		"bomb": inp.bomb = true
		"skill": inp.skill = true
		"ctrl": pass   # xử lý khi nhấc tay (chạm nhanh / giữ)
		"alt": view.alt_toggle()
		_:
			if hit.begins_with("bag"): inp.bag = int(hit.substr(3))
			else: inp[hit] = true

func _gold_center() -> Vector2: return ring_slots()[GOLD_IDX][1]

## bật bảng vật phẩm từ ô vàng cho ngón tay idx
func _gold_board(idx: int) -> void:
	_touch[idx] = "altdrag"
	_gold_moved = false
	view.alt_open_at(_gold_center() + position)

func _over_hud(screen_pos: Vector2) -> bool:
	if not view.hud.visible: return false
	var inv: Transform2D = view.hud.get_global_transform_with_canvas().affine_inverse()
	return Rect2(Vector2.ZERO, view.hud.size).has_point(inv * screen_pos)

func _hit(lp: Vector2) -> String:
	if lp.distance_to(joy_center()) < JOY_R + 30: return "joy"
	if lp.distance_to(bomb_center()) < BOMB_R + 6: return "bomb"
	for s in ring_slots():
		if lp.distance_to(s[1]) < float(s[2]) + 4: return s[0]
	if lp.distance_to(alt_btn_center()) < ALT_R + 5: return "alt"
	var sk := skill_slot()
	if not sk.is_empty() and lp.distance_to(sk[1]) < SKILL_R + 4: return sk[0]
	return ""

func _joy(lp: Vector2) -> void:
	var v := lp - joy_center()
	knob = v.limit_length(JOY_R * 0.5)   # núm chỉ lệch nhẹ, không đè mũi tên
	if v.length() < DIR_DEAD: dir = ""
	elif absf(v.x) > absf(v.y): dir = "right" if v.x > 0 else "left"
	else: dir = "down" if v.y > 0 else "up"

func _process(_d: float) -> void:
	_fit_screen()
	for idx in _touch.keys():   # đè giữ ô vàng đủ lâu → bật bảng
		if _touch[idx] == "ctrl" and Time.get_ticks_msec() - int(_press.get("ctrl", 0)) >= HOLD_MS: _gold_board(idx)
	queue_redraw()

func _draw() -> void:
	var now := Time.get_ticks_msec()
	var a := 0.6   # mờ để không che nhân vật ở góc
	# joystick: 4 mũi tên quanh tâm, núm gấu đi theo ngón tay
	var c := joy_center()
	draw_circle(c, KNOB * 0.5 + 34, Color(1, 1, 1, 0.12))
	var arw: Texture2D = _tex.joy_arrow
	for d in [["right", 0.0], ["down", PI / 2], ["left", PI], ["up", -PI / 2]]:
		var on: bool = dir == d[0]
		var s := 30.0
		draw_set_transform(c + Vector2.from_angle(d[1]) * (KNOB * 0.5 + 15), d[1], Vector2.ONE)
		draw_texture_rect(arw, Rect2(-s * 0.4, -s * 0.66, s * 0.85, s * 1.32), false, Color(1, 1, 1, 1.0 if on else a * 0.8))
	draw_set_transform(Vector2.ZERO)
	_img(_tex.joy_base, c + knob, KNOB, a)
	# nút đặt bóng
	var b := bomb_center()
	var k := 0.9 if now - int(_press.get("bomb", -1000)) < 120 else 1.0
	_img(_tex.bomb, b, BOMB_R * 2.1 * k, a)
	_draw_ring(now, a)

## 7 ô quanh nút bóng
func _draw_ring(now: int, a: float) -> void:
	var p: Dictionary = view.me()
	var bar: Array = p.get("bar", [])
	var eng = view.eng
	var sel: int = eng.sel_slot(p) if not bar.is_empty() else -1
	var f := UI.font("black")
	for s in ring_slots():
		var c: Vector2 = s[1]
		var rad: float = s[2]
		var i: int = s[3]
		var gold := i < 0
		var si := sel if gold else i
		var k: String = bar[si] if si >= 0 and si < bar.size() else ""
		var n: int = eng.bag_count(p, k)
		var pk := 0.88 if now - int(_press.get(s[0], -1000)) < 120 else 1.0
		draw_circle(c, rad - 3, Color(0.04, 0.15, 0.33, 0.55) if not gold else Color(0.33, 0.22, 0.02, 0.55))
		if k != "": _img(view.tex(BagItems.icon_path(k)), c + Vector2(0, 1), rad * 1.45 * pk, (a + 0.3) if n > 0 else 0.3)
		_img(_tex.ring_gold if gold else _tex.ring_blue, c + (Vector2(0, -rad * 0.12) if gold else Vector2.ZERO), rad * 2.3 * pk, a + 0.15)
		# số phím (ô bên) / chữ Ctrl (ô vàng)
		var tag := "Ctrl" if gold else str(i + 1)
		var tfs := 10 if gold else 11
		var tp := c + Vector2(-rad + 1, -rad + tfs) if not gold else c + Vector2(-14, -rad - 2)
		draw_string_outline(f, tp, tag, HORIZONTAL_ALIGNMENT_LEFT, -1, tfs, 3, Color("#0a2a5c"))
		draw_string(f, tp, tag, HORIZONTAL_ALIGNMENT_LEFT, -1, tfs, Color.WHITE)
		if n > 0:
			var txt := ("x%02d" % n) if gold else str(n)
			var fs := 13 if gold else 12
			var np := c + Vector2(rad * 0.15, rad - 1) if not gold else c + Vector2(rad * 0.25, rad + 4)
			draw_string_outline(f, np, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color.BLACK)
			draw_string(f, np, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UI.YELLOW)
	# nút ALT (sáng vàng khi bảng đang mở)
	var ac := alt_btn_center()
	var apk := 0.88 if now - int(_press.get("alt", -1000)) < 120 else 1.0
	draw_circle(ac, ALT_R * apk, Color(0.62, 0.42, 0.02, 0.9) if view.alt_board.open else Color(0.04, 0.2, 0.45, 0.8))
	draw_arc(ac, ALT_R * apk, 0, TAU, 28, Color(1, 0.85, 0.3, 0.95), 2.0)
	draw_string_outline(f, ac + Vector2(-ALT_R, 4), "ALT", HORIZONTAL_ALIGNMENT_CENTER, ALT_R * 2, 11, 3, Color("#0a2a5c"))
	draw_string(f, ac + Vector2(-ALT_R, 4), "ALT", HORIZONTAL_ALIGNMENT_CENTER, ALT_R * 2, 11, Color.WHITE)
	var sk := skill_slot()
	if not sk.is_empty():
		var pk := 0.88 if now - int(_press.get(sk[0], -1000)) < 120 else 1.0
		draw_circle(sk[1], SKILL_R - 3, Color(0.04, 0.15, 0.33, 0.55))
		_img(_icon(sk[0]), sk[1], SKILL_R * 1.35 * pk, a)
		_img(_tex.ring_blue, sk[1], SKILL_R * 2.3 * pk, a)
		if sk[0] == "remote":   # phím kích nổ trên bàn phím
			var tp: Vector2 = sk[1] + Vector2(-14, -SKILL_R - 4)
			draw_string_outline(f, tp, "Ctrl", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, 3, Color("#0a2a5c"))
			draw_string(f, tp, "Ctrl", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color.WHITE)

func _icon(key: String) -> Texture2D:
	match key:
		"needle": return view.tex(view.ITEM_IMG.needle)
		"shield": return view.tex(view.ITEM_IMG.shield)
		"remote": return view.tex("items/bubble.png")
		"skill": return view.tex("items/item_050.png")
	return null

## vẽ ảnh vừa khít cạnh lớn = s, tâm ở p
func _img(t: Texture2D, p: Vector2, s: float, alpha: float) -> void:
	if t == null: return
	var k := s / maxf(t.get_width(), t.get_height())
	var sz := t.get_size() * k
	draw_texture_rect(t, Rect2(p - sz / 2, sz), false, Color(1, 1, 1, alpha))
