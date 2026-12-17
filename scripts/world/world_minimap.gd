class_name WorldMinimap
extends Control
## Bản đồ nhỏ góc màn hình: ảnh 500×500 (1 điểm ảnh / ô) dựng MỘT lần, sau đó chỉ sửa điểm ảnh của ô vừa đổi
## (hộp vỡ) và đẩy lên GPU tối đa 2 lần/giây → gần như không tốn gì dù bản đồ rất lớn.
## Chấm: mình (trắng viền), đồng đội (xanh lá), người chơi khác (đỏ; trừ người đang trốn trong bụi / tàng hình), khung camera.
## Bấm vào bản đồ nhỏ → phát tín hiệu clicked (màn chơi mở bản đồ to giữa màn hình).
## Bản đồ to (mở khi bấm bản đồ nhỏ): lăn chuột (PC/web) hoặc chụm 2 ngón (điện thoại) để phóng quanh
## con trỏ / giữa 2 ngón, kéo để di chuyển, bấm không kéo = đóng.

signal clicked

var sim: WorldSim
var me: WPlayer
var img: Image
var tex: ImageTexture
var view_rect := Rect2()     # vùng camera đang nhìn (toạ độ ô)
var _flush := 0.0
var _pending := false
var _colors: Array = []      # [biome] -> [nền, hộp, cứng]
var _rev := 0                # WorldMap.revision lúc dựng ảnh (khác → bản đồ vừa tái tạo, dựng lại)

static func build_image(m: WorldMap) -> Image:
	var cols := _palette(m)
	var im := Image.create(WorldDef.W, WorldDef.H, false, Image.FORMAT_RGB8)
	for r in WorldDef.H:
		for c in WorldDef.W:
			im.set_pixel(c, r, _cell_color(m, cols, r * WorldDef.W + c))
	return im

static func _palette(m: WorldMap) -> Array:
	var out := []
	for b in WorldDef.biomes(m.layout):
		out.append([Color(b.mini[0]), Color(b.mini[1]), Color(b.mini[2]), Color(b.mini[0]).lerp(Color("#e8c873"), 0.65)])
	return out

static func _cell_color(m: WorldMap, cols: Array, i: int) -> Color:
	var t := m.tiles[i]
	if t == WorldDef.VOID: return Color(WorldDef.MINI_VOID)
	if t == WorldDef.WATER: return Color(WorldDef.MINI_WATER)
	var p: Array = cols[m.biome[i]]
	if t == WorldDef.SOLID: return p[2]
	if t == WorldDef.BOX or t == WorldDef.BREAKING: return p[1]
	if t == WorldDef.BUSH: return Color("#2f8f3a")
	if m.conveyors.has(i): return Color("#22d3ee")   # băng chuyền: xanh ngọc nổi bật trên bản đồ nhỏ
	var fk := m.floor_kind[i]
	if fk == WorldDef.F_BRIDGE: return Color("#a8743a")
	if fk == WorldDef.F_PATH or fk == WorldDef.F_PLAZA: return p[3]
	return p[0]

var big := false             # bản đồ phóng to giữa màn: chấm to hơn, có tên công trình
var shared: WorldMinimap     # bản đồ to dùng chung ảnh với bản đồ nhỏ

const ZOOM_SMALL := 8.0      # bản đồ nhỏ góc màn: cố định ~62×62 ô quanh mình (không lăn / chụm)
const ZOOM_MAX_BIG := 20.0   # bản đồ to: tới 25 ô ngang
const WHEEL_STEP := 1.2
const TAP_MOVE := 10.0       # dời tay quá ngần này (px) thì không tính là bấm
var zoom := 1.0
var focus := Vector2(WorldDef.W, WorldDef.H) / 2.0   # ô ở giữa khung (bản đồ to; bản đồ nhỏ luôn bám theo mình)
var _touches := {}           # chỉ số ngón -> vị trí (toạ độ trong khung)
var _pinch_d := 0.0
var _press_at := Vector2.ZERO
var _pressed := false
var _gestured := false       # đã chụm / kéo trong lần chạm này → nhấc tay không tính là bấm

func zoom_max() -> float: return ZOOM_MAX_BIG if big else ZOOM_SMALL
func zoom_min() -> float: return 1.0 if big else ZOOM_SMALL

