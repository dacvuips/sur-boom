class_name HubScreen
extends Control
## Sảnh chờ dạng bản đồ: người chơi dùng nhân vật của mình đi lại trong bản đồ 150×150 (HubMap),
## gặp người chơi khác (hiện là máy giả lập — sau này thay bằng dữ liệu mạng), chat (bong bóng trên đầu + khung chat),
## bấm NPC của từng khu để nghe hướng dẫn chế độ và mở danh sách phòng (LobbyScreen lo phần phòng).
##
## Nhẹ cho mạng sau này: mỗi người chỉ cần gửi ĐIỂM ĐẾN khi bấm (đường đi tự tính bằng AStarGrid2D ở mỗi máy)
## hoặc vị trí ~10 lần/giây khi đi bằng phím; không có bóng nước, không mô phỏng vật lý.
## Vẽ: nền chia chunk 16×16 vẽ một lần; khối/vật trang trí/người chỉ vẽ phần trong khung camera, sắp theo chiều sâu (y).

signal npc_talk(mode_id: String)
signal chat_sent(text: String)
signal bag_requested            # ô vật phẩm / ALT trên nút cảm ứng → LobbyScreen mở Túi Đồ
signal player_clicked(who, at: Vector2)   # bấm vào người chơi khác → LobbyScreen mở menu

const T := HubDef.T
const SPEED := 190.0
const BOT_SPEED := 140.0
const BOT_COUNT := 28
const BUBBLE_TIME := 5.0
const TALK_DIST := 2.2 * T
const HX := 11.0           # nửa bề ngang hộp va chạm (điểm ảnh)
const HY := 8.0
const ZOOM_MIN := 0.6
const ZOOM_MAX := 1.5

static var _map_cache: HubMap        # sinh một lần mỗi phiên
static var last_pos := Vector2.ZERO  # vị trí lần trước (vào trận rồi về sảnh vẫn đứng chỗ cũ)
static var chat_lines: Array = []    # khung chat giữ qua các lần dựng lại sảnh

class Walker:
	extends RefCounted
	var name := ""
	var char_id := ""
	var outfit := {}
	var pos := Vector2.ZERO
	var dir := "down"
	var moving := false
	var path := PackedVector2Array()
	var bot := false
	var say := ""
	var say_t := 0.0
	var wait := 0.0
	var level := 1

var map: HubMap
var astar: AStarGrid2D
var me: Walker
var walkers: Array = []
var font: Font
var blocked_fn := Callable()   # LobbyScreen: đang mở hộp thoại → không nhận phím/chuột
var profile := {}              # hồ sơ (thanh vật phẩm + số món trong túi cho các ô của nút cảm ứng)
var pad: TouchPad              # joystick + nút bóng + ô vật phẩm (dùng chung với trận đấu)
var _pv: _HubPad

var vp: SubViewport
var world: Node2D
var cam: Camera2D
var ents: _Ents
var _zoom := 1.0
var _sprite := {}              # chỉ số ảnh → [bộ ô, tên, khung] hoặc []
var _talk_to := -1             # NPC đang đi tới để nói chuyện
var near_npc := -1
var _click_fx := Vector3.ZERO  # x, y, thời gian còn lại của vòng đánh dấu chỗ bấm
var _chat_t := 3.0
var _ui_t := 0.0

var chat_box: PanelContainer
var chat_log: RichTextLabel
var chat_input: LineEdit
var whisper_to := ""            # đang tán gẫu mật với ai ("" = nói chung)
var _whisper_btn: Button
var minimap: _Mini            # bản đồ nhỏ góc phải (vùng quanh mình, như bản đồ Đại Chiến)
var _map_popup: Control        # bấm bản đồ nhỏ / phím M → bản đồ to giữa màn
var _big_map: _Mini
var _mini_tex: ImageTexture
var _bubble_sb: StyleBoxFlat
var _tag_sb: StyleBoxFlat

const MINI_SIZE := 150.0      # = bản đồ nhỏ Đại Chiến (WorldScreen)

func setup(nick: String, char_id: String, equip: Dictionary, f: Font) -> void:
	font = f
	if _map_cache == null:
		_map_cache = HubMap.new()
		_map_cache.generate()
	map = _map_cache
	_build_astar()
	me = Walker.new()
	me.name = nick
	me.char_id = char_id
	me.outfit = equip
	var start := last_pos if last_pos != Vector2.ZERO else (Vector2(map.spawn) + Vector2(0.5, 0.5)) * T
	if not map.walkable(int(start.x / T), int(start.y / T)): start = (Vector2(map.spawn) + Vector2(0.5, 0.5)) * T
	me.pos = start
	walkers = [me]
	_spawn_bots()
	_bubble_sb = StyleBoxFlat.new()
	_bubble_sb.bg_color = Color(1, 1, 1, 0.95)
	_bubble_sb.set_corner_radius_all(10)
	_bubble_sb.border_color = Color("#0b3a7a")
	_bubble_sb.set_border_width_all(2)
	_tag_sb = StyleBoxFlat.new()
	_tag_sb.set_corner_radius_all(14)
	_tag_sb.set_border_width_all(3)
	_tag_sb.border_color = Color.WHITE
	_tag_sb.shadow_color = Color(0, 0, 0, 0.35)
	_tag_sb.shadow_size = 4
	_build()

## đổi nhân vật / đồ đang mặc (sau khi vào Siêu Thị, chọn nhân vật…)
func set_me(nick: String, char_id: String, equip: Dictionary, prof := {}) -> void:
	if me == null: return
	me.name = nick; me.char_id = char_id; me.outfit = equip
	if not prof.is_empty(): profile = prof

func _build_astar() -> void:
	astar = AStarGrid2D.new()
	astar.region = Rect2i(0, 0, HubMap.W, HubMap.H)
	astar.cell_size = Vector2(T, T)
	astar.offset = Vector2(T / 2, T / 2)
	astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	astar.update()
	for r in HubMap.H:
		for c in HubMap.W:
			if not map.walkable(c, r): astar.set_point_solid(Vector2i(c, r), true)

func _spawn_bots() -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var names: Array = LobbyScreen.BOT_NAMES.duplicate()
	for k in BOT_COUNT:
		var b := Walker.new()
		b.bot = true
		var base: String = names[k % names.size()]
		b.name = base if k < names.size() else "%s%d" % [base, rng.randi_range(2, 99)]
		var ch: Dictionary = Chars.BASE.pick_random() if rng.randf() < 0.6 else Chars.CHARS.pick_random()
		b.char_id = ch.id
		b.outfit = Shop.random_outfit(b.char_id)
		b.level = rng.randi_range(1, 60)
		b.pos = _random_open(rng, HubDef.CENTER, 60.0)
		b.wait = rng.randf_range(0.0, 4.0)
		b.dir = ["down", "left", "right", "up"].pick_random()
		walkers.append(b)

