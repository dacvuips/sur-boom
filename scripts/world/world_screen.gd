class_name WorldScreen
extends Control
## Màn chơi bản đồ lớn (Đấu Trường và các chế độ sau này).
## Tối ưu vẽ cho bản đồ 500×500:
##  • thế giới nằm trong SubViewport riêng → Camera2D đi theo nhân vật không kéo lệch giao diện (HUD)
##  • bản đồ chia chunk 16×16 ô; CHỈ chunk trong khung camera (+1 vòng đệm) mới có Node; ra khỏi tầm thì trả về kho (pool)
##  • mỗi chunk vẽ nền/khối MỘT lần (Godot giữ sẵn lệnh vẽ); chỉ vẽ lại khi ô trong chunk đổi (hộp vỡ)
##  • người, bóng, tia nước, vật phẩm: chỉ vẽ cái nằm trong khung camera
##  • mô phỏng 30 Hz cố định, vẽ nội suy → mượt ở mọi tốc độ khung hình

signal exit_requested
signal restart_requested
signal bag_used(key: String)                 # dùng 1 món túi đồ → main trừ trong kho
signal bag_gained(key: String)               # nhặt 1 món túi đồ dưới sàn → main cộng vào kho
signal coins_collected(b: int, s: int, g: int)
signal rp_earned(delta: int)                    # Siêu Cấp: hết trận → main cộng/trừ RP hồ sơ   # rời bản đồ → main cộng xu nhặt được vào ví

const T := WorldDef.T
const CHUNK := WorldDef.CHUNK
const CPX := CHUNK * T                  # cỡ chunk (px)
const FIRE_DIR := {"left": 0, "up": 1, "right": 2, "down": 3}
const FIRE_FADE := [76, 80, 84, 88, 92, 96]
const FIRE_LIVE := 0.72
const ITEM_ORIG := MatchView.ITEM_ORIG
const ITEM_IMG := MatchView.ITEM_IMG          # TouchPad đọc view.ITEM_IMG
const COIN_KIND := MatchView.COIN_KIND
const ORIG_SHIP := MatchView.ORIG_SHIP
const MOUNT_SPR := MatchView.MOUNT_SPR
const BUBBLE_FRAME := 4.0 / OrigArt.TPS
const SOUND := {"place": "place", "explode": "explode", "item": "pickup", "trapped": "trapped", "pop": "pop", "rescue": "rescue"}
## nhặt món có tác dụng đặc biệt → dòng hướng dẫn (dùng chung với MatchView)
const ITEM_TIP := {
	"punch": "🥊 Punch Glove: stand on a balloon and press Space to throw it over walls",
	"ghost": "👻 Ghost: you are invisible for 8 seconds (your mount still shows)",
	"green_devil": "😈 Green Devil: your controls are reversed for 8 seconds!",
}
const ZOOM_MIN := 0.6
const ZOOM_MAX := 1.6

var host: WorldHost
var manager: WorldManager
var inst: WorldManager.WorldInstance
var sim: WorldSim
var me: WPlayer
var debug_cells := Rect2i()   # bài test: khung đỏ quanh ô để so vị trí vật phẩm
var font: Font

var vp: SubViewport
var world: Node2D
var cam: Camera2D
var floor_root: Node2D
var block_root: Node2D
var ents: Node2D
var minimap: WorldMinimap

var _alpha := 1.0
var _chunks := {}          # chunk -> [floor_node, block_node]
var _pool: Array = []
var _sprite_cache := {}    # "Tilexx/Tên" -> [set_path, name, frame] hoặc []
var _zoom := 1.0

# HUD
var _lbl_time: Label
var _lbl_stats: Label
var _lbl_feed: Label
var _top_row: Control
var _board_popup: Control      # bảng xếp hạng (bấm nút 🏆)
var _board_rows: VBoxContainer
var _settings_popup: Control   # ⚙: chỉnh zoom (cho điện thoại)
var _zoom_slider: HSlider
var _map_popup: Control        # bấm bản đồ nhỏ → bản đồ to giữa màn
var _big_map: WorldMinimap
var pad: TouchPad              # joystick + nút bóng + ô vật phẩm (giống trận thường)
var _tex := {}
var _coins0 := [0, 0, 0]
var trails := []        # dấu vệt sàn (FloorEffect) đang mờ dần {pid, bid, dir, pos, t, frame}
var _trail_run := {}    # id → {cell, n}
var pets := {}          # id → {pid, p, pos, dir, moving, trail}
const PET_FOLLOW := 30.0
const PET_SPEED := 420.0
var _pv: _PadView             # bộ chuyển: TouchPad viết cho MatchView, đọc view.me()/eng/hud…
var _lbl_center: Label
var _alert: Control    # viền cảnh báo nhấp nháy quanh màn (Bom Hẹn Giờ: mình đang cầm bom)

class _Alert:
	extends Control
	var screen: WorldScreen
	func _process(_d: float) -> void: queue_redraw()
	func _draw() -> void:
		if screen.sim == null: return
		var c: Color = screen.sim.mode.hud_alert(screen.me)
		if c.a <= 0.0: return
		var k := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 110.0)
		for i in 6:
			var w := 4.0 + i * 5.0
			draw_rect(Rect2(Vector2(w / 2, w / 2), size - Vector2(w, w)), Color(c.r, c.g, c.b, c.a * (0.55 - i * 0.08) * (0.5 + 0.5 * k)), false, 5.0)
## thanh kỹ năng (Anh Hùng): 3 ô E/R/T giữa đáy màn, bấm chuột được; ẩn với chế độ không có skill_bar
class _Skills:
	extends Control
	var screen: WorldScreen
	const BOX := 76.0
	const GAP := 10.0
	func _process(_d: float) -> void:
		visible = screen.sim != null and screen.sim.mode.has_method("skill_bar")
		if visible: queue_redraw()
	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			var k := int(e.position.x / (BOX + GAP))
			if k >= 0 and k < 3: screen.me.in_skill = k + 1
			accept_event()
	func _draw() -> void:
		if screen.sim == null or not screen.sim.mode.has_method("skill_bar"): return
		var bar: Array = screen.sim.mode.skill_bar(screen.me)
		var f := screen.font
		for k in bar.size():
			var s: Dictionary = bar[k]
			var r := Rect2(k * (BOX + GAP), 0, BOX, BOX)
			draw_rect(r, Color(0.04, 0.1, 0.25, 0.85))
			if s.locked:
				draw_rect(r, Color(0, 0, 0, 0.55))
				draw_string(f, r.position + Vector2(0, 46), "🔒 Lv.%d" % s.lv, HORIZONTAL_ALIGNMENT_CENTER, BOX, 15, Color(0.7, 0.7, 0.75))
			elif s.cd > 0.0:
				var h: float = BOX * s.cd / maxf(0.1, s.max)
				draw_rect(Rect2(r.position.x, r.end.y - h, BOX, h), Color(0, 0, 0, 0.55))
				draw_string(f, r.position + Vector2(0, 48), "%.0f" % ceilf(s.cd), HORIZONTAL_ALIGNMENT_CENTER, BOX, 24, Color.WHITE)
			draw_rect(r, Color("#facc15") if not s.locked and s.cd <= 0.0 else Color("#3b6fb6"), false, 3.0)
			draw_string_outline(f, r.position + Vector2(6, 20), s.key, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, 4, Color.BLACK)
			draw_string(f, r.position + Vector2(6, 20), s.key, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color("#facc15"))
			draw_string_outline(f, r.position + Vector2(0, BOX - 6), s.name, HORIZONTAL_ALIGNMENT_CENTER, BOX, 11, 3, Color.BLACK)
			draw_string(f, r.position + Vector2(0, BOX - 6), s.name, HORIZONTAL_ALIGNMENT_CENTER, BOX, 11, Color.WHITE)
var _skills: Control
var _end_panel: Control
var _feed: Array = []
var _hud_t := 0.0
var _fps_frames := 0
var _fps_t := 0.0
var _fps := 0

## cfg: {mode: "arena", players: [{name, char, outfit, bot}] (nhóm trên máy này = 1 đội), seed}
## host: WorldHost chạy nền mọi bản đồ (bản đồ luôn tồn tại, màn này chỉ "ghé vào" một bản đồ)
func setup(cfg: Dictionary, f: Font, h: WorldHost) -> void:
	font = f
	host = h
	manager = host.manager
	var party: Array = cfg.get("players", [{"name": Lang.t("You"), "char": ""}])
	inst = manager.join(cfg.get("mode", "arena"), party, {"seed": cfg.get("seed", 0), "map": cfg.get("map", 0)})
	if inst == null:
		push_warning(Lang.t("All %d maps are full") % WorldDef.MAX_INSTANCES)
		return
	sim = inst.sim
	_pv = _PadView.new(self)
	inst.set_meta("viewed", true)
	sim.events.clear()
	for p in sim.players:
		if not p.bot and p.local_slot == 0: me = p
	if me == null: me = sim.players[0]
	_coins0 = [me.coin_b, me.coin_s, me.coin_g]
	_build()

func _build() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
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
	var sky_bg := ColorRect.new()
	sky_bg.color = Color(WorldDef.SKY)
	sky_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sky.add_child(sky_bg)
	world = Node2D.new()
	vp.add_child(world)
	floor_root = Node2D.new()
	world.add_child(floor_root)
	block_root = Node2D.new()
	block_root.y_sort_enabled = true     # chunk hàng dưới vẽ sau → khối cao đè đúng lên hàng trên
	world.add_child(block_root)
	ents = _Ents.new()
	ents.screen = self
	world.add_child(ents)
	cam = Camera2D.new()
	cam.limit_left = 0
	cam.limit_top = -int(T * 2)
	cam.limit_right = int(WorldDef.W * T)
	cam.limit_bottom = int(WorldDef.H * T)
	cam.position_smoothing_enabled = true
	cam.position_smoothing_speed = 9.0
	world.add_child(cam)
	cam.position = Vector2(me.x, me.y)
	cam.reset_smoothing()
	_build_hud()

