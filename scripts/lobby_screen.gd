class_name LobbyScreen
extends Control
## Đại sảnh + phòng chờ + Siêu Thị/Túi Đồ — bố cục và kiểu dáng theo js/lobby.js + css/lobby.css của bản web.

signal start_match(cfg: Dictionary)
signal logout
signal lang_changed

static var BOT_NAMES := ["Cloudy", "Brownie", "Tiny Tim", "Chubby", "Puppy", "Cotton", "Gummy", "Pepper", "Sue Sue", "Bun", "Crybaby", "Panda", "Carrot", "Octopus", "Mango", "Peanut"]
static var BOT_LINES := ["Let's play! 💦", "I'm winning this time for sure!", "Don't trap me please 😅", "Ready!", "Who dares to 1v1?", "Hehe ✌️", "This map is so hard", "Put me on the Red team"]
static var HALL_LINES := ["Anyone hunting bosses?", "Zombie room has space", "Pipe Maze map is really hard", "Just hit Lv.10 🎉", "Anyone playing Paint the Floor?", "GG everyone", "Mage is so strong", "Looking for teammates to hunt bosses"]
static var NOTICES := [
	["🎉", "Welcome to Water Bomb Mayhem!", "10 game modes unlocked: from Classic to 3-Stage Boss Hunt."],
	["⚔️", "Hero Battle", "Pick Warrior or Mage in the room, break boxes to level up."],
	["🏆", "Super Ranked", "Win 2 of 3 rounds for +25 RP. A loss costs 15 RP."],
	["🌊", "Rising Water Survival", "Water rises one ring every 22 seconds — run to the middle of the map!"],
]
static var RULES := [["full", "Full Shop", "All items drop, including Needles and Shields"], ["noshop", "No Shop", "Only basic items drop (Balloon, Blast, Shoes)"], ["allno", "All No", "No item drops, higher starting stats"]]
static var HERO_ROLES := [
	{"id": "warrior", "label": "Warrior", "icon": "🛡️", "skill": "Seismic Shock", "desc": "Breaks nearby boxes, stuns enemies within 2 tiles"},
	{"id": "mage", "label": "Mage", "icon": "🔮", "skill": "Cross Water Storm", "desc": "Instantly fires a cross-shaped stream that doesn't hurt teammates"},
]

var acc: Dictionary
var profile: Dictionary
var room = null          # null = đang ở đại sảnh
var shop_try := {}       # Siêu Thị: đồ đang mặc thử (khoá equip → mã đồ), chưa mặc thật
var shop_try_char := ""  # mặc thử đồ gốc của nhân vật khác → khung xem trước hiện nhân vật đó
var rooms := []
var channel := 1
var system: String = SaveData.get_setting("system", "battle")   # ĐẠI CHIẾN (mặc định) / TRUYỀN THỐNG
var carousel_mode: String = Modes.of(system)[0].id
var mode_filter := "all"
var room_search := ""          # từ khoá tìm phòng (lọc theo tên/chủ phòng/mã)
var _rooms_redraw := Callable() # cách vẽ lại danh sách phòng đang hiện (để tự làm mới 10s/lần)
var _search_pop: Control        # ô tìm kiếm nhỏ (popover) nổi cạnh nút kính lúp
var hall_log := []
var room_log := []
var head: PanelContainer
var body: Control
var hall: Control        # lớp vẽ đại sảnh (toàn màn hình)
var hall_bg: TextureRect
var _bg_art: Control
var chat_timer: Timer
var carousel_scroll := 0.0
var hub: HubScreen       # ĐẠI CHIẾN: đại sảnh là bản đồ đi lại được (HubScreen) thay cho giao diện danh sách
var _zone_dlg: Control   # hộp thoại NPC của một khu (hướng dẫn + danh sách phòng của chế độ đó)

func setup(account: Dictionary) -> void:
	acc = account
	profile = SaveData.load_profile(acc)
	save()

func save() -> void: SaveData.save_profile(acc, profile)

func _rule_label(id: String) -> String:
	for r in RULES:
		if r[0] == id: return r[1]
	return id

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bg_art = CharArt.Art.new(_draw_bg, Vector2(UI.sw(), 720))
	add_child(_bg_art)
	hall_bg = _limg(self, "bg.jpg", Rect2(0, 0, UI.sw(), 720), TextureRect.STRETCH_KEEP_ASPECT_COVERED)
	hub = HubScreen.new()
	hub.blocked_fn = _modal_open
	add_child(hub)
	hub.profile = profile
	hub.setup(acc.nickname, profile.character, profile.equip, UI.font("head"))
	hub.npc_talk.connect(func(m: String):
		if m == "market": open_market()
		else: zone_modal(m))
	hub.player_clicked.connect(func(who, at: Vector2): if not _modal_open(): PlayerMenu.open(self, who, at))
	hub.bag_requested.connect(func(): if not _modal_open(): shop_modal(true))
	head = PanelContainer.new()
	var hb := UI.grad(UI.PANEL_TOP, UI.PANEL_BOT, 16, 3, UI.EDGE, Color.TRANSPARENT, 3, UI.RING, 4)
	hb.content_margin_left = 13; hb.content_margin_right = 13
	head.add_theme_stylebox_override("panel", hb)
	# màn rộng hơn 16:9: nền tràn màn hình, khối giao diện 1280 nằm giữa (UI.cx() = lề trái)
	head.position = Vector2(13 + UI.cx(), 11)
	head.size = Vector2(1254, 56)
	add_child(head)
	body = Control.new()
	body.position = Vector2(13 + UI.cx(), 80)
	body.size = Vector2(1254, 630)
	add_child(body)
	hall = Control.new()
	hall.position.x = UI.cx()
	hall.size = Vector2(1280, 720)
	hall.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(hall)
	if rooms.is_empty(): _gen_rooms()
	if system != "battle" or HubScreen.chat_lines.is_empty():
		hall_say("", Lang.t("Welcome %s to Water Bomb Mayhem!") % acc.nickname, true)
		if system == "battle": hall_say("", Lang.t("Walk to a zone and talk to its NPC to see the rooms of that mode."), true)
		else: hall_say("", Lang.t("Pick a mode on the carousel, then Create Room or Practice vs bots."), true)
	chat_timer = Timer.new()
	chat_timer.wait_time = 4.0
	chat_timer.autostart = true
	chat_timer.timeout.connect(_hall_tick)
	add_child(chat_timer)
	var refresh_timer := Timer.new()   # tự làm mới danh sách phòng mỗi 10 giây
	refresh_timer.wait_time = 10.0
	refresh_timer.autostart = true
	refresh_timer.timeout.connect(_rooms_tick)
	add_child(refresh_timer)
	render()

## nền: chuyển màu toả tròn từ trên xuống (radial-gradient của #lobby)
func _draw_bg(ci: Control, _n: float) -> void:
	ci.draw_rect(Rect2(0, 0, UI.sw(), 720), Color("#0a2a57"))
	for i in 28:
		var t := 1.0 - i / 27.0
		var col: Color = Color("#3fa9ff").lerp(Color("#1565c0"), clampf(t / 0.45, 0, 1)) if t < 0.45 else Color("#1565c0").lerp(Color("#0a2a57"), (t - 0.45) / 0.55)
		ci.draw_set_transform(Vector2(640, -72), 0, Vector2(900, 830) * t)
		ci.draw_circle(Vector2.ZERO, 1.0, col)
	ci.draw_set_transform(Vector2.ZERO)

## vẽ lại màn hình hiện tại (sảnh hoặc phòng)
func render() -> void:
	if visible: Sfx.music("stagesquare" if room == null else "prepare")   # nhạc sảnh / phòng chờ gốc
	var in_hall: bool = room == null
	var on_hub := hub_on()
	head.visible = not in_hall
	hall_bg.visible = in_hall and not on_hub
	hub.visible = on_hub
	body.visible = not on_hub
	UI.clear(body)
	UI.clear(hall)
	if on_hub:   # ĐẠI CHIẾN: bản đồ sảnh + thanh trên cùng (logo, Siêu Thị, Túi Đồ, tiền, thẻ người chơi)
		hub.set_me(acc.nickname, profile.character, profile.equip, profile)
		_hall_top(hall)
	elif in_hall: _render_hall()   # đại sảnh: giao diện ảnh ghép, không dùng thanh trên xanh
	else:
		_render_head()
		_render_room()

# ================================================================ thanh trên cùng
func _render_head() -> void:
	UI.clear(head)
	var h := UI.hbox(head, 10)
	var logo := TextureRect.new()   # ảnh logo game (cùng ảnh logo của sảnh)
	logo.texture = Shop.tex(LB + "logo.png")
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.custom_minimum_size = Vector2(107, 55)
	logo.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(logo)
	# kênh
	var chb := PanelContainer.new()
	var chs := UI.grad(UI.DARK, UI.DARK, 99, 2, UI.LINK, Color.TRANSPARENT, 0, Color.TRANSPARENT, 3)
	chs.content_margin_left = 10; chs.content_margin_right = 4
	chb.add_theme_stylebox_override("panel", chs)
	chb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(chb)
	var chh := UI.hbox(chb, 6)
	UI.label(chh, "●", 11, Color("#f87171") if system == "battle" else Color("#4ade80"))
	UI.label(chh, _system_name(system), 13, Color.WHITE, false, "black")
	chb.tooltip_text = Lang.t("Grand War: 100 players per map") if system == "battle" else Lang.t("Traditional: classic 15×15 maps")
	var cb := UI.button(chh, Lang.t("SWITCH"), _system_modal, "yellow", 11)
	_round(cb, 99)
	UI.spacer(h)
	# thanh điều hướng (biểu tượng + chữ nhỏ)
	for it in [["📜", Lang.t("Quests"), func(): _soon(Lang.t("QUESTS"))], ["🛒", Lang.t("Shop"), func(): shop_modal(false)], ["🎒", Lang.t("Bag"), func(): shop_modal(true)],
			["👥", Lang.t("Friends"), func(): _soon(Lang.t("FRIENDS"))], ["📖", Lang.t("Guide"), _guide_modal], ["⋯", Lang.t("More"), _more_menu]]:
		_nav_btn(h, it[0], it[1], it[2])
	# giọt nước
	var coin := PanelContainer.new()
	var cs := UI.grad(UI.DARK, UI.DARK, 99, 2, UI.LINK, Color.TRANSPARENT, 0, Color.TRANSPARENT, 4)
	cs.content_margin_left = 12; cs.content_margin_right = 12
	coin.add_theme_stylebox_override("panel", cs)
	coin.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	coin.tooltip_text = Lang.t("Water drops")
	h.add_child(coin)
	var coh := UI.hbox(coin, 5)
	UI.label(coh, "💧", 14)
	UI.label(coh, Shop.fmt_num(profile.coins), 14, UI.YELLOW, false, "black")
	# ví xu đồng / bạc / vàng (bấm để xem & đổi ra 💧)
	var wb := Button.new()
	wb.focus_mode = Control.FOCUS_NONE
	wb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	wb.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	wb.tooltip_text = Lang.t("Coin wallet — tap to exchange 💧 for Coins")
	var ws := UI.grad(UI.DARK, UI.DARK, 99, 2, Color("#fbbf24"), Color.TRANSPARENT, 0, Color.TRANSPARENT, 4)
	ws.content_margin_left = 8; ws.content_margin_right = 8
	wb.add_theme_stylebox_override("normal", ws)
	var wsh := UI.grad(Color("#0b2550"), Color("#0b2550"), 99, 2, UI.YELLOW, Color.TRANSPARENT, 0, Color.TRANSPARENT, 4)
	wsh.content_margin_left = 8; wsh.content_margin_right = 8
	wb.add_theme_stylebox_override("hover", wsh)
	wb.add_theme_stylebox_override("pressed", ws)
	wb.pressed.connect(_wallet_modal)
	h.add_child(wb)
	var wh := UI.hbox(wb, 3)
	wh.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wh.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	wh.alignment = BoxContainer.ALIGNMENT_CENTER
	wh.add_child(CoinIcon.make("g", 18))
	var wl := UI.label(wh, Shop.fmt_num(int(profile.get("xu", 0))), 13, Color(CoinIcon.COLOR), false, "black")
	wl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var wmin := 42.0 + 9 * wl.text.length()
	wb.custom_minimum_size = Vector2(wmin, 32)
	# thẻ người chơi
	var me := Button.new()
	me.focus_mode = Control.FOCUS_NONE
	me.custom_minimum_size = Vector2(176, 46)
	me.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	me.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	me.add_theme_stylebox_override("normal", UI.grad(UI.DARK, UI.DARK, 12, 2, Color("#fbbf24"), Color.TRANSPARENT, 0, Color.TRANSPARENT, 2))
	me.add_theme_stylebox_override("hover", UI.grad(Color("#0b2550"), Color("#0b2550"), 12, 2, UI.YELLOW, Color.TRANSPARENT, 0, Color.TRANSPARENT, 2))
	me.add_theme_stylebox_override("pressed", me.get_theme_stylebox("normal"))
	me.tooltip_text = Lang.t("Profile / change character")
	me.pressed.connect(_char_modal)
	h.add_child(me)
	var mh := UI.hbox(me, 6)
	UI.fill(mh)
	mh.offset_left = 3
	mh.add_child(_avatar(func(): return profile.character, Vector2(38, 38), func(): return profile.equip, "sq"))
	var mv := VBoxContainer.new()
	mv.alignment = BoxContainer.ALIGNMENT_CENTER
	mv.add_theme_constant_override("separation", -2)
	mh.add_child(mv)
	UI.label(mv, acc.nickname, 13, Color.WHITE, false, "black")
	LevelIcon.row(mv, profile.level, "Lv.%d • %s" % [profile.level, SaveData.tier_of(profile.rp)[1]], 11, UI.YELLOW)