func _random_open(rng: RandomNumberGenerator, around: Vector2, radius: float) -> Vector2:
	for tries in 60:
		var a := rng.randf() * TAU
		var d := sqrt(rng.randf()) * radius
		var c := int(around.x + cos(a) * d); var r := int(around.y + sin(a) * d)
		if map.walkable(c, r): return Vector2(c + 0.5, r + 0.5) * T
	return (Vector2(map.spawn) + Vector2(0.5, 0.5)) * T

# ================================================================ dựng cảnh
func _build() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var svc := SubViewportContainer.new()
	svc.stretch = true
	svc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	svc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(svc)
	vp = SubViewport.new()
	vp.size = Vector2i(int(UI.sw()), 720)
	vp.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_LINEAR
	svc.add_child(vp)
	var sky := CanvasLayer.new()
	sky.layer = -1
	vp.add_child(sky)
	var sky_bg := _SkyBg.new()
	sky_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sky.add_child(sky_bg)
	world = Node2D.new()
	vp.add_child(world)
	var floor_root := Node2D.new()
	world.add_child(floor_root)
	var cw := (HubMap.W + HubDef.CHUNK - 1) / HubDef.CHUNK
	var chh := (HubMap.H + HubDef.CHUNK - 1) / HubDef.CHUNK
	for cy in chh:
		for cx in cw:
			var ch := _Chunk.new()
			ch.hub = self
			ch.cx = cx; ch.cy = cy
			ch.position = Vector2(cx, cy) * HubDef.CHUNK * T
			floor_root.add_child(ch)
	ents = _Ents.new()
	ents.hub = self
	world.add_child(ents)
	cam = Camera2D.new()
	cam.limit_left = -int(T * 4)
	cam.limit_top = -int(T * 4)
	cam.limit_right = int((HubMap.W + 4) * T)
	cam.limit_bottom = int((HubMap.H + 4) * T)
	cam.position_smoothing_enabled = true
	cam.position_smoothing_speed = 8.0
	world.add_child(cam)
	cam.position = me.pos
	cam.reset_smoothing()
	_build_pad()
	_build_chat()
	_build_minimap()
	var hint := Label.new()
	hint.text = Lang.t("WASD / arrows or click to move • Talk to an NPC to see its rooms • Enter: chat")
	hint.add_theme_font_override("font", UI.font("bold"))
	hint.add_theme_font_size_override("font_size", 13)
	hint.add_theme_color_override("font_color", Color(1, 1, 1, 0.9))
	hint.add_theme_color_override("font_outline_color", Color(0.04, 0.16, 0.33, 0.9))
	hint.add_theme_constant_override("outline_size", 4)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.position = Vector2(230, 92)   # dưới thanh điều hướng, không đè joystick / cụm nút bóng
	hint.size = Vector2(840, 22)
	hint.autowrap_mode = TextServer.AUTOWRAP_OFF
	hint.add_theme_font_size_override("font_size", 12)
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(hint)

func _build_chat() -> void:
	chat_box = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.03, 0.12, 0.27, 0.72)
	sb.set_corner_radius_all(14)
	sb.border_color = Color(0.5, 0.8, 1.0, 0.55)
	sb.set_border_width_all(2)
	sb.content_margin_left = 10; sb.content_margin_right = 10; sb.content_margin_top = 8; sb.content_margin_bottom = 8
	chat_box.add_theme_stylebox_override("panel", sb)
	chat_box.size = Vector2(420, 190)
	chat_box.position = Vector2((UI.sw() - chat_box.size.x) / 2, 520)   # giữa đáy màn hình (joystick trái, cụm nút bóng phải)
	add_child(chat_box)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	chat_box.add_child(v)
	chat_log = RichTextLabel.new()
	chat_log.bbcode_enabled = true
	chat_log.scroll_following = true
	chat_log.size_flags_vertical = Control.SIZE_EXPAND_FILL
	chat_log.add_theme_font_override("normal_font", UI.font("bold"))
	chat_log.add_theme_font_override("bold_font", UI.font("black"))
	chat_log.add_theme_font_size_override("normal_font_size", 13)
	chat_log.add_theme_font_size_override("bold_font_size", 13)
	chat_log.add_theme_color_override("default_color", Color.WHITE)
	chat_log.mouse_filter = Control.MOUSE_FILTER_PASS
	chat_log.meta_underlined = false
	chat_log.meta_clicked.connect(func(meta): start_whisper(str(meta)))   # bấm tên trong khung chat → trả lời mật
	v.add_child(chat_log)
	chat_log.text = "\n".join(chat_lines)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	v.add_child(h)
	_whisper_btn = UI.button(h, "", func(): start_whisper(""), "dark", 12)
	_whisper_btn.tooltip_text = Lang.t("Stop private chat")
	_whisper_btn.visible = false
	chat_input = LineEdit.new()
	chat_input.placeholder_text = Lang.t("Press Enter to chat...")
	chat_input.max_length = 80
	chat_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chat_input.add_theme_font_override("font", UI.font("bold"))
	chat_input.add_theme_font_size_override("font_size", 13)
	h.add_child(chat_input)
	chat_input.text_submitted.connect(func(_t): _send_chat())
	UI.button(h, Lang.t("Send"), _send_chat, "blue", 13)

func _send_chat() -> void:
	var t := chat_input.text.strip_edges()
	chat_input.text = ""
	chat_input.release_focus()
	if t == "": return
	if t.begins_with("/w "):   # /w tên nội dung (tên có thể có dấu cách → khớp tên dài nhất)
		var rest := t.substr(3).strip_edges()
		var hit: Walker = null
		for w in walkers:
			if w != me and rest.to_lower().begins_with(w.name.to_lower() + " ") and (hit == null or w.name.length() > hit.name.length()): hit = w
		if hit == null: add_log("[i]%s[/i]" % Lang.t("No player with that name is here"))
		else: whisper(hit.name, rest.substr(hit.name.length() + 1).strip_edges())
		return
	if whisper_to != "":
		whisper(whisper_to, t)
		return
	say(me, t)
	chat_sent.emit(t)
	# người gần đó thỉnh thoảng đáp lại (máy giả lập)
	var near := walkers.filter(func(w): return w.bot and w.pos.distance_to(me.pos) < 8 * T)
	if not near.is_empty() and randf() < 0.6:
		var b: Walker = near.pick_random()
		get_tree().create_timer(randf_range(0.8, 1.8)).timeout.connect(func(): if is_instance_valid(self): say(b, LobbyScreen.BOT_LINES.pick_random()))

