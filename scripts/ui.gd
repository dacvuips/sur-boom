class_name UI
## Bộ dựng giao diện theo đúng CSS của bản web (css/lobby.css, index.html, css/game.css):
## khung chuyển màu viền xanh sáng + vòng viền ngoài, nút có bóng nổi 3D, chữ tiêu đề Baloo 2 vàng bóng nâu, chữ thường Nunito.

const BG := Color("#0a2a57")

## Bề rộng màn hình theo toạ độ giao diện. Chiều cao luôn 720; màn rộng hơn 16:9 (điện thoại 19.5:9, 20:9...)
## thì rộng hơn 1280 (project.godot: stretch aspect = expand) -> tràn màn hình, không viền đen hai bên.
static func sw() -> float:
	var t := Engine.get_main_loop() as SceneTree
	return maxf(1280.0, t.root.get_visible_rect().size.x) if t != null and t.root != null else 1280.0

## Lề trái để căn giữa khối thiết kế rộng 1280 trên màn rộng hơn
static func cx() -> float: return (sw() - 1280.0) / 2.0
const PANEL_TOP := Color("#14458c")
const PANEL_BOT := Color("#0b2a5a")
const EDGE := Color("#8fd3ff")
const RING := Color("#0b2a55")
const DARK := Color("#061937")
const GOLD := Color("#ffd23a")
const YELLOW := Color("#fde047")
const BROWN := Color("#7a2e00")
const INK := Color("#12395e")
const SKY := Color("#bae6fd")
const LINK := Color("#3fa9ff")
const TEXT := Color.WHITE
const MUTED := Color("#8fd3ff")
const PANEL_EDGE := EDGE
const PANEL := PANEL_TOP

static var _fonts := {}

# ---------------------------------------------------------------- font
## kind: head (Baloo 2 800), body (Nunito 800), black (Nunito 900), bold (Nunito 700)
static func font(kind := "body") -> Font:
	if _fonts.has(kind): return _fonts[kind]
	var emoji := SystemFont.new()
	emoji.font_names = PackedStringArray(["Segoe UI Emoji", "Segoe UI", "Arial"])
	var file := "res://assets/fonts/%s.ttf" % ("Baloo2" if kind == "head" else "Nunito")
	var base: FontFile = load(file) if ResourceLoader.exists(file) else null
	var fv := FontVariation.new()
	if base != null:
		base.fallbacks = [emoji]
		fv.base_font = base
	else:
		fv.base_font = emoji
	var w: int = {"head": 800, "body": 800, "black": 900, "bold": 700}.get(kind, 800)
	fv.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): w}
	_fonts[kind] = fv
	return fv

## giao diện mặc định cho cả game (ô nhập, danh sách chọn, thanh cuộn, gợi ý)
static func make_theme() -> Theme:
	var th := Theme.new()
	th.default_font = font("body")
	th.default_font_size = 14
	var inp := grad(DARK, DARK, 10, 2, LINK)
	inp.set_content_margin_all(7)
	var inp_f := grad(DARK, DARK, 10, 2, YELLOW)
	inp_f.set_content_margin_all(7)
	th.set_stylebox("normal", "LineEdit", inp)
	th.set_stylebox("focus", "LineEdit", inp_f)
	th.set_color("font_color", "LineEdit", Color.WHITE)
	th.set_color("font_placeholder_color", "LineEdit", Color("#5b84a8"))
	th.set_color("caret_color", "LineEdit", YELLOW)
	for st in ["normal", "hover", "pressed", "focus"]:
		th.set_stylebox(st, "OptionButton", grad(DARK, DARK, 10, 2, LINK if st != "hover" else YELLOW, Color.TRANSPARENT, 0, Color.TRANSPARENT, 7))
	th.set_color("font_color", "OptionButton", Color.WHITE)
	th.set_color("font_hover_color", "OptionButton", YELLOW)
	th.set_stylebox("panel", "PopupMenu", grad(PANEL_BOT, PANEL_BOT, 10, 2, EDGE))
	th.set_stylebox("hover", "PopupMenu", grad(Color("#1e5aa8"), Color("#1e5aa8"), 6))
	th.set_color("font_color", "PopupMenu", Color.WHITE)
	th.set_color("font_hover_color", "PopupMenu", YELLOW)
	var tip := grad(PANEL_BOT, PANEL_BOT, 8, 2, EDGE)
	tip.set_content_margin_all(6)
	th.set_stylebox("panel", "TooltipPanel", tip)
	th.set_color("font_color", "TooltipLabel", Color.WHITE)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1, 1, 1, 0.06)
	sb.set_corner_radius_all(4)
	var grab := StyleBoxFlat.new()
	grab.bg_color = Color("#3fa9ff99")
	grab.set_corner_radius_all(4)
	for sbn in ["VScrollBar", "HScrollBar"]:
		th.set_stylebox("scroll", sbn, sb)
		th.set_stylebox("grabber", sbn, grab)
		th.set_stylebox("grabber_highlight", sbn, grab)
		th.set_stylebox("grabber_pressed", sbn, grab)
	th.set_color("font_color", "CheckBox", SKY)
	th.set_color("font_hover_color", "CheckBox", Color.WHITE)
	th.set_color("font_pressed_color", "CheckBox", SKY)
	th.set_font("font", "CheckBox", font("body"))
	th.set_font_size("font_size", "CheckBox", 12)
	return th