func _nav_btn(parent: Node, icon: String, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(58, 46)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	b.add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.add_theme_stylebox_override("hover", UI.grad(Color("#ffffff1a"), Color("#ffffff1a"), 10))
	b.pressed.connect(func(): Sfx.play("click"); cb.call())
	parent.add_child(b)
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", -2)
	b.add_child(UI.fill(v))
	var i := UI.label(v, icon, 20, Color.WHITE)
	i.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var l := UI.label(v, text, 11, UI.SKY)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return b

func _more_menu() -> void:
	var pm := PopupMenu.new()
	pm.add_theme_font_override("font", UI.font("body"))
	pm.add_item((Lang.t("🎵 Music: ") + (Lang.t("On") if Sfx.music_on else Lang.t("Off"))), 0)
	pm.add_item((Lang.t("🔊 Sound: ") + (Lang.t("On") if Sfx.sfx_on else Lang.t("Off"))), 1)
	pm.add_item(Lang.t("⛶ Fullscreen"), 2)
	pm.add_item(Lang.label(), 5)
	pm.add_item(Lang.t("🚪 Switch account"), 3)
	pm.id_pressed.connect(func(id):
		match id:
			0: Sfx.toggle_music()
			1: Sfx.toggle_sfx()
			2:
				var w := get_window()
				w.mode = Window.MODE_WINDOWED if w.mode == Window.MODE_FULLSCREEN else Window.MODE_FULLSCREEN
			3: logout.emit()
			5:
				Lang.toggle()
				lang_changed.emit.call_deferred()
		pm.queue_free())
	add_child(pm)
	pm.popup(Rect2i(Vector2i(800, 86) if room == null else Vector2i(1000, 64), Vector2i(180, 0)))

func _round(b: Button, r: float) -> void:
	for k in ["normal", "hover", "pressed", "disabled"]:
		var s: StyleBox = b.get_theme_stylebox(k)
		if s is UI.GradBox:
			var c: UI.GradBox = (s as UI.GradBox).clone()
			c.radius = r
			b.add_theme_stylebox_override(k, c)

## ảnh nhân vật trên nền sáng: "sq" ô vuông bo góc (thanh trên), "pf" khung hồ sơ viền vàng, "none" không nền
func _avatar(char_fn: Callable, size: Vector2, eq_fn := Callable(), bg := "sq") -> Control:
	return CharArt.Art.new(func(ci: Control, now: float):
		var s := ci.size
		match bg:
			"sq": ci.draw_style_box(UI.grad(Color("#e0f2fe"), Color("#e0f2fe"), 9), Rect2(Vector2.ZERO, s))
			"pf":
				ci.draw_style_box(UI.grad(UI.YELLOW, UI.YELLOW, 14), Rect2(Vector2.ZERO, s))
				var inner := Rect2(Vector2(3, 3), s - Vector2(6, 6))
				ci.draw_style_box(UI.grad(Color("#e0f2fe"), Color("#7dd3fc"), 11), inner)
		var k := s.y / (36.0 if bg == "none" else 52.0)
		var eq: Dictionary = eq_fn.call() if eq_fn.is_valid() else {}
		CharArt.draw_outfitted(ci, Transform2D(0, Vector2(k, k), 0, Vector2(s.x / 2, s.y * 0.6 + sin(now / 400) * k)), char_fn.call(), eq, now, {"mood": "happy"}), size, true)

# ================================================================ ĐẠI SẢNH (giao diện ảnh ghép — assets/ui/lobby, cắt bởi tools/lobby_ui/slice_lobby.py)
const LB := "ui/lobby/"
const ROOMS_AT := Vector2(44, 264)     # khung danh sách phòng 920x350
const RIGHT_X := 978.0                 # cột phải rộng 290

func _gen_rooms() -> void:
	var n := 100 + channel * 37
	var modes := Modes.of(system).filter(func(m): return not m.get("soon", false))
	modes.shuffle()
	rooms = []
	# sảnh bản đồ: mỗi NPC chỉ hiện phòng chế độ của mình → mỗi chế độ 3 phòng
	for k in (modes.size() * 3 if system == "battle" else 7):
		var m: Dictionary = modes[k % modes.size()]
		var mx: int = randi_range(2, 4) if m.has("world") else (4 if m.id == "boss_hunt" else [4, 6, 8].pick_random())
		var host: String = BOT_NAMES.pick_random()
		n += 1
		rooms.append({"code": n, "title": [Lang.t("[Casual] %s's room") % host, Lang.t("%s having fun") % m.short, Lang.t("Join quick!"), Lang.t("%s carries all") % host].pick_random(),
			"mode": m.id, "map": Maps.MAPS.pick_random().id, "max": mx, "count": 1 + randi() % (mx - 1), "host": host,
			"playing": randf() < 0.3, "locked": randf() < 0.15, "rule": RULES.pick_random()[0], "world_map": randi_range(0, 2)})

## ảnh trong assets/ui/lobby kéo vừa khung r
func _limg(parent: Node, file: String, r: Rect2, mode := TextureRect.STRETCH_SCALE) -> TextureRect:
	var t := TextureRect.new()
	t.texture = Shop.tex(LB + file)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = mode
	t.position = r.position
	t.size = r.size
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(t)
	return t

## khung 9-slice từ ảnh 1x (viền giữ nguyên, phần giữa kéo giãn)
static func _lbox(file: String, l: float, t: float, r: float, b: float) -> StyleBoxTexture:
	var s := StyleBoxTexture.new()
	s.texture = Shop.tex(LB + file)
	s.texture_margin_left = l; s.texture_margin_top = t; s.texture_margin_right = r; s.texture_margin_bottom = b
	return s

## chữ đặt tuyệt đối, viền đậm kiểu game
func _olabel(parent: Node, text: String, size: int, col: Color, outline: Color, r: Rect2, align := HORIZONTAL_ALIGNMENT_LEFT, kind := "head") -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", UI.font(kind))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	if outline.a > 0:
		l.add_theme_color_override("font_outline_color", outline)
		l.add_theme_constant_override("outline_size", 5)
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.position = r.position
	l.size = r.size
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l

## vùng bấm trong suốt (sáng nhẹ khi rê chuột) đặt lên ảnh
func _hot(parent: Node, r: Rect2, cb: Callable, tip := "", radius := 12.0) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for k in ["normal", "pressed", "focus", "disabled"]: b.add_theme_stylebox_override(k, StyleBoxEmpty.new())
	b.add_theme_stylebox_override("hover", UI.grad(Color("#ffffff26"), Color("#ffffff26"), radius))
	b.position = r.position
	b.size = r.size
	b.tooltip_text = tip
	b.pressed.connect(func(): Sfx.play("click"); cb.call())
	parent.add_child(b)
	return b

## nút dùng ảnh nút của bộ UI (cao 42, đầu tròn giữ nguyên)
func _tex_button(parent: Node, file: String, text: String, r: Rect2, cb: Callable, left := 18.0, col := Color.WHITE, outline := Color("#0b3a7a")) -> Button:
	var b := _hot(parent, r, cb)
	var n := _lbox(file, left, 0, 18, 0)
	var hv := n.duplicate() as StyleBoxTexture
	hv.modulate_color = Color(1.12, 1.12, 1.12)
	b.add_theme_stylebox_override("normal", n)
	b.add_theme_stylebox_override("hover", hv)
	b.add_theme_stylebox_override("pressed", n)
	_olabel(b, text, 16 if text.length() <= 9 else 14, col, outline, Rect2(left - 6, 0, r.size.x - left - 4, r.size.y - 3), HORIZONTAL_ALIGNMENT_CENTER)
	return b

func _render_hall() -> void:
	_hall_top(hall)
	_hall_modes(hall)
	_hall_rooms(hall)
	_profile_panel(hall)
	_notice_panel(hall)
	_hall_chat(hall)

# ---------------------------------------------------------------- logo + thanh điều hướng + tiền + thẻ người chơi
func _hall_top(p: Control) -> void:
	_limg(p, "logo.png", Rect2(10, 2, 200, 105), TextureRect.STRETCH_KEEP_ASPECT_CENTERED)
	var nav := [
		["nav_home", Lang.t("Grand War") if system == "battle" else Lang.t("Traditional"), _system_modal, Lang.t("Grand War: 100 players per map") if system == "battle" else Lang.t("Traditional: classic 15×15 maps")],
		["nav_quest", Lang.t("Quests"), func(): _soon(Lang.t("QUESTS")), ""],
		["nav_shop", Lang.t("Shop"), func(): shop_modal(false), ""],
		["nav_bag", Lang.t("Bag"), func(): shop_modal(true), ""],
		["nav_friends", Lang.t("Friends"), func(): _soon(Lang.t("FRIENDS")), ""],
		["nav_guide", Lang.t("Guide"), _guide_modal, ""],
		["nav_more", Lang.t("More"), _more_menu, ""]]
	for i in nav.size():
		var it: Array = nav[i]
		var cx := 260.0 + i * 75
		var b := _hot(p, Rect2(cx - 37, 2, 74, 82), it[2], it[3])
		var tex: Texture2D = Shop.tex(LB + it[0] + ".png")
		var w := 52.0 * tex.get_width() / tex.get_height() if tex != null else 52.0
		_limg(b, it[0] + ".png", Rect2(37 - w / 2, 4, w, 52))
		_olabel(b, it[1], 13, Color.WHITE, Color("#5a2600"), Rect2(-13, 55, 100, 24), HORIZONTAL_ALIGNMENT_CENTER)
	# 💧 giọt nước (ô kim cương) — bấm mở Siêu Thị
	_limg(p, "bar_gem.png", Rect2(856, 22, 105, 38))
	var drops := Shop.fmt_num(profile.coins)
	_olabel(p, drops, 15 if drops.length() <= 5 else 12, Color.WHITE, Color("#0b2a55"), Rect2(886, 22, 50, 37), HORIZONTAL_ALIGNMENT_CENTER)
	_hot(p, Rect2(856, 22, 105, 38), func(): shop_modal(false), Lang.t("Water drops"), 19)
	# 🪙 ví Xu — bấm để đổi ra 💧
	_limg(p, "bar_coin.png", Rect2(966, 22, 93, 38))
	var xs := Shop.fmt_num(int(profile.get("xu", 0)))
	_olabel(p, xs, 15 if xs.length() <= 4 else 12, Color.WHITE, Color("#0b2a55"), Rect2(997, 22, 36, 37), HORIZONTAL_ALIGNMENT_CENTER)
	_hot(p, Rect2(966, 22, 93, 38), _wallet_modal, Lang.t("Coin wallet — tap to exchange 💧 for Coins"), 19)
	# thẻ người chơi
	var me := _hot(p, Rect2(1066, 12, 204, 62), _char_modal, Lang.t("Profile / change character"), 16)
	var ms := UI.grad(Color("#a65219"), Color("#62280a"), 16, 3, Color("#f5b52e"), Color.TRANSPARENT, 0, Color.TRANSPARENT, 0, 3, Color("#3a1604"))
	var mh := ms.clone()
	mh.stops = [[0.0, Color("#c0661f")], [1.0, Color("#74300c")]]
	me.add_theme_stylebox_override("normal", ms)
	me.add_theme_stylebox_override("hover", mh)
	me.add_theme_stylebox_override("pressed", ms)
	var av := _avatar(func(): return profile.character, Vector2(56, 56), func(): return profile.equip, "pf")
	av.position = Vector2(4, 3)
	av.size = Vector2(56, 56)
	av.mouse_filter = Control.MOUSE_FILTER_IGNORE
	me.add_child(av)
	_olabel(me, acc.nickname, 17, Color.WHITE, Color("#3a1604"), Rect2(66, 6, 134, 26))
	_olabel(me, "Lv.%d • %s" % [profile.level, SaveData.tier_of(profile.rp)[1]], 13, UI.YELLOW, Color("#3a1604"), Rect2(66, 30, 134, 24))

# ---------------------------------------------------------------- băng chuyền thẻ chế độ
## ảnh thẻ theo chế độ: tím = boss/anh hùng, zombie = xác sống, cam = đối kháng, xanh = còn lại
static func _card_art(m: Dictionary) -> String:
	var id: String = m.id
	if "zombie" in id: return "card_zombie.png"
	if "boss" in id or "hero" in id: return "card_purple.png"
	if "super" in id or "resurrection" in id or "vip" in id or "time_bomb" in id: return "card_orange.png"
	return "card_green.png"

func _hall_modes(p: Control) -> void:
	var sc := ScrollContainer.new()
	sc.position = Vector2(226, 88)
	sc.size = Vector2(736, 176)
	sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	p.add_child(sc)
	var track := UI.hbox(sc, 10)
	for m in Modes.of(system): _mode_card(track, m)
	sc.set_deferred("scroll_horizontal", int(carousel_scroll))
	var step := func(d: int): sc.scroll_horizontal += d * 186; carousel_scroll = sc.scroll_horizontal
	var la := _hot(p, Rect2(206, 152, 30, 44), func(): step.call(-1), "", 15)
	_limg(la, "arrow_left.png", Rect2(3, 7, 24, 30), TextureRect.STRETCH_KEEP_ASPECT_CENTERED)
	var ra := _hot(p, Rect2(944, 154, 34, 40), func(): step.call(1), "", 17)
	_limg(ra, "arrow_right.png", Rect2(2, 5, 30, 30), TextureRect.STRETCH_KEEP_ASPECT_CENTERED)

## một thẻ chế độ: ảnh thẻ + tên chế độ trên dải màu dưới, nhãn góc trên; thẻ đang chọn có viền vàng
func _mode_card(parent: Node, m: Dictionary) -> void:
	var on: bool = m.id == carousel_mode
	var soon: bool = m.get("soon", false)
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(176, 172)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for k in ["normal", "pressed", "focus"]: b.add_theme_stylebox_override(k, StyleBoxEmpty.new())
	b.add_theme_stylebox_override("hover", UI.grad(Color("#ffffff30"), Color("#ffffff10"), 18))
	b.tooltip_text = m.sub
	b.pressed.connect(func():
		Sfx.play("click")
		if soon: UI.toast(self, Lang.t("%s — coming soon!") % m.title); return
		if carousel_mode == m.id: _create_modal({"mode": m.id})
		else: carousel_mode = m.id; mode_filter = m.id; render())
	parent.add_child(b)
	var art := _limg(b, _card_art(m), Rect2(0, 2, 176, 168))
	art.show_behind_parent = true
	if soon: b.modulate = Color(0.75, 0.75, 0.75)
	var dark := Color(m.color).darkened(0.55)
	_olabel(b, m.title, 18 if m.title.length() <= 14 else 15, Color.WHITE, dark, Rect2(10, 104, 156, 54), HORIZONTAL_ALIGNMENT_CENTER).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var badge := UI.pill(b, Lang.t("COMING SOON") if soon else m.badge, Color("#cbd5e1") if soon else UI.YELLOW, Color("#334155") if soon else Color("#7a3a00"), 10, Color("#7a3a00"))
	badge.position = Vector2(176 - 8 - badge.get_combined_minimum_size().x, 6)
	if on:
		var ring := Panel.new()
		var rs := StyleBoxFlat.new()
		rs.draw_center = false
		rs.set_border_width_all(4)
		rs.border_color = UI.YELLOW
		rs.set_corner_radius_all(20)
		rs.shadow_color = Color("#fde04799")
		rs.shadow_size = 8
		ring.add_theme_stylebox_override("panel", rs)
		ring.position = Vector2(-1, 0)
		ring.size = Vector2(178, 172)
		ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(ring)

# ---------------------------------------------------------------- khung danh sách phòng
## fixed: chỉ hiện phòng của một chế độ (hộp thoại NPC trên bản đồ sảnh); redraw: vẽ lại sau khi làm mới
func _hall_rooms(p: Control, o := ROOMS_AT, fixed := "", redraw := Callable()) -> void:
	var again := redraw if redraw.is_valid() else render
	_rooms_redraw = again   # ghi lại cách vẽ lại danh sách này để tự làm mới mỗi 10 giây
	_limg(p, "rooms_panel.png", Rect2(o, Vector2(920, 350)))
	_olabel(p, Lang.t("ROOM LIST"), 20, Color("#fff4d6"), Color("#5a2600"), Rect2(o + Vector2(62, 27), Vector2(204, 42)))
	# lọc chế độ (đặt vào ô nâu có sẵn trên khung)
	var filter := OptionButton.new()
	filter.focus_mode = Control.FOCUS_NONE
	filter.flat = true
	filter.add_theme_font_override("font", UI.font("head"))
	filter.add_theme_font_size_override("font_size", 16)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]: filter.add_theme_color_override(c, Color("#fff4d6"))
	for k in ["normal", "hover", "pressed", "focus"]:
		var s := StyleBoxEmpty.new()
		s.content_margin_left = 14; s.content_margin_right = 8
		filter.add_theme_stylebox_override(k, s)
	if fixed != "":
		filter.add_item(Modes.mode_by_id(fixed).short)
		filter.disabled = true
		filter.add_theme_color_override("font_disabled_color", Color("#fff4d6"))
		filter.add_theme_stylebox_override("disabled", filter.get_theme_stylebox("normal"))
	else:
		filter.add_item(Lang.t("All Modes"))
		var ids := ["all"]
		for m in Modes.of(system): filter.add_item(m.short); ids.append(m.id)
		filter.select(maxi(0, ids.find(mode_filter)))
		filter.item_selected.connect(func(i): mode_filter = ids[i]; render())
	filter.position = o + Vector2(392, 38)
	filter.size = Vector2(172, 40)
	p.add_child(filter)
	# nút kính lúp = tìm kiếm phòng (danh sách tự làm mới mỗi 10 giây)
	var preset := {"mode": fixed} if fixed != "" else {}
	var mag_at := o + Vector2(573, 34)
	_hot(p, Rect2(mag_at, Vector2(48, 48)), func(): _room_search_popover(mag_at + Vector2(0, 54), again), Lang.t("Search"), 24)
	_tex_button(p, "btn_blue_pad.png", Lang.t("Practice"), Rect2(o + Vector2(632, 30), Vector2(130, 42)), _train, 44)
	_tex_button(p, "btn_gold_plus.png", Lang.t("Create Room"), Rect2(o + Vector2(770, 30), Vector2(140, 42)), func(): _create_modal(preset), 44, Color.WHITE, Color("#8a4a00"))
	# lưới thẻ phòng
	var rs := ScrollContainer.new()
	rs.position = o + Vector2(28, 100)
	rs.size = Vector2(866, 224)
	rs.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	p.add_child(rs)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 6)
	rs.add_child(grid)
	var flt := fixed if fixed != "" else mode_filter
	var q := room_search.to_lower()
	var list := rooms.filter(func(r):
		if flt != "all" and r.mode != flt: return false
		if q == "": return true
		return q in String(r.title).to_lower() or q in String(r.host).to_lower() or q in str(r.code))
	if list.is_empty():
		var msg := Lang.t("No rooms match \"%s\".") % room_search if q != "" else Lang.t("No open rooms yet.")
		_olabel(p, msg, 17, Color("#fff4d6"), Color("#3a1604"), Rect2(o + Vector2(28, 160), Vector2(866, 30)), HORIZONTAL_ALIGNMENT_CENTER)
		_tex_button(p, "btn_gold.png", Lang.t("Create new room"), Rect2(o + Vector2(370, 200), Vector2(180, 42)), func(): _create_modal(preset), 18, Color.WHITE, Color("#8a4a00"))
	for r in list: _room_card(grid, r)

# ---------------------------------------------------------------- NPC trên bản đồ sảnh: hướng dẫn chế độ + danh sách phòng
## bấm NPC của một khu: lời hướng dẫn cách chơi chế độ đó + khung DANH SÁCH PHÒNG (chỉ phòng của chế độ này),
## nút Tập Luyện / Tạo Phòng như giao diện cũ
func zone_modal(mode_id: String) -> void:
	_close_zone()
	var k := HubDef.zone_of_mode(mode_id)
	if k < 0: return
	Sfx.play("click")
	carousel_mode = mode_id
	var z: Dictionary = HubDef.ZONES[k]
	var m := Modes.mode_by_id(mode_id)
	var col := Color(z.color)
	var dim := ColorRect.new()
	dim.color = Color("#03203acc")   # cùng màu lớp phủ hộp thoại → _modal_open() chặn bản đồ sảnh
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	_zone_dlg = dim
	# NPC to bên trái
	var npc := CharArt.Art.new(func(ci: Control, now: float):
		var kk := 2.5
		var zombie: bool = z.npc == "zombie"
		ci.draw_set_transform(Vector2(ci.size.x / 2 - 0.0, ci.size.y - 10), 0, Vector2(2.4, 0.7))
		ci.draw_circle(Vector2.ZERO, 26, Color(0, 0, 0, 0.3))
		ci.draw_set_transform(Vector2.ZERO)
		CharArt.draw_outfitted(ci, Transform2D(0, Vector2(kk, kk), 0, Vector2(ci.size.x / 2, ci.size.y - 62 + sin(now / 420.0) * 3.0)),
			"bazzi" if zombie else z.npc, {}, now, {"dh": 60.0, "now": now, "zombie": zombie, "team": 1}), Vector2(230, 270), true)
	npc.position = Vector2(40, 14)
	npc.size = Vector2(230, 270)
	dim.add_child(npc)
	# khung lời thoại (giấy kem, viền gỗ như khung danh sách phòng)
	var sp := Panel.new()
	var ss := StyleBoxFlat.new()
	ss.bg_color = Color("#fff4d6")
	ss.set_corner_radius_all(22)
	ss.border_color = Color("#c26a1a")
	ss.set_border_width_all(5)
	ss.shadow_color = Color(0, 0, 0, 0.35)
	ss.shadow_size = 8
	sp.add_theme_stylebox_override("panel", ss)
	sp.position = Vector2(268, 40)
	sp.size = Vector2(832, 200)
	dim.add_child(sp)
	var tail := CharArt.Art.new(func(ci: Control, _n: float):
		ci.draw_colored_polygon(PackedVector2Array([Vector2(30, 0), Vector2(30, 40), Vector2(0, 30)]), Color("#c26a1a"))
		ci.draw_colored_polygon(PackedVector2Array([Vector2(34, 6), Vector2(34, 34), Vector2(9, 28)]), Color("#fff4d6")), Vector2(36, 40))
	tail.position = Vector2(236, 130)
	tail.size = Vector2(36, 40)
	dim.add_child(tail)
	# tên NPC (viên thuốc màu khu)
	var tag := PanelContainer.new()
	var ts := UI.grad(col.lightened(0.15), col.darkened(0.2), 99, 3, Color.WHITE, Color.TRANSPARENT, 0, Color.TRANSPARENT, 2)
	ts.content_margin_left = 16; ts.content_margin_right = 16
	tag.add_theme_stylebox_override("panel", ts)
	tag.position = Vector2(296, 22)
	dim.add_child(tag)
	var tl := UI.label(tag, Lang.t(z.npc_name), 17, Color.WHITE, false, "head")
	tl.add_theme_color_override("font_outline_color", col.darkened(0.6))
	tl.add_theme_constant_override("outline_size", 5)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	v.position = Vector2(30, 26)
	v.size = Vector2(772, 180)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sp.add_child(v)
	var th := HBoxContainer.new()
	th.add_theme_constant_override("separation", 10)
	v.add_child(th)
	if m.emblem != "": UI.texture(th, m.emblem, Vector2(34, 34))
	else: UI.label(th, m.icon, 24)
	var tt := UI.label(th, m.title, 24, col.darkened(0.15), false, "head")
	tt.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var badge := UI.pill(th, m.badge, UI.YELLOW, Color("#7a3a00"), 11, Color("#7a3a00"))
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	for line in z.guide:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		v.add_child(row)
		var dot := UI.label(row, "●", 12, col)
		dot.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		var gl := UI.label(row, Lang.t(line), 16, Color("#4a2a10"), true, "bold")
		gl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# danh sách phòng của chế độ này (cùng khung với giao diện cũ)
	var rooms_at := Vector2(180, 290)
	var box := Control.new()
	box.size = Vector2(1280, 720)
	box.position.x = UI.cx()   # khối 1280 căn giữa trên màn rộng
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dim.add_child(box)
	var draw_rooms := func(self_ref: Callable):
		UI.clear(box)
		_hall_rooms(box, rooms_at, mode_id, func(): self_ref.call(self_ref))
	draw_rooms.call(draw_rooms)
	# nút đóng
	var close := UI.button(dim, "✕", _close_zone, "red", 18, Vector2(48, 48))
	close.position = Vector2(1180, 22)
	_round(close, 99)

func _close_zone() -> void:
	if _zone_dlg != null and is_instance_valid(_zone_dlg): _zone_dlg.queue_free()
	_zone_dlg = null
	_rooms_redraw = Callable()   # khung danh sách trong hộp thoại đã biến mất, bỏ cách vẽ lại cũ
	_close_search()

