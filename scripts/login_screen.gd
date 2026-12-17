class_name LoginScreen
extends Control
## Đăng nhập / đăng ký theo ảnh tham chiếu: nền bãi mía + nhân vật trên xe (login_bg),
## hàng [1P] [khung cam] [2P] lấy nguyên từ sprite sheet (login_ui_sheet), 4 nút đáy cùng bộ.
## Nút và ô nhập đặt phủ lên hàng đó theo tỉ lệ, nên bố cục khớp ảnh ở mọi kích thước.
## Tài khoản lưu trong máy, mật khẩu băm SHA-256 có muối.
## Đăng ký chỉ cần ID + mật khẩu. Đăng nhập mà tài khoản chưa có biệt danh / nhân vật thì hiện bước
## bắt buộc chọn (setup); logged_in chỉ phát khi đã chọn xong nên không có đường nào vào game khác.

signal logged_in(acc: Dictionary)
signal lang_changed

const SHEET_PATH := "res://assets/ui/login/login_ui_sheet.png"
const BG_PATH := "res://assets/ui/login/login_bg.webp"
## vùng cắt trong sprite sheet (pixel của login_ui_sheet.png)
const R_ROW := Rect2(23, 505, 863, 226)       # cả hàng: [1P] [khung cam] [2P] + thanh bạc
const R_BAR := Rect2(948, 784, 142, 59)       # thanh xanh cho 4 nút đáy
const R_ARROW := Rect2(1030, 850, 128, 82)    # mũi tên cam (nút Thoát)
## vị trí trong hàng (toạ độ pixel của R_ROW)
const L_CAP_1P := Rect2(34, 60, 118, 109)     # nút 1P (xanh)
const L_CAP_2P := Rect2(709, 59, 120, 110)    # nút 2P (xanh lá)
const L_TITLE := Rect2(197, 9, 473, 51)       # dải tiêu đề trên khung cam
const L_FORM := Rect2(230, 60, 407, 110)      # vùng tối: ô nhập
const L_MSG := Rect2(205, 171, 457, 42)       # dải cam phía dưới: dòng thông báo
const FRAME_W := 700.0                        # bề rộng hàng trên màn hình (1280x720)
## logo game "Survior Boom" (cùng ảnh logo của sảnh)
const LOGO_PATH := "res://assets/ui/lobby/logo.png"
const LOGO_SRC := Vector2(600, 309)           # kích thước ảnh logo
const SIDE_W := 360.0                         # bề rộng cột trái (gần đây) và cột phải (logo)
## logo bóng loáng: một vệt sáng chéo như mặt gương quét qua (chỉ trên phần có hình)
const SHINE_SHADER := """
shader_type canvas_item;
uniform float period = 3.2;     // giây cho một vòng (quét + nghỉ)
uniform float sweep = 0.9;      // giây vệt sáng chạy qua
uniform float slant = 0.45;     // độ nghiêng vệt sáng
uniform float strength = 0.75;
void fragment() {
	vec4 c = COLOR;
	float t = mod(TIME, period) / sweep;
	float pos = mix(-0.5, 1.5, clamp(t, 0.0, 1.0));
	float d = UV.x + (UV.y - 0.5) * slant - pos;
	float core = smoothstep(0.045, 0.0, abs(d));            // lõi sáng mảnh
	float glow = smoothstep(0.16, 0.0, abs(d)) * 0.35;      // quầng mờ hai bên
	float gloss = smoothstep(0.55, 0.0, UV.y) * 0.10;       // bóng cố định nửa trên như mặt kính
	c.rgb += vec3((core + glow) * strength + gloss) * c.a;
	COLOR = c;
}
"""
## nền: các nhân vật gợn sóng nhẹ; mặt nạ elip quanh cụm nhân vật nên tre hai bên đứng yên
const RIPPLE_SHADER := """
shader_type canvas_item;
uniform vec2 center = vec2(0.54, 0.37);
uniform vec2 radius = vec2(0.36, 0.34);
uniform float amp = 0.0015;     // biên độ gợn (nhẹ)
uniform float freq = 30.0;
uniform float speed = 1.4;
void fragment() {
	vec2 q = (UV - center) / radius;
	float m = 1.0 - smoothstep(0.55, 1.0, length(q));
	vec2 off = vec2(sin(UV.y * freq + TIME * speed), cos(UV.x * freq * 0.8 + TIME * speed * 1.3) * 0.6) * amp * m;
	COLOR = texture(TEXTURE, UV + off);
}
"""
const ERR_COL := Color("#fca5a5")
const INFO_COL := Color("#fde047")