## vùng bản đồ (toạ độ ô) đang hiện trong khung
func src_rect() -> Rect2:
	var sz := Vector2(WorldDef.W, WorldDef.H) / zoom
	var f := focus
	if not big and me != null and me.state != WPlayer.DEAD: f = Vector2(me.x, me.y) / WorldDef.T
	elif not big: f = view_rect.get_center()
	var p := (f - sz / 2.0).clamp(Vector2.ZERO, Vector2(WorldDef.W, WorldDef.H) - sz)
	return Rect2(p, sz)

## phóng tới z, giữ nguyên ô đang nằm dưới điểm at (toạ độ trong khung)
func zoom_at(z: float, at: Vector2) -> void:
	var src := src_rect()
	var under := src.position + at / size * src.size
	zoom = clampf(z, zoom_min(), zoom_max())
	var sz := Vector2(WorldDef.W, WorldDef.H) / zoom
	focus = under - at / size * sz + sz / 2.0
	focus = focus.clamp(sz / 2.0, Vector2(WorldDef.W, WorldDef.H) - sz / 2.0)
	queue_redraw()

func _pan(px: Vector2) -> void:
	var sz := Vector2(WorldDef.W, WorldDef.H) / zoom
	focus = (src_rect().get_center() - px / size * sz).clamp(sz / 2.0, Vector2(WorldDef.W, WorldDef.H) - sz / 2.0)

func setup(s: WorldSim, player: WPlayer, from: WorldMinimap = null) -> void:
	sim = s
	me = player
	_colors = _palette(s.map)
	shared = from
	zoom = 1.0 if big else ZOOM_SMALL
	if from == null:
		img = build_image(sim.map)
		tex = ImageTexture.create_from_image(img)
		_rev = sim.map.revision
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton:
		if e.device == InputEvent.DEVICE_ID_EMULATION: return   # chuột giả từ ngón tay: đã xử lý ở _input
		if e.pressed and (e.button_index == MOUSE_BUTTON_WHEEL_UP or e.button_index == MOUSE_BUTTON_WHEEL_DOWN):
			var f: float = e.factor if e.factor > 0.0 else 1.0
			var step := pow(WHEEL_STEP, f)
			zoom_at(zoom * step if e.button_index == MOUSE_BUTTON_WHEEL_UP else zoom / step, e.position)
			accept_event()
		elif e.button_index == MOUSE_BUTTON_LEFT:
			if e.pressed:
				_pressed = true; _gestured = false; _press_at = e.position
			elif _pressed:
				_pressed = false
				if not _gestured: clicked.emit()
			accept_event()
	elif e is InputEventMouseMotion and e.device != InputEvent.DEVICE_ID_EMULATION:
		if _pressed and big and zoom > 1.0 and (_gestured or e.position.distance_to(_press_at) > TAP_MOVE):
			_gestured = true
			_pan(e.relative)
			accept_event()
	elif e is InputEventMagnifyGesture:   # chụm trên bàn di chuột (laptop / trình duyệt)
		zoom_at(zoom * e.factor, e.position)
		accept_event()

## ngón tay: tự theo dõi từng ngón (ngón thứ 2 có thể rơi ngoài khung) → chụm 2 ngón = phóng, 1 ngón kéo = di chuyển
func _input(e: InputEvent) -> void:
	if not is_visible_in_tree(): return
	if e is InputEventScreenTouch:
		var lp: Vector2 = get_global_transform_with_canvas().affine_inverse() * e.position
		if e.pressed:
			if _touches.is_empty() and not Rect2(Vector2.ZERO, size).has_point(lp): return
			if _touches.is_empty():
				_gestured = false; _press_at = lp
			_touches[e.index] = lp
			if _touches.size() == 2: _pinch_d = _pinch_dist(); _gestured = true
			get_viewport().set_input_as_handled()
		elif _touches.has(e.index):
			_touches.erase(e.index)
			if _touches.is_empty() and not _gestured: clicked.emit()
			if _touches.size() == 2: _pinch_d = _pinch_dist()
			get_viewport().set_input_as_handled()
	elif e is InputEventScreenDrag and _touches.has(e.index):
		var lp2: Vector2 = get_global_transform_with_canvas().affine_inverse() * e.position
		var old: Vector2 = _touches[e.index]
		_touches[e.index] = lp2
		if _touches.size() >= 2:
			var d := _pinch_dist()
			if _pinch_d > 4.0 and d > 4.0:
				var tv: Array = _touches.values()
				var mid: Vector2 = (tv[0] + tv[1]) / 2.0
				zoom_at(zoom * d / _pinch_d, mid)
				if big: _pan((lp2 - old) / 2.0)
			_pinch_d = d
		elif big and zoom > 1.0 and (_gestured or lp2.distance_to(_press_at) > TAP_MOVE):
			_gestured = true
			_pan(lp2 - old)
		elif lp2.distance_to(_press_at) > TAP_MOVE * 2.0:
			_gestured = true
		get_viewport().set_input_as_handled()