func _unhandled_input(e: InputEvent) -> void:
	# Esc đóng hộp thoại NPC (chỉ khi nó nằm trên cùng, không có hộp thoại khác đè lên)
	if e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_ESCAPE and _zone_dlg != null and is_instance_valid(_zone_dlg) \
			and get_child(get_child_count() - 1) == _zone_dlg:
		_close_zone()
		get_viewport().set_input_as_handled()

## neo control theo toạ độ pixel trên ảnh thẻ phòng (372x159) — tự co giãn theo kích thước thẻ
static func _at_card(c: Control, x0: float, y0: float, x1: float, y1: float) -> Control:
	c.anchor_left = x0 / 372.0; c.anchor_top = y0 / 159.0; c.anchor_right = x1 / 372.0; c.anchor_bottom = y1 / 159.0
	c.offset_left = 0; c.offset_top = 0; c.offset_right = 0; c.offset_bottom = 0
	return c

## thẻ phòng: ảnh room_card.png có sẵn ô xanh (mã phòng), biểu tượng người (số người) và nút nâu (Vào)
func _room_card(parent: Node, r: Dictionary) -> void:
	var m := Modes.mode_by_id(r.mode)
	var card := Control.new()
	card.custom_minimum_size = Vector2(280, 108)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(card)
	var bg := _limg(card, "room_card.png", Rect2())
	UI.fill(bg)
	if r.playing: bg.modulate = Color(0.9, 0.9, 0.9)
	_at_card(_olabel(card, "#%d" % r.code, 14, Color.WHITE, Color("#0d47a1"), Rect2(), HORIZONTAL_ALIGNMENT_CENTER), 15, 10, 80, 40)
	var tl := _at_card(_olabel(card, r.title + ("  🔒" if r.locked else ""), 13, Color("#4a2a10"), Color.TRANSPARENT, Rect2(), HORIZONTAL_ALIGNMENT_LEFT, "black"), 90, 10, 360, 42)
	tl.clip_text = true
	# chế độ + bản đồ • luật
	var mid := HBoxContainer.new()
	mid.add_theme_constant_override("separation", 8)
	mid.alignment = BoxContainer.ALIGNMENT_BEGIN
	mid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(mid)
	_at_card(mid, 18, 46, 360, 102)
	if m.emblem != "": UI.texture(mid, m.emblem, Vector2(30, 30)).size_flags_vertical = Control.SIZE_SHRINK_CENTER
	else: UI.label(mid, m.icon, 22).size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var mv := UI.vbox(mid, -4)
	mv.alignment = BoxContainer.ALIGNMENT_CENTER
	UI.label(mv, m.short, 15, Color(m.color).darkened(0.15), false, "head")
	var wm: int = r.get("world_map", 0)
	var map_name: String = (Lang.t("Auto") if wm == 0 else Lang.t("Map %d") % wm) if m.has("world") else Maps.map_by_id(r.map).name
	UI.label(mv, "%s • %s" % [map_name, _rule_label(r.rule)], 11, Color("#7a5a3a"), false, "bold")
	# số người (cạnh biểu tượng người) + trạng thái
	var bot := HBoxContainer.new()
	bot.add_theme_constant_override("separation", 8)
	bot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(bot)
	_at_card(bot, 44, 114, 270, 148)
	UI.label(bot, "%d/%d" % [r.count, r.max], 14, Color("#3a2410"), false, "black").size_flags_vertical = Control.SIZE_SHRINK_CENTER
	UI.label(bot, Lang.t("Playing") if r.playing else Lang.t("Waiting"), 14, Color("#dc2626") if r.playing else Color("#16a34a"), false, "head").size_flags_vertical = Control.SIZE_SHRINK_CENTER
	# nút nâu có sẵn trên ảnh = Vào
	var b := _hot(card, Rect2(), func(): _join(r), "", 14)
	_at_card(b, 279, 103, 358, 148)
	var jl := _olabel(b, Lang.t("Join"), 15, Color.WHITE, Color("#3a1604"), Rect2(), HORIZONTAL_ALIGNMENT_CENTER)
	UI.fill(jl)

# ---------------------------------------------------------------- hồ sơ nhân vật (ảnh 290x187, toạ độ theo khung đã cắt)
func _profile_panel(p: Control) -> void:
	var o := Vector2(RIGHT_X, 86)
	var box := Control.new()
	box.position = o
	box.size = Vector2(290, 187)
	p.add_child(box)
	_limg(box, "profile_panel.png", Rect2(0, 0, 290, 187))
	_olabel(box, Lang.t("Character Profile"), 13, Color("#fff4d6"), Color("#5a2600"), Rect2(54, 5, 118, 24))
	var av := _avatar(func(): return profile.character, Vector2(84, 96), func(): return profile.equip, "none")
	av.position = Vector2(30, 38)
	av.size = Vector2(84, 96)
	av.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(av)
	_hot(box, Rect2(28, 36, 88, 100), _char_modal, Lang.t("Profile / change character"))
	_olabel(box, acc.nickname, 19, Color.WHITE, Color("#3a1604"), Rect2(122, 34, 150, 28))
	_olabel(box, "Lv.%d • %s" % [profile.level, Chars.by_id(profile.character).name], 13, Color("#fde68a"), Color("#3a1604"), Rect2(122, 58, 150, 22), HORIZONTAL_ALIGNMENT_LEFT, "black")
	# thanh EXP đặt vào rãnh tối có sẵn
	var need: int = profile.level * 100
	var pct := clampf(float(profile.exp) / need, 0, 1)
	var bar := CharArt.Art.new(func(ci: Control, _n: float):
		if pct > 0: ci.draw_style_box(UI.grad(Color("#7dd3fc"), Color("#0284c7"), 8), Rect2(2, 2, maxf(12, (ci.size.x - 4) * pct), ci.size.y - 4)), Vector2(147, 16))
	bar.position = Vector2(121, 86)
	bar.size = Vector2(147, 16)
	box.add_child(bar)
	_olabel(box, "%d/%d EXP" % [profile.exp, need], 11, Color.WHITE, Color("#0b2a55"), Rect2(121, 85, 147, 17), HORIZONTAL_ALIGNMENT_CENTER, "black")
	# hạng
	var tier: Array = SaveData.tier_of(profile.rp)
	var rk := PanelContainer.new()
	var rsb := UI.grad(Color("#fdba74"), Color("#ea580c"), 99, 2, Color("#fff1c2"), Color.TRANSPARENT, 0, Color.TRANSPARENT, 1)
	rsb.content_margin_left = 8; rsb.content_margin_right = 10
	rk.add_theme_stylebox_override("panel", rsb)
	rk.position = Vector2(130, 106)
	rk.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(rk)
	var rh := UI.hbox(rk, 3)
	UI.texture(rh, "ranks/%s.webp" % tier[3], Vector2(18, 18))
	var rl := UI.label(rh, "%s • %d RP" % [tier[1], profile.rp], 12, Color.WHITE, false, "black")
	rl.add_theme_color_override("font_outline_color", Color("#7a2e00"))
	rl.add_theme_constant_override("outline_size", 3)
	# 3 ô thống kê có sẵn trên khung
	var cells := [Rect2(40, 135, 72, 38), Rect2(119, 135, 71, 38), Rect2(199, 135, 70, 38)]
	var stats := [[profile.wins, Lang.t("Wins")], [profile.losses, Lang.t("Losses")], [profile.kills, Lang.t("Kills")]]
	for i in 3:
		var c: Rect2 = cells[i]
		_olabel(box, str(stats[i][0]), 17, UI.YELLOW, Color("#3a1604"), Rect2(c.position.x, c.position.y - 2, c.size.x, 22), HORIZONTAL_ALIGNMENT_CENTER)
		_olabel(box, stats[i][1], 12, Color("#fde68a"), Color.TRANSPARENT, Rect2(c.position.x, c.position.y + 18, c.size.x, 18), HORIZONTAL_ALIGNMENT_CENTER, "black")

# ---------------------------------------------------------------- bảng thông báo (3 dòng có biểu tượng sẵn: loa, kiếm, cúp)
func _notice_panel(p: Control) -> void:
	var o := Vector2(RIGHT_X, 277)
	var box := Control.new()
	box.position = o
	box.size = Vector2(290, 250)
	p.add_child(box)
	_limg(box, "notice_panel.png", Rect2(0, 0, 290, 250))
	_olabel(box, Lang.t("NOTICE BOARD"), 16, UI.YELLOW, Color("#5a2600"), Rect2(56, 6, 160, 30))
	var rows := [Rect2(58, 44, 210, 56), Rect2(58, 112, 210, 46), Rect2(58, 168, 210, 46)]
	for i in 3:
		var n: Array = NOTICES[i]
		var r: Rect2 = rows[i]
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", -3)
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		v.position = r.position
		v.size = r.size
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(v)
		var t := UI.label(v, n[1], 13, Color.WHITE, false, "black")
		t.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		t.custom_minimum_size = Vector2(r.size.x, 0)
		var d := UI.label(v, n[2], 10, Color("#e7d3b5"), true, "bold")
		d.custom_minimum_size = Vector2(r.size.x, 0)
		d.max_lines_visible = 2

# ---------------------------------------------------------------- chat đại sảnh (khung xanh, kéo dọc)
func _hall_chat(p: Control) -> void:
	var o := Vector2(RIGHT_X, 531)
	var hgt := 720.0 - 6 - o.y
	var pc := Panel.new()
	pc.position = o
	pc.size = Vector2(290, hgt)
	pc.add_theme_stylebox_override("panel", _lbox("chat_panel.png", 16, 47, 16, 47))
	p.add_child(pc)
	_olabel(pc, Lang.t("Lobby Chat"), 16, UI.YELLOW, Color("#0b2a55"), Rect2(48, 4, 200, 30))
	var sc := ScrollContainer.new()
	sc.position = Vector2(14, 44)
	sc.size = Vector2(262, hgt - 44 - 50)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	pc.add_child(sc)
	var r := UI.rich(sc, "\n".join(hall_log), 12)
	r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.set_deferred("scroll_vertical", 100000)
	sc.ready.connect(func(): await get_tree().process_frame; if is_instance_valid(sc): sc.scroll_vertical = 100000)
	var e := LineEdit.new()
	e.placeholder_text = Lang.t("Type a message...")
	e.max_length = 80
	e.add_theme_font_override("font", UI.font("bold"))
	e.add_theme_font_size_override("font_size", 13)
	e.add_theme_color_override("font_color", Color.WHITE)
	e.add_theme_color_override("font_placeholder_color", Color("#9cc3f0"))
	for k in ["normal", "focus", "read_only"]:
		var s := StyleBoxEmpty.new()
		s.content_margin_left = 8
		e.add_theme_stylebox_override(k, s)
	e.position = Vector2(13, hgt - 39)
	e.size = Vector2(164, 31)
	pc.add_child(e)
	var send := func():
		var t := e.text.strip_edges()
		if t == "": return
		e.text = ""
		hall_say(acc.nickname, t)
		if randf() < 0.5: get_tree().create_timer(0.9).timeout.connect(func(): hall_say(BOT_NAMES.pick_random(), HALL_LINES.pick_random()))
	e.text_submitted.connect(func(_t): send.call())
	var sb := _hot(pc, Rect2(221, hgt - 39, 54, 31), send, "", 15)
	_olabel(sb, Lang.t("Send"), 15, Color.WHITE, Color("#0b3a7a"), Rect2(0, 0, 54, 30), HORIZONTAL_ALIGNMENT_CENTER)

func _chat_log(parent: Node, lines: Array, min_h := 0.0) -> void:
	var lp := PanelContainer.new()
	var ls := UI.dark_box(6)
	ls.content_margin_left = 8
	lp.add_theme_stylebox_override("panel", ls)
	lp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lp.custom_minimum_size = Vector2(0, min_h)
	parent.add_child(lp)
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	lp.add_child(sc)
	var r := UI.rich(sc, "\n".join(lines), 12)
	r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.set_deferred("scroll_vertical", 100000)
	sc.ready.connect(func(): await get_tree().process_frame; if is_instance_valid(sc): sc.scroll_vertical = 100000)

func _chat_input(parent: Node, on_send: Callable, with_select := false) -> void:
	var h := UI.hbox(parent, 5)
	if with_select:
		var sel := OptionButton.new()
		sel.add_item(Lang.t("Global chat"))
		sel.focus_mode = Control.FOCUS_NONE
		sel.add_theme_font_size_override("font_size", 13)
		h.add_child(sel)
	var e := UI.input(h, Lang.t("Type a message..."), 80)
	e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var send := func():
		var t := e.text.strip_edges()
		if t == "": return
		e.text = ""
		on_send.call(t)
	e.text_submitted.connect(func(_t): send.call())
	UI.button(h, Lang.t("Send"), send, "blue", 13)

func hall_say(who: String, text: String, sys := false) -> void:
	var line := ("[color=#fde047]📢 %s[/color]" % text) if sys else "[b]%s:[/b] %s" % [who, text]
	if hub_on():   # sảnh bản đồ: dòng chat vào khung chat của bản đồ, không dựng lại màn hình
		hub.add_log(line)
		return
	hall_log.append(line)
	if hall_log.size() > 50: hall_log.pop_front()
	if is_inside_tree() and room == null: render()

## đang ở đại sảnh dạng bản đồ (ĐẠI CHIẾN, chưa vào phòng)
func hub_on() -> bool:
	return hub != null and room == null and system == "battle"

func _hall_tick() -> void:
	if room != null or not is_visible_in_tree() or _modal_open(): return
	var r: Dictionary = rooms.pick_random()
	r.count = clampi(r.count + (1 if randf() < 0.5 else -1), 1, r.max)
	if randf() < 0.2: r.playing = not r.playing
	if hub_on(): return   # người chơi khác trên bản đồ tự trò chuyện (HubScreen)
	if randf() < 0.5: hall_say(BOT_NAMES.pick_random(), HALL_LINES.pick_random())
	render()

func _modal_open() -> bool:
	for c in get_children():
		if c is ColorRect and c.color == Color("#03203acc"): return true
	return false

## tự làm mới danh sách phòng mỗi 10 giây (tạo lại phòng + vẽ lại khung đang hiện)
func _rooms_tick() -> void:
	if room != null or not is_visible_in_tree(): return
	# hộp thoại NPC đang mở (ĐẠI CHIẾN): chỉ làm mới khi nó nằm trên cùng, không có hộp thoại khác đè lên
	if _zone_dlg != null and is_instance_valid(_zone_dlg):
		if get_child(get_child_count() - 1) == _zone_dlg and _rooms_redraw.is_valid():
			_gen_rooms(); _rooms_redraw.call()
		return
	# giao diện danh sách phòng của bản TRUYỀN THỐNG: vẽ lại cả sảnh, nhưng không đè lên hộp thoại khác
	if _modal_open() or hub_on(): return
	_gen_rooms(); render()

## ô tìm phòng nhỏ nổi cạnh nút kính lúp (không che cả màn hình); lọc ngay khi gõ
## bấm nút lần nữa để đóng; redraw: vẽ lại danh sách sau khi lọc
func _room_search_popover(at: Vector2, redraw: Callable) -> void:
	if _search_pop != null and is_instance_valid(_search_pop):   # đang mở → đóng lại
		_close_search(); return
	var pop := PanelContainer.new()
	pop.add_theme_stylebox_override("panel", UI.grad(UI.PANEL_TOP, UI.PANEL_BOT, 12, 3, UI.EDGE, Color.TRANSPARENT, 0, Color.TRANSPARENT, 6))
	pop.position = at
	pop.custom_minimum_size = Vector2(260, 0)
	add_child(pop)
	_search_pop = pop
	var row := UI.hbox(pop, 6)
	var e := UI.input(row, Lang.t("Room name, host or code"), 24)
	e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	e.text = room_search
	e.text_changed.connect(func(t: String): room_search = t.strip_edges(); redraw.call())
	e.text_submitted.connect(func(_t): _close_search())
	UI.button(row, "✕", func(): room_search = ""; _close_search(); redraw.call(), "dark", 13, Vector2(34, 0))
	e.call_deferred("grab_focus")

func _close_search() -> void:
	if _search_pop != null and is_instance_valid(_search_pop): _search_pop.queue_free()
	_search_pop = null

func _train() -> void:
	var boss := carousel_mode == "boss_hunt"
	open_room({"title": Lang.t("[AI Practice] %s's room") % acc.nickname, "mode": carousel_mode, "rule": "full", "max": 3 if boss else 4, "host": true, "fill": 2 if boss else 3})

func _join(r: Dictionary) -> void:
	if r.playing: UI.toast(self, Lang.t("This room is playing, wait for the match to end!")); return
	if r.count >= r.max: UI.toast(self, Lang.t("Room is full!")); return
	var go := func(): open_room({"code": r.code, "title": r.title, "mode": r.mode, "rule": r.rule, "max": r.max, "map": r.map, "host": false, "host_name": r.host, "count": r.count, "world_map": r.get("world_map", 0)})
	if not r.locked: return go.call()
	var md := UI.modal(self, Lang.t("🔒 PASSWORD-PROTECTED ROOM"), 440)
	_form_label(md[1], Lang.t("Enter password:"))
	var e := UI.input(md[1], Lang.t("Hint: bot rooms use 1234"), 12)
	var a := UI.acts(md[1])
	UI.button(a, Lang.t("CANCEL"), func(): md[0].queue_free(), "ghost")
	UI.button(a, Lang.t("Join Room"), func():
		if e.text == "1234": md[0].queue_free(); go.call()
		else: UI.toast(self, Lang.t("Wrong password!")), "gold")

func _form_label(parent: Node, t: String) -> Label:
	return UI.label(parent, t, 13, UI.SKY, false, "black")

## chợ; seller != "" = mở thẳng gian hàng của người đó
func open_market(seller := "") -> void:
	if _modal_open(): return
	Sfx.play("click")
	MarketScreen.open(self, seller)