# ================================================================ vòng chạy
func _process(delta: float) -> void:
	if sim == null: return
	# mô phỏng do WorldHost chạy nền; ở đây chỉ ghi phím + đọc sự kiện + vẽ
	_read_input()
	_handle_events()
	if _pv.layer != null and is_instance_valid(_pv.layer): _pv.layer.queue_redraw()
	_alpha = host.alpha
	if me.state != WPlayer.DEAD: cam.position = lerp_pos(me)
	elif me.respawn_t <= 0.0:   # bị loại / chờ vòng sau: camera theo đồng đội còn sống, không có thì người gần nhất
		var tg := _spectate_target()
		if tg != null: cam.position = lerp_pos(tg)
	cam.zoom = cam.zoom.lerp(Vector2(_zoom, _zoom), minf(1.0, delta * 10.0))
	_stream_chunks()
	_update_trails(delta)
	_update_pets(delta)
	ents.queue_redraw()
	_fps_frames += 1
	_fps_t += delta
	if _fps_t >= 0.5:
		_fps = int(_fps_frames / _fps_t)
		_fps_frames = 0
		_fps_t = 0.0
	_hud_t -= delta
	if _hud_t <= 0.0:
		_hud_t = 0.2
		_update_hud()

# ================================================================ vệt chạy gốc + thú cưng (giống MatchView, chỉ người trong khung)
func trail_of(p: WPlayer) -> String:
	if p.state != WPlayer.ALIVE or not p.moving or sim.phase == "countdown" or p.mount != "": return ""
	var bid := Shop.blur_of(p.outfit)
	if bid == "": return ""
	if not OrigArt.blur_is_floor(bid) and p.speed < OrigArt.BLUR_MIN_SPEED and p.potion_t <= 0.0: return ""
	return bid

func _near_view(p: WPlayer, v: Rect2) -> bool:
	return v.has_point(Vector2(p.x, p.y) / T) and not sim.hidden_from(me, p)

func _update_trails(delta: float) -> void:
	for i in range(trails.size() - 1, -1, -1):
		trails[i].t += delta
		if trails[i].t >= OrigArt.FLOOR_LIFE: trails.remove_at(i)
	var v := _view_cells().grow(3)
	for p in sim.players:
		if not _near_view(p, v): _trail_run.erase(p.id); continue
		var o := lerp_pos(p)
		var cell := Vector2i(roundi(o.x / T), roundi(o.y / T))
		var r: Dictionary = _trail_run.get(p.id, {"cell": cell, "n": 0})
		var bid := trail_of(p)
		if bid != "" and OrigArt.blur_is_floor(bid) and cell != r.cell:
			var mine := 0
			for m in trails:
				if m.pid == p.id: mine += 1
			if mine < OrigArt.FLOOR_MAX:
				trails.append({"pid": p.id, "bid": bid, "dir": CharArt.ORIG_DIR.get(p.dir, "Down"), "pos": o, "t": 0.0, "frame": r.n})
				r.n += 1
		r.cell = cell
		_trail_run[p.id] = r

func _update_pets(delta: float) -> void:
	var v := _view_cells().grow(4)
	var seen := {}
	for p in sim.players:
		var pid := Shop.pet_of(p.outfit)
		if pid == "" or not _near_view(p, v): continue
		seen[p.id] = true
		var o := lerp_pos(p)
		if not pets.has(p.id) or pets[p.id].pid != pid:
			pets[p.id] = {"pid": pid, "p": p, "pos": o + Vector2(-PET_FOLLOW, 0), "dir": "down", "moving": false, "trail": [o]}
		var s: Dictionary = pets[p.id]
		var tr: Array = s.trail
		if s.pos.distance_to(o) > 150: s.pos = o; tr.clear(); tr.append(o)
		if tr.is_empty() or o.distance_to(tr.back()) > 2.0:
			tr.append(o)
			if tr.size() > 120: tr.pop_front()
		var target: Vector2 = tr[0]
		var acc := 0.0
		for i in range(tr.size() - 1, 0, -1):
			acc += tr[i].distance_to(tr[i - 1])
			if acc >= PET_FOLLOW: target = tr[i - 1]; break
		var np: Vector2 = s.pos.move_toward(target, PET_SPEED * delta)
		var mv: Vector2 = np - s.pos
		s.moving = mv.length() > 0.2
		if s.moving: s.dir = ("right" if mv.x > 0 else "left") if absf(mv.x) > absf(mv.y) else ("down" if mv.y > 0 else "up")
		s.pos = np
	for k in pets.keys():
		if not seen.has(k): pets.erase(k)

func lerp_pos(p: WPlayer) -> Vector2:
	return Vector2(lerpf(p.px, p.x, _alpha), lerpf(p.py, p.y, _alpha))

func _read_input() -> void:
	if me == null: return
	var inp: Dictionary = _pv.pme.input
	if inp.get("bomb", false): me.in_bomb = true
	if int(inp.get("bag", -1)) >= 0: me.in_bag = int(inp.bag)
	if inp.get("ctrl", false): me.in_ctrl = true
	if inp.get("remote", false): me.in_remote = true
	inp.clear()
	if pad != null and pad.dir != "":
		me.in_dir = pad.dir
		return
	var d := ""
	if _pv.alt_board.open: me.in_dir = ""; return   # bảng Alt mở: phím mũi tên dùng để chọn ô
	if Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_A): d = "left"
	elif Input.is_key_pressed(KEY_RIGHT) or Input.is_key_pressed(KEY_D): d = "right"
	elif Input.is_key_pressed(KEY_UP) or Input.is_key_pressed(KEY_W): d = "up"
	elif Input.is_key_pressed(KEY_DOWN) or Input.is_key_pressed(KEY_S): d = "down"
	me.in_dir = d

## Alt bắt ở _input (trước giao diện) để nút đang giữ focus / hệ điều hành không nuốt mất phím
func _input(e: InputEvent) -> void:
	if sim == null or not (e is InputEventKey) or e.echo or not e.pressed: return
	if e.keycode != KEY_ALT and e.physical_keycode != KEY_ALT: return
	if _any_popup() or sim.phase == "over": return
	_pv.alt_toggle()
	get_viewport().set_input_as_handled()

func _unhandled_input(e: InputEvent) -> void:
	if sim == null: return
	if e is InputEventKey and not e.echo and _pv.alt_board.open and _pv.alt_key(e.keycode, e.pressed):
		get_viewport().set_input_as_handled(); return
	if e is InputEventKey and e.pressed and not e.echo:
		match e.keycode:
			KEY_SPACE:
				if me.state == WPlayer.DEAD and me.respawn_t <= 0.0: _spectate_next()   # đang xem: chuyển người
				else: me.in_bomb = true
			KEY_ESCAPE:
				if _any_popup(): _close_popups()
				else: exit_requested.emit()
			KEY_CTRL: me.in_ctrl = true
			KEY_R:
				me.in_remote = true
				if sim.mode is HeroMode: me.in_skill = 2
			KEY_E: if sim.mode is HeroMode: me.in_skill = 1
			KEY_T: if sim.mode is HeroMode: me.in_skill = 3
			KEY_TAB: _toggle(_board_popup)
			KEY_M: _toggle(_map_popup)
			KEY_EQUAL, KEY_KP_ADD: set_zoom(_zoom + 0.15)
			KEY_MINUS, KEY_KP_SUBTRACT: set_zoom(_zoom - 0.15)
			_:
				if e.keycode >= KEY_1 and e.keycode <= KEY_8: me.in_bag = e.keycode - KEY_1
	if e is InputEventMouseButton and e.pressed:
		if e.button_index == MOUSE_BUTTON_WHEEL_UP: set_zoom(_zoom + 0.1)
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN: set_zoom(_zoom - 0.1)

func set_zoom(z: float) -> void:
	_zoom = clampf(z, ZOOM_MIN, ZOOM_MAX)
	if _zoom_slider != null: _zoom_slider.set_value_no_signal(_zoom)