# ---------------------------------------------------------------- khung chuyển màu
## Hộp bo góc có nền chuyển màu dọc (2–3 điểm), viền, vòng viền ngoài, bóng nổi phía dưới.
class GradBox extends StyleBox:
	var stops: Array = []          # [[vị trí 0..1, Color]]
	var radius := 12.0
	var border_w := 0.0
	var border_col := Color.TRANSPARENT
	var ring_w := 0.0              # box-shadow: 0 0 0 Npx
	var ring_col := Color.TRANSPARENT
	var drop := 0.0                # box-shadow: 0 Npx 0 màu
	var drop_col := Color.TRANSPARENT
	var glow := Color.TRANSPARENT  # quầng sáng ngoài
	var gloss := false             # vệt sáng phía trên (thẻ đăng nhập)
	var dashed := false

	## sao chép đủ thuộc tính (duplicate() của Godot bỏ qua biến không export)
	func clone() -> GradBox:
		var g := GradBox.new()
		g.stops = stops.duplicate(true)
		for k in ["radius", "border_w", "border_col", "ring_w", "ring_col", "drop", "drop_col", "glow", "gloss", "dashed"]: g.set(k, get(k))
		for side in 4: g.set_content_margin(side, get_content_margin(side))
		return g

	func _get_draw_rect(rect: Rect2) -> Rect2:
		var g := maxf(ring_w, 0.0) + (8.0 if glow.a > 0 else 0.0)
		return Rect2(rect.position - Vector2(g, g), rect.size + Vector2(g * 2, g * 2 + drop))

	func _color_at(t: float) -> Color:
		if stops.is_empty(): return Color.TRANSPARENT
		if t <= stops[0][0]: return stops[0][1]
		for i in range(1, stops.size()):
			if t <= stops[i][0]:
				var a: Array = stops[i - 1]
				var b: Array = stops[i]
				return (a[1] as Color).lerp(b[1], (t - a[0]) / maxf(0.0001, b[0] - a[0]))
		return stops[-1][1]

	func _rr(rid: RID, r: Rect2, rad: float, col_fn: Callable) -> void:
		if r.size.x <= 0 or r.size.y <= 0: return
		rad = clampf(rad, 0.0, minf(r.size.x, r.size.y) / 2.0)
		var pts := PackedVector2Array()
		var cols := PackedColorArray()
		var seg := 6
		var corners := [[r.position + Vector2(r.size.x - rad, rad), -PI / 2], [r.end - Vector2(rad, rad), 0.0],
			[Vector2(r.position.x + rad, r.end.y - rad), PI / 2], [r.position + Vector2(rad, rad), PI]]
		for ci in 4:
			var c: Vector2 = corners[ci][0]
			var a0: float = corners[ci][1]
			for k in seg + 1:
				var p := c + Vector2.from_angle(a0 + PI / 2 * k / seg) * rad
				pts.append(p); cols.append(col_fn.call((p.y - r.position.y) / r.size.y))
			# điểm phụ dọc cạnh phải/trái để màu chuyển đều theo chiều dọc
			if ci == 0 or ci == 2:
				var x := r.end.x if ci == 0 else r.position.x
				var y0 := r.position.y + rad if ci == 0 else r.end.y - rad
				var y1 := r.end.y - rad if ci == 0 else r.position.y + rad
				for k in range(1, 8):
					var p := Vector2(x, lerpf(y0, y1, k / 8.0))
					pts.append(p); cols.append(col_fn.call((p.y - r.position.y) / r.size.y))
		# bỏ điểm trùng rồi chia tam giác hình quạt từ tâm (hình lồi) để không lỗi khi bo tròn hết cỡ
		var P := PackedVector2Array()
		var C := PackedColorArray()
		for i in pts.size():
			if P.is_empty() or P[-1].distance_squared_to(pts[i]) > 0.01:
				P.append(pts[i]); C.append(cols[i])
		if P.size() > 2 and P[0].distance_squared_to(P[-1]) <= 0.01:
			P.remove_at(P.size() - 1); C.remove_at(C.size() - 1)
		if P.size() < 3: return
		var ctr := r.get_center()
		P.append(ctr); C.append(col_fn.call(0.5))
		var idx := PackedInt32Array()
		var n := P.size() - 1
		for i in n: idx.append_array([n, i, (i + 1) % n])
		RenderingServer.canvas_item_add_triangle_array(rid, idx, P, C)

	func _draw(rid: RID, rect: Rect2) -> void:
		var flat := func(c: Color): return func(_t): return c
		if glow.a > 0:
			for i in 4:
				var g := glow
				g.a *= 0.16
				_rr(rid, rect.grow(ring_w + 2 + i * 2), radius + ring_w + 2 + i * 2, flat.call(g))
		if drop > 0 and drop_col.a > 0:
			_rr(rid, Rect2(rect.position + Vector2(0, drop), rect.size).grow(ring_w), radius + ring_w, flat.call(drop_col))
		if ring_w > 0 and ring_col.a > 0: _rr(rid, rect.grow(ring_w), radius + ring_w, flat.call(ring_col))
		if border_w > 0 and border_col.a > 0 and not dashed: _rr(rid, rect, radius, flat.call(border_col))
		var inner := rect.grow(-border_w) if not dashed else rect
		_rr(rid, inner, radius - border_w, _color_at)
		if dashed and border_w > 0:
			var per := 12.0
			var n := int((rect.size.x + rect.size.y) * 2 / per)
			for i in n:
				RenderingServer.canvas_item_add_line(rid, _perim(rect, i * per), _perim(rect, i * per + per * 0.55), border_col, border_w)
		if gloss:
			var gr := Rect2(rect.position + Vector2(10, 6), Vector2(rect.size.x - 20, rect.size.y * 0.34))
			_rr(rid, gr, 16, func(t): return Color(1, 1, 1, 0.13 * (1.0 - t)))

	func _perim(r: Rect2, d: float) -> Vector2:
		var w := r.size.x
		var h := r.size.y
		d = fmod(d, 2 * (w + h))
		if d < w: return r.position + Vector2(d, 0)
		d -= w
		if d < h: return r.position + Vector2(w, d)
		d -= h
		if d < w: return r.position + Vector2(w - d, h)
		return r.position + Vector2(0, h - (d - w))