## ví: Coin (nạp) → Xu, 💧 → Xu (đều một chiều). Xu dùng để giao dịch / mua bán ở Chợ
func _wallet_modal() -> void:
	var md := UI.modal(self, Lang.t("COIN WALLET"), 560)
	var info := UI.rich(md[1], Lang.t("[center]Coins are used for trading and the market. Get them from monsters in [b]Boss Hunt[/b] or by exchanging water drops.[/center]"), 13)
	info.add_theme_color_override("default_color", UI.SKY)
	var row := UI.hbox(md[1], 14)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(CoinIcon.make("g", 36, true))
	UI.label(row, Lang.t("Coins: %s") % Shop.fmt_num(int(profile.get("xu", 0))), 16, Color(CoinIcon.COLOR), false, "black")
	UI.label(row, "💧 %s" % Shop.fmt_num(int(profile.coins)), 16, Color.WHITE, false, "black")
	row.add_child(CoinIcon.make("pocket", 36, true))
	UI.label(row, "Coin: %s" % Shop.fmt_num(int(profile.get("cash", 0))), 16, Color(CoinIcon.CASH_COLOR), false, "black")
	# hai dòng đổi: [nguồn, hệ số, số Xu tối đa, hàm đổi]
	var rows := [
		[Lang.t("From water drops"), "%d 💧 = 1 %s" % [CoinIcon.XU_DROPS, Lang.t("Coins")], int(profile.coins) / CoinIcon.XU_DROPS, 1, "💧"],
		[Lang.t("From Coin"), "1 Coin = %d %s" % [CoinIcon.XU_PER_CASH, Lang.t("Coins")], int(profile.get("cash", 0)), CoinIcon.XU_PER_CASH, "Coin"]]
	for r in rows:
		var most: int = r[2]
		var per: int = r[3]   # Xu nhận được cho mỗi đơn vị nguồn (💧: mỗi Xu; Coin: mỗi Coin)
		var from_drops: bool = r[4] == "💧"
		UI.h3(md[1], "%s — %s" % [r[0], r[1]], 14)
		var pick := UI.hbox(md[1], 8)
		pick.alignment = BoxContainer.ALIGNMENT_CENTER
		UI.label(pick, Lang.t("Coins to get") if from_drops else Lang.t("Coin to spend"), 13, UI.SKY)
		var sp := SpinBox.new()
		sp.max_value = most
		sp.value = mini(100 if from_drops else 1, most)
		sp.custom_minimum_size = Vector2(130, 0)
		pick.add_child(sp)
		var cost := UI.label(pick, "", 13, UI.SKY)
		var show_cost := func(n): cost.text = ("= %s 💧" % Shop.fmt_num(int(n) * CoinIcon.XU_DROPS)) if from_drops else ("= %s %s" % [Shop.fmt_num(int(n) * per), Lang.t("Coins")])
		show_cost.call(sp.value)
		sp.value_changed.connect(show_cost)
		var b := UI.button(pick, Lang.t("EXCHANGE"), func():
			if sp.get_line_edit().has_focus(): sp.apply()
			var got := SaveData.buy_xu(profile, int(sp.value)) if from_drops else SaveData.cash_to_xu(profile, int(sp.value))
			if got <= 0: return
			save(); md[0].queue_free(); render()
			Sfx.play("buy")
			UI.toast(self, Lang.t("Exchanged for %s Coins") % Shop.fmt_num(got)), "gold", 13, Vector2(100, 34))
		b.disabled = most <= 0
	var acts := UI.acts(md[1])
	UI.button(acts, Lang.t("CLOSE"), func(): md[0].queue_free(), "ghost")
	UI.button(acts, Lang.t("TOP UP COIN"), func(): md[0].queue_free(); _topup_modal(), "blue", 14, Vector2(170, 36))

## nạp Coin. Bản offline chưa có cổng thanh toán: chỉ tài khoản GM nạp thử được (để kiểm thử đổi Coin → Xu)
func _topup_modal() -> void:
	var md := UI.modal(self, Lang.t("TOP UP COIN"), 520)
	var gm := SaveData.is_gm(acc.username)
	UI.label(md[1], Lang.t("Test top-up for GM accounts") if gm else Lang.t("Top-up needs the payment server, which the offline version does not have yet."), 13, UI.SKY, true).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var grid := HFlowContainer.new()
	grid.alignment = FlowContainer.ALIGNMENT_CENTER
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	md[1].add_child(grid)
	for n in CoinIcon.TOPUP:
		var amount: int = n
		var b := UI.button(grid, "+%s Coin" % Shop.fmt_num(amount), func():
			SaveData.add_cash(profile, amount)
			save(); Sfx.play("buy"); md[0].queue_free(); render()
			UI.toast(self, Lang.t("Topped up %s Coin") % Shop.fmt_num(amount)), "gold", 14, Vector2(130, 40))
		b.disabled = not gm
	UI.button(UI.acts(md[1]), Lang.t("BACK"), func(): md[0].queue_free(); _wallet_modal(), "ghost")

func _soon(title: String) -> void:
	var md := UI.modal(self, title, 460)
	var l := UI.rich(md[1], Lang.t("[center]This feature is still in development for the offline version.\nYou currently have [b]💧 %s[/b] water drops from matches.[/center]") % Shop.fmt_num(profile.coins), 14)
	l.add_theme_color_override("default_color", UI.SKY)
	UI.button(UI.acts(md[1]), Lang.t("CLOSE"), func(): md[0].queue_free(), "gold")

static func _system_name(s: String) -> String:
	return Lang.t("⚔️ Grand War") if s == "battle" else Lang.t("🏛️ Traditional")

## chọn hệ thống chơi (thay cho "Đổi kênh"): ĐẠI CHIẾN = 2 bản đồ lớn + chế độ bản đồ lớn; TRUYỀN THỐNG = như cũ
func _system_modal() -> void:
	var md := UI.modal(self, Lang.t("GAME SYSTEM"), 560)
	var h := UI.hbox(md[1], 8)
	for it in [["battle", Lang.t("100 players • big-map modes\nMap 1 & Map 2")], ["classic", Lang.t("15×15 maps • up to 8 players\nAll classic maps & modes")]]:
		var s: String = it[0]
		var b := UI.button(h, "%s\n%s" % [_system_name(s), it[1]], func(): md[0].queue_free(); set_system(s), "yellow" if s == system else "dark", 14, Vector2(0, 96))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UI.button(UI.acts(md[1]), Lang.t("CLOSE"), func(): md[0].queue_free(), "ghost")

func set_system(s: String, save := true) -> void:
	if s == system: return
	system = s
	if save: SaveData.set_setting("system", s)
	carousel_mode = Modes.of(s)[0].id
	mode_filter = "all"
	carousel_scroll = 0
	_gen_rooms()
	hall_say("", Lang.t("Switched to %s") % _system_name(s), true)
	render()

## lưới 2 cột chọn chế độ trong hộp thoại (.mgrid)
func _mode_grid(parent: Node, current: String, on_pick: Callable, enabled := true) -> void:
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 5)
	g.add_theme_constant_override("v_separation", 5)
	parent.add_child(g)
	for m in Modes.of(system):
		var on: bool = m.id == current
		var c := Color(m.color)
		var soon: bool = m.get("soon", false)
		var b := UI.button(g, "%s %s%s" % [m.icon, m.short, Lang.t(" (soon)") if soon else ""], func(): on_pick.call(m.id), "dark", 12)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.disabled = not enabled or soon
		for k in ["normal", "hover", "pressed", "disabled"]:
			var s := UI.grad(c if on else UI.DARK, c if on else UI.DARK, 9, 2, UI.YELLOW if on else c, Color.TRANSPARENT, 0, Color.TRANSPARENT, 4)
			s.content_margin_left = 8
			b.add_theme_stylebox_override(k, s)
		b.add_theme_color_override("font_disabled_color", Color.WHITE)

func _form_row(form: GridContainer, label: String) -> Control:
	var l := _form_label(form, label)
	l.custom_minimum_size = Vector2(150, 0)
	l.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var holder := VBoxContainer.new()
	holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	form.add_child(holder)
	return holder

func _create_modal(preset: Dictionary) -> void:
	_close_search()
	var st := {"title": Lang.t("[Casual] %s's room") % acc.nickname, "password": "", "mode": carousel_mode, "rule": "full", "max": 8}
	st.merge(preset, true)
	if Modes.mode_by_id(st.mode).has("world"): st.max = mini(st.max, 4)
	var md := UI.modal(self, Lang.t("CREATE NEW ROOM"), 640)
	var draw_form := func(self_ref: Callable):
		var v: VBoxContainer = md[1]
		while v.get_child_count() > 1: var c := v.get_child(1); v.remove_child(c); c.queue_free()
		var form := GridContainer.new()
		form.columns = 2
		form.add_theme_constant_override("h_separation", 10)
		form.add_theme_constant_override("v_separation", 8)
		v.add_child(form)
		var e := UI.input(_form_row(form, Lang.t("Room Name:")), "", 40)
		e.text = st.title
		e.text_changed.connect(func(t): st.title = t)
		var pw := UI.input(_form_row(form, Lang.t("Password (Optional):")), Lang.t("Leave empty if not needed"), 12)
		pw.text = st.password
		pw.text_changed.connect(func(t): st.password = t)
		_mode_grid(_form_row(form, Lang.t("Room Mode:")), st.mode, func(id):
			st.mode = id
			if (id == "boss_hunt" or Modes.mode_by_id(id).has("world")) and st.max > 4: st.max = 4
			self_ref.call(self_ref))
		UI.chips(_form_row(form, Lang.t("Item Rules:")), RULES, st.rule, func(id): st.rule = id; self_ref.call(self_ref))
		UI.chips(_form_row(form, Lang.t("Max Players:") if not Modes.mode_by_id(st.mode).has("world") else Lang.t("Team size:")), ([1, 2, 3, 4] if Modes.mode_by_id(st.mode).has("world") else [2, 3, 4, 5, 6, 7, 8]).map(func(n): return [n, str(n)]), st.max, func(n): st.max = n; self_ref.call(self_ref))
		var a := UI.acts(v)
		UI.button(a, Lang.t("CANCEL"), func(): md[0].queue_free(), "ghost")
		UI.button(a, Lang.t("CONFIRM CREATE ROOM"), func():
			md[0].queue_free()
			var title: String = String(st.title).strip_edges()
			open_room({"title": title if title != "" else Lang.t("%s's room") % acc.nickname, "password": st.password, "mode": st.mode, "rule": st.rule,
				"max": st.max, "host": true, "fill": preset.get("fill", 0)}), "gold")
	draw_form.call(draw_form)

# ================================================================ PHÒNG CHỜ
func open_room(o: Dictionary) -> void:
	_close_zone()
	var saved: Dictionary = profile.get("room", {})
	room = {"code": o.get("code", 100 + randi() % 900), "title": o.title, "password": o.get("password", ""), "mode": o.mode, "rule": o.get("rule", "full"),
		"max": o.get("max", 8), "map_id": o.get("map", saved.get("map_id", Maps.MAPS[0].id)), "random_map": false,
		"bot_level": saved.get("bot_level", "normal"), "host": o.host, "host_name": acc.nickname if o.host else o.get("host_name", ""),
		"role": saved.get("role", "warrior"), "world_map": int(o.get("world_map", saved.get("world_map", 0))), "slots": [], "ready": false}
	room.slots.resize(8)
	room.slots[0] = {"bot": false, "name": acc.nickname, "char": profile.character, "team": 0, "level": profile.level}
	var bots: int = o.get("fill", 0) if o.host else o.get("count", 2)
	for i in bots: _add_bot(_first_free(), true)
	if not o.host:
		if room.slots[1] == null: room.slots[1] = _make_bot(1)
		room.slots[1].host = true
		room.slots[1].name = room.host_name
	_fix_teams()
	room_log = []
	room_say("", Lang.t("You joined room #%d. %s") % [room.code, Lang.t("You are the Host.") if room.host else Lang.t("Host: %s.") % room.host_name], true)
	if not room.host: room_say("", Lang.t("Press READY — the host starts when everyone is ready."), true)
	SceneFx.play(get_parent(), "room", render, profile.character, profile.equip)

func leave_room() -> void:
	room = null
	SceneFx.play(get_parent(), "lobby", render, profile.character, profile.equip)

func _first_free() -> int:
	for i in room.max:
		if room.slots[i] == null: return i
	return -1

func _make_bot(i: int) -> Dictionary:
	var used = room.slots.filter(func(s): return s != null).map(func(s): return s.name)
	var names = BOT_NAMES.filter(func(n): return not used.has(n))
	var cid: String = Chars.CHARS.pick_random().id
	return {"bot": true, "name": names.pick_random(), "char": cid, "team": i % 2, "level": 1 + randi() % 30,
		"role": HERO_ROLES.pick_random().id, "ready": true, "outfit": Shop.random_outfit(cid)}

func _add_bot(i: int, quiet := false) -> void:
	if i < 0: UI.toast(self, Lang.t("Room is full!")); return
	var b := _make_bot(i)
	if Modes.mode_by_id(room.mode).teams == "free":
		var used = room.slots.filter(func(s): return s != null).map(func(s): return s.team)
		b.team = i % 2 if (used.has(0) and used.has(1)) else (0 if not used.has(0) else 1)
	room.slots[i] = b
	if not quiet:
		Sfx.play("pickup")
		get_tree().create_timer(0.6).timeout.connect(func(): if room != null: room_say(b.name, BOT_LINES.pick_random()))

func _fix_teams() -> void:
	var m := Modes.mode_by_id(room.mode)
	var teams := {}
	for p in room.slots:
		if p != null: teams[p.team] = true
	var one_team := teams.size() < 2
	for i in 8:
		var p = room.slots[i]
		if p == null: continue
		if i >= room.max: room.slots[i] = null; continue
		if m.teams == "two" and (p.team > 1 or one_team): p.team = i % 2
		if m.teams == "free" and one_team: p.team = i % Modes.TEAMS.size()
		if m.teams == "coop" or m.teams == "auto": p.team = 0

func room_say(who: String, text: String, sys := false) -> void:
	room_log.append(("[color=#fde047]📢 %s[/color]" % text) if sys else "[b]%s:[/b] %s" % [who, text])
	if room_log.size() > 60: room_log.pop_front()
	if is_inside_tree() and room != null: render()

func _render_room() -> void:
	var m := Modes.mode_by_id(room.mode)
	var v := UI.vbox(body, 10)
	v.size = body.size
	# ---------- thanh tên phòng (.rm-head)
	var hd := PanelContainer.new()
	var hs := UI.grad(UI.PANEL_TOP, UI.PANEL_BOT, 14, 3, UI.EDGE, Color.TRANSPARENT, 0, Color.TRANSPARENT, 4)
	hs.content_margin_left = 10; hs.content_margin_right = 10
	hd.add_theme_stylebox_override("panel", hs)
	v.add_child(hd)
	var hh := UI.hbox(hd, 8)
	var code := UI.pill(hh, "#%d" % room.code, UI.YELLOW, Color("#7a3a00"), 14)
	(code.get_theme_stylebox("panel") as UI.GradBox).radius = 8
	code.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	UI.label(hh, room.title, 19, Color.WHITE, false, "head")
	var tag := UI.pill(hh, "%s %s" % [m.icon, m.short], Color(0, 0, 0, 0), Color.WHITE, 12, Color(m.color).lightened(0.2))
	tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if room.password != "":
		UI.pill(hh, Lang.t("🔒 Password"), Color(0, 0, 0, 0), Color.WHITE, 12, UI.EDGE).size_flags_vertical = Control.SIZE_SHRINK_CENTER
	UI.spacer(hh)
	UI.button(hh, Lang.t("INFO"), _info_modal, "ghost")
	UI.button(hh, Lang.t("Leave room"), leave_room, "red")
	# ---------- thân: ô người chơi + chọn đội | bản đồ + cài đặt
	var row := UI.hbox(v, 10)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var left := UI.vbox(row, 10)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var grid := GridContainer.new()
	grid.columns = 4
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	left.add_child(grid)
	for i in 8: _slot(grid, i, m)
	var tp := UI.panel(left)
	var th := UI.hbox(tp, 6)
	UI.h3(th, Lang.t("PICK TEAM"))
	UI.label(th, {"two": Lang.t("(2 teams: Red – Blue)"), "free": Lang.t("(one color each = free-for-all)")}.get(m.teams, ""), 11, UI.MUTED).size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if m.teams == "coop" or m.teams == "auto":
		UI.label(tp, Lang.t("The whole room is ONE team (max 4) on a big map with 100 players • Add bot = add teammate") if m.has("world") else (Lang.t("Everyone on one team against monsters") if m.teams == "coop" else Lang.t("Zombies: teams are split at start")), 13, UI.SKY)
	else:
		var tf := HFlowContainer.new()
		tf.add_theme_constant_override("h_separation", 6)
		tp.add_child(tf)
		var opts: Array = Modes.TEAMS.slice(0, 2) if m.teams == "two" else Modes.TEAMS
		for i in opts.size():
			var on: bool = room.slots[0].team == i
			var tc := Color(opts[i].hex)
			var b := UI.button(tf, opts[i].label, func(): room.slots[0].team = i; render(), "blue", 13)
			for k in ["normal", "hover", "pressed"]:
				var s := UI.grad(tc.lightened(0.08 if k == "hover" else 0.0), tc.lightened(0.08 if k == "hover" else 0.0), 10, 3, UI.YELLOW if on else tc, Color.TRANSPARENT, 0, Color.TRANSPARENT, 4)
				s.content_margin_left = 14; s.content_margin_right = 14
				if on: s.glow = UI.YELLOW
				b.add_theme_stylebox_override(k, s)
			b.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.4))
			b.add_theme_constant_override("shadow_offset_y", 1)
	if room.mode == "hero":
		var rr := UI.hbox(tp, 6)
		for r in HERO_ROLES:
			var on: bool = room.role == r.id
			var b := Button.new()
			b.focus_mode = Control.FOCUS_NONE
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.custom_minimum_size = Vector2(0, 46)
			b.tooltip_text = r.desc
			var s := UI.grad(Color("#2e1065") if on else UI.DARK, Color("#2e1065") if on else UI.DARK, 12, 2, UI.YELLOW if on else Color("#3fa9ff88"), Color.TRANSPARENT, 0, Color.TRANSPARENT, 6)
			for k in ["normal", "hover", "pressed"]: b.add_theme_stylebox_override(k, s)
			b.pressed.connect(func(): Sfx.play("click"); room.role = r.id; _save_room_prefs(); render())
			rr.add_child(b)
			var bv := UI.vbox(b, -2)
			UI.fill(bv); bv.offset_left = 8; bv.offset_top = 4
			UI.label(bv, "%s %s" % [r.icon, r.label], 14, Color.WHITE, false, "black")
			UI.label(bv, r.skill, 11, Color("#c4b5fd"), false, "bold")
	# cột phải
	var right := UI.vbox(row, 10)
	right.custom_minimum_size = Vector2(330, 0)
	if m.has("world"): _world_map_panel(right)
	else: _map_panel(right)
	var st := UI.panel(right)
	st.get_parent().size_flags_vertical = Control.SIZE_EXPAND_FILL
	_set_label(st, Lang.t("Item Rules"))
	UI.chips(st, RULES, room.rule, func(r): room.rule = r; room_say("", Lang.t("Item rules: %s") % _rule_label(r), true), room.host)
	_set_label(st, Lang.t("AI Bots"))
	UI.chips(st, Modes.LEVELS.map(func(l): return [l.id, l.label]), room.bot_level, func(l): room.bot_level = l; _save_room_prefs(); render(), room.host, 11)
	# ---------- chân: chat | bắt đầu
	var foot := UI.hbox(v, 10)
	foot.custom_minimum_size = Vector2(0, 140)
	var chat := UI.panel(foot)
	chat.get_parent().size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_chat_log(chat, room_log)
	_chat_input(chat, func(t):
		room_say(acc.nickname, t)
		var bots = room.slots.filter(func(s): return s != null and s.bot)
		if not bots.is_empty() and randf() < 0.6:
			get_tree().create_timer(0.7).timeout.connect(func(): if room != null: room_say(bots.pick_random().name, BOT_LINES.pick_random())), true)
	var sc := UI.vbox(foot, 6)
	sc.custom_minimum_size = Vector2(330, 0)
	var n = room.slots.filter(func(s): return s != null).size()
	var info := PanelContainer.new()
	info.add_theme_stylebox_override("panel", UI.grad(Color("#061937aa"), Color("#061937aa"), 10, 0, Color.TRANSPARENT, Color.TRANSPARENT, 0, Color.TRANSPARENT, 5))
	sc.add_child(info)
	var il := UI.label(info, Lang.t("👤 %d/%d • %s • Bots: %s") % [n, room.max, _rule_label(room.rule), Modes.LEVELS.filter(func(l): return l.id == room.bot_level)[0].label], 12, Color("#e0f2fe"))
	il.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var ready_style: bool = not room.host and room.ready
	var sb := UI.button(sc, Lang.t("START") if room.host else (Lang.t("READY ✓") if room.ready else Lang.t("READY")), _press_start, "green" if ready_style else "gold", 34)
	sb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sb.add_theme_font_override("font", UI.font("head"))
	for k in ["normal", "hover", "pressed"]:
		var s2: UI.GradBox = (sb.get_theme_stylebox(k) as UI.GradBox).clone()
		s2.radius = 18; s2.border_w = 4; s2.border_col = Color("#fff7c2"); s2.drop = 6 if k != "pressed" else 3
		s2.glow = Color("#fde04766") if not ready_style else Color.TRANSPARENT
		sb.add_theme_stylebox_override(k, s2)