func _handle_events() -> void:
	var view := _view_cells().grow(4)
	for e in sim.events:
		var t: String = e.type
		var near := true
		if e.has("c"): near = view.has_point(Vector2(e.c, e.r))
		elif e.has("p"): near = view.has_point(Vector2(e.p.x, e.p.y) / T)
		if near and SOUND.has(t) and (t != "item" or e.p == me): Sfx.play(SOUND[t])
		match t:
			"pop":
				var k: WPlayer = e.killer
				if k != null and k != e.p:
					_push_feed("%s 💥 %s" % [k.name, e.p.name], k.team == me.team or e.p.team == me.team)
			"bag":
				if e.p == me: bag_used.emit(e.key)
			"bag_gain":
				if e.p == me:
					bag_gained.emit(e.key)
					_push_feed(Lang.t("🎒 +1 %s — added to your Bag") % BagItems.item_name(e.key), true)
			"throw":
				if near: Sfx.play("whoosh")
			"item":
				if e.p == me and ITEM_TIP.has(e.key): _push_feed(Lang.t(ITEM_TIP[e.key]), true)
			"over":
				_show_end(e.res)
			"infected":
				_push_feed(Lang.t("🧟 %s infected %s") % [e.by.name, e.p.name], e.p == me or e.by == me)
			"zombified":
				_push_feed(Lang.t("☣ %s turned into a zombie") % e.p.name, e.p.team == me.team)
				if e.p == me: Sfx.play("lose")
			"cured":
				if e.p == me: Sfx.play("pickup"); _push_feed(Lang.t("💊 Antidote used — you are cured!"), true)
			"tb_pass":
				_push_feed(Lang.t("💣 %s passed the bomb to %s") % [e.by.name, e.p.name], e.p == me or e.by == me)
				if e.p == me: Sfx.play("error")
			"tb_new":
				if e.p == me: Sfx.play("error"); _push_feed(Lang.t("💣 You got a time bomb!"), true)
			"tb_boom":
				_push_feed(Lang.t("💥 Time bomb exploded on %s") % e.p.name, e.p.team == me.team)
				if _view_cells().grow(6).has_point(Vector2(e.c, e.r)): Sfx.play("explode")
			"tb_launch":
				if e.p == me: Sfx.play("whoosh")
			"bucket":
				if e.p == me: Sfx.play("pickup"); _push_feed(Lang.t("🪣 Paint bucket picked up!"), true)
			"bucket_drop":
				_push_feed(Lang.t("🪣 Paint buckets appeared at the landmarks"), true)
			"flag":
				var mine: bool = sim.mode is SuperMode and (sim.mode as SuperMode).fac(me) == e.side
				_push_feed(Lang.t("%s %s captured flag %s") % [SuperMode.ICONS[e.side], Lang.t(SuperMode.NAMES[e.side]), e.name], mine)
				Sfx.play("pickup" if mine else "error")
			"pushed":
				if e.p == me: _push_feed(Lang.t("Enemy base — you were pushed out!"), true)
			"rp":
				if e.p == me:
					rp_earned.emit(e.delta)
					_push_feed(Lang.t("Match over: %s%d RP") % ["+" if e.delta >= 0 else "", e.delta], true)
			"vip_down":
				var vm: VipMode = sim.mode as VipMode
				var by_s: String = (Lang.t(" by %s") % e.by.name) if e.by != null else ""
				_push_feed(Lang.t("👑 %s captain %s is down%s — side out!") % [VipMode.ICONS[e.f], e.p.name, by_s], vm != null and vm.fac(me) == e.f)
				Sfx.play("lose" if vm != null and vm.fac(me) == e.f else "explode")
			"vip_shield":
				_push_feed(Lang.t("🛡 %s got a shield at the station") % e.p.name, e.p == me)
			"vip_steel":
				_push_feed(Lang.t("🛡 Steel Captain: %s") % e.p.name, e.p == me)
			"hero_up":
				if e.p == me: Sfx.play("pickup"); _push_feed(Lang.t("⬆ Level up! Lv.%d") % e.lv, true)
				elif e.lv >= 8: _push_feed(Lang.t("%s reached Lv.%d") % [e.p.name, e.lv], false)
			"hero_down":
				if e.p == me: _push_feed(Lang.t("⬇ Lost a level: Lv.%d") % e.lv, true)
			"hero_skill":
				if e.p == me: Sfx.play("whoosh")
			"shrine":
				_push_feed(Lang.t("⛩ %s's team took shrine %s (+50%% EXP)") % [e.who, e.name], e.team == me.team)
			"unlock":
				_push_feed(Lang.t("🔓 %s's team defeated %d monsters — elites & boss unlocked!") % [e.who, BossMode.UNLOCK], e.team == me.team)
				if e.team == me.team: Sfx.play("go")
			"boss_loot":
				_push_feed(Lang.t("💰 The Big Boss dropped a huge pile of coins — grab them!"), true)
				Sfx.play("win")
			"mon_wave":
				_push_feed(Lang.t("👹 Monsters respawned!"), false)
			"elite_down":
				_push_feed(Lang.t("⭐ %s defeated an elite (%d left)") % [e.p.name, e.left], e.p == me)
			"boss_spawn":
				_push_feed(Lang.t("👾 THE BIG BOSS APPEARED at %s!") % e.name, true)
				Sfx.play("explode")
			"boss_down":
				_push_feed(Lang.t("🏆 %s landed the final hit on the Big Boss!") % e.p.name, true)
			"house_closed":
				_push_feed(Lang.t("🏠 Safe house closed: %s") % e.name, true)
			"cure_drop":
				_push_feed(Lang.t("💊 Antidotes dropped at the plazas"), true)
			"fall":
				_push_feed(Lang.t("%s fell into the abyss") % e.p.name, e.p.team == me.team)
			"reset":
				for k in _chunks: for n in _chunks[k]: n.queue_redraw()
			"round":
				if e.phase == "play": Sfx.play("go")
				elif e.phase == "result":
					var won: bool = e.res.get("winner_team", -1) == me.team
					if e.res.has("side") and sim.mode is SuperMode: won = e.res.side == (sim.mode as SuperMode).fac(me)
					if e.res.has("side") and sim.mode is VipMode: won = e.res.side == (sim.mode as VipMode).fac(me)
					Sfx.play("win" if won else "lose")
	sim.events.clear()

func _push_feed(s: String, mine: bool) -> void:
	_feed.push_front(("★ " if mine else "") + s)
	if _feed.size() > 6: _feed.resize(6)

# ================================================================ chunk: chỉ giữ chunk quanh camera
func _view_cells() -> Rect2:
	var half := Vector2(vp.size) / cam.zoom / 2.0
	var c := cam.get_screen_center_position()
	return Rect2((c - half) / T, half * 2.0 / T)

func _stream_chunks() -> void:
	var v := _view_cells()
	var c0 := maxi(0, int(v.position.x / CHUNK) - 1)
	var r0 := maxi(0, int(v.position.y / CHUNK) - 1)
	var c1 := mini(WorldDef.CW - 1, int(v.end.x / CHUNK) + 1)
	var r1 := mini(WorldDef.CH - 1, int(v.end.y / CHUNK) + 1)
	var want := {}
	for r in range(r0, r1 + 1):
		for c in range(c0, c1 + 1):
			want[r * WorldDef.CW + c] = true
	for k in _chunks.keys():
		if not want.has(k):
			for n in _chunks[k]:
				n.visible = false
				_pool.append(n)
			_chunks.erase(k)
	for k in want:
		if _chunks.has(k): continue
		var fl := _take(floor_root, false)
		var bl := _take(block_root, true)
		for n in [fl, bl]:
			n.chunk = k
			n.position = Vector2((k % WorldDef.CW) * CPX, (k / WorldDef.CW) * CPX)
			n.visible = true
			n.queue_redraw()
		_chunks[k] = [fl, bl]
	# chunk có ô vừa đổi → vẽ lại (chỉ chunk đang hiện; chunk ngoài tầm sẽ vẽ mới khi vào tầm)
	if not sim.map.dirty.is_empty():
		for k in sim.map.dirty:
			if _chunks.has(k):
				_chunks[k][1].queue_redraw()
				_chunks[k][0].queue_redraw()   # nền cũng đổi khi ô thành vực (Sinh Tồn: đảo sụp)
		sim.map.dirty.clear()

func _take(parent: Node2D, blocks: bool) -> _Chunk:
	for i in range(_pool.size() - 1, -1, -1):
		var n: _Chunk = _pool[i]
		if n.blocks == blocks:
			_pool.remove_at(i)
			return n
	var n2 := _Chunk.new()
	n2.screen = self
	n2.blocks = blocks
	parent.add_child(n2)
	return n2

## "Tile18/farm00" → [đường bộ ô, tên, khung]; khung lấy theo "def" như MatchView._odraw
func sprite_ref(ref: String) -> Array:
	if _sprite_cache.has(ref): return _sprite_cache[ref]
	var parts := ref.split("/")
	var set_path := "map/" + parts[0]
	var sp := OrigArt.sprite(set_path, parts[1])
	var out := []
	if not sp.is_empty():
		var fi := OrigArt.seq_frame(sp.def, 0.0) if sp.has("def") else 0
		out = [set_path, parts[1], fi]
	else:
		push_warning(Lang.t("Missing tile image: ") + ref)
	_sprite_cache[ref] = out
	return out

func draw_ref(ci: CanvasItem, ref: String, pos: Vector2, fallback: Color) -> void:
	var s := sprite_ref(ref)
	if s.is_empty() or not OrigArt.draw(ci, s[0], s[1], s[2], pos):
		ci.draw_rect(Rect2(pos, Vector2(T, T)), fallback)

## vẽ khối (bụi / khối cứng / hộp) của ô i tại pos (góc trên-trái ô) lên ci
func draw_block(ci: CanvasItem, m: WorldMap, i: int, c: int, r: int, pos: Vector2) -> void:
	var t := m.tiles[i]
	if t == WorldDef.BUSH:
		draw_ref(ci, WorldDef.pick(WorldDef.bushes(m.layout), c, r), pos, Color("#2f8f3a"))
		return
	if t != WorldDef.SOLID and t != WorldDef.BOX: return
	var b: Dictionary = WorldDef.biomes(m.layout)[m.biome[i]]
	if t == WorldDef.SOLID: draw_ref(ci, WorldDef.pick(b.solid, c, r), pos, Color(b.mini[2]))
	else: draw_ref(ci, WorldDef.pick(b.box, c, r), pos, Color(b.mini[1]))

static func is_block(t: int) -> bool: return t == WorldDef.BUSH or t == WorldDef.SOLID or t == WorldDef.BOX

class _Chunk:
	extends Node2D
	var screen: WorldScreen
	var chunk := -1
	var blocks := false

	func _draw() -> void:
		if chunk < 0: return
		var m := screen.sim.map
		var c0 := (chunk % WorldDef.CW) * CHUNK
		var r0 := (chunk / WorldDef.CW) * CHUNK
		for r in range(r0, mini(r0 + CHUNK, WorldDef.H)):
			for c in range(c0, mini(c0 + CHUNK, WorldDef.W)):
				var i := r * WorldDef.W + c
				var pos := Vector2((c - c0) * T, (r - r0) * T)
				if blocks: _block(m, i, c, r, pos)
				else: _floor(m, i, c, r, pos)

	func _floor(m: WorldMap, i: int, c: int, r: int, pos: Vector2) -> void:
		var t := m.tiles[i]
		var b: Dictionary = WorldDef.biomes(m.layout)[m.biome[i]]
		if t == WorldDef.VOID:
			# vách đảo: ô trời ngay dưới đất → vách đất 1 ô như mép đảo nổi trong ảnh mẫu
			if r > 0 and m.tiles[i - WorldDef.W] != WorldDef.VOID:
				draw_rect(Rect2(pos, Vector2(T, T)), Color(WorldDef.CLIFF))
				draw_rect(Rect2(pos + Vector2(0, T * 0.65), Vector2(T, T * 0.35)), Color(WorldDef.CLIFF_DARK))
				if m.tiles[i - WorldDef.W] == WorldDef.WATER:   # thác nước
					draw_rect(Rect2(pos + Vector2(4, 0), Vector2(T - 8, T)), Color(0.75, 0.92, 1.0, 0.9))
			return
		if t == WorldDef.WATER:
			var list: Array = WorldDef.WATER_SHALLOW if b.get("shallow", false) else WorldDef.WATER_DEEP
			screen.draw_ref(self, WorldDef.pick(list, c, r), pos, Color(WorldDef.MINI_WATER))
			return
		var ref: String
		match m.floor_kind[i]:
			WorldDef.F_PATH: ref = WorldDef.pick(b.path, c, r)
			WorldDef.F_PLAZA: ref = WorldDef.pick(b.plaza, c, r)
			WorldDef.F_ACCENT: ref = WorldDef.pick(b.accent, c, r)
			WorldDef.F_BRIDGE:
				var horiz := m.tile(c - 1, r) == WorldDef.WATER or m.tile(c + 1, r) == WorldDef.WATER
				ref = WorldDef.pick(WorldDef.BRIDGE_H if horiz else WorldDef.BRIDGE_V, c, r)
			_: ref = WorldDef.pick(b.floor, c, r)
		screen.draw_ref(self, ref, pos, Color(b.mini[0]))

	func _block(m: WorldMap, i: int, c: int, r: int, pos: Vector2) -> void:
		screen.draw_block(self, m, i, c, r, pos)