## bật / tắt ("") chế độ tán gẫu mật
func start_whisper(who: String) -> void:
	if who == me.name: return
	if is_blocked(who):
		add_log("[i]%s[/i]" % Lang.t("You blocked this player"))
		return
	whisper_to = who
	_whisper_btn.visible = who != ""
	_whisper_btn.text = Lang.t("To %s ✕") % who
	chat_input.placeholder_text = Lang.t("Private message...") if who != "" else Lang.t("Press Enter to chat...")
	if who != "": chat_input.grab_focus()

func is_blocked(who: String) -> bool: return profile.get("blocked", []).has(who)

## nhắn riêng: không có bong bóng trên đầu
func whisper(who: String, text: String) -> void:
	if text == "" or is_blocked(who): return
	_private_line(Lang.t("To %s") % who, who, text)
	get_tree().create_timer(randf_range(1.0, 2.2)).timeout.connect(func():
		if is_instance_valid(self) and not is_blocked(who):
			_private_line(Lang.t("From %s") % who, who, Lang.t(WHISPER_REPLIES.pick_random())))

func _private_line(label: String, who: String, text: String) -> void:
	add_log("[color=#d8b4fe][url=%s][b]%s:[/b][/url] %s[/color]" % [who, esc(label), esc(text)])

static func esc(s: String) -> String: return s.replace("[", "[lb]")

const WHISPER_REPLIES := ["Hi! What's up?", "Sure, let me think.", "Are you free for a match?", "Haha nice", "I'm looking around the market", "OK!"]

## nói: bong bóng trên đầu + một dòng trong khung chat
func say(w: Walker, text: String) -> void:
	w.say = text
	w.say_t = BUBBLE_TIME
	var who := esc(w.name) if w == me else "[url=%s]%s[/url]" % [w.name, esc(w.name)]
	add_log("[b][color=%s]%s:[/color][/b] %s" % ["#fde047" if w == me else "#7dd3fc", who, esc(text)])

## người chơi khác ở điểm wp (người đứng trước nhất), null nếu không có
func walker_at(wp: Vector2) -> Walker:
	var hit: Walker = null
	for w in walkers:
		if w != me and Rect2(w.pos + Vector2(-20, -66), Vector2(40, 84)).has_point(wp) and (hit == null or w.pos.y > hit.pos.y): hit = w
	return hit

func add_log(line: String) -> void:
	chat_lines.append(line)
	if chat_lines.size() > 60: chat_lines.pop_front()
	if chat_log != null: chat_log.text = "\n".join(chat_lines)

## nút cảm ứng giống trận: joystick (trái dưới) đi 4 hướng; nút bóng = nói chuyện với NPC gần nhất;
## vòng ô = thanh vật phẩm đã gắn ở Túi Đồ (hiện số món đang có). Vật phẩm chỉ dùng trong trận → bấm ô / ALT mở Túi Đồ.
func _build_pad() -> void:
	_pv = _HubPad.new(self)
	var holder := Control.new()   # lệch MIN_SIDE như WorldScreen → TouchPad dùng bố cục "có lề": nút sát 2 góc dưới
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.position = Vector2(TouchPad.MIN_SIDE, 0)
	add_child(holder)
	pad = TouchPad.new(_pv)
	pad.map_w = UI.sw() - TouchPad.MIN_SIDE * 2
	holder.add_child(pad)

func _pad_actions() -> void:
	var inp: Dictionary = _pv.pme.input
	if inp.is_empty(): return
	if inp.get("bomb", false):
		if near_npc >= 0: talk(near_npc)
		else: UI.toast(self, Lang.t("Walk up to an NPC and press this button to talk"))
	var slot := int(inp.get("bag", -1))
	if inp.get("ctrl", false): slot = _pv.eng.sel_slot(null)
	if slot >= 0 or inp.get("skill", false):
		var bar: Array = _pv.pme.bar
		var k: String = bar[slot] if slot >= 0 and slot < bar.size() else ""
		if k == "": UI.toast(self, Lang.t("Empty slot — open the Bag to equip items"))
		else: UI.toast(self, Lang.t("%s: items can only be used in a match") % BagItems.item_name(k))
	inp.clear()

func _build_minimap() -> void:
	var img := Image.create(HubMap.W, HubMap.H, false, Image.FORMAT_RGBA8)
	for r in HubMap.H:
		for c in HubMap.W:
			var col := map.mini_color(c, r)
			img.set_pixel(c, r, col if col.a > 0.0 else Color(HubDef.SKY))
	_mini_tex = ImageTexture.create_from_image(img)
	minimap = _Mini.new()
	minimap.hub = self
	minimap.position = Vector2(UI.cx() + 1280 - MINI_SIZE - 12, 84)   # thẳng dưới thẻ người chơi (khối giữa màn)   # dưới thẻ người chơi của thanh trên
	minimap.size = Vector2(MINI_SIZE, MINI_SIZE)
	add_child(minimap)
	minimap.setup()
	minimap.clicked.connect(toggle_map)
	_build_map_popup()

## bản đồ to giữa màn (giống popup bản đồ của WorldScreen): lăn chuột / chụm để phóng, kéo để di chuyển, bấm để đóng
func _build_map_popup() -> void:
	_map_popup = Control.new()
	_map_popup.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_map_popup.visible = false
	_map_popup.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_map_popup)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.45)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(func(e): if e is InputEventMouseButton and e.pressed: toggle_map())
	_map_popup.add_child(dim)
	var pc := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#0a2a5c")
	sb.bg_color.a = 0.97
	sb.set_corner_radius_all(14)
	sb.border_color = Color("#3b82f6")
	sb.set_border_width_all(2)
	sb.set_content_margin_all(14)
	pc.add_theme_stylebox_override("panel", sb)
	var sz := Vector2(580, 596)
	pc.position = Vector2((UI.sw() - sz.x) / 2, 116)   # nằm dưới thanh trên cùng của sảnh (logo, Siêu Thị, Túi Đồ…)
	pc.custom_minimum_size = sz
	pc.size = sz
	_map_popup.add_child(pc)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	pc.add_child(vb)
	var head := HBoxContainer.new()
	vb.add_child(head)
	var tl := Label.new()
	tl.text = Lang.t("MAP — %s") % Lang.t("Lobby")
	tl.add_theme_font_override("font", font)
	tl.add_theme_font_size_override("font_size", 20)
	tl.add_theme_color_override("font_color", Color("#fde68a"))
	tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(tl)
	UI.button(head, "✕", toggle_map, "red", 16, Vector2(40, 36))
	_big_map = _Mini.new()
	_big_map.hub = self
	_big_map.big = true
	_big_map.custom_minimum_size = Vector2(524, 524)
	vb.add_child(_big_map)
	_big_map.setup()
	_big_map.clicked.connect(toggle_map)