func _map_panel(right: Control) -> void:
	var mp := UI.panel(right)
	var mh := UI.hbox(mp, 6)
	UI.h3(mh, Lang.t("MAP"))
	UI.spacer(mh)
	var map := Maps.map_by_id(room.map_id)
	var preview_grid := Maps.build_grid(map, map.id)
	var pv := CharArt.Art.new(func(ci: Control, _now: float):
		ci.draw_style_box(UI.grad(UI.DARK, UI.DARK, 10, 2, UI.LINK), Rect2(Vector2.ZERO, ci.size))
		_draw_map_preview(ci, map, preview_grid, Rect2(Vector2(4, 4), ci.size - Vector2(8, 8))), Vector2(306, 118))
	mp.add_child(pv)
	var nm := UI.label(mh, Lang.t("RANDOM") if room.random_map else map.name, 14, Color.WHITE, false, "black")
	nm.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if not room.random_map:
		UI.label(mh, "★".repeat(map.stars) + "☆".repeat(5 - map.stars), 12, UI.YELLOW).size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mp.move_child(pv, 1)
	var pick_btn := UI.button(mp, Lang.t("PICK MAP"), _map_modal, "blue")
	pick_btn.disabled = not room.host
	if not room.host: pick_btn.tooltip_text = Lang.t("Only the host can pick the map")

## Đấu Trường (bản đồ lớn): chọn Bản đồ 1 / Bản đồ 2 (ảnh thu nhỏ) hoặc Tự động (vào bản đồ ít người hơn)
const WORLD_MAPS := [[1, "Map 1", "ui/world/map1.png", "Classic Isle — two rivers, 9 lands"], [2, "Map 2", "ui/world/map2.png", "Round Isle — Toy Town + 8 lands"]]
func _world_map_panel(right: Control) -> void:
	var mp := UI.panel(right)
	var mh := UI.hbox(mp, 6)
	UI.h3(mh, Lang.t("MAP"))
	UI.spacer(mh)
	var cur: int = room.get("world_map", 0)
	var pick := func(n: int):
		if not room.host: return
		Sfx.play("click")
		room.world_map = n
		_save_room_prefs()
		room_say("", Lang.t("Picked map %s") % (Lang.t("Auto") if n == 0 else Lang.t("Map %d") % n), true)
		render()
	var cards := UI.hbox(mp, 8)
	for wm in WORLD_MAPS:
		var n: int = wm[0]
		var on := cur == n
		var b := Button.new()
		b.custom_minimum_size = Vector2(149, 150)
		b.focus_mode = Control.FOCUS_NONE
		b.disabled = not room.host
		b.tooltip_text = Lang.t(wm[3]) if room.host else Lang.t("Only the host can pick the map")
		for k in ["normal", "hover", "pressed", "disabled"]:
			var sb := StyleBoxFlat.new()
			sb.bg_color = Color("#0b2a55") if k != "hover" else Color("#123a72")
			sb.set_corner_radius_all(10)
			sb.set_border_width_all(3 if on else 1)
			sb.border_color = UI.YELLOW if on else Color("#3b6fb6")
			b.add_theme_stylebox_override(k, sb)
		b.pressed.connect(func(): pick.call(n))
		cards.add_child(b)
		var bv := UI.vbox(b, 2)
		UI.fill(bv); bv.offset_left = 6; bv.offset_top = 6; bv.offset_right = -6
		bv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		UI.texture(bv, wm[2], Vector2(137, 112))
		var l := UI.label(bv, Lang.t(wm[1]), 14, UI.YELLOW if on else Color.WHITE, false, "black")
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var auto := UI.button(mp, ("✔ " if cur == 0 else "") + Lang.t("🎲 Auto (map with fewer players)"), func(): pick.call(0), "yellow" if cur == 0 else "dark", 12)
	auto.disabled = not room.host
	if room.mode == "w_hero":   # Anh Hùng: mỗi người tự chọn vai (lưu trong cài đặt)
		var rp := UI.panel(right)
		var rh := UI.hbox(rp, 6)
		UI.h3(rh, Lang.t("HERO ROLE"))
		var role: String = SaveData.get_setting("hero_role", "warrior")
		for r in [["warrior", "⚔️ Warrior", "E: Dash • R: Iron Shield • T: Shockwave"], ["mage", "🔮 Mage", "E: Water Beam • R: Frost • T: Balloon Rain"]]:
			var id: String = r[0]
			var b2 := UI.button(rh, ("✔ " if role == id else "") + Lang.t(r[1]), func():
				Sfx.play("click"); SaveData.set_setting("hero_role", id); render(), "yellow" if role == id else "dark", 12)
			b2.tooltip_text = Lang.t(r[2])

func _set_label(parent: Node, t: String) -> void:
	var l := UI.label(parent, t, 11, UI.MUTED, false, "black")
	l.add_theme_constant_override("letter_spacing", 1)

## một ô người chơi (.slot): nền trắng → xanh nhạt, viền màu đội; ô trống viền nét đứt; ô đóng tối
func _slot(grid: GridContainer, i: int, m: Dictionary) -> void:
	var pc := Button.new()
	pc.focus_mode = Control.FOCUS_NONE
	pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pc.custom_minimum_size = Vector2(0, 120)
	grid.add_child(pc)
	if i >= room.max:
		var cs := UI.grad(Color("#06193799"), Color("#06193799"), 14, 3, Color("#0b2550"))
		for k in ["normal", "hover", "pressed", "disabled"]: pc.add_theme_stylebox_override(k, cs)
		pc.disabled = true
		var cv := VBoxContainer.new()
		cv.alignment = BoxContainer.ALIGNMENT_CENTER
		pc.add_child(UI.fill(cv))
		UI.label(cv, "✕", 28, Color("#475569"), false, "black").horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		UI.label(cv, Lang.t("Close"), 12, Color("#475569")).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		return
	var p = room.slots[i]
	pc.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	if p == null:
		var es := UI.grad(Color("#0b2550aa"), Color("#0b2550aa"), 14, 3, Color("#8fd3ff88"))
		es.dashed = true
		var eh := es.clone()
		eh.stops = [[0.0, UI.PANEL_TOP], [1.0, UI.PANEL_TOP]]
		for k in ["normal", "pressed"]: pc.add_theme_stylebox_override(k, es)
		pc.add_theme_stylebox_override("hover", eh)
		var ev := VBoxContainer.new()
		ev.alignment = BoxContainer.ALIGNMENT_CENTER
		ev.add_theme_constant_override("separation", -6)
		pc.add_child(UI.fill(ev))
		UI.label(ev, "+", 40, UI.MUTED, false, "head").horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		UI.label(ev, Lang.t("Add bot") if room.host else Lang.t("Empty slot"), 12, UI.MUTED).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		pc.pressed.connect(func():
			Sfx.play("click")
			if room.host: _add_bot(i); render()
			else: UI.toast(self, Lang.t("Only the host can add bots")))
		return
	var team: Dictionary = Modes.TEAMS[p.team % Modes.TEAMS.size()]
	var show_team: bool = m.teams != "coop" and m.teams != "auto"
	var is_me: bool = not p.bot
	var tc := Color(team.hex) if show_team else UI.EDGE
	var ss := UI.grad(Color.WHITE, Color("#dbeafe"), 14, 3, tc, Color.TRANSPARENT, 3 if is_me else 0, UI.YELLOW, 6, 4, Color("#0b2a55"))
	for k in ["normal", "hover", "pressed"]: pc.add_theme_stylebox_override(k, ss)
	if is_me: pc.pressed.connect(func(): Sfx.play("click"); _char_modal())
	var eq_fn := func(): return profile.equip if is_me else p.get("outfit", {})
	# trang trí ô gốc: nền / đồ đáy ô / bảng cấp nằm dưới nhân vật; hiệu ứng ô / viền đẳng đè lên trên
	var deco_back := CharArt.Art.new(func(ci: Control, now: float): _draw_slot_deco(ci, Shop.slot_decos(eq_fn.call()), now, false), Vector2.ZERO, true)
	pc.add_child(UI.fill(deco_back))
	deco_back.clip_contents = true
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 0)
	pc.add_child(UI.fill(v))
	v.offset_top = 14; v.offset_bottom = -6
	var av := _avatar(func(): return p.char, Vector2(0, 58), eq_fn, "none")
	av.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(av)
	var sn: String = Shop.slot_decos(eq_fn.call()).get("sname", "")
	if sn != "":   # viền tên gốc: dải nền sau tên, chữ trắng
		var plate := CharArt.Art.new(func(ci: Control, now: float):
			var e := OrigArt.slot_item(sn)
			var k := ci.size.y / float(e.get("h", 22))
			var w: float = minf(ci.size.x, float(e.get("w", 120)) * k)
			OrigArt.draw_slot(ci, Rect2(Vector2((ci.size.x - w) / 2, 0), Vector2(w, ci.size.y)), sn, now / 1000.0), Vector2(0, 22), true)
		v.add_child(plate)
		var pl := UI.label(plate, p.name, 12, Color.WHITE, false, "black")
		pl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		pl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		pl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		pl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.7))
		pl.add_theme_constant_override("shadow_offset_y", 1)
	else:
		var nm := UI.label(v, p.name, 13, UI.INK, false, "black")
		nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var lv: int = profile.level if is_me else p.level
	LevelIcon.row(v, lv, "Lv.%d • %s" % [lv, Chars.by_id(p.char).name], 10, Color("#64748b"), true)
	var rc := CenterContainer.new()
	v.add_child(rc)
	var host_flag: bool = p.get("host", false) or (room.host and is_me)
	var ready: bool = room.ready if is_me else p.get("ready", false)
	UI.pill(rc, Lang.t("👑 Host") if host_flag else (Lang.t("READY") if ready else Lang.t("Waiting")), Color("#f59e0b") if host_flag else (Color("#16a34a") if ready else Color("#94a3b8")), Color.WHITE, 10)
	if show_team:
		var tb := UI.button(pc, team.label, func():
			if p.bot and not room.host: UI.toast(self, Lang.t("Only the host can change a bot's team")); return
			p.team = (1 - p.team) if m.teams == "two" else (p.team + 1) % Modes.TEAMS.size()
			render(), "blue", 10)
		for k in ["normal", "hover", "pressed"]:
			var s := UI.grad(tc, tc, 99, 0, Color.TRANSPARENT, Color.TRANSPARENT, 0, Color.TRANSPARENT, 1)
			s.content_margin_left = 8; s.content_margin_right = 8
			tb.add_theme_stylebox_override(k, s)
		tb.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.35))
		tb.add_theme_constant_override("shadow_offset_y", 1)
		tb.position = Vector2(5, 5)
		tb.tooltip_text = Lang.t("Change team")
	var deco_front := CharArt.Art.new(func(ci: Control, now: float): _draw_slot_deco(ci, Shop.slot_decos(eq_fn.call()), now, true), Vector2.ZERO, true)
	pc.add_child(UI.fill(deco_front))
	deco_front.clip_contents = true
	if room.mode == "hero":
		var role_id: String = room.role if is_me else p.role
		var ri := UI.label(pc, HERO_ROLES[0 if role_id == "warrior" else 1].icon, 16)
		ri.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		ri.position = Vector2(-48, 3)
	if p.bot and room.host:
		var kb := UI.button(pc, "✕", func(): room_say("", Lang.t("%s left the room") % p.name, true); room.slots[i] = null; Sfx.play("pop"); render(), "red", 11, Vector2(22, 22))
		for k in ["normal", "hover", "pressed"]:
			var s := UI.grad(Color("#ef4444"), Color("#ef4444"), 11, 0, Color.TRANSPARENT, Color.TRANSPARENT, 0, Color.TRANSPARENT, 0)
			kb.add_theme_stylebox_override(k, s)
		kb.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		kb.offset_left = -26; kb.offset_top = 4; kb.offset_right = -4; kb.offset_bottom = 26
		kb.tooltip_text = Lang.t("Remove bot")

func _draw_map_preview(ci: Control, map: Dictionary, g: Array, area := Rect2()) -> void:
	if area.size == Vector2.ZERO: area = Rect2(Vector2.ZERO, ci.size)
	var ts := Maps.tileset(map.theme)
	var th := Maps.theme_by_id(map.theme)
	var s: float = min(area.size.x / Maps.COLS, area.size.y / Maps.ROWS)
	var o := area.position + Vector2((area.size.x - s * Maps.COLS) / 2, (area.size.y - s * Maps.ROWS) / 2)
	if room != null and room.random_map and map.id == room.map_id and area.size.x > 200:
		ci.draw_rect(Rect2(o, Vector2(s * Maps.COLS, s * Maps.ROWS)), Color("#0b2550"))
		ci.draw_string(UI.font("head"), o + Vector2(0, s * Maps.ROWS / 2 + 20), "? ? ?", HORIZONTAL_ALIGNMENT_CENTER, s * Maps.COLS, 54, UI.YELLOW)
		return
	var ot := Maps.orig_tiles(map.theme)
	if not ot.is_empty():   # xem trước bằng ảnh gốc Survivor Boom
		var sp: String = "map/" + ot.set
		var k := s / 40.0
		for r in Maps.ROWS:
			for c in Maps.COLS:
				OrigArt.draw(ci, sp, Maps.orig_floor(ot, c, r), 0, o + Vector2(c, r) * s, Color.WHITE, k)
		for r in Maps.ROWS:
			for c in Maps.COLS:
				var v: int = g[r][c]
				if v == 1 or v == 2 or v == 4: OrigArt.draw(ci, sp, Maps.orig_block(ot, c, r, v), 0, o + Vector2(c, r) * s, Color.WHITE, k)
		for spn in Maps.SPAWNS: ci.draw_circle(o + (Vector2(spn) + Vector2(0.5, 0.5)) * s, s * 0.3, Color("#ef4444"))
		return
	var fl := Shop.tex(ts.floor)
	for r in range(0, Maps.ROWS, 2):
		for c in range(0, Maps.COLS, 2):
			var rr := Rect2(o + Vector2(c, r) * s, Vector2(min(2, Maps.COLS - c), min(2, Maps.ROWS - r)) * s)
			if fl: ci.draw_texture_rect(fl, Rect2(o + Vector2(c, r) * s, Vector2(s, s) * 2), false)
			else: ci.draw_rect(rr, Color(th.floor[0]))
	for r in Maps.ROWS:
		for c in Maps.COLS:
			var v: int = g[r][c]
			if v == 0: continue
			var t := Shop.tex(ts.get("push", "tpoison/crate.webp") if v == 4 else Maps.tile_variant(ts.solid if v == 1 else ts.box, c, r))
			if t:
				var h := s * t.get_height() / t.get_width()
				ci.draw_texture_rect(t, Rect2(o.x + c * s, o.y + r * s + s - h, s, h), false)
	for sp in Maps.SPAWNS: ci.draw_circle(o + (Vector2(sp) + Vector2(0.5, 0.5)) * s, s * 0.3, Color("#ef4444"))

## bảng chọn bản đồ theo chủ đề (.mtable): nền trắng, nhóm chủ đề thu gọn được
func _map_modal() -> void:
	var md := UI.modal(self, Lang.t("PICK MAP BY THEME"), 640)
	var open := {Maps.map_by_id(room.map_id).theme: true}
	var tbl := PanelContainer.new()
	var ws := StyleBoxFlat.new()
	ws.bg_color = Color.WHITE
	ws.set_corner_radius_all(12)
	tbl.add_theme_stylebox_override("panel", ws)
	md[1].add_child(tbl)
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(600, 430)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tbl.add_child(sc)
	var v := UI.vbox(sc, 0)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var pick := func(id: String):
		room.random_map = id == "random"
		if not room.random_map: room.map_id = id
		_save_room_prefs()
		room_say("", Lang.t("Host picked a random map") if room.random_map else Lang.t("Picked map %s") % Maps.map_by_id(room.map_id).name, true)
		md[0].queue_free()
	var rebuild := func(self_ref: Callable):
		UI.clear(v)
		_mt_row(v, [Lang.t("Map name / Theme"), Lang.t("Players"), "Sao"], Color("#0b84d8"), Color.WHITE, Callable(), 12)
		_mt_row(v, [Lang.t("🎲 RANDOM"), "8", "? ? ? ? ?"], Color("#fef3c7") if room.random_map else Color.WHITE, Color("#7c3aed"), func(): pick.call("random"))
		for t in Maps.THEMES:
			var tid: String = t.id
			_mt_row(v, [Lang.t("%s Theme: %s") % ["▾" if open.has(tid) else "▸", t.name], "", ""], Color("#dbeafe"), Color("#0b4f8a"), func():
				if open.has(tid): open.erase(tid)
				else: open[tid] = true
				self_ref.call(self_ref))
			if not open.has(tid): continue
			for m in Maps.MAPS.filter(func(x): return x.theme == tid):
				var mid: String = m.id
				var g := Maps.build_grid(m, m.id)
				var on: bool = not room.random_map and mid == room.map_id
				var r := _mt_row(v, [m.name, str(m.get("players", 8)), "★".repeat(m.stars) + "☆".repeat(5 - m.stars)], Color("#fef3c7") if on else Color.WHITE, UI.INK, func(): pick.call(mid))
				var pv := CharArt.Art.new(func(ci: Control, _n: float):
					ci.draw_rect(Rect2(Vector2.ZERO, ci.size), Color("#94a3b8"))
					_draw_map_preview(ci, m, g, Rect2(Vector2(1, 1), ci.size - Vector2(2, 2))), Vector2(45, 39))
				var first: HBoxContainer = r.get_meta("first")
				first.add_child(pv)
				first.move_child(pv, 0)
	rebuild.call(rebuild)
	var a := UI.acts(md[1])
	UI.button(a, Lang.t("Show all"), func():
		for t in Maps.THEMES: open[t.id] = true
		rebuild.call(rebuild), "ghost")
	UI.button(a, Lang.t("Collapse all"), func(): open.clear(); rebuild.call(rebuild), "ghost")
	UI.button(a, Lang.t("CLOSE"), func(): md[0].queue_free(), "gold")