## tạo khung chuyển màu: top → bot (mid tuỳ chọn ở 45%)
static func grad(top: Color, bot: Color, radius := 12.0, border := 0.0, border_col := Color.TRANSPARENT,
		mid := Color.TRANSPARENT, ring := 0.0, ring_col := Color.TRANSPARENT, pad := 8.0, drop := 0.0, drop_col := Color.TRANSPARENT) -> GradBox:
	var g := GradBox.new()
	g.stops = [[0.0, top], [0.45, mid], [1.0, bot]] if mid.a > 0 else [[0.0, top], [1.0, bot]]
	g.radius = radius
	g.border_w = border
	g.border_col = border_col
	g.ring_w = ring
	g.ring_col = ring_col
	g.drop = drop
	g.drop_col = drop_col
	g.set_content_margin_all(pad + border)
	return g

## khung .panel của sảnh
static func panel_box(pad := 9.0) -> GradBox:
	return grad(Color("#14458cf2"), Color("#0b2a5af2"), 16, 3, EDGE, Color.TRANSPARENT, 3, RING, pad)

static func dark_box(pad := 6.0, radius := 10.0) -> GradBox:
	return grad(DARK, DARK, radius, 0, Color.TRANSPARENT, Color.TRANSPARENT, 0, Color.TRANSPARENT, pad)

## khung phẳng (giữ tương thích)
static func style(bg: Color, edge := Color.TRANSPARENT, radius := 12, border := 2, pad := 10) -> GradBox:
	return grad(bg, bg, radius, border if edge.a > 0 else 0, edge, Color.TRANSPARENT, 0, Color.TRANSPARENT, pad)