func _pinch_dist() -> float:
	var v: Array = _touches.values()
	return (v[0] as Vector2).distance_to(v[1])

func _process(delta: float) -> void:
	if sim == null: return
	if shared != null:
		if is_visible_in_tree(): queue_redraw()
		return
	if sim.map.revision != _rev:
		_rev = sim.map.revision
		img = build_image(sim.map)
		tex.set_image(img)
		sim.map.changed_cells.clear()
	# PackedArray là kiểu giá trị → phải xoá trên chính sim.map, không phải bản sao
	if not sim.map.changed_cells.is_empty():
		for i in sim.map.changed_cells: img.set_pixel(i % WorldDef.W, i / WorldDef.W, _cell_color(sim.map, _colors, i))
		sim.map.changed_cells.clear()
		_pending = true
	_flush -= delta
	if _pending and _flush <= 0.0:
		tex.update(img)
		_flush = 0.5
		_pending = false
	queue_redraw()

func _draw() -> void:
	var tx: ImageTexture = shared.tex if shared != null else tex
	if tx == null: return
	var r := Rect2(Vector2.ZERO, size)
	draw_rect(r, Color(0.05, 0.1, 0.2, 0.75))
	# phóng to: vẽ cả bản đồ với tỉ lệ k rồi dời gốc → chỉ phần src_rect nằm trong khung (clip_contents cắt phần thừa)
	var src := src_rect()
	var k := size / src.size
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST if zoom > 1.5 else CanvasItem.TEXTURE_FILTER_PARENT_NODE   # phóng to: ô vuông sắc nét
	draw_set_transform(-src.position * k)
	draw_texture_rect(tx, Rect2(Vector2.ZERO, Vector2(WorldDef.W, WorldDef.H) * k), false)
	var dot := 2.0 if big else 1.0
	var font := ThemeDB.fallback_font
	for lm in sim.map.landmarks:
		var lp := Vector2(lm.c, lm.r) * k
		draw_circle(lp, 2.5 * dot, Color(1, 0.95, 0.5, 0.9))
		if big:
			var nm: String = lm.name
			draw_string_outline(font, lp + Vector2(6, 4), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, 4, Color(0, 0, 0, 0.8))
			draw_string(font, lp + Vector2(6, 4), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("#fef3c7"))
	sim.mode.draw_minimap(self, k, big)
	draw_rect(Rect2(view_rect.position * k, view_rect.size * k), Color(1, 1, 1, 0.9), false, 1.0)
	for p in sim.players:
		if p.state == WPlayer.DEAD or p == me: continue
		var mate: bool = not sim.mode.is_enemy(me, p)
		if not mate and sim.hidden_from(me, p): continue
		var pos := Vector2(p.x, p.y) / WorldDef.T * k
		var dc := sim.mode.dot_color(me, p)
		draw_circle(pos, 3.2 * dot, Color.BLACK)
		draw_circle(pos, 2.4 * dot, dc if dc.a > 0.0 else (Color("#4ade80") if mate else Color("#ef4444")))
	if me != null and me.state != WPlayer.DEAD:
		var mp := Vector2(me.x, me.y) / WorldDef.T * k
		draw_circle(mp, 4.5 * dot, Color.BLACK)
		draw_circle(mp, 3.4 * dot, Color.WHITE)
	draw_set_transform(Vector2.ZERO)
	draw_rect(r, Color(1, 1, 1, 0.6), false, 2.0)
	if big and zoom > 1.01:   # mức phóng hiện góc dưới
		var zt := "x%.1f" % zoom
		draw_string_outline(font, Vector2(6, size.y - 6), zt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, 3, Color(0, 0, 0, 0.8))
		draw_string(font, Vector2(6, size.y - 6), zt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.WHITE)