func _mt_row(parent: Node, cols: Array, bg: Color, fg: Color, cb: Callable, size := 13) -> Control:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 30)
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_width_top = 1
	s.border_color = Color("#e0f2fe")
	var hv: StyleBoxFlat = s.duplicate()
	hv.bg_color = Color("#e0f2fe") if bg == Color.WHITE else bg
	for k in ["normal", "pressed", "focus", "disabled"]: b.add_theme_stylebox_override(k, s)
	b.add_theme_stylebox_override("hover", hv)
	if cb.is_valid():
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		b.pressed.connect(func(): Sfx.play("click"); cb.call())
	parent.add_child(b)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	b.add_child(UI.fill(h))
	h.offset_left = 10; h.offset_right = -10
	var first := HBoxContainer.new()
	first.add_theme_constant_override("separation", 8)
	first.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(first)
	var l0 := UI.label(first, cols[0], size, fg, false, "black")
	l0.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var l1 := UI.label(h, cols[1], size, fg, false, "black")
	l1.custom_minimum_size = Vector2(60, 0)
	l1.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var l2 := UI.label(h, cols[2], size, Color("#f59e0b") if fg == UI.INK else fg, false, "black")
	l2.custom_minimum_size = Vector2(110, 0)
	l2.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.set_meta("first", first)
	return b

func _info_modal() -> void:
	var host: bool = room.host
	var md := UI.modal(self, Lang.t("ROOM INFO") + ("" if host else Lang.t("  (only the host can edit)")), 640)
	var st := {"mode": room.mode, "max": room.max, "title": room.title, "password": room.password}
	var draw_form := func(self_ref: Callable):
		var v: VBoxContainer = md[1]
		while v.get_child_count() > 1: var c := v.get_child(1); v.remove_child(c); c.queue_free()
		var form := GridContainer.new()
		form.columns = 2
		form.add_theme_constant_override("h_separation", 10)
		form.add_theme_constant_override("v_separation", 8)
		v.add_child(form)
		var e := UI.input(_form_row(form, Lang.t("Room Name:")), "", 40)
		e.text = st.title
		e.editable = host
		e.text_changed.connect(func(t): st.title = t)
		var pw := UI.input(_form_row(form, Lang.t("Password:")), Lang.t("None"), 12)
		pw.text = st.password
		pw.editable = host
		pw.text_changed.connect(func(t): st.password = t)
		_mode_grid(_form_row(form, Lang.t("Mode:")), st.mode, func(id): st.mode = id; self_ref.call(self_ref), host)
		UI.chips(_form_row(form, Lang.t("Max Players:")), [2, 3, 4, 5, 6, 7, 8].map(func(n): return [n, str(n)]), st.max, func(n): st.max = n; self_ref.call(self_ref), host)
		var a := UI.acts(v)
		UI.button(a, Lang.t("CLOSE"), func(): md[0].queue_free(), "ghost")
		if host:
			UI.button(a, Lang.t("SAVE"), func():
				var changed: bool = st.mode != room.mode
				room.title = st.title if String(st.title).strip_edges() != "" else room.title
				room.password = st.password
				room.mode = st.mode
				room.max = min(4, st.max) if st.mode == "boss_hunt" else st.max
				_fix_teams()
				md[0].queue_free()
				if changed: room_say("", Lang.t("Mode: %s") % Modes.mode_by_id(room.mode).title, true)
				else: render(), "gold")
	draw_form.call(draw_form)

func _save_room_prefs() -> void:
	profile.room = {"map_id": room.map_id, "bot_level": room.bot_level, "role": room.role, "world_map": room.get("world_map", 0)}
	save()

func _press_start() -> void:
	if room.host: return _try_start()
	room.ready = not room.ready
	render()
	if room.ready:
		room_say("", Lang.t("Everyone is ready — host starts in 2 seconds..."), true)
		var r = room
		get_tree().create_timer(2.0).timeout.connect(func(): if is_same(room, r) and room.ready and is_visible_in_tree(): _try_start())

func _try_start() -> void:
	var m := Modes.mode_by_id(room.mode)
	var players := []
	for i in room.max:
		var p = room.slots[i]
		if p != null: players.append(p)
	if players.size() < (1 if m.teams == "coop" else 2): Sfx.play("error"); UI.toast(self, Lang.t("Need at least 2 players, add a bot!")); return
	if m.teams != "coop" and m.teams != "auto":
		var teams := {}
		for p in Modes.normalize_teams(room.mode, players): teams[p.team] = true
		if teams.size() < 2: Sfx.play("error"); UI.toast(self, Lang.t("Need at least 2 different teams — change someone's team!")); return
	_save_room_prefs()
	var list := []
	for i in room.max:
		var p = room.slots[i]
		if p == null: continue
		var e := {"name": p.name, "char": p.char, "bot": p.bot, "team": p.team, "slot": i, "role": room.role if not p.bot else p.role,
			"outfit": profile.equip.duplicate() if not p.bot else p.get("outfit", {})}
		# 8 ô vật phẩm túi đồ (phím 1–8) + ô mở rộng: main._start nạp món đã gắn + số lượng trong túi
		list.append(e)
	start_match.emit({"mode": room.mode, "rule": room.rule, "bot_level": room.bot_level,
		"map_id": Maps.MAPS.pick_random().id if room.random_map else room.map_id, "players": list,
		"map": room.get("world_map", 0)})   # Đấu Trường: 1 / 2 = vào đúng bản đồ đó, 0 = tự xếp vào bản đồ ít người hơn

# ================================================================ chọn nhân vật (.cgrid)
func _char_modal() -> void:
	var md := UI.modal(self, Lang.t("PICK CHARACTER"), 660)
	var sel := [profile.character]
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	var gsc := ScrollContainer.new()   # nhiều nhân vật gốc → cuộn dọc
	gsc.custom_minimum_size = Vector2(640, 440)
	gsc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	md[1].add_child(gsc)
	gsc.add_child(grid)
	var redraw := func(self_ref: Callable):
		UI.clear(grid)
		for c in Chars.CHARS:
			var id: String = c.id
			var on: bool = id == sel[0]
			var b := Button.new()
			b.focus_mode = Control.FOCUS_NONE
			b.custom_minimum_size = Vector2(148, 134)
			b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			var s := UI.grad(UI.PANEL_TOP if on else UI.DARK, UI.PANEL_TOP if on else UI.DARK, 14, 3, UI.YELLOW if on else Color("#3fa9ff55"))
			for k in ["normal", "hover", "pressed"]: b.add_theme_stylebox_override(k, s)
			b.pressed.connect(func(): Sfx.play("click"); sel[0] = id; self_ref.call(self_ref))
			grid.add_child(b)
			var v := VBoxContainer.new()
			v.add_theme_constant_override("separation", 0)
			b.add_child(UI.fill(v))
			v.offset_top = 6
			var av := CharArt.Art.new(func(ci: Control, now: float):
				var k := 1.9
				CharArt.draw_outfitted(ci, Transform2D(0, Vector2(k, k), 0, Vector2(ci.size.x / 2, 46 + (sin(now / 300) * 2 if on else 0.0))), id, profile.equip, now, {"mood": "happy" if on else ""}), Vector2(0, 76), on)
			v.add_child(av)
			var st: Dictionary = c.stats
			for t in [[c.name, 14, Color.WHITE], [c.desc, 11, UI.SKY], ["💧%d/%d  🔥%d/%d  👟%d/%d" % [st.bombs, st.max_bombs, st.power, st.max_power, st.speed, st.max_speed], 10, UI.YELLOW]]:
				var l := UI.label(v, t[0], t[1], t[2], false, "black" if t[1] == 14 else "body")
				l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	redraw.call(redraw)
	var a := UI.acts(md[1])
	UI.button(a, Lang.t("Cancel"), func(): md[0].queue_free(), "ghost")
	UI.button(a, Lang.t("Select"), func():
		profile.character = sel[0]; save(); md[0].queue_free(); Sfx.play("buy")
		if room != null: room.slots[0].char = profile.character
		render(), "gold")

func _guide_modal() -> void:
	var md := UI.modal(self, Lang.t("GUIDE"), 640)
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(600, 420)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	md[1].add_child(sc)
	var v := UI.vbox(sc, 4)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sec := func(t: String, body_t: String):
		UI.label(v, t, 16, UI.YELLOW, false, "head")
		var r := UI.rich(v, body_t, 13)
		r.add_theme_color_override("default_color", Color("#e0f2fe"))
	sec.call(Lang.t("Controls"), Lang.t("[bgcolor=#fde047][color=#7a3a00] WASD [/color][/bgcolor] / [bgcolor=#fde047][color=#7a3a00] ↑↓←→ [/color][/bgcolor] move • [bgcolor=#fde047][color=#7a3a00] Space [/color][/bgcolor] place balloon • [bgcolor=#fde047][color=#7a3a00] E [/color][/bgcolor] use item/skill • [bgcolor=#fde047][color=#7a3a00] Shift [/color][/bgcolor] use picked-up item • [bgcolor=#fde047][color=#7a3a00] 1–8 [/color][/bgcolor] use bag items • [bgcolor=#fde047][color=#7a3a00] Ctrl [/color][/bgcolor] use selected item • [bgcolor=#fde047][color=#7a3a00] Alt [/color][/bgcolor] change selected item • [bgcolor=#fde047][color=#7a3a00] F1–F8 [/color][/bgcolor] emotes • [bgcolor=#fde047][color=#7a3a00] Enter [/color][/bgcolor] chat • [bgcolor=#fde047][color=#7a3a00] Esc [/color][/bgcolor] pause"))
	sec.call(Lang.t("Basic rules"), Lang.t("Balloons burst in a cross after 2.6 seconds. Getting hit traps you in a bubble for 4.2 seconds: teammates touch to rescue, enemies touch to finish you."))
	sec.call(Lang.t("Items"), Lang.t("💧 +1 Balloon • 🔥 +1 Range • 👟 +1 Speed • ⭐ Max Range • 💉 Needle (escape bubble) • 🛡️ Shield (blocks blasts 2s) • 💊 Antidote (Zombies)"))
	var modes_t := ""
	for m in Modes.of(system): modes_t += "[b]%s %s[/b] — %s\n" % [m.icon, m.title, m.sub]
	sec.call(Lang.t("Game modes"), modes_t)
	UI.button(UI.acts(md[1]), Lang.t("CLOSE"), func(): md[0].queue_free(), "gold")

# ================================================================ Siêu Thị / Túi Đồ (.shop)
const SHOP_PAGE := 40

func shop_modal(bag: bool, tab := "obomb") -> void:
	shop_try = {}; shop_try_char = ""
	var md := UI.modal(self, Lang.t("BAG") if bag else Lang.t("SHOP"), 900)
	var title: Label = md[1].get_child(0)
	var view := [tab]
	var page := [0]
	var all_chars := [false]
	var row := UI.hbox(md[1], 12)
	var left := UI.vbox(row, 8)
	left.custom_minimum_size = Vector2(210, 0)
	var pvw := CharArt.Art.new(_draw_shop_preview, Vector2(206, 256), true)
	pvw.clip_contents = true   # vệt chạy / cánh to không tràn ra ngoài khung xem trước
	var pvc := CenterContainer.new()
	left.add_child(pvc)
	pvc.add_child(pvw)
	var wear := HFlowContainer.new()
	wear.alignment = FlowContainer.ALIGNMENT_CENTER
	wear.add_theme_constant_override("h_separation", 4)
	wear.add_theme_constant_override("v_separation", 4)
	left.add_child(wear)
	var msg := UI.label(left, "", 12, Color("#86efac"), true, "black")
	msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	msg.custom_minimum_size = Vector2(206, 18)
	var right := UI.vbox(row, 8)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var tabs := HFlowContainer.new()
	tabs.add_theme_constant_override("h_separation", 5)
	tabs.add_theme_constant_override("v_separation", 5)
	right.add_child(tabs)
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(0, 400)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right.add_child(sc)
	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	sc.add_child(grid)
	var refresh := func(self_ref: Callable):
		title.text = (Lang.t("BAG") if bag else Lang.t("SHOP")) + "   💧 " + Shop.fmt_num(profile.coins) + (Lang.t("   ⭐ GM: FREE PURCHASE") if SaveData.is_gm(acc.username) else "")
		UI.clear(wear)
		var any := false
		var my_oid: String = Chars.by_id(profile.character).get("orig", "")
		for k in profile.equip:
			var wi := Shop.item(profile.equip[k])
			if wi.is_empty() or (wi.has("char") and wi.char != my_oid): continue   # chỉ hiện đồ của nhân vật đang chọn
			UI.pill(wear, wi.name, Color("#0b84d8"), Color.WHITE, 11)
			any = true
		if not any: UI.label(wear, Lang.t("Nothing equipped"), 11, UI.MUTED)
		UI.clear(tabs)
		# nhóm như cửa hàng gốc: Trang Phục (deco + bóng) / Đồ Avatar (đồ theo nhân vật) / Khác
		var cur_group: String = Shop.SLOTS.filter(func(x): return x.id == view[0])[0].get("group", "other")
		for g in SHOP_GROUPS:
			var gid: String = g[0]
			var gb := UI.button(tabs, g[1], func():
				if gid != cur_group: view[0] = Shop.SLOTS.filter(func(x): return x.get("group", "other") == gid)[0].id; page[0] = 0; self_ref.call(self_ref),
				"gold" if gid == cur_group else "dark", 13)
			if gid != cur_group:
				for c in ["font_color", "font_hover_color"]: gb.add_theme_color_override(c, UI.SKY)
		var brk := Control.new()
		brk.custom_minimum_size = Vector2(600, 0)
		tabs.add_child(brk)   # xuống dòng: các mục của nhóm
		for s in Shop.SLOTS:
			if s.get("group", "other") != cur_group: continue
			var sid: String = s.id
			var on: bool = sid == view[0]
			var b := UI.button(tabs, s.name, func(): view[0] = sid; page[0] = 0; self_ref.call(self_ref), "gold" if on else "dark", 12)
			b.icon = Shop.tex(s.icon)
			b.expand_icon = false
			b.add_theme_constant_override("icon_max_width", 26)
			if not on:
				for c in ["font_color", "font_hover_color"]: b.add_theme_color_override(c, UI.SKY)
			for k in ["normal", "hover", "pressed"]:
				var s2: UI.GradBox = (b.get_theme_stylebox(k) as UI.GradBox).clone()
				s2.content_margin_left = 4; s2.content_margin_right = 8; s2.content_margin_top = 3; s2.content_margin_bottom = 3
				if on: s2.border_w = 2; s2.border_col = Color("#fff7c2"); s2.drop = 0
				b.add_theme_stylebox_override(k, s2)
		UI.clear(grid)
		var list := Shop.catalog().filter(func(i): return i.slot == view[0])
		var worig: bool = Shop.ORIG_SLOT_IDS.has(view[0])
		if worig:
			# đồ gốc: mặc định chỉ hiện đồ vừa nhân vật đang chọn; bấm để xem đồ của mọi nhân vật
			var oid: String = Chars.by_id(profile.character).get("orig", "")
			var cname: String = Chars.by_id(profile.character).get("name", "")
			if oid != "" and not BoomDB.items_for(oid).is_empty():
				if not all_chars[0]: list = list.filter(func(i): return i.char == oid)
				var fb := UI.button(tabs, Lang.t("👤 Fits %s") % cname if not all_chars[0] else Lang.t("👥 All characters"),
					func(): all_chars[0] = not all_chars[0]; page[0] = 0; self_ref.call(self_ref), "blue", 12)
				fb.tooltip_text = Lang.t("Original gear only fits its own character")
			elif not bag:
				# game gốc không có đồ cho nhân vật này → hiện đồ của mọi nhân vật thay vì để trống
				var note := UI.label(tabs, Lang.t("%s has no original gear in Survivor Boom. These belong to other characters: you can buy them, and they show when you switch to the character listed under each item.") % cname, 12, UI.YELLOW, true)
				note.custom_minimum_size = Vector2(600, 0)
		if bag: list = list.filter(func(i): return int(profile.stock.get(i.key, 0)) > 0 if i.slot == "item" else profile.owned.has(i.id))   # túi: chỉ món đang có
		sc.custom_minimum_size.y = 400
		if view[0] == "item" and bag:
			# màn "Vật phẩm > Vật dụng" như game gốc: 8 ô chữ thập + khối mở rộng + túi 4×2 có trang
			sc.custom_minimum_size.y = 482
			_inv_screen(grid, func(): self_ref.call(self_ref), func(): md[0].queue_free(); shop_modal(false, "item"))
			return
		if view[0] == "item":
			var tip := UI.label(tabs, Lang.t("39 items from the original game. After buying, go to BAG → ITEMS and drag them onto the 8 slots (keys 1–8) to use in matches."), 12, UI.YELLOW, true)
			tip.custom_minimum_size = Vector2(600, 0)
		# mục nhiều món (1.017 bóng gốc) → chia trang 40 món để mở nhanh
		var pages := ceili(list.size() / float(SHOP_PAGE))
		if pages > 1:
			page[0] = clampi(page[0], 0, pages - 1)
			var pg := UI.hbox(tabs, 4)
			UI.button(pg, "◀", func(): page[0] -= 1; self_ref.call(self_ref), "dark", 12)
			UI.label(pg, " Trang %d/%d " % [page[0] + 1, pages], 12, UI.SKY)
			UI.button(pg, "▶", func(): page[0] += 1; self_ref.call(self_ref), "dark", 12)
			list = list.slice(page[0] * SHOP_PAGE, (page[0] + 1) * SHOP_PAGE)
		if list.is_empty():
			var empty_msg := Lang.t("Nothing in this section yet — visit the Shop!") if bag else Lang.t("Sold out")
			if worig and not all_chars[0] and not bag:
				empty_msg = Lang.t("This character can't wear original gear.\nCharacters that can: ") + ", ".join(_wear_chars())
			UI.label(grid, empty_msg, 13, UI.MUTED, true).custom_minimum_size = Vector2(600, 0)
		for it in list: _shop_card(grid, it, bag, msg, func(): self_ref.call(self_ref))
	refresh.call(refresh)
	UI.button(UI.acts(md[1]), Lang.t("CLOSE"), func(): md[0].queue_free(); render(), "ghost")

# ================================================================ Túi Đồ → Vật phẩm (màn "Vật dụng" gốc)
## ảnh gốc V/MyInfo/*, toạ độ đo trên ảnh 2x; vẽ thu nhỏ INV_S
const INV_S := 0.55
const INV_BG := Vector2(658, 490)
const INV_SLOT := Vector2(62, 58)
## 8 ô chính (ô 1..8): ô 1–4 vòng trong (trên, trái, dưới, phải), ô 5–8 vòng ngoài
const INV_MAIN := [Vector2(296, 96), Vector2(136, 216), Vector2(296, 336), Vector2(456, 216),
	Vector2(296, 26), Vector2(58, 216), Vector2(296, 406), Vector2(534, 216)]