# ---------------------------------------------------------------- khối dựng
## khung có tiêu đề (h3 vàng); trả về VBox bên trong
static func panel(parent: Node, title := "", box: StyleBox = null) -> VBoxContainer:
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", box if box != null else panel_box())
	parent.add_child(pc)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	pc.add_child(v)
	if title != "": h3(v, title)
	return v

## tiêu đề vàng Baloo 2 có bóng nâu
static func h3(parent: Node, text: String, size := 17, col := GOLD, shadow := BROWN) -> Label:
	var l := label(parent, text, size, col, false, "head")
	l.add_theme_color_override("font_shadow_color", shadow)
	l.add_theme_constant_override("shadow_offset_x", 0)
	l.add_theme_constant_override("shadow_offset_y", 2)
	return l

static func label(parent: Node, text: String, size := 14, col := TEXT, wrap := false, kind := "body") -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font(kind))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	if wrap: l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l

static func rich(parent: Node, text := "", size := 13) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = true
	r.scroll_active = false
	r.text = text
	r.add_theme_font_override("normal_font", font("bold"))
	r.add_theme_font_override("bold_font", font("black"))
	for k in ["normal_font_size", "bold_font_size"]: r.add_theme_font_size_override(k, size)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(r)
	return r

## kiểu nút của bản web (.btn, .btn.gold, .btn.red, .btn.ghost, .chips button)
static func btn_styles(kind: String) -> Dictionary:
	var top: Color; var mid := Color.TRANSPARENT; var bot: Color; var drop: Color
	var border := 0.0; var bcol := Color.TRANSPARENT; var fcol := Color.WHITE
	match kind:
		"gold": top = Color("#ffe25a"); mid = Color("#ffcc29"); bot = Color("#ff8a1f"); drop = Color("#b45309"); fcol = Color("#7a3a00")
		"red": top = Color("#f87171"); bot = Color("#dc2626"); drop = Color("#991b1b")
		"green": top = Color("#86efac"); bot = Color("#22c55e"); drop = Color("#15803d"); fcol = Color("#064e3b")
		"ghost": top = Color("#0b2550"); bot = Color("#0b2550"); drop = Color.TRANSPARENT; border = 2; bcol = Color("#3fa9ff88")
		"dark": top = DARK; bot = DARK; drop = Color.TRANSPARENT; border = 2; bcol = Color("#3fa9ff88")
		"yellow": top = YELLOW; bot = YELLOW; drop = Color.TRANSPARENT; border = 2; bcol = YELLOW; fcol = Color("#7a3a00")
		_: top = Color("#38bdf8"); bot = Color("#0b84d8"); drop = Color("#075a94")
	var dh := 3.0 if drop.a > 0 else 0.0
	var n := grad(top, bot, 10, border, bcol, mid, 0, Color.TRANSPARENT, 5, dh, drop)
	var h := grad(top.lightened(0.1), bot.lightened(0.1), 10, border, bcol.lightened(0.3) if border > 0 else bcol, mid.lightened(0.1) if mid.a > 0 else mid, 0, Color.TRANSPARENT, 5, dh, drop)
	var p := grad(top.darkened(0.06), bot.darkened(0.06), 10, border, bcol, mid.darkened(0.06) if mid.a > 0 else mid, 0, Color.TRANSPARENT, 5, minf(dh, 1.0), drop)
	for s in [n, h, p]:
		s.content_margin_left = 12 + border; s.content_margin_right = 12 + border
	p.content_margin_top += 2
	p.content_margin_bottom -= 2
	return {"normal": n, "hover": h, "pressed": p, "font": fcol}

static func style_button(b: BaseButton, kind := "blue", size := 13) -> void:
	var st := btn_styles(kind)
	for k in ["normal", "hover", "pressed", "focus"]: b.add_theme_stylebox_override(k, st.get(k, st.normal))
	var dis: GradBox = st.normal.clone()
	dis.stops = [[0.0, Color("#33415580")], [1.0, Color("#1e293b80")]]
	dis.drop = 0
	b.add_theme_stylebox_override("disabled", dis)
	b.add_theme_font_override("font", font("black"))
	b.add_theme_font_size_override("font_size", size)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]: b.add_theme_color_override(c, st.font)
	b.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.5))

## nút; kind: blue, gold, red, ghost, green, dark, yellow
static func button(parent: Node, text: String, cb: Callable, kind := "blue", size := 13, min := Vector2.ZERO) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = min
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	style_button(b, kind, size)
	b.pressed.connect(func(): Sfx.play("click"))
	if cb.is_valid(): b.pressed.connect(cb)
	parent.add_child(b)
	return b