func toggle_map() -> void:
	_map_popup.visible = not _map_popup.visible
	if _map_popup.visible: _big_map.zoom = 1.0
	pad.visible = not _map_popup.visible
	Sfx.play("click")

# ================================================================ vòng chạy
func _process(delta: float) -> void:
	if me == null or not is_visible_in_tree(): return
	var busy := _busy()
	_pv.pme.bar = BagItems.bar_of(profile) if not profile.is_empty() else []
	if not busy:
		_pad_actions()
		_move_me(delta)
	else:
		me.moving = false
		_pv.pme.input.clear()
	for w in walkers:
		if w.bot: _bot_tick(w, delta)
		if w.say_t > 0.0:
			w.say_t -= delta
			if w.say_t <= 0.0: w.say = ""
	_chat_t -= delta
	if _chat_t <= 0.0:   # người chơi khác (máy) trò chuyện
		_chat_t = randf_range(4.0, 9.0)
		var b: Walker = walkers[1 + randi() % (walkers.size() - 1)]
		say(b, (LobbyScreen.HALL_LINES + LobbyScreen.BOT_LINES).pick_random())
	if _click_fx.z > 0.0: _click_fx.z -= delta
	_check_npc()
	cam.position = me.pos
	cam.zoom = cam.zoom.lerp(Vector2(_zoom, _zoom), minf(1.0, delta * 10.0))
	last_pos = me.pos
	ents.queue_redraw()
	_ui_t -= delta
	if _ui_t <= 0.0:
		_ui_t = 0.1
		minimap.queue_redraw()
		if _map_popup.visible: _big_map.queue_redraw()

func _busy() -> bool:
	if blocked_fn.is_valid() and blocked_fn.call(): return true
	return chat_input.has_focus() or (_map_popup != null and _map_popup.visible)

func _move_me(delta: float) -> void:
	var v := Vector2.ZERO
	if Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_A): v.x -= 1
	if Input.is_key_pressed(KEY_RIGHT) or Input.is_key_pressed(KEY_D): v.x += 1
	if Input.is_key_pressed(KEY_UP) or Input.is_key_pressed(KEY_W): v.y -= 1
	if Input.is_key_pressed(KEY_DOWN) or Input.is_key_pressed(KEY_S): v.y += 1
	match pad.dir:   # joystick cảm ứng
		"left": v = Vector2(-1, 0)
		"right": v = Vector2(1, 0)
		"up": v = Vector2(0, -1)
		"down": v = Vector2(0, 1)
	if v != Vector2.ZERO:
		me.path = PackedVector2Array()
		_talk_to = -1
		v = v.normalized() * SPEED * delta
		var moved := false
		if v.x != 0.0 and _free(me.pos + Vector2(v.x, 0)): me.pos.x += v.x; moved = true
		if v.y != 0.0 and _free(me.pos + Vector2(0, v.y)): me.pos.y += v.y; moved = true
		me.moving = moved
		me.dir = _dir_of(v)
		return
	_follow(me, SPEED, delta)

## hộp va chạm quanh chân nhân vật nằm trọn trong ô đi được
func _free(p: Vector2) -> bool:
	for q in [Vector2(-HX, -HY), Vector2(HX, -HY), Vector2(-HX, HY), Vector2(HX, HY)]:
		var w: Vector2 = p + q
		if not map.walkable(floori(w.x / T), floori(w.y / T)): return false
	return true

static func _dir_of(v: Vector2) -> String:
	if absf(v.x) > absf(v.y): return "right" if v.x > 0 else "left"
	return "down" if v.y > 0 else "up"

## đi theo đường đã tính (tâm ô) — đường do AStarGrid2D tính chỉ đi qua ô trống, chéo chỉ khi không vướng góc
func _follow(w: Walker, speed: float, delta: float) -> void:
	if w.path.is_empty():
		w.moving = false
		return
	var step := speed * delta
	while step > 0.0 and not w.path.is_empty():
		var to := w.path[0]
		var d := w.pos.distance_to(to)
		if d > 0.5: w.dir = _dir_of(to - w.pos)
		if d <= step:
			w.pos = to
			step -= d
			w.path.remove_at(0)
		else:
			w.pos += (to - w.pos) / d * step
			step = 0.0
	w.moving = not w.path.is_empty()

func path_to(w: Walker, cell: Vector2i) -> bool:
	var from := Vector2i(floori(w.pos.x / T), floori(w.pos.y / T))
	if not map.walkable(from.x, from.y) or not map.walkable(cell.x, cell.y): return false
	var p := astar.get_point_path(from, cell, true)
	if p.size() > 0: p.remove_at(0)   # ô đang đứng
	w.path = p
	return not p.is_empty() or from == cell

func _bot_tick(b: Walker, delta: float) -> void:
	if not b.path.is_empty():
		_follow(b, BOT_SPEED, delta)
		if b.path.is_empty(): b.wait = randf_range(2.0, 9.0)
		return
	b.moving = false
	b.wait -= delta
	if b.wait > 0.0: return
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var roll := rng.randf()
	var tgt: Vector2
	var cell := Vector2i(floori(b.pos.x / T), floori(b.pos.y / T))
	if roll < 0.35 and not map.npcs.is_empty():   # tới chỗ NPC một khu (như đang xem phòng)
		var n: Dictionary = map.npcs.pick_random()
		tgt = _random_open(rng, Vector2(n.c, n.r), 4.0)
	elif roll < 0.55: tgt = _random_open(rng, HubDef.CENTER, HubDef.PLAZA_R)
	else: tgt = _random_open(rng, Vector2(cell), 18.0)
	if not path_to(b, Vector2i(floori(tgt.x / T), floori(tgt.y / T))): b.wait = 1.0

func _check_npc() -> void:
	near_npc = -1
	var best := TALK_DIST * 1.25
	for k in map.npcs.size():
		var d: float = me.pos.distance_to(map.npcs[k].pos)
		if d < best: best = d; near_npc = k
	if _talk_to >= 0 and me.path.is_empty():
		var n: Dictionary = map.npcs[_talk_to]
		if me.pos.distance_to(n.pos) <= TALK_DIST:
			me.dir = _dir_of(n.pos - me.pos)
			var m: String = n.mode
			_talk_to = -1
			npc_talk.emit(m)
		else: _talk_to = -1