var registering := false
var picked := ""                 # nhân vật đang chọn ở bước tạo nhân vật (chưa bấm thì rỗng)
var pending := {}                # tài khoản đã đăng nhập nhưng chưa chọn biệt danh / nhân vật
var remember_me := true
var busy := false               # đang chờ server / đang tải gói: bỏ qua bấm thêm
## đã thử vào lại bằng phiên đã lưu (chỉ 1 lần mỗi lần mở game; đổi ngôn ngữ dựng lại màn hình không thử lại)
static var _resume_tried := false
var _top: Control   # hàng nút trên cùng (nhạc, ngôn ngữ, toàn màn hình...) — bám mép phải
var authed := {}                # đã đăng nhập xong nhưng chưa tải xong gói (bấm 1P lại = thử tải lại)
var sheet: Texture2D
var f_user: LineEdit
var f_pass: LineEdit
var f_nick: LineEdit
var msg: Label
var frame: Control
var card_title: Label
var setup_box: Control
var setup_msg: Label
var bottom_hide: Array[Control] = []   # nút đáy bị ẩn ở bước tạo nhân vật (chỉ còn Thoát)
var bottom_gap: Control
var recent_box: VBoxContainer
var recent_panel: Control
var char_grid: GridContainer
var btn_1p: Button
var btn_2p: Button
var btn_signup: Button

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	Sfx.music("stagelogin")   # nhạc màn đăng nhập gốc
	sheet = _load_tex(SHEET_PATH)
	# ---------- nền: bãi mía, nhân vật trên xe
	var bg := TextureRect.new()
	bg.texture = _load_tex(BG_PATH)
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.material = _shader_mat(RIPPLE_SHADER)   # nhân vật gợn sóng
	add_child(bg)
	# ---------- cột giữa: hàng khung + nút đáy
	var page := VBoxContainer.new()
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	page.offset_bottom = -14
	page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_theme_constant_override("separation", 12)
	add_child(page)
	var top_gap := Control.new()
	top_gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	top_gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(top_gap)
	page.add_child(_build_extra())
	page.add_child(_build_frame())
	var bottom := HBoxContainer.new()
	bottom.alignment = BoxContainer.ALIGNMENT_CENTER
	bottom.add_theme_constant_override("separation", 8)
	page.add_child(bottom)
	var forgot := _bottom_button(bottom, Lang.t("Forgot password"), func(): _info(Lang.t("Please contact support to recover your password.") if SaveData.online() else Lang.t("Password recovery isn't available on this offline server.")))
	btn_signup = _bottom_button(bottom, "", func(): _set_mode(not registering))
	var howto := _bottom_button(bottom, Lang.t("How to play"), func(): _info(Lang.t("Enter ID & password, then press 1P to play. Press Register to create a new account.")))
	_bottom_button(bottom, Lang.t("Exit"), func(): get_tree().quit(), true)
	bottom_hide = [forgot, btn_signup, howto]
	bottom_gap = Control.new()   # chỉ bật ở bước tạo nhân vật để tấm chọn đứng giữa màn
	bottom_gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bottom_gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom_gap.visible = false
	page.add_child(bottom_gap)
	page.move_child(bottom_gap, bottom.get_index())
	# ---------- góc phải trên: âm nhạc, hiệu ứng, ngôn ngữ, FPS, toàn màn hình, ghi nhớ đăng nhập
	var top := UI.hbox(self, 8)
	_top = top
	_top_pill(top, func(): return Lang.t("🎵 Music: ") + (Lang.t("On") if Sfx.music_on else Lang.t("Off")), func(): Sfx.toggle_music())
	_top_pill(top, func(): return Lang.t("🔊 Effects: ") + (Lang.t("On") if Sfx.sfx_on else Lang.t("Off")), func(): Sfx.toggle_sfx())
	_top_pill(top, func(): return Lang.label(), func(): Lang.toggle(); lang_changed.emit.call_deferred())
	_top_pill(top, func(): return Lang.t("⛶ Fullscreen"), func():
		var w := get_window()
		w.mode = Window.MODE_WINDOWED if w.mode == Window.MODE_FULLSCREEN else Window.MODE_FULLSCREEN)
	_top_pill(top, func(): return Lang.t("🔖 Remember me: ") + (Lang.t("On") if remember_me else Lang.t("Off")), func():
		remember_me = not remember_me
		Api.persist = remember_me
		if remember_me: Api._save_session()
		else: Api.forget_saved())
	top.reset_size()
	top.position = Vector2(UI.sw() - 12 - top.get_combined_minimum_size().x, 10)
	top.resized.connect(func(): top.position.x = UI.sw() - 12 - top.size.x)   # chữ nút đổi dài/ngắn: giữ sát mép phải
	_set_mode(false)
	if pending.is_empty(): f_user.grab_focus()
	else: _show_setup(pending)   # đổi ngôn ngữ giữa chừng: dựng lại đúng bước tạo nhân vật
	if pending.is_empty() and not _resume_tried and SaveData.online() and Api.has_saved_session():
		_resume_tried = true
		_resume.call_deferred()