## 4 khối góc (trên-trái, trên-phải, dưới-trái, dưới-phải) — ảnh MP_BtItemBack0x: 3 khung 196×168 (khoá, khoá-rê chuột, đã mở)
const INV_BLOCK := [Vector2(38, 12), Vector2(420, 14), Vector2(38, 310), Vector2(420, 308)]
const INV_BLOCK_IMG := [0, 1, 2, 3]
const INV_BLOCK_CELL := [Vector2(28, 20), Vector2(106, 20), Vector2(28, 88), Vector2(106, 88)]
const INV_BAG := Vector2(654, 318)
const INV_TB := 32.0          # hàng nút giữa ô chữ thập và túi
const INV_PAGES := 5
var inv := {"sel": "", "multi": false, "marks": {}, "page": 0, "drag": {}, "hover": ""}

func _inv_tex(n: String) -> Texture2D: return Shop.tex("ui/myinfo/%s.png" % n)

func _inv_slot_rect(i: int) -> Rect2:
	if i < BagItems.BAR_SIZE: return Rect2(INV_MAIN[i] * INV_S, INV_SLOT * INV_S)
	var b := BagItems.block_of(i)
	var j: int = (i - BagItems.BAR_SIZE) % BagItems.EXT_PER_BLOCK
	return Rect2((INV_BLOCK[b] + INV_BLOCK_CELL[j]) * INV_S, INV_SLOT * INV_S)

func _inv_bag_origin() -> Vector2: return Vector2(0, INV_BG.y * INV_S + INV_TB)

func _inv_cell_rect(c: int) -> Rect2:
	return Rect2(_inv_bag_origin() + Vector2(44 + 144 * (c % 4), 16 + 118 * (c / 4)) * INV_S, Vector2(134, 112) * INV_S)

## nút trang 01–05 + mũi tên trên dải dưới của túi
func _inv_page_rects() -> Array:
	var y := _inv_bag_origin().y + 262 * INV_S
	var out := []
	out.append(["prev", Rect2(Vector2(22 * INV_S, y), Vector2(40, 22))])
	for p in INV_PAGES: out.append([str(p), Rect2(Vector2((210 + p * 52) * INV_S, y), Vector2(26, 22))])
	out.append(["next", Rect2(Vector2(INV_BAG.x * INV_S - 22 * INV_S - 40, y), Vector2(40, 22))])
	return out

## món trong túi (đang có), theo thứ tự bảng gốc
func _inv_items() -> Array:
	var out := []
	for r in BagItems.LIST:
		if int(profile.stock.get(r[0], 0)) > 0: out.append(r[0])
	return out

## ô/khối/túi dưới vị trí chuột: "s:i" ô, "b:k" khối khoá, "c:key" món túi, "p:x" trang, "bag" vùng túi
func _inv_hit(pos: Vector2) -> String:
	for i in BagItems.ALL_SLOTS:
		if i >= BagItems.BAR_SIZE and not BagItems.block_open(profile, BagItems.block_of(i)): continue
		if _inv_slot_rect(i).grow(2).has_point(pos): return "s:%d" % i
	for b in BagItems.EXT_BLOCKS:
		if not BagItems.block_open(profile, b) and Rect2(INV_BLOCK[b] * INV_S, Vector2(196, 168) * INV_S).has_point(pos): return "b:%d" % b
	var items := _inv_items()
	for c in 8:
		var idx: int = inv.page * 8 + c
		if _inv_cell_rect(c).has_point(pos): return ("c:" + items[idx]) if idx < items.size() else "bag"
	for pr in _inv_page_rects():
		if (pr[1] as Rect2).has_point(pos): return "p:" + pr[0]
	if Rect2(_inv_bag_origin(), INV_BAG * INV_S).has_point(pos): return "bag"
	return ""

## đặt món vào ô (mỗi món chỉ ở 1 ô; kéo từ ô khác sang thì đổi chỗ)
func _inv_place(key: String, slot: int, from_slot := -1) -> void:
	var bar := BagItems.bar_of(profile)
	var old: String = bar[slot]
	for j in bar.size():
		if bar[j] == key: bar[j] = ""
	bar[slot] = key
	if from_slot >= 0 and from_slot != slot and old != "": bar[from_slot] = old
	profile.bar = bar; save(); Sfx.play("click")

func _inv_unequip(slot: int) -> void:
	var bar := BagItems.bar_of(profile)
	bar[slot] = ""; profile.bar = bar; save(); Sfx.play("click")

func _inv_confirm(title: String, text: String, ok_text: String, on_ok: Callable) -> void:
	var md := UI.modal(self, title, 420)
	UI.label(md[1], text, 14, Color.WHITE, true).custom_minimum_size = Vector2(380, 0)
	var a := UI.acts(md[1])
	UI.button(a, ok_text, func(): md[0].queue_free(); on_ok.call(), "gold")
	UI.button(a, Lang.t("CANCEL"), func(): md[0].queue_free(), "ghost")

## mua thẻ "Slot mở rộng": mở khối b
func _inv_buy_block(b: int, refresh: Callable) -> void:
	var gm := SaveData.is_gm(acc.username)
	var price := 0 if gm else BagItems.EXT_PRICE
	_inv_confirm(Lang.t("EXTRA SLOTS"), Lang.t("Block of 4 item slots — buy an \"Extra Slot\" card to unlock this block now (max 4 blocks).\nPrice: 💧 %s") % Shop.fmt_num(price),
		"MUA", func():
			if profile.coins < price: Sfx.play("error"); UI.toast(self, Lang.t("Not enough 💧 (need %s)") % Shop.fmt_num(price)); return
			profile.coins -= price
			var open: Array = profile.get("ext_blocks", [])
			if not BagItems.block_open(profile, b): open.append(b)
			profile.ext_blocks = open
			save(); Sfx.play("buy"); UI.toast(self, Lang.t("Item slot block unlocked!")); refresh.call())

func _inv_delete(keys: Array, refresh: Callable) -> void:
	var bar := BagItems.bar_of(profile)
	var ok := keys.filter(func(k): return not bar.has(k))
	if ok.is_empty(): Sfx.play("error"); UI.toast(self, Lang.t("In use — unequip it before deleting")); return
	var n := 0
	for k in ok: n += int(profile.stock.get(k, 0))
	var names := ", ".join(ok.map(func(k): return BagItems.item_name(k)))
	_inv_confirm(Lang.t("DELETE ITEM"), Lang.t("Delete %s (%d pcs)?\n(no gold refund)%s") % [names, n, "" if ok.size() == keys.size() else Lang.t("\nItems placed on slots are kept.")],
		Lang.t("DELETE"), func():
			for k in ok: profile.stock.erase(k)
			inv.marks = {}; inv.sel = ""
			save(); Sfx.play("click"); refresh.call())

func _inv_screen(parent: Control, refresh: Callable, open_shop: Callable) -> void:
	var W := INV_BG.x * INV_S
	var H := INV_BG.y * INV_S + INV_TB + INV_BAG.y * INV_S
	var art := CharArt.Art.new(func(ci: Control, now: float): _inv_draw(ci, now), Vector2(W, H), true)
	art.mouse_filter = Control.MOUSE_FILTER_STOP
	art.name = "InvScreen"
	var wrap := Control.new()   # canh giữa khung trong vùng bên phải
	wrap.custom_minimum_size = Vector2(624, H)
	parent.add_child(wrap)
	wrap.add_child(art)
	art.position = Vector2((624 - W) / 2, 0)
	var items := _inv_items()
	inv.page = clampi(inv.page, 0, INV_PAGES - 1)
	if inv.sel.begins_with("c:") and not items.has(inv.sel.substr(2)): inv.sel = ""
	art.gui_input.connect(func(e: InputEvent): _inv_input(art, e, refresh))
	# hàng nút như game gốc: CHỌN NHIỀU · TRANG BỊ · XÓA (+ mua thêm ở Cửa hàng)
	var tb := HBoxContainer.new()
	tb.add_theme_constant_override("separation", 6)
	tb.position = Vector2(0, INV_BG.y * INV_S + 3)
	tb.size = Vector2(W, INV_TB - 6)
	art.add_child(tb)
	if inv.multi:
		UI.button(tb, Lang.t("Exit multi-select"), func(): inv.multi = false; inv.marks = {}; refresh.call(), "dark", 11)
		UI.button(tb, Lang.t("DESELECT"), func(): inv.marks = {}; refresh.call(), "dark", 11).tooltip_text = Lang.t("Unmark all")
		UI.button(tb, Lang.t("ALL"), func():
			for k in _inv_items(): inv.marks[k] = true
			refresh.call(), "dark", 11).tooltip_text = Lang.t("Mark every selectable item (all pages)")
		UI.button(tb, Lang.t("DELETE (%d)") % inv.marks.size(), func(): _inv_delete(inv.marks.keys(), refresh), "red" if not inv.marks.is_empty() else "dark", 11)
	else:
		UI.button(tb, Lang.t("MULTI-SELECT"), func(): inv.multi = true; inv.marks = {}; inv.sel = ""; refresh.call(), "dark", 11).tooltip_text = Lang.t("Mark many items then DELETE at once")
		var sel: String = inv.sel
		var bar := BagItems.bar_of(profile)
		var equipped := sel.begins_with("s:") or (sel.begins_with("c:") and bar.has(sel.substr(2)))
		UI.button(tb, Lang.t("UNEQUIP") if equipped else Lang.t("EQUIP"), func():
			if sel == "": Sfx.play("error"); UI.toast(self, Lang.t("Tap an item in the bag to select it, then tap EQUIP")); return
			if sel.begins_with("s:"): _inv_unequip(int(sel.substr(2))); inv.sel = ""
			else:
				var k := sel.substr(2)
				var b2 := BagItems.bar_of(profile)
				if b2.has(k): _inv_unequip(b2.find(k))
				else:
					var free := -1
					for i in b2.size():
						if b2[i] == "" and (i < BagItems.BAR_SIZE or BagItems.block_open(profile, BagItems.block_of(i))): free = i; break
					if free < 0: Sfx.play("error"); UI.toast(self, Lang.t("No free slots — drag an item off a slot or unlock more slot blocks")); return
					_inv_place(k, free)
			refresh.call(), "blue", 11)
		UI.button(tb, Lang.t("DELETE"), func():
			if not sel.begins_with("c:"): Sfx.play("error"); UI.toast(self, Lang.t("Tap an item in the bag to select it, then tap DELETE")); return
			_inv_delete([sel.substr(2)], refresh), "dark", 11)
	var sp := Control.new(); sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL; tb.add_child(sp)
	UI.button(tb, Lang.t("🛒 BUY MORE"), open_shop, "gold", 11).tooltip_text = Lang.t("Buy more items at the Shop")

func _inv_input(art: Control, e: InputEvent, refresh: Callable) -> void:
	if e is InputEventMouseMotion:
		var h := _inv_hit(e.position)
		if not inv.drag.is_empty():
			inv.drag.pos = e.position
			if e.position.distance_to(inv.drag.start) > 6: inv.drag.moving = true
		if h != inv.hover:
			inv.hover = h
			art.tooltip_text = _inv_tip(h)
		return
	if not (e is InputEventMouseButton): return
	var h := _inv_hit(e.position)
	if e.button_index == MOUSE_BUTTON_RIGHT and e.pressed:   # chuột phải vào ô: cởi
		if h.begins_with("s:") and BagItems.bar_of(profile)[int(h.substr(2))] != "":
			_inv_unequip(int(h.substr(2))); inv.sel = ""; refresh.call()
		return
	if e.button_index != MOUSE_BUTTON_LEFT: return
	if e.pressed:
		var key := ""
		var from := -1
		if h.begins_with("c:") and not inv.multi: key = h.substr(2)
		elif h.begins_with("s:"):
			from = int(h.substr(2)); key = BagItems.bar_of(profile)[from]
		inv.drag = {"key": key, "from": from, "start": e.position, "pos": e.position, "moving": false, "hit": h} if key != "" else {"key": "", "hit": h, "start": e.position, "pos": e.position, "moving": false, "from": -1}
		return
	# thả chuột
	var d: Dictionary = inv.drag
	inv.drag = {}
	if d.is_empty(): return
	if d.moving and d.key != "":   # kéo thả: vào ô → đặt / đổi chỗ; xuống túi → cởi
		if h.begins_with("s:"): _inv_place(d.key, int(h.substr(2)), d.from); inv.sel = ""
		elif (h == "bag" or h.begins_with("c:")) and d.from >= 0: _inv_unequip(d.from); inv.sel = ""
		refresh.call(); return
	# bấm (không kéo)
	if h.begins_with("p:"):
		var p := h.substr(2)
		inv.page = clampi(inv.page + (-1 if p == "prev" else 1), 0, INV_PAGES - 1) if p == "prev" or p == "next" else int(p)
		Sfx.play("click")
	elif h.begins_with("b:"): _inv_buy_block(int(h.substr(2)), refresh); return
	elif h.begins_with("c:"):
		var k := h.substr(2)
		if inv.multi:
			if BagItems.bar_of(profile).has(k): Sfx.play("error"); UI.toast(self, Lang.t("Match items: drag off the slot, then delete one by one"))
			elif inv.marks.has(k): inv.marks.erase(k)
			else: inv.marks[k] = true
		else: inv.sel = "" if inv.sel == h else h
		Sfx.play("click")
	elif h.begins_with("s:"):
		var i := int(h.substr(2))
		if inv.sel.begins_with("c:"): _inv_place(inv.sel.substr(2), i); inv.sel = ""   # đã chọn món ở túi → đặt vào ô
		elif BagItems.bar_of(profile)[i] != "": inv.sel = "" if inv.sel == h else h; Sfx.play("click")
	refresh.call()

func _inv_tip(h: String) -> String:
	if h.begins_with("s:"):
		var i := int(h.substr(2))
		var k: String = BagItems.bar_of(profile)[i]
		var keytxt := (Lang.t("key %d") % (i + 1)) if i < BagItems.BAR_SIZE else Lang.t("Alt select then Ctrl")
		if k == "": return Lang.t("Slot %d (%s) — drag an item from the bag below onto this slot") % [i + 1, keytxt]
		return Lang.t("%s (%s) — drag to another slot to swap, drag down to the bag to remove · right-click: unequip") % [BagItems.item_name(k), keytxt]
	if h.begins_with("b:"): return Lang.t("Block of 4 item slots — tap to buy \"Extra Slot\": each card unlocks 1 block right away (max 4)")
	if h.begins_with("c:"):
		var k := h.substr(2)
		var r := BagItems.get_item(k)
		return Lang.t("%s · have %d\n%s\nMatch item — drag onto a slot above (number keys / Alt board)") % [r[1], int(profile.stock.get(k, 0)), r[4]]
	return ""