# ================================================================ người, bóng, tia nước, vật phẩm
class _Ents:
	extends Node2D
	var screen: WorldScreen

	func _draw() -> void:
		var s := screen
		var sim := s.sim
		var now := float(Time.get_ticks_msec())
		var v := s._view_cells().grow(2)
		var c0 := maxi(0, int(v.position.x))
		var r0 := maxi(0, int(v.position.y))
		var c1 := mini(WorldDef.W - 1, int(v.end.x))
		var r1 := mini(WorldDef.H - 1, int(v.end.y))
		var m := sim.map
		# vẽ theo chiều sâu (y): thứ ở hàng dưới vẽ sau, đè lên hàng trên. Khối cao (cột, cây, nhà) đã vẽ ở lớp
		# khối bên dưới; khối nào có người / bóng / vật phẩm ngay phía trên (2 hàng) thì vẽ lại đúng lượt để che đúng
		var dl: Array = []   # [khoá y, Callable]
		var near := {}       # ô có thứ cần khối hàng dưới che lên
		var mark := func(c: int, r: int):
			for dc in [-1, 0, 1]:
				for dr in [1, 2]: near[Vector2i(c + dc, r + dr)] = true
		sim.mode.draw_world(self, Rect2i(c0, r0, c1 - c0, r1 - r0), now)   # lớp riêng của chế độ (Sinh Tồn: ô sắp sụp nháy đỏ)
		if not m.conveyors.is_empty():   # băng chuyền (sát sàn, có chuyển động → vẽ mỗi khung ở lớp này)
			var cimg := s.tex("map/factory/conveyor.webp")
			for ci in m.conveyors:
				var cc: int = ci % WorldDef.W; var cr: int = ci / WorldDef.W
				if cc < c0 or cc > c1 or cr < r0 or cr > r1: continue
				ConveyorArt.draw(self, Vector2(cc * T + T / 2.0, cr * T + T / 2.0), m.conveyors[ci], m.conveyor_style[ci], now, T, cimg, s.font)
		for tr in s.trails:   # dấu vệt sàn mờ dần (nằm sát sàn: vẽ trước hết)
			var al := maxf(0.0, 255.0 - 15.0 * floorf(tr.t / 0.03)) / 255.0
			OrigArt.draw_blur(self, Transform2D(0, tr.pos - Vector2(T / 2, T / 2)), tr.bid, tr.dir, 0.0, true, Color(1, 1, 1, al), tr.frame)
		# quét ô trong khung (vài trăm ô) thay vì duyệt cả từ điển vật phẩm của toàn bản đồ
		for r in range(r0, r1 + 1):
			for c in range(c0, c1 + 1):
				var i := r * WorldDef.W + c
				var pos := Vector2(c * T, r * T)
				var ky := r * T + T * 0.5
				if s.debug_cells.has_point(Vector2i(c, r)): draw_rect(Rect2(pos, Vector2(T, T)), Color.RED, false, 1.0)
				if sim.traps.has(i): _trap(sim.traps[i], pos)   # bẫy nằm sát sàn
				if sim.items.has(i): dl.append([ky, _item.bind(sim.items[i], pos, now)]); mark.call(c, r)
				if sim.breaking.has(i): dl.append([ky, _breaking.bind(m, i, c, r, pos, sim.breaking[i])])
				if sim.bombs.has(i):
					var b: Dictionary = sim.bombs[i]
					if not b.get("hidden", false) or b.owner == s.me.id: dl.append([ky + 0.1, _bomb.bind(b, pos, now)]); mark.call(c, r)
				var f = sim.flames.get(i)
				if f != null: dl.append([ky + 0.2, _flame.bind(f, pos, now, c, r)]); mark.call(c, r)
		var pr := Rect2(v.position * T, v.size * T)
		var vis: Array = []
		for p in sim.players:
			if p.state == WPlayer.DEAD and p.dead_t > 0.6: continue
			# kẻ địch trốn trong bụi / tàng hình; Ma đang cưỡi thú: vẫn vẽ để hiện thú cưỡi (người thì ẩn trong _player)
			if sim.hidden_from(s.me, p) and not (p.ghost > 0.0 and p.mount != "" and p.state == WPlayer.ALIVE and p.cloak <= 0.0): continue
			var pp := s.lerp_pos(p)
			if pr.has_point(pp):
				vis.append([pp.y, p, pp])
				mark.call(int(pp.x / T), int(pp.y / T))
				if fmod(pp.y, T) > T * 0.5: mark.call(int(pp.x / T), int(pp.y / T) - 1)
		for pid in s.pets:
			var ps: Dictionary = s.pets[pid]
			if pr.has_point(ps.pos): vis.append([ps.pos.y - 1.0, null, ps]); mark.call(int(ps.pos.x / T), int(ps.pos.y / T))
		for e in sim.mode.world_sprites(self, Rect2i(c0, r0, c1 - c0, r1 - r0), now):   # quái: xếp chiều sâu như nhân vật
			dl.append([e[0], e[1]])
			mark.call(int(e[2].x / T), int(e[2].y / T))
			mark.call(int(e[2].x / T), int(e[2].y / T) - 1)
		# khối vẽ lại sẽ đè lên phần ngọn của khối cao ở 1–2 hàng dưới nó (cột biển "+", cây, nhà…) → vẽ lại
		# cả các khối đó nữa (lan dần xuống dưới) để thứ tự trên→dưới luôn đúng, không "đổi chỗ" khi người đi qua
		var queue: Array = near.keys()
		var redraw := {}
		while not queue.is_empty():
			var g: Vector2i = queue.pop_back()
			if redraw.has(g) or g.x < 0 or g.y < 0 or g.x >= WorldDef.W or g.y >= WorldDef.H or g.y > r1 + 2: continue
			var gi: int = g.y * WorldDef.W + g.x
			if not WorldScreen.is_block(m.tiles[gi]): continue
			redraw[g] = true
			for dc in [-1, 0, 1]:
				for dr in [1, 2]: queue.append(Vector2i(g.x + dc, g.y + dr))
		for g in redraw:   # khối cao ở hàng dưới: vẽ lại sau mọi thứ ở hàng trên nó
			var gi: int = g.y * WorldDef.W + g.x
			dl.append([g.y * T + T * 0.5 + 0.5, s.draw_block.bind(self, m, gi, g.x, g.y, Vector2(g.x * T, g.y * T))])
		vis.sort_custom(func(a, b): return a[0] < b[0])
		for e in vis:   # vệt chạy gốc gắn sau lưng: vẽ TRƯỚC mọi nhân vật / thú cưng (như MatchView)
			if e[1] == null: continue
			var bid := s.trail_of(e[1])
			if bid != "" and not OrigArt.blur_is_floor(bid):
				OrigArt.draw_blur(self, Transform2D(0, e[2] - Vector2(T / 2, T / 2)), bid, CharArt.ORIG_DIR.get(e[1].dir, "Down"), now / 1000.0, true)
		for e in vis:
			dl.append([e[0], _pet.bind(e[2], now) if e[1] == null else _player.bind(e[1], e[2], now)])
		dl.sort_custom(func(a, b): return a[0] < b[0])
		for d in dl: d[1].call()
		if s.me != null and s.me.scan > 0.0:   # Kính soi: món giấu trong hộp (hộp vỡ ra đúng món này)
			for r in range(r0, r1 + 1):
				for c in range(c0, c1 + 1):
					var i := r * WorldDef.W + c
					if m.tiles[i] != WorldDef.BOX: continue
					var lt := sim.box_loot(i)
					if lt != "": MatchView.draw_scan_icon(self, lt, Vector2(c * T + T / 2, r * T + T / 2 - 6), s.tex(MatchView.ITEM_IMG.get(lt, "")))
		vis = vis.filter(func(e): return e[1] != null and not (sim.hidden_from(s.me, e[1]) and e[1].ghost > 0.0))
		for e in vis: _name(e[1], e[2])

	func _item(type: String, pos: Vector2, now: float) -> void:
		var hop := -absf(sin(now / 300.0 + pos.x)) * 3.0
		if COIN_KIND.has(type):
			var k: String = COIN_KIND[type]
			var sz := Vector2(36, 39) if k == "pocket" else Vector2(25, 25)
			CoinIcon.draw_coin(self, k, Rect2(pos + Vector2(T / 2 - sz.x / 2, T / 2 - sz.y / 2 - 4 + hop), sz), CoinIcon.frame_at(now / 1000.0 + pos.x * 0.003))
			return
		# bóng nhỏ dưới vật phẩm (như trận thường): nảy lên cao thì bóng thu nhỏ, nhạt đi
		var up := absf(hop) / 3.0
		_shadow_f(pos + MatchView.ITEM_SHADOW_OFF, MatchView.SHADOW_ITEM, 1.0 - 0.35 * up, Vector2.ONE * (1.0 - 0.3 * up))
		if ITEM_ORIG.has(type) and OrigArt.has_sprite("fx", ITEM_ORIG[type]):
			# điểm neo gốc mỗi ảnh khác nhau (Kim/Thuốc lệch trái + xuống, Item/* cao nửa ô): dời tâm ảnh vào giữa ô
			var f0: Array = OrigArt.sprite("fx", ITEM_ORIG[type]).f[0]
			var ipos: Vector2 = pos + MatchView.ITEM_CENTER - Vector2(f0[5] + f0[3] * 0.5, f0[6] + f0[4] * 0.5) + Vector2(0, hop)
			# viền chớp quanh vật phẩm như game gốc: trắng ↔ đỏ nhạt, đổi mỗi 4 tick
			var ol := OrigArt.outline("fx", ITEM_ORIG[type], 0)
			if not ol.is_empty():
				var glow := Color.WHITE if int(now / 1000.0 * OrigArt.TPS / 4.0) % 2 == 0 else Color("#ffb3b3")
				draw_texture(ol.tex, ipos + ol.off, glow)
			if OrigArt.draw_fx(self, ITEM_ORIG[type], 0, ipos): return
		var pic := screen.tex(ITEM_IMG.get(type, ""))
		if pic == null:
			draw_circle(pos + Vector2(T / 2, T / 2), 12, Color.YELLOW)
			return
		var src := Rect2(Vector2.ZERO, pic.get_size())
		if MatchView.ITEM_SHEET.has(type):
			var sh: Array = MatchView.ITEM_SHEET[type]
			src.size = Vector2(floorf(pic.get_width() / float(sh[0])), floorf(pic.get_height() / float(sh[1])))
		var k2 := 30.0 / maxf(src.size.x, src.size.y)
		var w := src.size * k2
		draw_texture_rect_region(pic, Rect2(pos + Vector2(T / 2, T / 2 + hop) - w / 2, w), src)

	func _trap(t: Dictionary, pos: Vector2) -> void:
		var tx := screen.tex(BagItems.icon_path(t.kind))
		if tx == null: return
		var k := (T * 0.7) / maxf(tx.get_width(), tx.get_height())
		var sz := tx.get_size() * k
		draw_texture_rect(tx, Rect2(pos + Vector2(T / 2, T * 0.62) - sz / 2, sz), false, Color(1, 1, 1, 0.9))

	## bóng nước: skin "Bóng Nước" người đặt đang mặc + bóng đổ co dãn theo nhịp nhún (như MatchView._draw_bomb)
	func _bomb(b: Dictionary, pos: Vector2, now: float) -> void:
		var owner := screen.sim.player_by_id_fast(b.owner)
		var oskin: String = Shop.orig_bomb_key(owner.outfit) if owner != null else ""
		var bt: float = now / 1000.0 + b.c * 0.13 + b.r * 0.29
		var sq := OrigArt.bomb_squash(oskin, bt)
		_shadow_f(pos, MatchView.SHADOW_BOMB, 1.4, Vector2(sq.x, 1.0 / maxf(0.6, sq.y)) if sq != Vector2.ONE else Vector2.ONE)
		OrigArt.draw_bomb(self, oskin, bt, pos)

	func _shadow_f(pos: Vector2, frame: int, alpha := 1.0, k := Vector2.ONE) -> void:
		var sp := OrigArt.sprite("fx", "Shadow/Shadow")
		if sp.is_empty() or frame >= sp.f.size(): return
		var f: Array = sp.f[frame]
		var mid := pos + Vector2(f[5] + f[3] * 0.5, f[6] + f[4] * 0.5)
		draw_set_transform(mid, 0, k)
		OrigArt.draw(self, "fx", "Shadow/Shadow", frame, -Vector2(f[5] + f[3] * 0.5, f[6] + f[4] * 0.5), Color(1, 1, 1, MatchView.SHADOW_A * alpha))
		draw_set_transform_matrix(Transform2D.IDENTITY)

	## thú cưng gốc đi theo chủ
	func _pet(ps: Dictionary, now: float) -> void:
		var p: WPlayer = ps.p
		var anim := "Blink"
		var t := now / 1000.0
		var loop := true
		if p.state == WPlayer.DEAD:
			anim = "Out"; t = p.dead_t; loop = false
			if t > OrigArt.pet_anim_len(ps.pid, "Out") + 0.2: return
		elif p.state == WPlayer.TRAPPED: anim = "Fluster"
		elif ps.moving: anim = "Walking" + CharArt.ORIG_DIR.get(ps.dir, "Down")
		var pos: Vector2 = ps.pos
		OrigArt.draw(self, "fx", "Shadow/Shadow", 0, pos - Vector2(T / 2, T / 2), Color(1, 1, 1, 0.3))
		OrigArt.draw_pet(self, Transform2D(0, pos - Vector2(T / 2, T / 2)), ps.pid, anim, t, loop)

	func _breaking(m: WorldMap, i: int, c: int, r: int, pos: Vector2, left: float) -> void:
		var b: Dictionary = WorldDef.biomes(m.layout)[m.biome[i]]
		var s := screen.sprite_ref(WorldDef.pick(b.box, c, r))
		if s.is_empty(): return
		var sp := OrigArt.sprite(s[0], s[1])
		var t := WorldSim.BOX_BREAK - left
		if sp.has("brk"): OrigArt.draw(self, s[0], s[1], OrigArt.seq_frame(sp.brk, t, false), pos)
		else: OrigArt.draw(self, s[0], s[1], s[2], pos, Color(1, 1, 1, left / WorldSim.BOX_BREAK))

	func _flame(f: Dictionary, pos: Vector2, now: float, c: int, r: int) -> void:
		var k: float = 1.0 - f.t / WorldSim.FLAME_TIME
		var tick: int = int(now / 1000.0 * OrigArt.TPS) + c + r
		if f.part == "center":
			var a := 1.0 if k < FIRE_LIVE else 1.0 - (k - FIRE_LIVE) / (1.0 - FIRE_LIVE)
			if not OrigArt.draw_fx(self, "Bomb/Fire00", tick % 4, pos, Color(1, 1, 1, a)):
				draw_rect(Rect2(pos, Vector2(T, T)), Color(0.4, 0.8, 1, 0.7))
			return
		var d: int = FIRE_DIR.get(f.part, 0)
		var fr: int
		if k < FIRE_LIVE: fr = (4 + (tick % 3) * 4 + d) if f.end else (16 + (tick % 11) * 4 + d)
		else: fr = FIRE_FADE[mini(int((k - FIRE_LIVE) / (1.0 - FIRE_LIVE) * FIRE_FADE.size()), FIRE_FADE.size() - 1)] + d
		if not OrigArt.draw_fx(self, "Bomb/Fire00", fr, pos):
			draw_rect(Rect2(pos + Vector2(6, 6), Vector2(T - 12, T - 12)), Color(0.4, 0.8, 1, 0.7))

	func _player(p: WPlayer, pp: Vector2, now: float) -> void:
		var me := screen.me
		var alpha := 1.0
		if p.state == WPlayer.ALIVE and p.invuln > 0.0 and p.shield_t <= 0.0 and int(now / 90) % 2: alpha = 0.45
		if p.state == WPlayer.DEAD: alpha = maxf(0.0, 1.0 - p.dead_t / 0.6)
		var sim := screen.sim
		var in_bush := sim.map.tiles[p.cell()] == WorldDef.BUSH
		if (in_bush or p.cloak > 0.0) and p.state != WPlayer.DEAD: alpha = minf(alpha, 0.5)   # mình / đồng đội đang ẩn: mờ
		# Ma: nhân vật + phụ kiện tàng hình với kẻ địch (thú cưỡi vẫn hiện); mình / đồng đội thấy mờ, sắp hết thì nháy
		var ghost_on := p.ghost > 0.0 and p.state == WPlayer.ALIVE
		var hide_body := ghost_on and sim.hidden_from(me, p)
		var body_a := alpha
		if ghost_on: body_a = 0.0 if hide_body else minf(alpha, 0.4 if p.ghost > 1.5 or int(now / 120) % 2 else 0.8)
		if not (hide_body and p.mount == ""):
			OrigArt.draw(self, "fx", "Shadow/Shadow", 0, pp - Vector2(T / 2, T / 2), Color(1, 1, 1, 0.35 * alpha))   # bóng gốc tự canh trong ô 40×40 (như MatchView._shadow)
		# màu đội theo QUAN HỆ (100 người không đủ màu riêng): mình/đồng đội xanh, địch đỏ; tên mang màu riêng từng đội
		var tint := 0 if sim.mode.is_enemy(me, p) else 1
		var st := "ALIVE" if p.state == WPlayer.ALIVE else ("TRAPPED" if p.state == WPlayer.TRAPPED else "DEAD")
		var orig := CharArt.orig_id(p.char_id, {"zombie": p.zombie}) != ""
		var m_id := p.mount if p.state == WPlayer.ALIVE else ""
		var ride_y := 0.0
		var ship := ""
		if orig and m_id != "": ship = ORIG_SHIP.get(m_id, "") + "-" + CharArt.ORIG_DIR.get(p.dir, "Down")
		if ship != "" and OrigArt.has_sprite("fx", "Ship/" + ship):
			var sp := OrigArt.sprite("fx", "Ship/" + ship)
			var fi: int = int(now / 110.0) % sp.f.size() if (p.moving or m_id == "ufo") else 0
			OrigArt.draw(self, "fx", "Ship/" + ship, fi, pp - Vector2(T / 2, T / 2), Color(1, 1, 1, alpha))
		elif m_id != "" and MOUNT_SPR.has(m_id):
			ship = ""
			var ms: Dictionary = MOUNT_SPR[m_id]
			var mtex := screen.tex(ms.src)
			if mtex != null:
				var fw := floori(mtex.get_width() / float(ms.cols))
				var fh := floori(mtex.get_height() / float(ms.rows))
				var mrow: int = ms.get(p.dir, 0)
				var mcol: int = int(now / 140.0) % int(ms.cols) if p.moving else 0
				var mw: float = ms.size
				var mh: float = mw * float(fh) / maxf(1.0, float(fw))
				draw_texture_rect_region(mtex, Rect2(pp.x - mw * 0.5, pp.y + 18.0 - mh, mw, mh), Rect2(mcol * fw, mrow * fh, fw, fh), Color(1, 1, 1, alpha))
				ride_y = -13.0
		if hide_body: return   # tàng hình: chỉ còn thú cưỡi
		CharArt.draw_outfitted(self, Transform2D(0, pp + Vector2(0, -6 + ride_y)), p.char_id, p.outfit if p.state == WPlayer.ALIVE and not p.zombie else {}, now,
			{"dir": p.dir, "moving": p.moving, "walk": p.walk, "state": st, "alpha": body_a, "dh": 60.0, "team": tint, "now": now, "dead_t": p.dead_t, "ride": ship != "", "zombie": p.zombie})
		if p.zombie and p.stun > 0.0:   # xác sống bị choáng: vòng sao vàng quay
			for k in 3:
				var a := now / 160.0 + k * TAU / 3.0
				draw_circle(pp + Vector2(cos(a) * 14, -46 + sin(a) * 5), 3.5, Color("#fde047"))
		if p.zombie and p.boost_t > 0.0: draw_arc(pp + Vector2(0, -8), 24, 0, TAU, 24, Color(0.6, 1, 0.2, 0.6), 2.0)
		if p.infect > 0.0:   # nhiễm độc: bong bóng xanh độc + số giây
			var pulse := 0.5 + 0.5 * sin(now / 120.0)
			draw_circle(pp + Vector2(0, -10), 26, Color(0.5, 0.85, 0.1, 0.16 + 0.12 * pulse))
			draw_arc(pp + Vector2(0, -10), 26, 0, TAU, 32, Color(0.2, 0.3, 0.05, 0.6), 4.0)
			draw_arc(pp + Vector2(0, -10), 26, -PI / 2, -PI / 2 + TAU * p.infect / ZombieMode.INFECT, 32, Color("#a3e635"), 4.0)
			var tx := "☣ %.1f" % p.infect
			var fp := pp + Vector2(-screen.font.get_string_size(tx, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x / 2, -74)
			draw_string_outline(screen.font, fp, tx, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 4, Color(0, 0, 0, 0.85))
			draw_string(screen.font, fp, tx, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("#bef264"))
		if p.shield_t > 0.0: OrigArt.draw_shield(self, Transform2D.IDENTITY, pp, now / 1000.0, p.shield_t)
		if p.curse > 0.0 and p.state == WPlayer.ALIVE: MatchView.draw_curse_icon(self, pp + Vector2(0, -66 + ride_y), now, p.curse)
		sim.mode.draw_player_extra(self, p, pp, now, screen.font)
		if p.state == WPlayer.TRAPPED:
			var since := WorldSim.TRAP_TIME - p.trapped_t
			var bf := 6 if since >= BUBBLE_FRAME * 3 else int(since / BUBBLE_FRAME)
			if p.trapped_t < WorldSim.TRAP_TIME * 0.3 and int(now / 120) % 2: bf = 7
			if not OrigArt.draw_fx(self, "Bomb/Bubble00", bf, pp + Vector2(-20, -20), Color(1, 1, 1, 0.74 if bf >= 6 else 0.95)):
				draw_circle(pp + Vector2(0, -6), 24, Color(0.7, 0.9, 1, 0.45))
		elif p.state == WPlayer.DEAD and p.dead_t < BUBBLE_FRAME * 3:
			OrigArt.draw_fx(self, "Bomb/Bubble00", 3 + int(p.dead_t / BUBBLE_FRAME), pp + Vector2(-20, -20))

	func _name(p: WPlayer, pp: Vector2) -> void:
		if p.state == WPlayer.DEAD: return
		var me := screen.me
		var col := WorldScreen.team_color(p.team)
		if p == me: col = Color.WHITE
		var label := p.name
		var fs := 12
		var w := screen.font.get_string_size(label, HORIZONTAL_ALIGNMENT_CENTER, -1, fs).x
		var pos := pp + Vector2(-w / 2, -50)
		draw_string_outline(screen.font, pos, label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color(0, 0, 0, 0.8))
		draw_string(screen.font, pos, label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
		# mũi tên lớn trên tên: xanh dương = mình, xanh lá = đồng đội
		if p == me: MatchView.draw_head_arrow(self, pp + Vector2(0, -66), MatchView.HEAD_ME, Time.get_ticks_msec())
		elif p.team == me.team and not screen.sim.mode.is_enemy(me, p):
			MatchView.draw_head_arrow(self, pp + Vector2(0, -66), MatchView.HEAD_MATE, Time.get_ticks_msec())

## màu riêng cho từng đội (tỉ lệ vàng → 100 đội vẫn phân biệt được)
static func team_color(team: int) -> Color:
	return Color.from_hsv(fmod(team * 0.618034, 1.0), 0.55, 1.0)

# ================================================================ HUD
func _label(parent: Node, size: int, col := Color.WHITE) -> Label:
	var l := Label.new()
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("outline_size", 5)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l

func _panel(rect: Rect2) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.03, 0.1, 0.22, 0.62)
	sb.set_corner_radius_all(10)
	sb.set_content_margin_all(8)
	sb.border_color = Color("#3fa9ff88")
	sb.set_border_width_all(1)
	p.add_theme_stylebox_override("panel", sb)
	p.position = rect.position
	p.custom_minimum_size = rect.size
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(p)
	return p

func _build_hud() -> void:
	_hud_from = get_child_count()
	var top := _panel(Rect2(400, 8, 480, 40))
	_lbl_time = _label(top, 20, Color("#fde68a"))
	_lbl_time.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var st := _panel(Rect2(10, 8, 250, 64))
	_lbl_stats = _label(st, 15)
	# góc phải trên: bản đồ nhỏ (bấm để phóng to), dưới là nút Xếp hạng + Cài đặt, rồi dòng hạ gục
	minimap = WorldMinimap.new()
	minimap.position = Vector2(UI.sw() - 150 - 12, 12)
	minimap.size = Vector2(150, 150)   # nhỏ gọn, chỉ hiện vùng quanh mình (WorldMinimap.ZOOM_SMALL)
	add_child(minimap)
	minimap.setup(sim, me)
	minimap.clicked.connect(func(): _toggle(_map_popup))
	var row := HBoxContainer.new()
	_top_row = row
	row.position = Vector2(UI.sw() - 190 - 12, 170)
	row.add_theme_constant_override("separation", 8)
	add_child(row)
	var bb := _button(row, Lang.t("🏆 Ranking"), Vector2(130, 40))
	bb.pressed.connect(func(): _toggle(_board_popup))
	var sb := _button(row, "⚙", Vector2(52, 40))
	sb.add_theme_font_size_override("font_size", 22)
	sb.pressed.connect(func(): _toggle(_settings_popup))
	_lbl_feed = _label(self, 12, Color("#fecaca"))
	_lbl_feed.position = Vector2(UI.sw() - 260 - 12, 258)
	_lbl_feed.size = Vector2(260, 120)
	_lbl_feed.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_skills = _Skills.new()
	_skills.screen = self
	_skills.position = Vector2(640 - (76 * 3 + 20) / 2.0, 630)
	_skills.size = Vector2(76 * 3 + 20, 76)
	add_child(_skills)
	_alert = _Alert.new()
	_alert.screen = self
	_alert.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_alert.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_alert)
	_lbl_center = _label(self, 30, Color("#fde68a"))
	_lbl_center.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lbl_center.position = Vector2(340, 96)   # dưới thanh tên chế độ, không che nhân vật giữa màn
	_lbl_center.size = Vector2(600, 120)
	# nút điều khiển (cảm ứng / chuột) như trận thường
	_pv.hud = Control.new()
	_pv.hud.visible = false
	add_child(_pv.hud)
	# TouchPad tự tính "lề hai bên bản đồ" từ vị trí khung cha → đặt khung cha lệch MIN_SIDE để nó dùng bố cục
	# có lề như trận thường: joystick sát góc trái dưới, nút bóng + vòng ô vật phẩm sát góc phải dưới
	var holder := Control.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.position = Vector2(TouchPad.MIN_SIDE, 0)
	add_child(holder)
	pad = TouchPad.new(_pv)
	pad.map_w = UI.sw() - TouchPad.MIN_SIDE * 2
	holder.add_child(pad)
	_pv.layer = Control.new()   # bảng vật phẩm (Alt) vẽ trên các nút cảm ứng, cùng hệ toạ độ với pad
	_pv.layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pv.layer.draw.connect(func(): if _pv.alt_board.open: _pv.draw_board(Time.get_ticks_msec()))
	holder.add_child(_pv.layer)
	_build_board_popup()
	_build_settings_popup()
	_build_map_popup()
	_update_hud()