## F5 / mở lại app: có phiên đã lưu ("Ghi nhớ đăng nhập") -> vào thẳng game, không phải gõ lại mật khẩu
func _resume() -> void:
	if busy: return
	busy = true
	_info(Lang.t("Signing you back in..."))
	var res: Dictionary = await SaveData.resume_async()
	busy = false
	if not is_inside_tree(): return
	if not res.ok:
		msg.text = ""   # phiên hết hạn / mất mạng: đăng nhập như thường
		return
	authed = res.account
	_submit()

# ---------------------------------------------------------------- tải ảnh
## đọc ảnh trực tiếp từ file, không cần Godot đã import (ảnh mới thêm chưa có .import)
func _load_tex(path: String) -> Texture2D:
	var res := load(path) if ResourceLoader.exists(path) else null
	if res is Texture2D: return res
	var img := Image.load_from_file(ProjectSettings.globalize_path(path))
	if img == null:
		push_error("Không đọc được ảnh màn đăng nhập: " + path)
		return null
	return ImageTexture.create_from_image(img)

func _atlas(r: Rect2) -> AtlasTexture:
	var t := AtlasTexture.new()
	t.atlas = sheet
	t.region = r
	return t

## đặt một control theo toạ độ pixel của hàng (tỉ lệ theo khung, nên co giãn đúng)
func _anchor(c: Control, r: Rect2) -> void:
	c.anchor_left = r.position.x / R_ROW.size.x
	c.anchor_top = r.position.y / R_ROW.size.y
	c.anchor_right = r.end.x / R_ROW.size.x
	c.anchor_bottom = r.end.y / R_ROW.size.y
	c.offset_left = 0; c.offset_top = 0; c.offset_right = 0; c.offset_bottom = 0