func talk(k: int) -> void:
	var n: Dictionary = map.npcs[k]
	if me.pos.distance_to(n.pos) <= TALK_DIST:
		me.path = PackedVector2Array()
		_talk_to = k
		return
	# ô trống cạnh NPC gần mình nhất
	var best := Vector2i(-1, -1)
	var bd := INF
	for dr in range(-2, 3):
		for dc in range(-2, 3):
			var c: int = n.c + dc; var r: int = n.r + dr
			if not map.walkable(c, r): continue
			var d := me.pos.distance_to(Vector2(c + 0.5, r + 0.5) * T) + Vector2(dc, dr).length() * T * 2.0
			if d < bd: bd = d; best = Vector2i(c, r)
	if best.x >= 0 and path_to(me, best): _talk_to = k

# ================================================================ chuột / phím
func _unhandled_input(e: InputEvent) -> void:
	if me == null or not is_visible_in_tree() or (blocked_fn.is_valid() and blocked_fn.call()): return
	if e is InputEventKey and e.pressed and not e.echo:
		if chat_input.has_focus():
			if e.keycode == KEY_ESCAPE: chat_input.release_focus(); get_viewport().set_input_as_handled()
			return
		match e.keycode:
			KEY_M: toggle_map(); get_viewport().set_input_as_handled()
			KEY_ESCAPE: if _map_popup.visible: toggle_map(); get_viewport().set_input_as_handled()
			KEY_ENTER, KEY_KP_ENTER:
				chat_input.grab_focus(); get_viewport().set_input_as_handled()
			KEY_E, KEY_SPACE:
				if near_npc >= 0: talk(near_npc); get_viewport().set_input_as_handled()
			KEY_EQUAL, KEY_KP_ADD: _zoom = clampf(_zoom + 0.15, ZOOM_MIN, ZOOM_MAX)
			KEY_MINUS, KEY_KP_SUBTRACT: _zoom = clampf(_zoom - 0.15, ZOOM_MIN, ZOOM_MAX)

func _gui_input(e: InputEvent) -> void:
	if me == null or (blocked_fn.is_valid() and blocked_fn.call()): return
	if e is InputEventMouseButton and e.pressed:
		if chat_input.has_focus(): chat_input.release_focus()
		match e.button_index:
			MOUSE_BUTTON_WHEEL_UP: _zoom = clampf(_zoom + 0.1, ZOOM_MIN, ZOOM_MAX)
			MOUSE_BUTTON_WHEEL_DOWN: _zoom = clampf(_zoom - 0.1, ZOOM_MIN, ZOOM_MAX)
			MOUSE_BUTTON_LEFT: _click(vp.get_canvas_transform().affine_inverse() * e.position, e.position)
		accept_event()

func _click(wp: Vector2, at: Vector2) -> void:
	var who := walker_at(wp)
	for k in map.npcs.size():   # bấm trúng NPC → đi tới rồi nói chuyện
		var n: Dictionary = map.npcs[k]
		if Rect2(n.pos + Vector2(-26, -78), Vector2(52, 96)).has_point(wp) and (who == null or who.pos.y <= n.pos.y):
			talk(k)
			return
	if who != null:   # bấm trúng người chơi → menu, không đi tới đó
		player_clicked.emit(who, at)
		return
	go_to(Vector2i(floori(wp.x / T), floori(wp.y / T)))

## đi tới ô (bấm chuột / bản đồ nhỏ); ô bị chặn thì tìm ô trống gần nhất
func go_to(cell: Vector2i) -> void:
	_talk_to = -1
	var target := cell
	if not map.walkable(cell.x, cell.y):
		var bd := INF
		target = Vector2i(-1, -1)
		for dr in range(-3, 4):
			for dc in range(-3, 4):
				if map.walkable(cell.x + dc, cell.y + dr) and Vector2(dc, dr).length() < bd:
					bd = Vector2(dc, dr).length(); target = Vector2i(cell.x + dc, cell.y + dr)
		if target.x < 0: return
	if path_to(me, target): _click_fx = Vector3((target.x + 0.5) * T, (target.y + 0.5) * T, 0.6)

func view_cells() -> Rect2:
	var half := Vector2(vp.size) / cam.zoom / 2.0
	var c := cam.get_screen_center_position()
	return Rect2((c - half) / T, half * 2.0 / T)

# ================================================================ vẽ
func sprite_of(ref_i: int) -> Array:
	if _sprite.has(ref_i): return _sprite[ref_i]
	var parts := map.refs[ref_i].split("/")
	var set_path := "map/" + parts[0]
	var sp := OrigArt.sprite(set_path, parts[1])
	var out := []
	if not sp.is_empty(): out = [set_path, parts[1], OrigArt.seq_frame(sp.def, 0.0) if sp.has("def") else 0]
	else: push_warning("HubScreen: thiếu ảnh " + map.refs[ref_i])
	_sprite[ref_i] = out
	return out

func draw_ref(ci: CanvasItem, ref_i: int, pos: Vector2, fallback: Color) -> void:
	var s := sprite_of(ref_i)
	if s.is_empty() or not OrigArt.draw(ci, s[0], s[1], s[2], pos): ci.draw_rect(Rect2(pos, Vector2(T, T)), fallback)

func draw_text(ci: CanvasItem, p: Vector2, text: String, size: int, col: Color, outline := Color(0, 0, 0, 0.85), w := 4) -> void:
	var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var at := p - Vector2(tw / 2, 0)
	ci.draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, w, outline)
	ci.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)

## bộ chuyển cho TouchPad (viết cho MatchView: đọc view.me(), view.eng, view.alt_board, view.hud…)
class _HubPad:
	const ITEM_IMG := MatchView.ITEM_IMG
	var hub: HubScreen
	var paused: bool:
		get: return not hub.is_visible_in_tree() or hub._busy()
	var eng: _HubEng
	var hud := Control.new()
	var alt_board := {"open": false}
	var pme := {"input": {}, "bar": [], "zombie": false, "remote_bombs": false}
	var _tex := {}
	func _init(h: HubScreen) -> void:
		hub = h
		hud.visible = false
		eng = _HubEng.new(self)
	func me() -> Dictionary: return pme
	func tex(path: String) -> Texture2D:
		if not _tex.has(path): _tex[path] = load(MatchView.A + path) if ResourceLoader.exists(MatchView.A + path) else null
		return _tex[path]
	func count(k: String) -> int: return int(hub.profile.get("stock", {}).get(k, 0)) if k != "" else 0
	# bảng vật phẩm (Alt) của trận không dùng ở sảnh: ALT / đè giữ ô vàng → mở Túi Đồ
	func alt_toggle() -> void: hub.bag_requested.emit()
	func alt_open_at(_c: Vector2) -> void: hub.bag_requested.emit()
	func alt_close() -> void: pass
	func alt_pick(_use: bool) -> void: pass
	func alt_touch(_p: Vector2) -> void: pass
	func alt_hover(_p: Vector2) -> int: return -1