func tex(path: String) -> Texture2D:
	if not _tex.has(path):
		_tex[path] = load(MatchView.A + path) if ResourceLoader.exists(MatchView.A + path) else null
	return _tex[path]

func _button(parent: Node, text: String, sz: Vector2) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = sz
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", font)
	b.add_theme_font_size_override("font_size", 15)
	for k in ["normal", "hover", "pressed"]:
		var bs := StyleBoxFlat.new()
		bs.bg_color = Color("#0b3a7a") if k == "normal" else (Color("#1554a8") if k == "hover" else Color("#082a5a"))
		bs.set_corner_radius_all(10)
		bs.border_color = Color("#60a5fa")
		bs.set_border_width_all(2)
		b.add_theme_stylebox_override(k, bs)
	parent.add_child(b)
	return b

## khung popup giữa màn: nền tối mờ phủ cả màn (bấm ra ngoài để đóng) + bảng
func _popup(sz: Vector2, title: String) -> Array:
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.visible = false
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(root)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.45)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(func(e):
		if e is InputEventMouseButton and e.pressed: _close_popups())
	root.add_child(dim)
	var pc := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#0a2a5c")
	sb.bg_color.a = 0.97
	sb.set_corner_radius_all(14)
	sb.border_color = Color("#3b82f6")
	sb.set_border_width_all(2)
	sb.set_content_margin_all(14)
	pc.add_theme_stylebox_override("panel", sb)
	pc.position = (Vector2(UI.sw(), 720) - sz) / 2
	pc.custom_minimum_size = sz
	pc.size = sz
	root.add_child(pc)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	pc.add_child(vb)
	var head := HBoxContainer.new()
	vb.add_child(head)
	var tl := _label(head, 20, Color("#fde68a"))
	tl.text = title
	tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var close := _button(head, "✕", Vector2(40, 36))
	close.pressed.connect(_close_popups)
	return [root, vb]