## nhóm nút chọn một (.chips): nền tối viền xanh, đang chọn = vàng; items: [[id, nhãn, gợi ý?]]
static func chips(parent: Node, items: Array, current, on_pick: Callable, enabled := true, size := 12) -> HFlowContainer:
	var f := HFlowContainer.new()
	f.add_theme_constant_override("h_separation", 5)
	f.add_theme_constant_override("v_separation", 5)
	parent.add_child(f)
	for it in items:
		var on: bool = it[0] == current
		var b := button(f, it[1], func(): on_pick.call(it[0]), "yellow" if on else "dark", size)
		if it.size() > 2: b.tooltip_text = it[2]
		if not enabled:
			b.disabled = true
			if on:
				b.add_theme_stylebox_override("disabled", btn_styles("yellow").normal)
				b.add_theme_color_override("font_disabled_color", Color("#7a3a00"))
	return f

static func input(parent: Node, hint: String, max_len := 80) -> LineEdit:
	var e := LineEdit.new()
	e.placeholder_text = hint
	e.max_length = max_len
	e.add_theme_font_override("font", font("bold"))
	e.add_theme_font_size_override("font_size", 13)
	parent.add_child(e)
	return e

## viên thuốc nhỏ (tag, mã phòng, nhãn đội…)
static func pill(parent: Node, text: String, bg: Color, fg := Color.WHITE, size := 11, edge := Color.TRANSPARENT) -> PanelContainer:
	var pc := PanelContainer.new()
	var sb := grad(bg, bg, 99, 2 if edge.a > 0 else 0, edge, Color.TRANSPARENT, 0, Color.TRANSPARENT, 1)
	sb.content_margin_left = 8 + sb.border_w; sb.content_margin_right = 8 + sb.border_w
	pc.add_theme_stylebox_override("panel", sb)
	pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(pc)
	var l := label(pc, text, size, fg, false, "black")
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return pc

static func hbox(parent: Node, sep := 8) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	parent.add_child(h)
	return h

static func vbox(parent: Node, sep := 8) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	parent.add_child(v)
	return v

static func spacer(parent: Node) -> Control:
	var c := Control.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(c)
	return c

static func texture(parent: Node, path: String, size: Vector2) -> TextureRect:
	var t := TextureRect.new()
	t.texture = Shop.tex(path)
	t.custom_minimum_size = size
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(t)
	return t

static func clear(n: Node) -> void:
	for c in n.get_children():
		n.remove_child(c)
		c.queue_free()

## cho nội dung nằm phủ kín nút cha (Button không tự sắp xếp con)
static func fill(c: Control) -> Control:
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c

## hộp thoại giữa màn hình (.lb-modal); trả về [lớp phủ, VBox nội dung]
static func modal(root: Control, title: String, width := 620.0) -> Array:
	var dim := ColorRect.new()
	dim.color = Color("#03203acc")
	root.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	dim.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var pc := PanelContainer.new()
	pc.custom_minimum_size = Vector2(width, 0)
	var box := grad(PANEL_TOP, PANEL_BOT, 20, 3, EDGE, Color.TRANSPARENT, 3, RING, 14)
	box.glow = Color("#38bdf8")
	pc.add_theme_stylebox_override("panel", box)
	center.add_child(pc)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	pc.add_child(v)
	var t := h3(v, title, 22)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return [dim, v]

## hàng nút cuối hộp thoại (.acts)
static func acts(parent: Node) -> HBoxContainer:
	var h := hbox(parent, 8)
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	return h

static func toast(root: Control, text: String) -> void:
	var pc := PanelContainer.new()
	var sb := grad(PANEL_BOT, PANEL_BOT, 99, 2, YELLOW, Color.TRANSPARENT, 0, Color.TRANSPARENT, 8)
	sb.content_margin_left = 20; sb.content_margin_right = 20
	pc.add_theme_stylebox_override("panel", sb)
	pc.z_index = 50
	var l := label(pc, text, 14, Color.WHITE, false, "black")
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(pc)
	pc.reset_size()
	pc.position = Vector2(root.size.x / 2 - pc.size.x / 2, root.size.y - 30 - pc.size.y)
	root.get_tree().create_timer(2.6).timeout.connect(func(): if is_instance_valid(pc): pc.queue_free())