class _HubEng:
	var pv
	var phase := "lobby"
	var mode := {"id": "lobby"}
	func _init(p) -> void: pv = p
	## ô vàng = ô đầu tiên còn món
	func sel_slot(_p) -> int:
		var bar: Array = pv.pme.bar
		for i in mini(bar.size(), BagItems.BAR_SIZE):
			if pv.count(bar[i]) > 0: return i
		return 0
	func bag_count(_p, k: String) -> int: return pv.count(k)

class _SkyBg:
	extends Control
	func _draw() -> void:
		var top := Color("#5bc0f5"); var bot := Color("#c9ecfb")
		for i in 24:
			draw_rect(Rect2(0, size.y * i / 24.0, size.x, size.y / 24.0 + 1), top.lerp(bot, i / 23.0))

class _Chunk:
	extends Node2D
	var hub: HubScreen
	var cx := 0
	var cy := 0

	func _draw() -> void:
		var m := hub.map
		var c0 := cx * HubDef.CHUNK; var r0 := cy * HubDef.CHUNK
		for r in range(r0, mini(r0 + HubDef.CHUNK, HubMap.H)):
			for c in range(c0, mini(c0 + HubDef.CHUNK, HubMap.W)):
				var i := r * HubMap.W + c
				var pos := Vector2((c - c0) * T, (r - r0) * T)
				if m.kind[i] != HubDef.VOID:
					hub.draw_ref(self, m.floor_ref[i], pos, Color("#5fbf3f"))
					continue
				# vách đảo nổi: 2 ô dưới mép đất, thác nước ở vài cột
				var up1 := r > 0 and m.kind[i - HubMap.W] != HubDef.VOID
				var up2 := r > 1 and m.kind[i - HubMap.W * 2] != HubDef.VOID and not up1
				if up1 or up2:
					var top := Color(HubDef.CLIFF) if up1 else Color(HubDef.CLIFF_DARK)
					draw_rect(Rect2(pos, Vector2(T, T)), top)
					if up1: draw_rect(Rect2(pos + Vector2(0, T * 0.7), Vector2(T, T * 0.3)), Color(HubDef.CLIFF_DARK))
					else: draw_colored_polygon(PackedVector2Array([pos, pos + Vector2(T, 0), pos + Vector2(T * 0.7, T), pos + Vector2(T * 0.3, T)]), Color(HubDef.CLIFF_DARK).darkened(0.2))
				if m.falls.has(c):
					var land := r
					while land > 0 and m.kind[land * HubMap.W + c] == HubDef.VOID: land -= 1
					var dist := r - land
					if dist >= 1 and dist <= 7:
						var a := 0.9 - dist * 0.11
						draw_rect(Rect2(pos + Vector2(6, 0), Vector2(T - 12, T)), Color(0.85, 0.96, 1.0, a))
						draw_rect(Rect2(pos + Vector2(12, 0), Vector2(4, T)), Color(1, 1, 1, a))