func _toggle(p: Control) -> void:
	var show := not p.visible
	_close_popups()
	p.visible = show
	if show and p == _board_popup: _fill_board()
	pad.visible = not show

func _any_popup() -> bool:
	return _board_popup.visible or _settings_popup.visible or _map_popup.visible

func _close_popups() -> void:
	for p in [_board_popup, _settings_popup, _map_popup]: p.visible = false
	pad.visible = true

static var BOARD_COLS := [["PLAYER", 330, Color("#bfdbfe")], ["KILLS", 70, Color("#fde68a")], ["RESCUES", 70, Color("#86efac")],
	["DEATHS", 70, Color("#fca5a5")], ["MONEY", 110, Color("#fde047")]]

func _build_board_popup() -> void:
	var r := _popup(Vector2(760, 540), Lang.t("LEADERBOARD — MAP %d") % inst.id)
	_board_popup = r[0]
	var vb: VBoxContainer = r[1]
	var head := HBoxContainer.new()
	vb.add_child(head)
	for c in BOARD_COLS:
		var l := _label(head, 14, c[2])
		l.text = c[0]
		l.custom_minimum_size.x = c[1]
		if c[0] != Lang.t("PLAYER"): l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(720, 440)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(sc)
	_board_rows = VBoxContainer.new()
	_board_rows.add_theme_constant_override("separation", 6)
	_board_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(_board_rows)