func _inv_draw(ci: Control, now: float) -> void:
	var S := INV_S
	var f := UI.font("black")
	var bar := BagItems.bar_of(profile)
	var items := _inv_items()
	var bg := _inv_tex("MP_Back_ItemDeco")
	if bg != null: ci.draw_texture_rect(bg, Rect2(Vector2.ZERO, INV_BG * S), false)
	# khối góc: khoá (rê chuột thì sẫm lại) / đã mở
	for b in BagItems.EXT_BLOCKS:
		var t := _inv_tex("MP_BtItemBack0%d" % INV_BLOCK_IMG[b])
		if t == null: continue
		var open := BagItems.block_open(profile, b)
		var fr := 2 if open else (1 if inv.hover == "b:%d" % b else 0)
		ci.draw_texture_rect_region(t, Rect2(INV_BLOCK[b] * S, Vector2(196, 168) * S), Rect2(fr * 196, 0, 196, 168))
	# nhân vật giữa khung
	var k := 1.45
	CharArt.draw_outfitted(ci, Transform2D(0, Vector2(k, k), 0, Vector2(327, 262) * S + Vector2(0, sin(now / 400) * 1.5)), profile.character, profile.equip, now, {"mood": "happy"})
	# các ô
	for i in BagItems.ALL_SLOTS:
		if i >= BagItems.BAR_SIZE and not BagItems.block_open(profile, BagItems.block_of(i)): continue
		var r := _inv_slot_rect(i)
		var key: String = bar[i]
		var dragging_this: bool = not inv.drag.is_empty() and inv.drag.get("moving", false) and inv.drag.from == i
		if key != "" and not dragging_this: _inv_icon(ci, key, r, 1.0)
		if inv.sel == "s:%d" % i or (inv.sel.begins_with("c:") and inv.sel.substr(2) == key and key != ""):
			ci.draw_rect(r.grow(1), UI.YELLOW, false, 2.0)
		elif inv.hover == "s:%d" % i and not inv.drag.is_empty() and inv.drag.get("moving", false):
			ci.draw_rect(r.grow(1), Color("#7dd3fc"), false, 2.0)
		var num := str(i + 1) if i < BagItems.BAR_SIZE else ""
		if num != "":
			ci.draw_string_outline(f, r.position + Vector2(2, 10), num, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, 3, Color("#1f2937"))
			ci.draw_string(f, r.position + Vector2(2, 10), num, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#e5e7eb"))
	# túi 4×2
	var bo := _inv_bag_origin()
	var bt := _inv_tex("MP_ItemBag")
	if bt != null: ci.draw_texture_rect(bt, Rect2(bo, INV_BAG * S), false)
	for c in 8:
		var idx: int = inv.page * 8 + c
		if idx >= items.size(): break
		var key: String = items[idx]
		var r := _inv_cell_rect(c)
		var n := int(profile.stock.get(key, 0))
		_inv_icon(ci, key, Rect2(r.position + Vector2(r.size.x * 0.18, 2), Vector2(r.size.x * 0.64, r.size.y * 0.8)), 1.0)
		var tx := "x%d" % n
		ci.draw_string_outline(f, r.end - Vector2(6 + 7 * tx.length(), 4), tx, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, 3, Color.BLACK)
		ci.draw_string(f, r.end - Vector2(6 + 7 * tx.length(), 4), tx, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.WHITE)
		if bar.has(key):   # dấu V xanh: đang gắn trên ô
			var vr := Rect2(Vector2(r.end.x - 16, r.position.y + 3), Vector2(13, 12))
			ci.draw_rect(vr, Color("#16a34a")); ci.draw_string(f, vr.position + Vector2(2, 10), "v", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color.WHITE)
		if inv.multi and inv.marks.has(key):
			ci.draw_rect(r, Color(0.9, 0.2, 0.2, 0.28)); ci.draw_rect(r, Color("#f87171"), false, 2.0)
		elif inv.sel == "c:" + key: ci.draw_rect(r.grow(1), UI.YELLOW, false, 2.0)
	if items.is_empty():
		ci.draw_string(UI.font("body"), bo + Vector2(0, 70), Lang.t("Bag has no items — visit the Shop!"), HORIZONTAL_ALIGNMENT_CENTER, INV_BAG.x * S, 13, UI.MUTED)
	# trang 01–05
	for pr in _inv_page_rects():
		var rr: Rect2 = pr[1]
		var txt: String = "◀" if pr[0] == "prev" else ("▶" if pr[0] == "next" else "%02d" % (int(pr[0]) + 1))
		var on: bool = pr[0] == str(inv.page)
		ci.draw_string_outline(f, rr.position + Vector2(0, 16), txt, HORIZONTAL_ALIGNMENT_CENTER, rr.size.x, 13, 3, Color("#0a2a5c"))
		ci.draw_string(f, rr.position + Vector2(0, 16), txt, HORIZONTAL_ALIGNMENT_CENTER, rr.size.x, 13, Color.WHITE if on else UI.SKY)
	# món đang kéo theo chuột
	if not inv.drag.is_empty() and inv.drag.get("moving", false) and inv.drag.key != "":
		var sz := INV_SLOT * S
		_inv_icon(ci, inv.drag.key, Rect2(inv.drag.pos - sz / 2, sz), 0.85)

func _inv_icon(ci: Control, key: String, r: Rect2, a: float) -> void:
	var t := Shop.tex(BagItems.icon_path(key))
	if t == null: return
	var q := minf((r.size.x - 4) / t.get_width(), (r.size.y - 4) / t.get_height())
	var isz := t.get_size() * q
	ci.draw_texture_rect(t, Rect2(r.position + (r.size - isz) / 2, isz), false, Color(1, 1, 1, a))

## bấm ô hàng: mặc thử món đó lên khung xem trước (bấm lần nữa để bỏ). Không mua, không mặc thật.
func _shop_try(it: Dictionary, msg: Label) -> void:
	var k := Shop.equip_key(it)
	Sfx.play("click")
	if shop_try.get(k) == it.id:
		shop_try.erase(k)
		msg.text = ""
	else:
		shop_try[k] = it.id
		msg.add_theme_color_override("font_color", Color("#67e8f9"))
		msg.text = Lang.t("Trying on: %s") % it.name
	# đồ gốc của nhân vật khác → xem trước trên nhân vật đó
	shop_try_char = ""
	var my_oid: String = Chars.by_id(profile.character).get("orig", "")
	for key in shop_try:
		var t := Shop.item(shop_try[key])
		if t.has("char") and t.char != my_oid:
			for c in Chars.CHARS:
				if c.get("orig", "") == t.char: shop_try_char = c.id; break

static var SHOP_GROUPS := [["item", "ITEMS"], ["costume", "OUTFITS"], ["avatar", "AVATAR GEAR"], ["character", "CHARACTERS"], ["slot", "SLOT DECOR"], ["other", "OTHER"]]

## tên nhân vật trong game ứng với mã gốc (C08 → Mắt Xanh)
func _char_name_of(oid: String) -> String:
	for c in Chars.CHARS:
		if c.get("orig", "") == oid: return c.name
	return oid

## tên các nhân vật có đồ gốc để mặc
func _wear_chars() -> Array:
	var out := []
	for c in Chars.CHARS:
		var o: String = c.get("orig", "")
		if o != "" and not BoomDB.items_for(o).is_empty() and not out.has(c.name): out.append(c.name)
	return out

func _shop_card(grid: GridContainer, it: Dictionary, bag: bool, msg: Label, refresh: Callable) -> void:
	var own: bool = profile.owned.has(it.id)
	var on: bool = Shop.is_equipped(profile.equip, it)
	var tried: bool = it.slot != "item" and shop_try.get(Shop.equip_key(it)) == it.id
	var n := int(profile.stock.get(it.get("key", ""), 0))
	var pc := PanelContainer.new()
	pc.custom_minimum_size = Vector2(118, 0)
	var cs := UI.grad(UI.DARK, UI.DARK, 12, 2, UI.YELLOW if on else (Color("#22d3ee") if tried else Color("#3fa9ff55")), Color.TRANSPARENT, 0, Color.TRANSPARENT, 5)
	if on: cs.glow = Color("#fde04766")
	elif tried: cs.glow = Color("#22d3ee55")
	pc.add_theme_stylebox_override("panel", cs)
	pc.tooltip_text = it.get("desc", it.name) + ("" if it.slot == "item" else Lang.t("\nTap a slot to try it on"))
	grid.add_child(pc)
	if it.slot != "item":
		pc.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		pc.gui_input.connect(func(e: InputEvent):
			if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
				_shop_try(it, msg); refresh.call())
	var v := UI.vbox(pc, 4)
	var thc := CenterContainer.new()
	v.add_child(thc)
	var thumb := CharArt.Art.new(func(ci: Control, now: float): _draw_thumb(ci, it, now), Vector2(84, 84), it.slot == "bg" or it.slot == "obomb" or it.slot == "pet" or it.slot == "blur" or it.slot.begins_with("s"))
	thumb.clip_contents = it.slot == "blur"   # cụm hạt vệt chạy rộng hơn ô
	thc.add_child(thumb)
	var l := UI.label(v, it.name, 11, Color.WHITE, true, "black")
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.custom_minimum_size = Vector2(106, 28)
	if it.has("char") and it.char != Chars.by_id(profile.character).get("orig", ""):
		var fit := UI.label(v, "Cho: " + _char_name_of(it.char), 10, UI.SKY)   # đồ gốc của nhân vật khác
		fit.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var gm := SaveData.is_gm(acc.username)
	var price_text := "⭐ GM 0" if gm else "💧 " + Shop.fmt_num(it.price)   # GM thấy giá 0, không bị trừ 💧
	var do_buy := func():
		var err := Shop.buy(profile, it.id, gm)
		if err != "": Sfx.play("error"); msg.add_theme_color_override("font_color", Color("#fca5a5")); msg.text = err; return
		Sfx.play("buy")
		msg.add_theme_color_override("font_color", Color("#86efac")); msg.text = (Lang.t("Bought %s!") if not gm else Lang.t("GM got %s for free!")) % it.name
		save(); refresh.call()
	var bc := CenterContainer.new()
	v.add_child(bc)
	if it.slot == "item":
		if n > 0 or not bag:
			var cnt := UI.label(v, (Lang.t("%d left") % n) if n > 0 else Lang.t("None"), 10, UI.YELLOW if n > 0 else UI.MUTED)
			cnt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		else:
			UI.button(bc, price_text, do_buy, "gold", 11)
	elif own:
		UI.button(bc, Lang.t("Take off") if on else Lang.t("Wear"), func(): Shop.toggle_equip(profile, it.id); Sfx.play("click"); save(); refresh.call(), "ghost" if on else "blue", 11)
	else:
		UI.button(bc, price_text, do_buy, "gold", 11)

## ô hàng: nền tròn xanh, nhân vật đang thử món đó (bóng/phông nền thì vẽ ảnh của món)
func _draw_thumb(ci: Control, it: Dictionary, now: float) -> void:
	var sz := ci.size
	ci.draw_style_box(UI.grad(Color("#1e5aa8"), Color("#0b2550"), 10), Rect2(Vector2.ZERO, sz))
	match it.slot:
		"bg":
			var f = Shop.bg_frame(it.id, now)
			if f != null:
				var w: float = sz.y * f[1].size.x / f[1].size.y
				ci.draw_texture_rect_region(f[0], Rect2((sz.x - w) / 2, 0, w, sz.y), f[1])
		"blur":   # vệt chạy: các cụm hạt nối nhau chạy ngang qua ô
			_draw_blur_run(ci, it.key, Vector2(sz.x / 2 + 34, sz.y / 2 + 6), 0.9, now)
		"sbg", "sprop", "sfx", "slvl", "sfan":   # trang trí ô 100×100: vẽ cả ô thu nhỏ
			var k := minf(sz.x, sz.y) - 8
			var e := OrigArt.slot_item(it.key)
			var a: Array = e.get("a", [0, 0])
			var q := k / 100.0
			var box := Rect2((sz - Vector2(k, k)) / 2, Vector2(k, k))
			if it.slot == "sfan": box = Rect2(box.position - Vector2(a[0], a[1]) * q, Vector2(e.get("w", 100), e.get("h", 100)) * q)
			else: ci.draw_rect(box, Color("#1e3a6b"))
			OrigArt.draw_slot(ci, box, it.key, now / 1000.0)
		"sname":   # viền tên: icon gốc, thiếu thì dải nền
			if not OrigArt.draw_slot_icon(ci, Rect2(Vector2(4, 4), sz - Vector2(8, 8)), it.key):
				var e := OrigArt.slot_item(it.key)
				var w: float = sz.x - 8
				var h: float = w * float(e.get("h", 22)) / float(e.get("w", 120))
				OrigArt.draw_slot(ci, Rect2(Vector2(4, (sz.y - h) / 2), Vector2(w, h)), it.key, now / 1000.0)
		"slad":
			var e := OrigArt.slot_item(it.key)
			var s2 := Vector2(e.get("w", 43), e.get("h", 39)) * 1.4
			OrigArt.draw_slot(ci, Rect2((sz - s2) / 2, s2), it.key, now / 1000.0)
		"emote":   # biểu cảm: icon gốc
			OrigArt.draw_emote_icon(ci, Rect2(Vector2(6, 6), sz - Vector2(12, 12)), it.key, Color.WHITE, 1.4)
		"pet":   # thú cưng đứng chớp mắt giữa ô
			var k := 1.5
			OrigArt.draw_pet(ci, Transform2D(0, Vector2(k, k), 0, Vector2(sz.x / 2 - 20 * k, sz.y - 4 - 40 * k)), it.key, "Blink", now / 1000.0)
		"dhead", "dtop", "dbody", "dback", "dfx":   # deco gốc: icon của game gốc
			OrigArt.draw_deco_icon(ci, Rect2(6, 6, sz.x - 12, sz.y - 12), it.key)
		"ohair", "otop", "oset", "oface", "oglass", "odeco", "oback":   # chỉ vẽ món đồ, không có thân nhân vật
			OrigArt.draw_item(ci, Rect2(8, 8, sz.x - 16, sz.y - 16), it.id)
		"obomb":   # bóng gốc nhún đúng nhịp, phóng to giữa ô
			var k := 1.5
			OrigArt.draw_bomb(ci, it.key, now / 1000.0, sz / 2 - Vector2(20, 22) * k, Color.WHITE, k)
		"item":   # ảnh vừa khít giữa ô + số phím trên thanh vật phẩm (góc trên trái)
			var t := Shop.tex(it.src)
			if t != null:
				var k := minf((sz.x - 24) / t.get_width(), (sz.y - 24) / t.get_height())
				var isz := t.get_size() * k
				ci.draw_texture_rect(t, Rect2((sz - isz) / 2, isz), false)
			if BagItems.fx(it.key) == "":   # chưa có tác dụng trong trận
				ci.draw_rect(Rect2(0, sz.y - 18, sz.x, 18), Color(0, 0, 0, 0.55))
				ci.draw_string(UI.font("body"), Vector2(0, sz.y - 5), Lang.t("not usable yet"), HORIZONTAL_ALIGNMENT_CENTER, sz.x, 10, UI.MUTED)
			var slot_i: int = BagItems.bar_of(profile).find(it.key)
			if slot_i >= 0:
				var f := UI.font("black")
				ci.draw_string_outline(f, Vector2(6, 18), str(slot_i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, 4, Color("#0a2a5c"))
				ci.draw_string(f, Vector2(6, 18), str(slot_i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color.WHITE)
		_:   # cánh…: chỉ vẽ món đồ
			var k := 1.55
			Shop.draw_accessory(ci, Transform2D(0, Vector2(k, k), 0, Vector2(sz.x / 2, sz.y * 0.6)), it.id, now)

## khung xem trước: phông nền động + nhân vật mặc đồ + bóng nước (viền xanh như canvas của bản web)
## vệt chạy hướng Right như game gốc; c = tâm ô của nhân vật (vệt nằm sau lưng, bên trái)
## dấu sàn FloorEffect: vài dấu mờ dần nối nhau phía sau
func _draw_blur_run(ci: CanvasItem, bid: String, c: Vector2, k: float, now: float) -> void:
	var t := now / 1000.0
	if not OrigArt.blur_is_floor(bid):
		OrigArt.draw_blur(ci, Transform2D(0, Vector2(k, k), 0, c - Vector2(20, 20) * k), bid, "Right", t, true)
		return
	# như đang chạy sang phải ~6 ô/giây: mỗi ô một dấu khung cố định, dấu cũ cách 1 ô về phía sau và mờ dần
	var per := 0.17
	var n := int(t / per)
	for i in 3:
		var age := fposmod(t, per) + i * per
		if age >= OrigArt.FLOOR_LIFE: continue
		var p := c - Vector2(20 + 40 * (i + 1) - fposmod(t, per) / per * 40, 20) * k
		var al := maxf(0.0, 255.0 - 15.0 * floorf(age / 0.03)) / 255.0
		OrigArt.draw_blur(ci, Transform2D(0, Vector2(k, k), 0, p), bid, "Right", t, true, Color(1, 1, 1, al), n - i)

## trang trí ô gốc trong khung ci (thẻ người chơi / khung xem trước). front = lớp đè lên nhân vật
##   nền ô: phủ kín (giữ tỉ lệ, cắt phần thừa) · đồ đáy ô, hiệu ứng ô: kéo theo khung · bảng cấp: ô vuông sát phải
##   viền đẳng: góc trên-phải · pháo mừng (fan = true): ô vuông giữa khung
func _draw_slot_deco(ci: Control, d: Dictionary, now: float, front: bool, fan := false) -> void:
	var t := now / 1000.0
	var r := Rect2(Vector2(3, 3), ci.size - Vector2(6, 6))
	if not front:
		if d.has("sbg"):
			var k := maxf(r.size.x, r.size.y)
			OrigArt.draw_slot(ci, Rect2(r.get_center() - Vector2(k, k) / 2, Vector2(k, k)), d.sbg, t, Color(1, 1, 1, 0.92))
		if d.has("sprop"): OrigArt.draw_slot(ci, r, d.sprop, t)
		if d.has("slvl"):
			var q := r.size.y * 0.8
			OrigArt.draw_slot(ci, Rect2(Vector2(r.end.x - q, r.end.y - q), Vector2(q, q)), d.slvl, t)
		if not fan and (d.has("sbg") or d.has("sprop") or d.has("slvl")):   # thẻ phòng: dải mờ sau tên / cấp cho dễ đọc
			ci.draw_style_box(UI.style(Color(1, 1, 1, 0.62), Color.TRANSPARENT, 10, 0, 0), Rect2(Vector2(r.position.x + 8, r.end.y - 60), Vector2(r.size.x - 16, 56)))
		return
	if d.has("sfx"): OrigArt.draw_slot(ci, r, d.sfx, t)
	if d.has("slad"):
		var e := OrigArt.slot_item(d.slad)
		var sz := Vector2(e.get("w", 43), e.get("h", 39)) * 0.8
		OrigArt.draw_slot(ci, Rect2(Vector2(r.end.x - sz.x - 30, r.position.y + 2), sz), d.slad, t)
	if fan and d.has("sfan"):
		var e := OrigArt.slot_item(d.sfan)
		var k := r.size.y / 100.0
		var a: Array = e.get("a", [0, 0])
		var sz := Vector2(e.get("w", 100), e.get("h", 100)) * k
		OrigArt.draw_slot(ci, Rect2(r.get_center() - Vector2(50, 50) * k - Vector2(a[0], a[1]) * k, sz), d.sfan, t)

func _draw_shop_preview(ci: Control, now: float) -> void:
	var sz := ci.size
	var inner := Rect2(Vector2(3, 3), sz - Vector2(6, 6))
	ci.draw_style_box(UI.grad(UI.EDGE, UI.EDGE, 14, 0, Color.TRANSPARENT, Color.TRANSPARENT, 0, Color.TRANSPARENT, 0, 4, Color(0, 0, 0, 0.3)), Rect2(Vector2.ZERO, sz))
	var eq: Dictionary = profile.equip.merged(shop_try, true)   # đồ đang mặc + đồ mặc thử
	var f = Shop.bg_frame(eq.get("bg"), now)
	if f != null: ci.draw_texture_rect_region(f[0], inner, f[1])
	else: ci.draw_style_box(UI.grad(Color("#38bdf8"), Color("#0b2a5a"), 11), inner)
	var sd := Shop.slot_decos(eq)   # trang trí ô: xem như ô của mình trong phòng chờ
	_draw_slot_deco(ci, sd, now, false, true)
	var k := 2.5
	var cid: String = shop_try_char if shop_try_char != "" else profile.character
	var pet := Shop.pet_of(eq)
	var blur := Shop.blur_of(eq)
	if blur != "":   # vệt chạy sau lưng nhân vật (như đang chạy sang phải)
		_draw_blur_run(ci, blur, Vector2(sz.x / 2 - (26 if pet != "" else 0), sz.y * 0.56 + 10), 1.6, now)
	if pet != "":   # thú cưng đứng bên phải nhân vật
		var pk := 2.0
		OrigArt.draw_pet(ci, Transform2D(0, Vector2(pk, pk), 0, Vector2(sz.x * 0.77 - 20 * pk, sz.y * 0.56 + 21 * k * 0.8 - 40 * pk)), pet, "Blink", now / 1000.0)
	var copt := {"mood": "happy"}
	var emo: String = Shop.item(shop_try.get("emote")).get("key", "")
	if emo != "":   # đang thử biểu cảm: nhân vật diễn lặp lại (đồ đang mặc ẩn như game gốc)
		var ek := OrigArt.emote_key(CharArt.orig_id(cid), emo)
		if ek != "": copt = {"emote": {"key": ek, "t": fposmod(now / 1000.0, OrigArt.emote_len(ek) + 0.6), "loop": false}}
	CharArt.draw_outfitted(ci, Transform2D(0, Vector2(k, k), 0, Vector2(sz.x / 2 - (26 if pet != "" else 0), sz.y * 0.56 + (0.0 if emo != "" else sin(now / 400) * 3))), cid, eq, now, copt)
	var ob := Shop.orig_bomb_key(eq)
	if ob != "": OrigArt.draw_bomb(ci, ob, now / 1000.0, Vector2(sz.x - 72, sz.y - 66), Color.WHITE, 1.1)
	if sd.has("sname"):   # viền tên + tên mình ở đáy khung
		var e := OrigArt.slot_item(sd.sname)
		var w: float = minf(sz.x - 20, float(e.get("w", 120)) * 1.4)
		var h: float = w * float(e.get("h", 22)) / float(e.get("w", 120))
		var pr := Rect2(Vector2((sz.x - w) / 2, sz.y - h - 12), Vector2(w, h))
		OrigArt.draw_slot(ci, pr, sd.sname, now / 1000.0)
		var fnt := UI.font("black")
		var nick: String = acc.nickname
		ci.draw_string_outline(fnt, Vector2(pr.position.x, pr.get_center().y + 5), nick, HORIZONTAL_ALIGNMENT_CENTER, w, 13, 3, Color(0, 0, 0, 0.6))
		ci.draw_string(fnt, Vector2(pr.position.x, pr.get_center().y + 5), nick, HORIZONTAL_ALIGNMENT_CENTER, w, 13, Color.WHITE)
	# pháo mừng (lúc thắng) chỉ hiện khi đang thử nó: chạy 2,5 s rồi nghỉ 1,5 s để còn thấy nhân vật
	_draw_slot_deco(ci, sd, now, true, shop_try.has("sfan") and fposmod(now / 1000.0, 4.0) < 2.5)

## Màn hình đổi cỡ (xoay máy, đổi cỡ cửa sổ trình duyệt): nền tràn màn, khối giao diện 1280 về giữa
func _notification(what: int) -> void:
	if what != NOTIFICATION_RESIZED or head == null: return
	var w := UI.sw()
	if _bg_art != null: _bg_art.custom_minimum_size = Vector2(w, 720); _bg_art.size = Vector2(w, 720); _bg_art.queue_redraw()
	if hall_bg != null: hall_bg.size = Vector2(w, 720)
	head.position.x = 13 + UI.cx()
	body.position.x = 13 + UI.cx()
	hall.position.x = UI.cx()