# ---------------------------------------------------------------- khung đăng nhập
func _build_frame() -> Control:
	frame = Control.new()
	var s := FRAME_W / R_ROW.size.x
	frame.custom_minimum_size = Vector2(FRAME_W, R_ROW.size.y * s)
	frame.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# hàng gốc của sprite sheet làm nền (đáy)
	var row := TextureRect.new()
	row.texture = _atlas(R_ROW)
	row.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	row.stretch_mode = TextureRect.STRETCH_SCALE
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	frame.add_child(row)
	# nút 1P / 2P nằm trên hai nửa nút
	btn_1p = _cap_button(L_CAP_1P, "1P", _submit)
	frame.add_child(btn_1p)
	btn_2p = _cap_button(L_CAP_2P, "2P", func(): _set_mode(not registering))
	# tạm khoá 2P: giữ nguyên hình, không bấm được (đăng ký dùng nút ĐĂNG KÝ ở dưới)
	btn_2p.disabled = true
	btn_2p.mouse_default_cursor_shape = Control.CURSOR_ARROW
	btn_2p.add_theme_stylebox_override("disabled", StyleBoxEmpty.new())
	btn_2p.add_theme_color_override("font_disabled_color", Color.WHITE)
	btn_2p.tooltip_text = Lang.t("Coming soon")
	frame.add_child(btn_2p)
	# tiêu đề trên dải cam: – ĐĂNG NHẬP –
	var th := HBoxContainer.new()
	th.alignment = BoxContainer.ALIGNMENT_CENTER
	th.add_theme_constant_override("separation", 10)
	th.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_anchor(th, L_TITLE)
	frame.add_child(th)
	_dash(th)
	card_title = UI.label(th, "", 22, Color("#b3261e"), false, "head")
	card_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	card_title.add_theme_color_override("font_outline_color", Color("#fff7e0"))
	card_title.add_theme_constant_override("outline_size", 7)
	_dash(th)
	# tấm xanh đậm phủ kín vùng tối, hai hàng nhãn + ô nhập dính liền
	var plate := PanelContainer.new()
	_anchor(plate, L_FORM.grow(-6))
	plate.add_theme_stylebox_override("panel", UI.grad(Color("#1b4f9a"), Color("#0f2f63"), 8, 2, Color("#081a3a"), Color.TRANSPARENT, 0, Color.TRANSPARENT, 3))
	frame.add_child(plate)
	var fv := UI.vbox(plate, 4)
	f_user = _field(fv, Lang.t("Login ID"), Lang.t("Enter ID"), true)
	f_pass = _field(fv, Lang.t("Password"), Lang.t("Password"), true)
	f_pass.secret = true
	# dòng thông báo nằm ở dải cam phía dưới
	msg = UI.label(frame, "", 11, ERR_COL, true, "black")
	_anchor(msg, L_MSG)
	msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	msg.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	msg.add_theme_color_override("font_outline_color", Color("#4a1d00"))
	msg.add_theme_constant_override("outline_size", 4)
	return frame

## gạch cam hai bên tiêu đề
func _dash(parent: Node) -> void:
	var d := Panel.new()
	d.custom_minimum_size = Vector2(16, 5)
	d.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	d.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#f97316")
	sb.set_corner_radius_all(3)
	sb.set_border_width_all(1)
	sb.border_color = Color("#fff3d6")
	d.add_theme_stylebox_override("panel", sb)
	parent.add_child(d)

## phía trên khung, 3 cột: [đăng nhập gần đây (nền trong suốt)] [tấm tạo nhân vật] [logo game]
func _build_extra() -> Control:
	var mc := MarginContainer.new()
	mc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mc.add_theme_constant_override("margin_left", 24)
	mc.add_theme_constant_override("margin_right", 24)
	var side := HBoxContainer.new()
	side.add_theme_constant_override("separation", 12)
	side.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mc.add_child(side)
	# trái: đăng nhập gần đây, không nền; cột luôn giữ chỗ để ô đăng ký đứng giữa
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(SIDE_W, 0)
	left.alignment = BoxContainer.ALIGNMENT_END
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	side.add_child(left)
	# tấm đen hơi trong suốt chứa danh sách; cột trái vẫn giữ chỗ khi tấm ẩn
	var rp := PanelContainer.new()
	var rsb := StyleBoxFlat.new()
	rsb.bg_color = Color(0, 0, 0, 0.45)
	rsb.set_corner_radius_all(12)
	rsb.set_content_margin_all(10)
	rp.add_theme_stylebox_override("panel", rsb)
	left.add_child(rp)
	recent_panel = rp
	recent_box = UI.vbox(rp, 4)
	# giữa: bước tạo nhân vật (biệt danh + chọn nhân vật), hiện sau khi đăng nhập
	var mid := CenterContainer.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	side.add_child(mid)
	setup_box = _glass(mid)
	setup_box.visible = false
	var rv := UI.vbox(setup_box, 6)
	var st := UI.label(rv, Lang.t("Create your character"), 22, UI.YELLOW, false, "head")
	st.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	f_nick = _field(rv, Lang.t("Nickname"), Lang.t("Name shown in game (2–16 characters)"))
	f_nick.max_length = 16
	(f_nick.get_parent().get_child(0) as Control).size_flags_stretch_ratio = 0.4   # đủ chỗ cho chữ gợi ý
	UI.label(rv, Lang.t("Starting character"), 12, Color.WHITE, false, "black")
	char_grid = GridContainer.new()
	char_grid.columns = 6
	char_grid.add_theme_constant_override("h_separation", 6)
	var csc := ScrollContainer.new()
	csc.custom_minimum_size = Vector2(0, 160)
	csc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	rv.add_child(csc)
	csc.add_child(char_grid)
	_render_chars()
	setup_msg = UI.label(rv, "", 12, ERR_COL, true, "black")
	setup_msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var ok := UI.button(rv, Lang.t("PLAY"), _finish_setup, "yellow", 18, Vector2(220, 44))
	ok.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	# phải: logo game
	side.add_child(_build_logo())
	_render_recent()
	return mc