## bảng xếp hạng từng người: nhiều hạ gục nhất lên đầu (bằng nhau → ít chết hơn, nhiều tiền hơn)
func _fill_board() -> void:
	for c in _board_rows.get_children(): c.queue_free()
	var list: Array = sim.players.duplicate()
	var md := sim.mode
	list.sort_custom(func(a: WPlayer, b: WPlayer):
		if md.board_score(a) != md.board_score(b): return md.board_score(a) > md.board_score(b)
		if a.kills != b.kills: return a.kills > b.kills
		if a.deaths != b.deaths: return a.deaths < b.deaths
		return a.money() > b.money())
	for k in list.size():
		var p: WPlayer = list[k]
		var pc := PanelContainer.new()
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color("#123a78") if p != me else Color("#1d4f9c")
		sb.set_corner_radius_all(10)
		sb.border_color = Color("#facc15") if p == me else Color("#2b5fae")
		sb.set_border_width_all(2 if p == me else 1)
		sb.set_content_margin_all(6)
		pc.add_theme_stylebox_override("panel", sb)
		_board_rows.add_child(pc)
		var hb := HBoxContainer.new()
		pc.add_child(hb)
		var mate: bool = p.team == me.team
		var bs := md.board_score(p)
		var name := "%d   %s%s%s%s" % [k + 1, "🧟 " if p.zombie else "", ("⭐%d  " % bs) if bs > -2147483648 else "", p.name, Lang.t(" (You)") if p == me else (Lang.t(" • teammate") if mate else "")]
		var vals := [name, str(p.kills), str(p.rescues), str(p.deaths), Lang.t("%d coins") % p.money()]
		for j in BOARD_COLS.size():
			var l := _label(hb, 15, Color.WHITE if j == 0 else BOARD_COLS[j][2])
			l.text = vals[j]
			l.custom_minimum_size.x = BOARD_COLS[j][1] - (0 if j > 0 else 0)
			if j > 0: l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			if j == 0 and mate: l.add_theme_color_override("font_color", Color("#86efac") if p != me else Color("#fde047"))

func _build_settings_popup() -> void:
	var r := _popup(Vector2(420, 290), Lang.t("SETTINGS"))
	_settings_popup = r[0]
	var vb: VBoxContainer = r[1]
	var l := _label(vb, 16)
	l.text = Lang.t("Map zoom")
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	vb.add_child(hb)
	var minus := _button(hb, "－", Vector2(48, 44))
	_zoom_slider = HSlider.new()
	_zoom_slider.min_value = ZOOM_MIN
	_zoom_slider.max_value = ZOOM_MAX
	_zoom_slider.step = 0.05
	_zoom_slider.value = _zoom
	_zoom_slider.custom_minimum_size = Vector2(230, 44)
	_zoom_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_zoom_slider.value_changed.connect(func(v): _zoom = v)
	hb.add_child(_zoom_slider)
	var plus := _button(hb, "＋", Vector2(48, 44))
	minus.pressed.connect(func(): set_zoom(_zoom - 0.1))
	plus.pressed.connect(func(): set_zoom(_zoom + 0.1))
	var hb2 := HBoxContainer.new()
	hb2.alignment = BoxContainer.ALIGNMENT_CENTER
	hb2.add_theme_constant_override("separation", 12)
	vb.add_child(hb2)
	var rs := _button(hb2, Lang.t("Default"), Vector2(140, 44))
	rs.pressed.connect(func(): set_zoom(1.0))
	var ex := _button(hb2, Lang.t("Leave map"), Vector2(160, 44))
	ex.pressed.connect(func(): exit_requested.emit())
	var lg := _button(vb, Lang.label(), Vector2(380, 44))
	lg.pressed.connect(func(): Lang.toggle(); _rebuild_hud.call_deferred())

var _hud_from := 0
## đổi ngôn ngữ: dựng lại toàn bộ HUD + popup (giữ nguyên trận đang chạy)
func _rebuild_hud() -> void:
	var kids := get_children()
	for i in range(_hud_from, kids.size()):
		remove_child(kids[i])
		kids[i].queue_free()
	_build_hud()

func _build_map_popup() -> void:
	var r := _popup(Vector2(600, 660), Lang.t("MAP — %s") % sim.mode.title())
	_map_popup = r[0]
	var vb: VBoxContainer = r[1]
	_big_map = WorldMinimap.new()
	_big_map.custom_minimum_size = Vector2(570, 570)
	_big_map.big = true
	vb.add_child(_big_map)
	_big_map.setup(sim, me, minimap)
	_big_map.clicked.connect(_close_popups)

func _update_hud() -> void:
	# không đếm thời gian: chỉ tên chế độ + bản đồ đang ở (2 bản đồ chạy song song)
	_lbl_time.text = Lang.t("%s  •  MAP %d") % [sim.mode.title(), inst.id]
	var status := sim.mode.hud_status(me)
	if status != "": _lbl_time.text += "\n" + status
	_lbl_time.add_theme_font_size_override("font_size", 16 if status != "" else 20)
	var extra := ""
	if me.mount != "": extra += "  🐢"
	if me.can_kick: extra += "  🦶"
	if me.remote: extra += "  📡 R"
	if me.punch: extra += "  🥊"
	if me.ghost > 0.0: extra += "  👻 %d" % ceili(me.ghost)
	if me.curse > 0.0: extra += "  😈 %d" % ceili(me.curse)
	_lbl_stats.text = Lang.t("Kills %d • Rescues %d • Deaths %d • 🪙 %d coins\n💣 %d   💧 %d   👟 %d%s") % [me.kills, me.rescues, me.deaths, me.money(), me.bombs_max, me.power, me.speed, extra]
	_lbl_feed.text = "\n".join(_feed)
	var center := ""
	if sim.phase == "countdown": center = str(ceili(sim.countdown))
	elif me.state == WPlayer.DEAD and me.respawn_t > 0.0:
		center = Lang.t("Respawn in %.1f seconds\n%s") % [me.respawn_t, Lang.t("next to the nearest teammate") if _has_mate() else Lang.t("at a safe drop point")]
	elif me.state == WPlayer.TRAPPED: center = Lang.t("Trapped! Wait for a teammate to rescue you…")
	var mc := sim.mode.hud_center(me)
	if mc != "" and sim.phase != "countdown": center = mc
	if _end_panel != null: center = ""
	_lbl_center.text = center
	minimap.view_rect = _view_cells()
	if _big_map != null: _big_map.view_rect = minimap.view_rect
	if _board_popup.visible: _fill_board()
	_pv.pme.bar = me.bar
	_pv.pme.remote_bombs = me.remote
	_pv.eng.phase = sim.phase