class _Ents:
	extends Node2D
	var hub: HubScreen

	func _draw() -> void:
		var h := hub
		var m := h.map
		var now := float(Time.get_ticks_msec())
		var v := h.view_cells().grow(2)
		var c0 := maxi(0, int(v.position.x)); var r0 := maxi(0, int(v.position.y))
		var c1 := mini(HubMap.W - 1, int(v.end.x)); var r1 := mini(HubMap.H - 1, int(v.end.y) + 2)
		var dl: Array = []
		for r in range(r0, r1 + 1):
			for c in range(c0, c1 + 1):
				var i := r * HubMap.W + c
				if m.kind[i] == HubDef.SOLID and m.block_ref[i] >= 0: dl.append([r * T + T * 0.5, 0, i, c, r])
		var pv := v.grow(4)
		for p in m.props:
			if pv.has_point(Vector2(p.c, p.r)): dl.append([p.r * T + T * 0.5, 1, p])
		for b in m.bombs:
			if pv.has_point(b / T): dl.append([b.y + T * 0.5, 4, b])
		var pr := Rect2(v.position * T, v.size * T)
		for w in h.walkers:
			if pr.has_point(w.pos): dl.append([w.pos.y, 2, w])
		for k in m.npcs.size():
			if pr.has_point(m.npcs[k].pos): dl.append([m.npcs[k].pos.y, 3, k])
		dl.sort_custom(func(a, b): return a[0] < b[0])
		if h._click_fx.z > 0.0:   # vòng chỗ bấm
			var k := h._click_fx.z / 0.6
			draw_arc(Vector2(h._click_fx.x, h._click_fx.y), 8.0 + 10.0 * (1.0 - k), 0, TAU, 24, Color(1, 1, 0.4, k), 3.0)
		for d in dl:
			match d[1]:
				0: h.draw_ref(self, m.block_ref[d[2]], Vector2(d[3] * T, d[4] * T), Color("#777"))
				1:
					var p: Dictionary = d[2]
					h.draw_ref(self, p.i, Vector2(p.c * T, p.r * T), Color("#2f7d32"))
				2: _walker(d[2], now)
				3: _npc(d[2], now)
				4:
					var bp: Vector2 = d[2]
					OrigArt.draw(self, "fx", "Shadow/Shadow", 0, bp, Color(1, 1, 1, 0.35))
					if not OrigArt.draw_bomb(self, "", now / 1000.0 + bp.x * 0.01, bp): draw_circle(bp + Vector2(T / 2, T / 2), 14, Color("#2563eb"))
		# chữ đè lên trên mọi thứ: tên, bảng tên khu, bong bóng chat
		for k in HubDef.ZONES.size(): _zone_sign(k, pr.grow(T * 6))
		for k in m.npcs.size():
			if pr.has_point(m.npcs[k].pos): _npc_tag(k, now)
		for w in h.walkers:
			if pr.has_point(w.pos): _name(w)
		for w in h.walkers:
			if w.say != "" and pr.has_point(w.pos): _bubble(w.pos + Vector2(0, -88), w.say, w.say_t)

	func _walker(w: HubScreen.Walker, now: float) -> void:
		OrigArt.draw(self, "fx", "Shadow/Shadow", 0, w.pos - Vector2(T / 2, T / 2), Color(1, 1, 1, 0.35))
		CharArt.draw_outfitted(self, Transform2D(0, w.pos + Vector2(0, -6)), w.char_id, w.outfit, now,
			{"dir": w.dir, "moving": w.moving, "state": "ALIVE", "dh": 60.0, "team": 1, "now": now})
		if w == hub.me:   # mũi tên chỉ nhân vật của mình
			var y := -76.0 + sin(now / 220.0) * 3.0
			draw_colored_polygon(PackedVector2Array([w.pos + Vector2(-7, y), w.pos + Vector2(7, y), w.pos + Vector2(0, y + 9)]), Color("#facc15"))

	func _npc(k: int, now: float) -> void:
		var n: Dictionary = hub.map.npcs[k]
		var pos: Vector2 = n.pos
		var d := hub.me.pos - pos
		var look := d.length() < 5.0 * T
		var dir := HubScreen._dir_of(d) if look else "down"
		var zombie: bool = n.char == "zombie"
		OrigArt.draw(self, "fx", "Shadow/Shadow", 0, pos - Vector2(T / 2, T / 2), Color(1, 1, 1, 0.4))
		# vòng sáng màu khu dưới chân NPC
		var col := HubDef.npc_color(n)
		var pulse := 0.5 + 0.5 * sin(now / 300.0)
		draw_arc(pos + Vector2(0, 14), 22, 0, TAU, 32, Color(col, 0.35 + 0.3 * pulse), 3.0)
		CharArt.draw_outfitted(self, Transform2D(0, pos + Vector2(0, -6)), "bazzi" if zombie else n.char, {}, now,
			{"dir": dir, "moving": false, "state": "ALIVE", "dh": 64.0, "team": 1, "now": now, "zombie": zombie})

	func _npc_tag(k: int, now: float) -> void:
		var h := hub
		var n: Dictionary = h.map.npcs[k]
		var zcol := HubDef.npc_color(n)
		var pos: Vector2 = n.pos
		var name := Lang.t(n.name)
		var tw := h.font.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
		var r := Rect2(pos + Vector2(-tw / 2 - 9, -96), Vector2(tw + 18, 22))
		var sb := StyleBoxFlat.new()
		sb.bg_color = zcol.darkened(0.25)
		sb.set_corner_radius_all(11)
		sb.border_color = Color(1, 1, 1, 0.9)
		sb.set_border_width_all(2)
		draw_style_box(sb, r)
		h.draw_text(self, pos + Vector2(0, -80), name, 13, Color.WHITE, Color(0, 0, 0, 0.6), 3)
		# dấu "!" nhảy trên đầu: NPC có việc
		var by := -112.0 + sin(now / 200.0) * 4.0
		draw_circle(pos + Vector2(0, by), 11, Color("#facc15"))
		draw_arc(pos + Vector2(0, by), 11, 0, TAU, 20, Color("#7a3a00"), 2.0)
		h.draw_text(self, pos + Vector2(0, by + 6), "!", 17, Color("#7a3a00"), Color(0, 0, 0, 0), 0)
		if k == h.near_npc:   # gợi ý phím
			var hint := Lang.t("[E] Talk")
			var hw := h.font.get_string_size(hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
			var hr := Rect2(pos + Vector2(-hw / 2 - 10, 26), Vector2(hw + 20, 24))
			var hs := StyleBoxFlat.new()
			hs.bg_color = Color(0.03, 0.12, 0.27, 0.85)
			hs.set_corner_radius_all(12)
			draw_style_box(hs, hr)
			h.draw_text(self, pos + Vector2(0, 43), hint, 14, Color("#fde047"), Color(0, 0, 0, 0), 0)

	## bảng tên khu (như ảnh mẫu): viên thuốc màu khu, viền trắng, biểu tượng + tên chế độ
	func _zone_sign(k: int, area: Rect2) -> void:
		var h := hub
		var z: Dictionary = HubDef.ZONES[k]
		var zc := HubDef.zone_center(k)
		var to_c := (HubDef.CENTER - zc).normalized()
		# đặt bảng ở giữa khu, lệch về phía xa quảng trường (đứng ở cửa khu là thấy)
		var p := (zc - to_c * 5.5) * T
		if not area.has_point(p): return
		var m := Modes.mode_by_id(z.mode)
		var title: String = m.short
		var fs := 26
		var tw := h.font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var r := Rect2(p + Vector2(-tw / 2 - 34, -24), Vector2(tw + 62, 46))
		h._tag_sb.bg_color = Color(z.color)
		draw_style_box(h._tag_sb, r)
		draw_circle(r.position + Vector2(22, 23), 15, Color(1, 1, 1, 0.92))
		var tex: Texture2D = Shop.tex(m.emblem) if m.emblem != "" else null
		if tex != null: draw_texture_rect(tex, Rect2(r.position + Vector2(9, 10), Vector2(26, 26)), false)
		else: h.draw_text(self, r.position + Vector2(22, 31), m.icon, 18, Color.WHITE, Color(0, 0, 0, 0), 0)
		h.draw_text(self, Vector2(r.position.x + 40 + tw / 2, r.position.y + 33), title, fs, Color.WHITE, Color(z.color).darkened(0.55), 6)

	func _name(w: HubScreen.Walker) -> void:
		var col := Color("#fde047") if w == hub.me else Color.WHITE
		hub.draw_text(self, w.pos + Vector2(0, 34), w.name, 12, col, Color(0.04, 0.16, 0.33, 0.9), 4)

	func _bubble(at: Vector2, text: String, t: float) -> void:
		var h := hub
		var s := text if text.length() <= 34 else text.substr(0, 33) + "…"
		var tw := h.font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
		var r := Rect2(at + Vector2(-tw / 2 - 10, -26), Vector2(tw + 20, 28))
		var a := clampf(t / 0.4, 0.0, 1.0)
		h._bubble_sb.bg_color = Color(1, 1, 1, 0.95 * a)
		h._bubble_sb.border_color = Color(0.04, 0.23, 0.48, a)
		draw_style_box(h._bubble_sb, r)
		draw_colored_polygon(PackedVector2Array([at + Vector2(-6, 1), at + Vector2(6, 1), at + Vector2(0, 9)]), Color(1, 1, 1, 0.95 * a))
		h.draw_text(self, at + Vector2(0, -7), s, 13, Color(0.08, 0.1, 0.2, a), Color(0, 0, 0, 0), 0)

## bản đồ nhỏ — cùng giao diện & tỉ lệ với WorldMinimap (Đại Chiến): khung vuông nền tối viền trắng,
## chỉ hiện vùng quanh mình với cùng số điểm ảnh / ô như bản đồ Đại Chiến (~62 ô ngang trong khung 150 px),
## chấm viền đen (mình trắng, người khác xanh, NPC khu vàng). Bấm → bản đồ to (big): lăn / chụm phóng, kéo di chuyển, bấm đóng.
class _Mini:
	extends Control
	signal clicked
	var hub: HubScreen
	var big := false
	## Đại Chiến: 500 ô / ZOOM_SMALL 8 = 62,5 ô trong khung → sảnh 150 ô hiện cùng 62,5 ô
	const CELLS_SMALL := float(WorldDef.W) / WorldMinimap.ZOOM_SMALL
	const ZOOM_MAX_BIG := 6.0     # bản đồ to: tới 25 ô ngang (như Đại Chiến)
	const WHEEL_STEP := 1.2
	const TAP_MOVE := 10.0
	var zoom := 1.0
	var focus := Vector2(HubMap.W, HubMap.H) / 2.0
	var _touches := {}
	var _pinch_d := 0.0
	var _press_at := Vector2.ZERO
	var _pressed := false
	var _gestured := false

	func setup() -> void:
		zoom = 1.0 if big else HubMap.W / CELLS_SMALL
		mouse_filter = Control.MOUSE_FILTER_STOP
		clip_contents = true
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	func zoom_max() -> float: return ZOOM_MAX_BIG if big else HubMap.W / CELLS_SMALL
	func zoom_min() -> float: return 1.0 if big else HubMap.W / CELLS_SMALL

	func src_rect() -> Rect2:
		var full := Vector2(HubMap.W, HubMap.H)
		var sz := full / zoom
		var f := focus if big else hub.me.pos / HubDef.T
		return Rect2((f - sz / 2.0).clamp(Vector2.ZERO, full - sz), sz)

	func zoom_at(z: float, at: Vector2) -> void:
		var src := src_rect()
		var under := src.position + at / size * src.size
		zoom = clampf(z, zoom_min(), zoom_max())
		var full := Vector2(HubMap.W, HubMap.H)
		var sz := full / zoom
		focus = (under - at / size * sz + sz / 2.0).clamp(sz / 2.0, full - sz / 2.0)
		queue_redraw()

	func _pan(px: Vector2) -> void:
		var full := Vector2(HubMap.W, HubMap.H)
		var sz := full / zoom
		focus = (src_rect().get_center() - px / size * sz).clamp(sz / 2.0, full - sz / 2.0)
		queue_redraw()

	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseButton:
			if e.device == InputEvent.DEVICE_ID_EMULATION: return
			if e.pressed and big and (e.button_index == MOUSE_BUTTON_WHEEL_UP or e.button_index == MOUSE_BUTTON_WHEEL_DOWN):
				var f: float = e.factor if e.factor > 0.0 else 1.0
				var step := pow(WHEEL_STEP, f)
				zoom_at(zoom * step if e.button_index == MOUSE_BUTTON_WHEEL_UP else zoom / step, e.position)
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
		elif e is InputEventMagnifyGesture and big:
			zoom_at(zoom * e.factor, e.position)
			accept_event()

	func _input(e: InputEvent) -> void:
		if not is_visible_in_tree(): return
		if e is InputEventScreenTouch:
			var lp: Vector2 = get_global_transform_with_canvas().affine_inverse() * e.position
			if e.pressed:
				if _touches.is_empty() and not Rect2(Vector2.ZERO, size).has_point(lp): return
				if _touches.is_empty(): _gestured = false; _press_at = lp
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
			if _touches.size() >= 2 and big:
				var d := _pinch_dist()
				if _pinch_d > 4.0 and d > 4.0:
					var tv: Array = _touches.values()
					zoom_at(zoom * d / _pinch_d, (tv[0] + tv[1]) / 2.0)
					_pan((lp2 - old) / 2.0)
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

	func _draw() -> void:
		var h := hub
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(r, Color(0.05, 0.1, 0.2, 0.75))
		var src := src_rect()
		var k := size / src.size
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST if zoom > 1.5 else CanvasItem.TEXTURE_FILTER_PARENT_NODE
		draw_set_transform(-src.position * k)
		draw_texture_rect(h._mini_tex, Rect2(Vector2.ZERO, Vector2(HubMap.W, HubMap.H) * k), false)
		var dot := 2.0 if big else 1.0
		var font := ThemeDB.fallback_font
		for n in h.map.npcs:   # NPC khu = mốc (như công trình trên bản đồ Đại Chiến)
			var lp: Vector2 = n.pos / HubDef.T * k
			draw_circle(lp, 3.2 * dot, Color.BLACK)
			draw_circle(lp, 2.5 * dot, HubDef.npc_color(n).lightened(0.25))
			if big:
				var nm: String = Lang.t(n.title) if n.zone < 0 else n.title
				draw_string_outline(font, lp + Vector2(8, 5), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 4, Color(0, 0, 0, 0.8))
				draw_string(font, lp + Vector2(8, 5), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("#fef3c7"))
		var v := h.view_cells()
		draw_rect(Rect2(v.position * k, v.size * k), Color(1, 1, 1, 0.9), false, 1.0)
		for w in h.walkers:
			if w == h.me: continue
			var pos: Vector2 = w.pos / HubDef.T * k
			draw_circle(pos, 3.2 * dot, Color.BLACK)
			draw_circle(pos, 2.4 * dot, Color("#38bdf8"))
		var mp: Vector2 = h.me.pos / HubDef.T * k
		draw_circle(mp, 4.5 * dot, Color.BLACK)
		draw_circle(mp, 3.4 * dot, Color.WHITE)
		draw_set_transform(Vector2.ZERO)
		draw_rect(r, Color(1, 1, 1, 0.6), false, 2.0)
		if big and zoom > 1.01:
			var zt := "x%.1f" % zoom
			draw_string_outline(font, Vector2(6, size.y - 6), zt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, 3, Color(0, 0, 0, 0.8))
			draw_string(font, Vector2(6, size.y - 6), zt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.WHITE)

## Màn hình đổi cỡ: HUD bám mép / giữa màn theo bề rộng mới
func _notification(what: int) -> void:
	if what != NOTIFICATION_RESIZED or minimap == null: return
	chat_box.position.x = (UI.sw() - chat_box.size.x) / 2
	minimap.position.x = UI.cx() + 1280 - MINI_SIZE - 12
	if pad != null: pad.map_w = UI.sw() - TouchPad.MIN_SIDE * 2