func _build_logo() -> Control:
	var logo := Control.new()
	logo.custom_minimum_size = Vector2(SIDE_W, SIDE_W * LOGO_SRC.y / LOGO_SRC.x)
	logo.size_flags_vertical = Control.SIZE_SHRINK_END
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var t := TextureRect.new()
	t.texture = _load_tex(LOGO_PATH)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	t.material = _shader_mat(SHINE_SHADER)   # vệt sáng gương quét qua logo
	logo.add_child(t)
	return logo

func _shader_mat(code: String) -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = code
	var m := ShaderMaterial.new()
	m.shader = sh
	return m

## tấm kính xanh trong mờ, căn giữa
func _glass(parent: Node) -> PanelContainer:
	var pc := PanelContainer.new()
	pc.custom_minimum_size = Vector2(440, 0)
	pc.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	pc.add_theme_stylebox_override("panel", UI.grad(Color("#0b2a5ae0"), Color("#0b2a5ae0"), 14, 2, UI.EDGE, Color.TRANSPARENT, 0, Color.TRANSPARENT, 10))
	parent.add_child(pc)
	return pc

## nút 1P / 2P: trong suốt, chỉ sáng lên khi di chuột; chữ nổi viền tối
func _cap_button(r: Rect2, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_anchor(b, r)
	var empty := StyleBoxEmpty.new()
	var hover := StyleBoxFlat.new()
	hover.bg_color = Color(1, 1, 1, 0.14)
	hover.set_corner_radius_all(60)
	var press := StyleBoxFlat.new()
	press.bg_color = Color(0, 0, 0, 0.18)
	press.set_corner_radius_all(60)
	b.add_theme_stylebox_override("normal", empty)
	b.add_theme_stylebox_override("focus", empty)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", press)
	b.add_theme_font_override("font", UI.font("head"))
	b.add_theme_font_size_override("font_size", 34)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]: b.add_theme_color_override(c, Color.WHITE)
	b.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	b.add_theme_constant_override("outline_size", 6)
	b.pressed.connect(func(): Sfx.play("click"))
	if cb.is_valid(): b.pressed.connect(cb)
	return b

## 4 nút đáy: thanh xanh của sprite sheet, chữ trắng viền xanh đậm (Thoát có mũi tên)
func _bottom_button(parent: Node, text: String, cb: Callable, arrow := false) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(168, 43)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var n := StyleBoxTexture.new()
	n.texture = _atlas(R_BAR)
	n.texture_margin_left = 22; n.texture_margin_right = 22
	n.texture_margin_top = 12; n.texture_margin_bottom = 12
	var h := n.duplicate() as StyleBoxTexture
	h.modulate_color = Color(1.12, 1.12, 1.12)
	var p := n.duplicate() as StyleBoxTexture
	p.modulate_color = Color(0.8, 0.8, 0.8)
	b.add_theme_stylebox_override("normal", n)
	b.add_theme_stylebox_override("hover", h)
	b.add_theme_stylebox_override("pressed", p)
	b.add_theme_stylebox_override("focus", n)
	b.add_theme_font_override("font", UI.font("head"))
	b.add_theme_font_size_override("font_size", 17)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]: b.add_theme_color_override(c, Color.WHITE)
	b.add_theme_color_override("font_outline_color", Color("#06274f"))
	b.add_theme_constant_override("outline_size", 5)
	b.pressed.connect(func(): Sfx.play("click"))
	if cb.is_valid(): b.pressed.connect(cb)
	if arrow:
		var ar := TextureRect.new()
		ar.texture = _atlas(R_ARROW)
		ar.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ar.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ar.anchor_left = 1.0; ar.anchor_right = 1.0; ar.anchor_top = 0.5; ar.anchor_bottom = 0.5
		ar.offset_left = -36; ar.offset_right = -12; ar.offset_top = -9; ar.offset_bottom = 9
		b.add_child(ar)
	parent.add_child(b)
	return b