## TouchPad viết cho MatchView: lớp này đóng vai "view" (me(), eng, hud, tex, ITEM_IMG, alt_*) trên WorldSim
class _PadView:
	const ITEM_IMG := MatchView.ITEM_IMG
	var screen: WorldScreen
	var paused := false
	var eng: _PadEng
	var hud: Control
	var alt_board := {"open": false, "cur": Vector2i(2, 2), "anchor": null}
	var pme := {"input": {}, "bar": [], "zombie": false, "remote_bombs": false}
	func _init(s: WorldScreen) -> void:
		screen = s
		eng = _PadEng.new(s)
	func me() -> Dictionary: return pme
	func tex(path: String) -> Texture2D: return screen.tex(path)
	# ---------------- bảng vật phẩm (Alt) — giống trận thường (MatchView); toạ độ = khung chứa pad
	var layer: Control
	func _ext_open(b: int) -> bool:
		var ext: Array = screen.me.ext_blocks
		return ext.has(b) or ext.has(float(b))
	func alt_slot_at(g: Vector2i) -> int:
		if g == Vector2i(2, 2): return -1
		var m := MatchView.ALT_MAIN.find(g)
		if m >= 0: return m
		for b in 4:
			var d: Vector2i = g - MatchView.ALT_BLOCK[b]
			if d.x >= 0 and d.x < 2 and d.y >= 0 and d.y < 2:
				return BagItems.BAR_SIZE + b * BagItems.EXT_PER_BLOCK + d.y * 2 + d.x if _ext_open(b) else -2
		return -2
	func alt_cell_of(i: int) -> Vector2i:
		if i < BagItems.BAR_SIZE: return MatchView.ALT_MAIN[i]
		var b := BagItems.block_of(i)
		var j: int = (i - BagItems.BAR_SIZE) % BagItems.EXT_PER_BLOCK
		return MatchView.ALT_BLOCK[b] + Vector2i(j % 2, j / 2)
	func alt_open() -> void:
		if screen.sim.phase == "over": return
		var m := screen.me
		alt_board.open = true
		alt_board.anchor = null
		alt_board.cur = alt_cell_of(screen.sim.sel_slot(m)) if not m.bar.is_empty() else Vector2i(2, 2)
		Sfx.play("click")
	func alt_close() -> void: alt_board.open = false
	func alt_open_at(center: Vector2) -> void:
		alt_open()
		alt_board.anchor = center
		alt_board.cur = Vector2i(2, 2)
	func alt_toggle() -> void:
		if alt_board.open: alt_pick(false)
		else: alt_open()
	func alt_pick(use: bool) -> void:
		var i := alt_slot_at(alt_board.cur)
		alt_close()
		if i < 0: return
		var m := screen.me
		if i >= m.bar.size() or screen.sim.bag_count(m, m.bar[i]) <= 0: Sfx.play("error"); return
		m.sel = i
		if use: m.in_bag = i
		Sfx.play("click")
	func alt_hover(pos: Vector2) -> int:
		for y in 5:
			for x in 5:
				var g := Vector2i(x, y)
				if alt_cell_rect(g).grow(4 * MatchView.ALT_SCALE).has_point(pos):
					var i := alt_slot_at(g)
					if i != -2 and g != alt_board.cur: alt_board.cur = g; Sfx.play("click")
					return i
		return -3
	func alt_touch(pos: Vector2) -> void:
		for y in 5:
			for x in 5:
				var g := Vector2i(x, y)
				if alt_cell_rect(g).grow(2).has_point(pos):
					if alt_slot_at(g) == -2: return
					alt_board.cur = g; alt_pick(false); return
		alt_close()
	## phím khi bảng đang mở; true = đã xử lý
	func alt_key(k: int, pressed: bool) -> bool:
		var dirs := {KEY_LEFT: Vector2i(-1, 0), KEY_A: Vector2i(-1, 0), KEY_RIGHT: Vector2i(1, 0), KEY_D: Vector2i(1, 0),
			KEY_UP: Vector2i(0, -1), KEY_W: Vector2i(0, -1), KEY_DOWN: Vector2i(0, 1), KEY_S: Vector2i(0, 1)}
		if dirs.has(k):
			if not pressed: return true
			var g: Vector2i = alt_board.cur
			for step in 4:   # bỏ qua ô khoá, đi tiếp theo hướng
				g += dirs[k]
				if g.x < 0 or g.y < 0 or g.x > 4 or g.y > 4: return true
				if alt_slot_at(g) != -2: alt_board.cur = g; Sfx.play("click"); return true
			return true
		if not pressed: return false
		match k:
			KEY_ENTER, KEY_KP_ENTER: alt_pick(false); return true
			KEY_CTRL, KEY_SPACE: alt_pick(true); return true
			KEY_ESCAPE: alt_close(); return true
		return false
	## khung bảng: bật từ ô vàng → quanh ô vàng; bật bằng Alt → phía trên nhân vật (giữa màn hình)
	func alt_rect() -> Rect2:
		var s := 224.0 * MatchView.ALT_SCALE
		var lo := Vector2(-TouchPad.MIN_SIDE + 4, 22)
		var hi := Vector2(UI.sw() - TouchPad.MIN_SIDE - s - 4, 720 - s - 18)
		var a: Vector2
		if alt_board.anchor != null: a = alt_board.anchor - Vector2(s, s) / 2
		else:   # nhân vật luôn ở giữa màn hình (camera bám theo)
			var mp: Vector2 = layer.get_global_transform_with_canvas().affine_inverse() * (layer.get_viewport_rect().size / 2)
			a = Vector2(mp.x - s / 2, mp.y - s - 50)
			if a.y < lo.y: a.y = mp.y + 30
		return Rect2(a.clamp(lo, hi), Vector2(s, s))
	func alt_cell_rect(g: Vector2i) -> Rect2:
		var r := alt_rect()
		var k := MatchView.ALT_SCALE
		return Rect2(r.position + Vector2(14 + 40 * g.x, 14 + 40 * g.y) * k, Vector2(36, 36) * k)
	func draw_board(now: float) -> void:
		var ci := layer
		var m := screen.me
		var sim := screen.sim
		var r := alt_rect()
		var sheet := tex("ui/altboard/ItemBox.png")
		if sheet != null:
			var bg := Color(1, 1, 1, MatchView.ALT_BG_ALPHA)
			ci.draw_texture_rect_region(sheet, r, Rect2(0, 0, 224, 224), bg)
			for b in 4:
				if not _ext_open(b): continue
				var o: Vector2i = MatchView.ALT_BLOCK[b]
				var src := Rect2(Vector2(10 + 40 * o.x, 10 + 40 * o.y), Vector2(84, 84))
				ci.draw_texture_rect_region(sheet, Rect2(r.position + src.position * MatchView.ALT_SCALE, src.size * MatchView.ALT_SCALE), Rect2(src.position + Vector2(896, 0), src.size), bg)
		var f := UI.font("black")
		for y in 5:
			for x in 5:
				var g := Vector2i(x, y)
				var i := alt_slot_at(g)
				var cr := alt_cell_rect(g)
				if i == -1:
					_text(cr.get_center() + Vector2(0, 5), "X", 14, Color("#e5e7eb"))
					continue
				if i < 0: continue
				var k: String = m.bar[i] if i < m.bar.size() else ""
				var n: int = sim.bag_count(m, k)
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
		var cur := tex("ui/altboard/ItemBoxCursor.png")
		var cc := alt_cell_rect(alt_board.cur)
		if cur != null:
			var fr := int(now / 250.0) % 2
			ci.draw_texture_rect_region(cur, Rect2(cc.position - Vector2(4, 4) * MatchView.ALT_SCALE, Vector2(44, 44) * MatchView.ALT_SCALE), Rect2(fr * 44, 0, 44, 44))
		else: ci.draw_rect(cc.grow(2), UI.YELLOW, false, 2.0)
		var csl := alt_slot_at(alt_board.cur)
		var nm := Lang.t("Close") if csl == -1 else (BagItems.item_name(m.bar[csl]) if csl >= 0 and csl < m.bar.size() and m.bar[csl] != "" else Lang.t("Empty slot"))
		_text(Vector2(r.get_center().x, r.position.y - 4), nm, 12, UI.YELLOW)
		var hint := Lang.t("Drag to a slot and lift to select · drop on X to cancel") if alt_board.anchor != null else Lang.t("Arrows pick a slot · Enter/Alt select · Ctrl/Space select + use")
		_text(Vector2(r.get_center().x, r.end.y + 12), hint, 9, Color("#e0f2fe"))
	func _text(pos: Vector2, t: String, size: int, col: Color) -> void:
		var w := 600.0
		var q := Vector2(pos.x - w / 2, pos.y + size * 0.35)
		layer.draw_string_outline(screen.font, q, t, HORIZONTAL_ALIGNMENT_CENTER, w, size, 4, Color(0, 0, 0, 0.75 * col.a))
		layer.draw_string(screen.font, q, t, HORIZONTAL_ALIGNMENT_CENTER, w, size, col)

class _PadEng:
	var screen: WorldScreen
	var phase := "play"
	var mode := {"id": "world"}
	func _init(s: WorldScreen) -> void: screen = s
	func sel_slot(_p) -> int: return screen.sim.sel_slot(screen.me)
	func bag_count(_p, k: String) -> int: return screen.sim.bag_count(screen.me, k)

var _spec: WPlayer
func _spectate_target() -> WPlayer:
	if _spec != null and _spec.state != WPlayer.DEAD and sim.players.has(_spec): return _spec
	_spec = null
	var bd := 1e18
	for p in sim.players:
		if p == me or p.state == WPlayer.DEAD: continue
		var d := Vector2(p.x - me.x, p.y - me.y).length_squared() * (0.01 if p.team == me.team else 1.0)
		if d < bd: bd = d; _spec = p
	return _spec

## người xem bấm Space: chuyển sang người còn sống kế tiếp
func _spectate_next() -> void:
	var alive: Array = sim.players.filter(func(p): return p != me and p.state != WPlayer.DEAD)
	if alive.is_empty(): return
	var k := alive.find(_spec)
	_spec = alive[(k + 1) % alive.size()]

func _has_mate() -> bool:
	for p in sim.players:
		if p != me and p.team == me.team and p.state == WPlayer.ALIVE: return true
	return false

func _show_end(res: Dictionary) -> void:
	if _end_panel != null: return
	var sb: Array = sim.mode.scoreboard()
	var win: bool = res.get("winner_team", -1) == me.team
	_end_panel = _panel(Rect2(390, 170, 500, 360))
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	_end_panel.add_child(vb)
	var t := _label(vb, 34, Color("#fde047") if win else Color("#fca5a5"))
	t.text = Lang.t("VICTORY!") if win else Lang.t("GAME OVER")
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var info := _label(vb, 14)
	var lines := [String(res.get("reason", ""))]
	for k in mini(5, sb.size()):
		lines.append(Lang.t("%d. %s — %d kills") % [k + 1, ", ".join(sb[k].members), sb[k].kills])
	lines.append(Lang.t("You: %d kills, %d pops, %d rescues") % [me.kills, me.deaths, me.rescues])
	info.text = "\n".join(lines)
	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_child(hb)
	for pair in [[Lang.t("Play again"), restart_requested], [Lang.t("Exit"), exit_requested]]:
		var b := Button.new()
		b.text = pair[0]
		b.custom_minimum_size = Vector2(140, 44)
		b.pressed.connect(func(): pair[1].emit())
		hb.add_child(b)
	_end_panel.mouse_filter = Control.MOUSE_FILTER_STOP

## rời màn: chỉ đưa đội mình ra khỏi bản đồ; bản đồ + máy tiếp tục chạy nền (không dispose)
func _exit_tree() -> void:
	if me != null:
		coins_collected.emit(me.coin_b - _coins0[0], me.coin_s - _coins0[1], me.coin_g - _coins0[2])
	if manager != null and inst != null and me != null:
		manager.leave(inst, me.team)
		inst.remove_meta("viewed")

## Màn hình đổi cỡ: HUD bên phải bám mép phải theo bề rộng mới
func _notification(what: int) -> void:
	if what != NOTIFICATION_RESIZED or minimap == null: return
	var w := UI.sw()
	minimap.position.x = w - 150 - 12
	if _top_row != null: _top_row.position.x = w - 190 - 12
	if _lbl_feed != null: _lbl_feed.position.x = w - 260 - 12
	if pad != null: pad.map_w = w - TouchPad.MIN_SIDE * 2