## một hàng như ảnh gốc: nhãn xanh chữ in hoa dính liền ô trắng; fill = chia đều chiều cao tấm
func _field(parent: Node, lab: String, hint: String, fill := false) -> LineEdit:
	var h := UI.hbox(parent, 4)
	h.custom_minimum_size = Vector2(0, 30)
	if fill: h.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var tag := PanelContainer.new()
	tag.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tag.size_flags_stretch_ratio = 0.95
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tag.add_theme_stylebox_override("panel", UI.grad(Color("#4aa8ff"), Color("#1560c8"), 6, 1.5, Color("#0b3a80"), Color.TRANSPARENT, 0, Color.TRANSPARENT, 1))
	h.add_child(tag)
	var tl := UI.label(tag, (lab + ":").to_upper(), 15, Color("#eaf6ff"), false, "head")
	tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	tl.add_theme_color_override("font_outline_color", Color("#0a2a5a"))
	tl.add_theme_constant_override("outline_size", 5)
	var e := LineEdit.new()
	e.placeholder_text = hint
	e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	e.add_theme_font_override("font", UI.font("bold"))
	e.add_theme_font_size_override("font_size", 14)
	e.add_theme_color_override("font_color", Color("#0b1f3a"))
	e.add_theme_color_override("font_placeholder_color", Color("#9aa5b1"))
	e.add_theme_color_override("caret_color", Color("#0b1f3a"))
	e.add_theme_stylebox_override("normal", _ink(Color.WHITE, Color("#c7d2e0"), 1))
	e.add_theme_stylebox_override("focus", _ink(Color("#fffbea"), Color("#f59e0b"), 2))
	e.text_submitted.connect(func(_t): _submit())
	h.add_child(e)
	return e

func _ink(bg: Color, edge: Color, border := 1) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(5)
	sb.set_border_width_all(border)
	sb.border_color = edge
	sb.content_margin_left = 8; sb.content_margin_right = 8
	return sb

func _top_pill(parent: Node, text_fn: Callable, cb: Callable) -> void:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.text = text_fn.call()
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var sb := UI.grad(Color("#0b2a5ad9"), Color("#0b2a5ad9"), 99, 2, UI.EDGE, Color.TRANSPARENT, 0, Color.TRANSPARENT, 4)
	sb.content_margin_left = 13; sb.content_margin_right = 13
	var hv := UI.grad(Color("#14458c"), Color("#14458c"), 99, 2, UI.EDGE, Color.TRANSPARENT, 0, Color.TRANSPARENT, 4)
	hv.content_margin_left = 13; hv.content_margin_right = 13
	for k in ["normal", "pressed", "focus"]: b.add_theme_stylebox_override(k, sb)
	b.add_theme_stylebox_override("hover", hv)
	b.add_theme_font_override("font", UI.font("body"))
	b.add_theme_font_size_override("font_size", 12)
	for c in ["font_color", "font_hover_color", "font_pressed_color"]: b.add_theme_color_override(c, Color.WHITE)
	b.pressed.connect(func(): cb.call(); b.text = text_fn.call(); Sfx.play("click"))
	parent.add_child(b)

func _render_chars() -> void:
	UI.clear(char_grid)
	for c in Chars.CHARS:
		var id: String = c.id
		var on := id == picked
		var nm: String = c.name
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(64, 78)
		b.tooltip_text = "%s — %s" % [c.name, c.desc]
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var empty := StyleBoxEmpty.new()
		for k in ["normal", "hover", "pressed", "focus"]: b.add_theme_stylebox_override(k, empty)
		b.pressed.connect(func(): picked = id; Sfx.play("click"); _render_chars())
		b.add_child(UI.fill(CharArt.Art.new(func(ci: Control, _now: float):
			var r := 28.0
			var ctr := Vector2(32, 31 - (2 if on else 0))
			if on:
				for i in 3: ci.draw_circle(ctr, r + 5 + i * 2, Color(0.99, 0.88, 0.28, 0.16))
			ci.draw_circle(ctr, r + 3, UI.YELLOW if on else Color("#3fa9ff55"))
			for i in 6: ci.draw_circle(ctr - Vector2(0, 5) * (i / 5.0), r * (1.0 - i * 0.12), Color("#7dd3fc").lerp(Color("#e0f2fe"), i / 5.0))
			CharArt.draw_body(ci, Transform2D(0, Vector2(1.2, 1.2), 0, ctr + Vector2(0, 3)), id, {"mood": "happy" if on else "", "alpha": 1.0 if on else 0.8})
			var f := UI.font("black")
			var w := f.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
			var pr := Rect2(32 - w / 2 - 7, 61, w + 14, 15)
			ci.draw_style_box(UI.grad(UI.YELLOW if on else UI.PANEL_BOT, UI.YELLOW if on else UI.PANEL_BOT, 99), pr)
			ci.draw_string(f, Vector2(pr.position.x + 7, 73), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#7a3a00") if on else Color.WHITE), Vector2(64, 78), on)))
		char_grid.add_child(b)

func _render_recent() -> void:
	UI.clear(recent_box)
	var list := SaveData.recents()
	recent_panel.visible = not registering and not list.is_empty()
	if list.is_empty(): return
	var head := UI.label(recent_box, Lang.t("RECENT LOGINS"), 12, Color.WHITE, false, "black")
	head.add_theme_color_override("font_outline_color", Color("#0b2a5a"))
	head.add_theme_constant_override("outline_size", 5)
	var h := HFlowContainer.new()
	h.add_theme_constant_override("h_separation", 6)
	recent_box.add_child(h)
	for a in list:
		var acc: Dictionary = a
		var b := UI.button(h, "      " + acc.nickname + "      ", func(): _set_mode(false); f_user.text = acc.username; f_pass.text = ""; f_pass.grab_focus(), "dark", 12)
		for k in ["normal", "hover", "pressed"]:
			var s2: UI.GradBox = b.get_theme_stylebox(k).clone()
			s2.radius = 99
			b.add_theme_stylebox_override(k, s2)
		if Content.is_ready:   # chưa nạp gói nội dung (bản Web / APK trước khi đăng nhập): chưa có ảnh nhân vật
			var art := CharArt.Art.new(func(ci: Control, _n: float): CharArt.draw_body(ci, Transform2D(0, Vector2(0.55, 0.55), 0, Vector2(14, ci.size.y / 2 + 1)), acc.character, {"mood": "happy"}), Vector2(26, 26))
			art.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
			art.offset_right = 28
			b.add_child(art)
		var x := Button.new()
		x.text = "×"
		x.flat = true
		x.focus_mode = Control.FOCUS_NONE
		x.add_theme_color_override("font_color", Color("#8fb6d6"))
		x.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
		x.offset_left = -20
		x.pressed.connect(func(): SaveData.forget(acc.username); _render_recent())
		b.add_child(x)

func _set_mode(reg: bool) -> void:
	registering = reg
	card_title.text = Lang.t("SIGN UP") if reg else Lang.t("LOG IN")
	btn_1p.tooltip_text = Lang.t("Register") if reg else Lang.t("PLAY")
	btn_signup.text = Lang.t("LOG IN") if reg else Lang.t("Register")
	f_pass.placeholder_text = Lang.t("At least 6 characters") if reg else Lang.t("Password")
	msg.text = ""
	recent_panel.visible = not reg and recent_box.get_child_count() > 0

func _info(text: String) -> void:
	msg.add_theme_color_override("font_color", INFO_COL)
	msg.text = text
	Sfx.play("click")

func _fail(text: String) -> void:
	msg.add_theme_color_override("font_color", ERR_COL)
	msg.text = text
	Sfx.play("error")
	var box: Control = frame if pending.is_empty() else setup_box
	var x0 := box.position.x
	var tw := create_tween()
	for x in [-7, 7, -7, 7, 0]: tw.tween_property(box, "position:x", x0 + x, 0.06)

## bước bắt buộc: ẩn form đăng nhập và mọi lối đi khác, chỉ còn chọn xong hoặc Thoát
func _show_setup(acc: Dictionary) -> void:
	pending = acc
	_render_chars()   # danh sách nhân vật gốc chỉ đầy đủ sau khi nạp gói nội dung
	frame.visible = false
	recent_panel.visible = false
	for b in bottom_hide: b.visible = false
	bottom_gap.visible = true
	setup_box.visible = true
	msg = setup_msg
	msg.text = ""
	f_nick.grab_focus()

func _finish_setup() -> void:
	if busy: return
	busy = true
	var res: Dictionary = await SaveData.set_identity_async(pending.username, f_nick.text.strip_edges(), picked)
	busy = false
	if not is_inside_tree(): return
	if not res.ok: return _fail(res.error)
	_enter(res.account)

func _enter(acc: Dictionary) -> void:
	if remember_me: SaveData.remember(acc)
	Sfx.play("buy")
	logged_in.emit(acc)

## Đăng nhập / đăng ký -> (có server) tải gói nội dung -> chọn nhân vật (lần đầu) hoặc vào game.
## Gói nội dung chỉ tải được SAU khi đăng nhập (server cấp token tải gói).
func _submit() -> void:
	if busy: return
	if not pending.is_empty(): return _finish_setup()
	var acc: Dictionary = authed
	if acc.is_empty():
		var u := f_user.text.strip_edges()
		var p := f_pass.text
		var err := SaveData.validate(u, p)
		if err != "": return _fail(err)
		busy = true
		_info(Lang.t("Connecting...") if SaveData.online() else "")
		Api.persist = remember_me   # ghi nhớ = giữ phiên qua F5 / mở lại app
		var res: Dictionary = await SaveData.login_async(u, p, registering)
		busy = false
		if not is_inside_tree(): return
		if not res.ok: return _fail(res.error)
		acc = res.account
		authed = acc
		f_pass.text = ""
	if not Content.is_ready:
		busy = true
		msg.text = ""
		var dl := _download_popup()
		var on_progress := func(done: int, total: int, text: String):
			dl.detail.text = text
			dl.bar.value = float(done) / total if total > 0 else 0.0
			dl.pct.text = "%d%%" % int(100.0 * done / total) if total > 0 else ""
		Content.inst.progress.connect(on_progress)
		var e: String = await Content.ensure()
		Content.inst.progress.disconnect(on_progress)
		busy = false
		if not is_inside_tree(): return
		if e != "":
			Sfx.play("error")
			dl.detail.text = e
			dl.detail.add_theme_color_override("font_color", Color("#fca5a5"))
			dl.retry.visible = true
			dl.close.visible = true
			return
		dl.root.queue_free()
	if SaveData.needs_setup(acc):
		Sfx.play("buy")
		_show_setup(acc)
	else: _enter(acc)


## Hộp thoại tải dữ liệu game (sau đăng nhập, bản Web / APK): cho người chơi biết đang tải gì, bao nhiêu, nhanh chậm.
func _download_popup() -> Dictionary:
	var m := UI.modal(self, Lang.t("Downloading game data"), 560.0)
	var v: VBoxContainer = m[1]
	var info := UI.label(v, Lang.t("First time only: the game downloads its pictures and sounds. Next time it starts right away."), 14, UI.TEXT, true)
	info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var bar := ProgressBar.new()
	bar.custom_minimum_size = Vector2(0, 24)
	bar.max_value = 1.0
	bar.show_percentage = false
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color("#38bdf8"); fill.set_corner_radius_all(10)
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0, 0, 0, 0.45); back.set_corner_radius_all(10)
	bar.add_theme_stylebox_override("fill", fill)
	bar.add_theme_stylebox_override("background", back)
	v.add_child(bar)
	var row := UI.hbox(v, 8)
	var detail := UI.label(row, Lang.t("Connecting..."), 14, UI.TEXT, true)
	detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var pct := UI.label(row, "", 18, UI.GOLD)
	var acts := UI.acts(v)
	var d := {"root": m[0], "bar": bar, "detail": detail, "pct": pct}
	d.retry = UI.button(acts, Lang.t("Retry"), func():
		m[0].queue_free()
		_submit(), "green", 15, Vector2(140, 40))
	d.close = UI.button(acts, Lang.t("Close"), func(): m[0].queue_free(), "blue", 15, Vector2(140, 40))
	d.retry.visible = false
	d.close.visible = false
	return d

## Màn hình đổi cỡ (xoay máy, đổi cỡ cửa sổ trình duyệt): hàng nút trên cùng giữ sát mép phải
func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and _top != null: _top.position.x = UI.sw() - 12 - _top.size.x
