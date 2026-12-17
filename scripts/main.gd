extends Control
## Luồng game: Đăng nhập → Đại sảnh / Phòng chờ / Siêu Thị → Trận đấu → Kết quả + thưởng → về Phòng chờ.
## Màn hình 1280×720; trận đấu (980×540) được phóng to vừa màn hình.

var font: Font
var acc := {}
var login: LoginScreen
var lobby: LobbyScreen
var stage: Node2D          # khung chứa trận đấu (đã phóng to)
var match_view: MatchView
var world_view: WorldScreen       # bản đồ lớn 500×500 (Đấu Trường…)
var world_host: WorldHost          # chạy nền 2 bản đồ lớn / chế độ suốt phiên chơi (tạo khi lần đầu vào)
var last_cfg := {}
var rewarded := false

func _ready() -> void:
	font = UI.font("body")
	theme = UI.make_theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = UI.BG
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	Sfx.init(self)
	get_tree().root.size_changed.connect(_fit_stage)   # xoay máy / đổi cỡ cửa sổ: căn lại bàn chơi
	Api.init(self)       # server tài khoản (rỗng = chế độ trong máy)
	Content.init(self)   # gói nội dung tải sau khi đăng nhập (bản Web / APK)
	if SaveData.online(): get_tree().auto_accept_quit = false   # đóng game: gửi nốt hồ sơ rồi mới thoát
	FpsCap.init()
	Lang.load_saved()
	get_window().title = Lang.t("Water Bomb Mayhem")   # tên dự án (project.godot) giữ tiếng Việt vì nó quyết định thư mục lưu user://
	var args := Array(OS.get_cmdline_user_args()).filter(func(a): return not str(a).begins_with("--api-url="))   # Api đọc riêng
	if args.has("--vi"):   # bài thử: chạy bằng tiếng Việt (không lưu)
		args.erase("--vi")
		Lang.set_lang("vi", false)
	if args.size() >= 2 and args[0] == "--test":
		_autotest(args)
		return
	_show_login()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		SaveData.push_now()   # APK xuống nền (có thể bị tắt hẳn) / web chuyển tab: gửi hồ sơ ngay
	if what == NOTIFICATION_WM_CLOSE_REQUEST and SaveData.online():
		var t := get_tree().create_timer(5.0)   # mạng hỏng: không giữ game quá 5 giây
		var done := [false]
		t.timeout.connect(func(): done[0] = true)
		while not done[0] and (SaveData._push_wanted or SaveData._pushing):
			if not SaveData._pushing: SaveData._push()
			await get_tree().process_frame
		get_tree().quit()

# ---------------------------------------------------------------- màn hình
func _clear_screens() -> void:
	for n in [login, lobby, stage, world_view]:
		if n != null and is_instance_valid(n): n.queue_free()
	login = null; lobby = null; stage = null; match_view = null; world_view = null

## pending / remember: giữ bước tạo nhân vật khi dựng lại màn hình (đổi ngôn ngữ)
func _show_login(pending := {}, remember := true) -> void:
	_clear_screens()
	login = LoginScreen.new()
	login.pending = pending
	login.remember_me = remember
	add_child(login)
	login.lang_changed.connect(func(): _show_login(login.pending, login.remember_me))
	login.logged_in.connect(func(a):
		var pr := SaveData.load_profile(a)   # hình player = nhân vật + đồ đang mặc trong hồ sơ
		SaveData.set_setting("system", "battle")   # đăng nhập → vào thẳng sảnh bản đồ (ĐẠI CHIẾN)
		HubScreen.last_pos = Vector2.ZERO          # đứng ở quảng trường giữa
		SceneFx.play(self, "lobby", func(): _show_lobby(a), pr.character, pr.equip))

func _show_lobby(a: Dictionary, room = null) -> void:
	_clear_screens()
	acc = a
	lobby = LobbyScreen.new()
	lobby.setup(acc)
	lobby.room = room
	add_child(lobby)
	lobby.lang_changed.connect(func(): _show_lobby(acc, lobby.room))
	lobby.start_match.connect(func(cfg): SceneFx.play(self, "battle", func(): _start(cfg), lobby.profile.character, lobby.profile.equip))
	lobby.logout.connect(func():
		SaveData.logout_async()   # gửi nốt hồ sơ, huỷ phiên ở server
		SceneFx.play(self, "lobby", _show_login, lobby.profile.character, lobby.profile.equip))

## bàn chơi: lớn nhất vừa màn hình, nằm giữa (màn rộng thì hai bên là nền)
## chừa TOP phía trên bản đồ để nhân vật hàng đầu vẫn có chỗ cho đầu, tên và mũi tên đỏ lớn
func _fit_stage() -> void:
	if stage == null or not is_instance_valid(stage): return
	const TOP := 66.0
	var k: float = min(UI.sw() / 620.0, 720.0 / (540.0 + TOP))
	stage.scale = Vector2(k, k)
	stage.position = Vector2((UI.sw() - 620 * k) / 2, TOP * k + (720 - (540 + TOP) * k) / 2)

func _start(cfg: Dictionary) -> void:
	last_cfg = cfg
	if Modes.mode_by_id(cfg.mode).get("world", false):
		_start_world(cfg)
		return
	var room = lobby.room if lobby != null else null
	if lobby != null: lobby.visible = false; lobby.set_meta("room", room)
	if stage != null: stage.queue_free()
	stage = Node2D.new()
	# bảng thông tin bên phải giờ là popup (nút ☰) → bản đồ chiếm trọn chiều cao, căn giữa màn hình
	# chừa TOP phía trên bản đồ để nhân vật hàng đầu vẫn có chỗ cho đầu, tên và mũi tên đỏ lớn
	_fit_stage()
	add_child(stage)
	match_view = MatchView.new()
	stage.add_child(match_view)
	rewarded = false
	match_view.reward_fn = _reward
	match_view.bag_fn = _bag_used
	match_view.bag_gain_fn = _bag_gained
	match_view.kill_reward_fn = _kill_drop
	_fill_bag(cfg)
	match_view.setup(cfg, font)
	match_view.exit_requested.connect(_leave_match)
	match_view.restart_requested.connect(func(): _start(last_cfg))

## Bản đồ lớn: nhóm người chơi trên máy này (người + máy cùng phòng chờ, tối đa 4) vào CHUNG một đội;
## phần còn lại của 100 chỗ do WorldManager lấp bằng máy.
func _start_world(cfg: Dictionary) -> void:
	if lobby != null: lobby.visible = false
	if world_view != null: world_view.queue_free()
	# cả phòng chờ (người + máy đã thêm, tối đa 4) = MỘT đội → số người trong phòng chính là cỡ đội 1–4
	var party := []
	for p in cfg.get("players", []):
		var q := {"name": p.get("name", Lang.t("You")), "char": p.get("char", ""), "outfit": p.get("outfit", {}), "bot": p.get("bot", false)}
		if not q.bot: q.role = SaveData.get_setting("hero_role", "warrior")   # Anh Hùng: vai chọn trong phòng
		for k in ["bar", "bag", "test_bag"]:
			if p.has(k): q[k] = p[k]
		party.append(q)
	party.sort_custom(func(a, b): return int(a.bot) < int(b.bot))   # người thật đứng đầu (local_slot 0 = camera)
	if party.is_empty(): party.append({"name": acc.get("nickname", Lang.t("You")), "char": acc.get("character", "")})
	_fill_bag({"players": party})   # người chơi mang thanh vật phẩm + túi đồ vào bản đồ như trận thường
	if world_host == null:
		world_host = WorldHost.new()
		add_child(world_host)
	world_view = WorldScreen.new()
	add_child(world_view)
	world_view.setup({"mode": Modes.mode_by_id(cfg.mode).world, "team_size": clampi(int(cfg.get("team_size", party.size())), 1, 4),
		"players": party.slice(0, 4), "seed": cfg.get("seed", 0), "map": cfg.get("map", 0)}, font, world_host)
	Sfx.music_theme("village")
	world_view.bag_used.connect(_bag_used)
	world_view.bag_gained.connect(_bag_gained)
	world_view.coins_collected.connect(func(b: int, s: int, g: int):
		if lobby == null or b + s + g <= 0: return
		var pr := lobby.profile
		pr.xu = int(pr.get("xu", 0)) + CoinIcon.xu_of(b, s, g)
		lobby.save())
	world_view.rp_earned.connect(func(d: int):
		if lobby == null: return
		lobby.profile.rp = maxi(0, int(lobby.profile.rp) + d)
		lobby.save())
	world_view.exit_requested.connect(func():
		var ch: String = lobby.profile.character if lobby != null else "giot"
		SceneFx.play(self, "result", func():
			if world_view != null: world_view.queue_free(); world_view = null
			_back_to_room(), ch, lobby.profile.equip if lobby != null else {}))
	world_view.restart_requested.connect(func(): _start_world(last_cfg))

## người chơi (không phải máy) mang thanh vật phẩm đã gắn ở Túi Đồ + toàn bộ số món đang có vào trận;
## dùng món nào thì trừ ngay trong túi (_bag_used) → chơi lại / thoát giữa trận không mất món chưa dùng
func _fill_bag(cfg: Dictionary) -> void:
	if lobby == null: return
	var prof := lobby.profile
	for q in cfg.players:
		if q.get("bot", false): continue
		if not q.has("bar"): q.bar = BagItems.bar_of(prof)
		if not q.has("ext_blocks"): q.ext_blocks = prof.get("ext_blocks", []).duplicate()
		if q.has("bag") and q.get("test_bag", false): continue
		var bag := {}
		for k in q.bar:
			if k != "": bag[k] = int(prof.stock.get(k, 0))
		q.bag = bag

## đồ thử cho --test world: 1 vệt chạy gắn lưng, 1 thú cưng, 1 skin bóng nước
func _test_outfit() -> Dictionary:
	var out := {}
	for slot in ["blur", "pet", "obomb"]:
		var l := Shop.catalog().filter(func(i): return i.slot == slot and (slot != "blur" or not OrigArt.blur_is_floor(String(i.key))))
		if not l.is_empty(): out[Shop.equip_key(l[mini(5, l.size() - 1)])] = l[mini(5, l.size() - 1)].id
	return out

func _bag_used(key: String) -> void:
	if lobby == null: return
	var st: Dictionary = lobby.profile.stock
	if int(st.get(key, 0)) > 0: st[key] = int(st[key]) - 1
	lobby.save()

## nhặt món túi đồ dưới sàn (Kính soi / Phi tiêu / Lò xo) → cộng vào Túi Đồ, lưu ngay
func _bag_gained(key: String) -> void:
	if lobby == null: return
	var st: Dictionary = lobby.profile.stock
	st[key] = int(st.get(key, 0)) + 1
	lobby.save()

## hạ được một đối thủ trong trận → cộng ngay 💧 vào ví và lưu
func _kill_drop(n: int) -> void:
	if lobby == null or n <= 0: return
	lobby.profile.coins = int(lobby.profile.coins) + n
	lobby.save()

## bỏ trận giữa chừng thì tính thua (như bản web)
func _leave_match() -> void:
	if match_view != null and match_view.eng.phase != "over" and lobby != null:
		var p := lobby.profile
		p.losses += 1
		if last_cfg.mode == "super_cup": p.rp = max(0, p.rp - 15)   # bỏ trận Siêu Cấp bị trừ RP
		lobby.save()
	var ch: String = lobby.profile.character if lobby != null else "giot"
	SceneFx.play(self, "result", _back_to_room, ch, lobby.profile.equip if lobby != null else {})

func _back_to_room() -> void:
	if stage != null: stage.queue_free(); stage = null; match_view = null
	if lobby != null:
		lobby.profile = SaveData.load_profile(acc)
		if lobby.room != null: lobby.room.ready = false
		lobby.visible = true
		lobby.render()

## tính + lưu thưởng cho người chơi (chỉ một lần mỗi trận)
func _reward(res: Dictionary) -> Dictionary:
	var rows := {}
	var mode: String = last_cfg.mode
	for q in match_view.eng.players: rows[q.id] = SaveData.reward_of(mode, res, q)
	var me: Dictionary = match_view.me()
	var mine: Dictionary = rows[me.id]
	var draw: bool = res.get("draw", false)
	var won: bool = not draw and res.get("winners", []).has(me.team)
	var text := "+%d EXP • +%d 💧" % [mine.exp, mine.coins]
	var rp := 0
	if mode == "super_cup": rp = 0 if draw else (25 if won else -15)
	if lobby != null and not rewarded:
		rewarded = true
		var p := lobby.profile
		var leveled := SaveData.apply_rewards(p, mine.exp, mine.coins, won, draw, me.kills)
		var xu := CoinIcon.xu_of(me.get("coin_b", 0), me.get("coin_s", 0), me.get("coin_g", 0))   # xu quái rớt → ví Xu
		if xu > 0:
			p.xu = int(p.get("xu", 0)) + xu
			text += Lang.t(" • +%d Coins") % xu
		if mode == "super_cup":
			p.rp = max(0, p.rp + rp)
			text += Lang.t(" • %s%d RP (%d RP — rank %s)") % ["+" if rp >= 0 else "", rp, p.rp, SaveData.tier_of(p.rp)[1]]
		if leveled: text += Lang.t(" • LEVEL UP %d!") % p.level
		lobby.save()
	return {"text": text, "rows": rows}

# ---------------------------------------------------------------- chạy thử tự động
## godot -- --test login <ảnh>              : màn đăng nhập
## godot -- --test setup <ảnh>              : bước tạo nhân vật sau đăng nhập (tài khoản thử, không lưu)
## godot -- --test lobby <ảnh>              : đại sảnh (tài khoản thử)
## godot -- --test wallet <ảnh>             : bảng ví xu đồng / bạc / vàng
## godot -- --test room <mode> <ảnh>        : phòng chờ
## godot -- --test shop <ảnh>               : siêu thị
## godot -- --test fx <ảnh>                 : màn che chuyển cảnh
## godot -- --test match <mode> <map> <giây> <ảnh> : trận đấu (có thưởng)
var _test_flags := {}
func _autotest(args: Array) -> void:
	var what: String = args[1]
	var out: String = args[args.size() - 1]
	var test_acc := {"username": "autotest", "nickname": Lang.t("Tester"), "character": "giot"}
	match what:
		"online":   # --test online <tài khoản> <mật khẩu> <ảnh> (cần --api-url=...): đăng ký/đăng nhập, lưu hồ sơ lên server
			var u: String = args[2]
			var pw: String = args[3]
			var r: Dictionary = await SaveData.login_async(u, pw, true)
			if not r.ok: r = await SaveData.login_async(u, pw, false)
			print("ONLINE login ok=", r.ok, " ", r.get("error", ""), " acc=", r.get("account", {}))
			if r.ok and SaveData.needs_setup(r.account):
				var s: Dictionary = await SaveData.set_identity_async(u, "Thu " + u.right(4), "giot")
				print("ONLINE identity ok=", s.ok, " ", s.get("error", ""))
			if r.ok:
				print("ONLINE content ", await Content.ensure(), " ready=", Content.is_ready)
				var tex = load("res://assets/shop/bag_icon.webp")   # nằm trong gói "ui" (chỉ có sau khi tải)
				print("ONLINE pack resource ", tex is Texture2D, " boomdb chars ", BoomDB.index().get("chars", []).size())
				var pr := SaveData.load_profile(r.account)
				var before: int = pr.coins
				pr.coins += 100; pr.cash += 999   # cash: server phải từ chối (chỉ server cộng khi nạp)
				SaveData.save_profile(r.account, pr)
				await SaveData.flush()
				print("ONLINE saved coins ", before, " -> ", pr.coins, "  cash after server guard = ", pr.cash)
				await SaveData.logout_async()
				print("ONLINE logged_in after logout = ", Api.logged_in())
			get_tree().quit()
			return
		"login": _show_login()
		"setup": _show_login({"username": "autotest", "nickname": "", "character": ""})
		"hub":   # --test hub [c r] [npc <chế độ>] [talk <chế độ>] [map] <ảnh>: sảnh bản đồ, đứng ở ô (c, r), mở hộp thoại NPC
			HubScreen.last_pos = Vector2.ZERO
			_show_lobby(test_acc)
			lobby.set_system("battle", false)
			if args.size() > 4 and args[2].is_valid_int():
				lobby.hub.me.pos = (Vector2(int(args[2]), int(args[3])) + Vector2(0.5, 0.5)) * HubDef.T
				lobby.hub.cam.position = lobby.hub.me.pos
				lobby.hub.cam.reset_smoothing()
			lobby.hub.say(lobby.hub.me, Lang.t("Hello everyone!"))
			await get_tree().create_timer(2.5).timeout
			if args.has("npc"): lobby.zone_modal(args[args.find("npc") + 1]); await get_tree().create_timer(0.6).timeout
			if args.has("map"): lobby.hub.toggle_map(); await get_tree().create_timer(0.4).timeout   # bản đồ to giữa màn
			if args.has("talk"):   # đi bộ tới NPC khu (theo đường AStar) → hộp thoại tự mở khi tới nơi
				var k := HubDef.zone_of_mode(args[args.find("talk") + 1])
				lobby.hub.talk(k)
				print("HUB path ", lobby.hub.me.path.size(), " ô")
				var t0 := Time.get_ticks_msec()
				while lobby._zone_dlg == null and Time.get_ticks_msec() - t0 < 30000: await get_tree().process_frame
				print("HUB talk opened=", lobby._zone_dlg != null, " after ", Time.get_ticks_msec() - t0, " ms, dist ", lobby.hub.me.pos.distance_to(lobby.hub.map.npcs[k].pos))
				await get_tree().create_timer(0.6).timeout
		"social":   # --test social <menu|whisper|trade|market|detail|mine|sell|stalls|npc> <ảnh>: chợ / chat mật / giao dịch (chợ thử riêng)
			MarketService.path = "user://market_test.json"
			HubScreen.last_pos = Vector2.ZERO
			_show_lobby(test_acc)
			lobby.set_system("battle", false)
			var view: String = args[2]
			var h := lobby.hub
			h.pad.visible = true
			var who = h.walkers[1]
			who.pos = h.me.pos + Vector2(90, 0)
			who.path = PackedVector2Array(); who.wait = 99.0
			lobby.profile.coins = 50000; lobby.profile.xu = 700
			lobby.profile.stock = {"needle": 5, "shield": 3, "banana": 2}
			var owned := Shop.catalog().filter(func(i): return i.slot in ["wing", "pet", "obomb"])
			lobby.profile.owned = [owned[0].id, owned[1].id, owned[-1].id]
			await get_tree().create_timer(1.0).timeout
			var click := func(at: Vector2):   # bấm chuột thật
				for down in [true, false]:
					var e := InputEventMouseButton.new(); e.button_index = MOUSE_BUTTON_LEFT; e.pressed = down; e.position = at; e.global_position = at
					Input.parse_input_event(e)
					await get_tree().process_frame
			match view:
				"menu", "whisper":
					await click.call(h.vp.get_canvas_transform() * (who.pos + Vector2(0, -20)))
					print("MENU open=", lobby.get_node_or_null("PlayerMenu") != null)
					if view == "whisper":
						lobby.get_node("PlayerMenu").queue_free()
						h.start_whisper(who.name)
						h.chat_input.text = "Hello [there]"
						h._send_chat()
						h.start_whisper(who.name)
						await get_tree().create_timer(2.6).timeout
				"trade":
					var w := TradeWindow.open(lobby, who.name)
					await get_tree().create_timer(1.8).timeout
					w._put(Inventory.goods("stock", "needle", 5)); w._put(Inventory.goods("stock", "needle", 5))
					w._put(Inventory.goods("own", owned[0].id))
					w._spin.value = 300
					w._lock()
					await get_tree().create_timer(4.8).timeout
					print("TRADE locked=", w.session.locked, " can_confirm=", w.session.can_confirm(0), " value ", w.session.value(0), "/", w.session.value(1))
					if args.has("done"):
						w._confirm()
						await get_tree().create_timer(1.5).timeout
						print("TRADE done owned=", lobby.profile.owned, " coins=", lobby.profile.coins)
				"market", "detail", "mine", "sell", "stalls", "mail":
					MarketService.set_title("autotest", "Tester", "Cheap wings!")
					if MarketService.listings_of(MarketService.load_db(), "autotest").is_empty():
						MarketService.post(lobby.profile, "autotest", "Tester", Inventory.goods("stock", "needle", 2), 15, "Kim xịn, giá mềm đây!")
					if view == "mail":   # hộp thu có sẵn tiền + 1 món trả lại
						var d := MarketService.load_db()
						var box := MarketService.mailbox(d, "autotest")
						box.xu = 1425; box.goods = [Inventory.goods("own", owned[0].id)]
						MarketService.save_db(d)
					var m := MarketScreen.open(lobby)
					if view in ["mine", "stalls", "mail"]: m.show_tab(view)
					if view == "sell": m.show_tab("mine"); m._sell_form(Inventory.goods("own", owned[1].id))
					if view == "detail": m._detail(MarketService.search(m.db, {"group": "character"})[0])
				"npc":
					h.me.pos = (Vector2(HubDef.MARKET_CELL) + Vector2(-1.5, 0.5)) * HubDef.T
					h.cam.position = h.me.pos; h.cam.reset_smoothing()
					await get_tree().create_timer(0.8).timeout
					if args.has("open"): h.talk(h.map.npcs.size() - 1); await get_tree().create_timer(1.0).timeout
			await get_tree().create_timer(0.8).timeout
		"lobby":   # --test lobby [battle|classic] [modal] <ảnh>
			_show_lobby(test_acc)
			if args.size() > 3: lobby.set_system(args[2], false); lobby.set_system(args[2], false)
			if args.has("modal"): lobby._system_modal()
		"wallet":   # ví xu (hồ sơ thử được nạp sẵn xu, không lưu)
			_show_lobby(test_acc)
			lobby.profile.xu = 117; lobby.profile.cash = 25
			lobby.render()
			await get_tree().process_frame
			lobby._wallet_modal()
			await get_tree().create_timer(0.6).timeout
		"room":
			_show_lobby(test_acc)
			await get_tree().process_frame
			lobby.open_room({"title": Lang.t("[AI Practice] Test room"), "mode": args[2], "rule": "full", "max": 6, "host": true, "fill": 3})
			await get_tree().create_timer(1.8).timeout
			if args.size() > 4 and args[3].begins_with("pick"):   # --test room arena_world pick2 <ảnh>: chọn Bản đồ 2 rồi bắt đầu
				lobby.room.world_map = int(args[3].substr(4))
				lobby._try_start()
				await get_tree().create_timer(4.0).timeout
				if world_view != null: print("JOINED map ", world_view.inst.id, " layout ", world_view.sim.map.layout)
		"shop", "shopgm", "bag":   # shopgm: thử quyền GM (0 💧 vẫn mua được, không bị trừ); bag: mở Túi Đồ
			SaveData.test_gm = args[1] == "shopgm"
			_show_lobby(test_acc)
			lobby.profile.coins = 0 if SaveData.test_gm else 99999
			if SaveData.test_gm:
				var it0: Dictionary = Shop.catalog().filter(func(i): return i.slot == "wing" and not lobby.profile.owned.has(i.id))[0]
				print("GM BUY ", it0.id, " price ", it0.price, " -> '", Shop.buy(lobby.profile, it0.id, SaveData.is_gm("autotest")), "' coins ", lobby.profile.coins)
				var e0 := Shop.buy(lobby.profile, "obomb_Bomb002", false)
				print("NORMAL BUY with 0 coins -> '", e0, "'")
			for id in ["hat_samurai", "wing_phoenix", "bg_sakura", "face_shades_star"]:
				if not lobby.profile.owned.has(id): Shop.buy(lobby.profile, id)
			if args.size() > 4:   # shop <mục> <nhân vật>: thử đồ gốc trên nhân vật đó (mua sẵn 2 món đầu mỗi mục)
				lobby.profile.character = args[3]
				var oid: String = Chars.by_id(args[3]).get("orig", "")
				for sid in Shop.ORIG_SLOT_IDS:
					var l := Shop.catalog().filter(func(i): return i.slot == sid and i.char == oid)
					if l.size() > 1: Shop.buy(lobby.profile, l[1].id)
			await get_tree().process_frame
			if args[1] == "bag":
				for id in ["item_shield", "item_shield", "item_spring", "item_needle", "item_banana", "item_drill", "item_cloak", "item_revive", "item_dart", "item_oxygen"]: Shop.buy(lobby.profile, id)
				lobby.profile.ext_blocks = [0]   # thử khối mở rộng đã mở
			lobby.shop_modal(args[1] == "bag", args[2] if args.size() > 3 else "ohair")
			if args[1] == "bag" and args.size() > 4 and args[3] == "drag":   # thử kéo Vỏ chuối từ túi thả vào ô 4, bấm khối góc trên-phải
				await get_tree().process_frame
				var art: Control = lobby.find_child("InvScreen", true, false)
				var send := func(t: int, p: Vector2, down := false):
					var e: InputEvent
					if t == 0:
						e = InputEventMouseButton.new(); e.button_index = MOUSE_BUTTON_LEFT; e.pressed = down
					else: e = InputEventMouseMotion.new()
					e.position = p
					art.gui_input.emit(e)
				var items: Array = lobby._inv_items()
				var from: Vector2 = lobby._inv_cell_rect(items.find("banana")).get_center()
				var to: Vector2 = lobby._inv_slot_rect(3).get_center()
				send.call(0, from, true); send.call(1, from + Vector2(20, -20)); send.call(1, to); send.call(0, to, false)
				print("BAR ", BagItems.bar_of(lobby.profile))
				art = lobby.find_child("InvScreen", true, false)
				var blk: Vector2 = (lobby.INV_BLOCK[1] + Vector2(98, 84)) * lobby.INV_S
				send.call(0, blk, true); send.call(0, blk, false)
		"fx":
			_show_lobby(test_acc)
			SceneFx.play(self, "battle", func(): pass, lobby.profile.character, lobby.profile.equip)
			await get_tree().create_timer(0.25).timeout
		"match":
			_show_lobby(test_acc)
			lobby.profile.equip = {"hat": "hat_samurai", "wing": "wing_phoenix"}
			var players := [{"name": Lang.t("Tester"), "char": "giot", "bot": false, "team": 0, "slot": 0, "outfit": lobby.profile.equip, "test_bag": true,
				"bar": ["needle", "shield", "potion", "banana", "spring", "dart", "", "", "drill"], "bag": {"needle": 1, "shield": 5, "potion": 1, "banana": 3, "spring": 2, "dart": 1, "drill": 2}, "ext_blocks": [0, 3]}]
			for i in 3: players.append({"name": LobbyScreen.BOT_NAMES[i], "char": Chars.CHARS[i + 1].id, "bot": true, "team": ((i + 1) % 2) if args[2] == "super_cup" else i + 1, "slot": i + 1, "outfit": Shop.random_outfit(Chars.CHARS[i + 1].id)})
			if args.size() > 6 and args[5] == "floor":   # thử dấu sàn FloorEffect gốc cho cả 4 người
				var fid: String = Shop.catalog().filter(func(i): return i.slot == "blur" and String(i.key).begins_with("FloorEffect"))[0].id
				for q in players: q.outfit = q.outfit.duplicate(); q.outfit["blur"] = fid
			_start({"mode": args[2], "map_id": args[3], "rule": "full", "bot_level": "normal", "players": players})
			await get_tree().create_timer(float(args[4])).timeout
			if args.size() > 6 and args[5] == "conv":   # thử kiểu băng chuyền trên bản đồ bất kỳ (gắn sơ đồ desert_08)
				var ec = match_view.eng
				ec.conveyors = Maps.conveyors_of({"id": "beach_2"})
				for g in ec.conveyors: ec.grid[g.y][g.x] = 0
				await get_tree().create_timer(0.3).timeout
			if args.size() > 6 and args[5] == "items":   # thử vị trí vật phẩm rớt trên nền: 1 hàng các loại
				var e = match_view.eng
				e.items.clear()
				var r := 7
				var types := ["needle", "cure", "shield", "bomb", "fire", "speed", "kick", "remote"]
				for k in types.size():
					e.grid[r][2 + k] = 0
					e.items.append({"c": 2 + k, "r": r, "type": types[k], "protect": 99.0, "t": 0.0, "drop": 0.0})
				match_view.debug_cells = Rect2i(2, r, types.size(), 1)
				await get_tree().create_timer(0.5).timeout
			if args.size() > 6 and args[5] == "alt":   # thử bảng vật phẩm (Alt): mở, sang trái 1 ô
				# gửi phím thật như người chơi bấm (Alt rồi ←) để thử cả đường nhận phím
				for kc in [KEY_ALT, KEY_LEFT]:
					for down in [true, false]:
						var ev := InputEventKey.new(); ev.keycode = kc; ev.physical_keycode = kc; ev.pressed = down
						if kc == KEY_ALT: ev.alt_pressed = down
						Input.parse_input_event(ev)
						await get_tree().process_frame
				print("ALT OPEN ", match_view.alt_board)
				# Alt lần 2 khi một nút giao diện đang giữ focus → chọn ô và đóng bảng
				var btns := match_view.find_children("*", "Button", true, false)
				if not btns.is_empty(): (btns[0] as Button).grab_focus()
				for down in [true, false]:
					var ev2 := InputEventKey.new(); ev2.keycode = KEY_ALT; ev2.physical_keycode = KEY_ALT; ev2.pressed = down
					Input.parse_input_event(ev2)
					await get_tree().process_frame
				print("ALT AGAIN (focus on button) ", match_view.alt_board)
				# bấm chuột vào nút ALT trên màn hình → mở lại
				var pad = match_view.pad
				var sp: Vector2 = pad.get_global_transform_with_canvas() * pad.alt_btn_center()
				for down in [true, false]:
					var mb := InputEventMouseButton.new(); mb.button_index = MOUSE_BUTTON_LEFT; mb.pressed = down; mb.position = sp; mb.global_position = sp
					Input.parse_input_event(mb)
					await get_tree().process_frame
				print("ALT BUTTON CLICK ", match_view.alt_board)
				match_view.alt_close()
				# điện thoại: đè ô vàng, kéo tới ô 3 (Thuốc), nhấc tay → món Ctrl = ô 3
				var to_scr := func(mp: Vector2) -> Vector2: return match_view.get_global_transform_with_canvas() * mp
				var gold: Vector2 = pad.get_global_transform_with_canvas() * pad._gold_center()
				var send := func(ev: InputEvent): Input.parse_input_event(ev); await get_tree().process_frame
				for step in 2:
					var mb1 := InputEventMouseButton.new(); mb1.button_index = MOUSE_BUTTON_LEFT; mb1.pressed = true; mb1.position = gold; mb1.global_position = gold
					await send.call(mb1)
					var mm := InputEventMouseMotion.new(); mm.position = gold + Vector2(-40, -20); mm.global_position = mm.position
					await send.call(mm)
					var target: Vector2 = to_scr.call(match_view.alt_cell_rect(Vector2i(2, 3) if step == 0 else Vector2i(1, 2)).get_center())
					var mm2 := InputEventMouseMotion.new(); mm2.position = target; mm2.global_position = target
					await send.call(mm2)
					print("GOLD DRAG step%d " % step, match_view.alt_board)
					if step == 1: break   # giữ nguyên ngón để chụp ảnh
					var mb2 := InputEventMouseButton.new(); mb2.button_index = MOUSE_BUTTON_LEFT; mb2.pressed = false; mb2.position = target; mb2.global_position = target
					await send.call(mb2)
					print("GOLD RELEASE sel=", match_view.me().sel, " open=", match_view.alt_board.open)
				await get_tree().create_timer(0.3).timeout
			if args.size() > 6 and args[5] == "shield":   # thử khiên bảo vệ cho 2 người đầu
				for i in 2: match_view.eng.players[i].shield_timer = 2.0; match_view.eng.players[i].invuln = 2.0
				await get_tree().create_timer(0.55).timeout
			if args.size() > 6 and args[5] == "chat":   # thử biểu cảm + chat
				for i in match_view.eng.players.size(): match_view.set_emote(match_view.eng.players[i], Emotes.LIST[i * 2 % 8].id, 5)
				match_view._send_chat(Lang.t("Hi everyone, let's battle!"))
				await get_tree().create_timer(1.6).timeout
			if args.size() > 6 and args[5] == "boom":   # thử tia nổ: bóng tầm 4 của từng đội ở giữa bản đồ
				var e: MatchEngine = match_view.eng
				for i in e.players.size():
					var q: Dictionary = e.players[i]
					var cr: Vector2i = [Vector2i(4, 4), Vector2i(10, 4), Vector2i(4, 9), Vector2i(10, 9)][i % 4]
					for dy in range(-4, 5):
						for dx in range(-4, 5):
							var x := cr.x + dx
							var y := cr.y + dy
							if (dx == 0 or dy == 0) and x >= 0 and y >= 0 and x < Maps.COLS and y < Maps.ROWS:
								var row = e.grid[y]
								row[x] = 0
								e.grid[y] = row
					e.bombs.append({"c": cr.x, "r": cr.y, "timer": 0.01, "power": 4, "owner": q.id, "skill": false, "safe_team": null, "pass": {}})
					q.bombs_placed += 1
				await get_tree().create_timer(0.12).timeout
				get_tree().paused = false
				match_view.set_process(false)   # đứng hình đúng lúc tia nổ đang to nhất
			if args.size() > 6 and args[5] == "push":   # thử khối gỗ trượt: dời 1 khối đẩy được sang phải, chụp lúc đang trượt giữa chừng
				var e3: MatchEngine = match_view.eng
				for r in Maps.ROWS:
					for c in Maps.COLS - 1:
						if e3.grid[r][c] == MatchEngine.PUSH_BOX and e3.grid[r][c + 1] == 0 and not e3.has_meta("pushed"):
							e3.grid[r][c] = 0; e3.grid[r][c + 1] = MatchEngine.PUSH_BOX; e3.set_meta("pushed", true)
							match_view.pushing["%d,%d" % [c + 1, r]] = {"fc": c, "fr": r, "t": -0.4}
							print("PUSH TEST at ", c, ",", r)
			if args.size() > 6 and args[5] == "trap":   # thử bong bóng nhốt người + vỡ bóng + thú cưỡi
				var e2: MatchEngine = match_view.eng
				for i in e2.players.size():
					var q: Dictionary = e2.players[i]
					if i == 1 or i == 2: q.outfit["wing"] = "wing_phoenix"
					if i == 1: q.mount = "owl"
					elif i == 2: q.mount = "ufo"
					else: q.team = e2.players[1].team; q.invuln = 0.0; e2.trap(q, -1)
				await get_tree().create_timer(0.5).timeout
			if args.size() > 6 and args[5].begins_with("end"):
				# end = kết thúc 1 hiệp; end2 = 2 hiệp (Siêu Cấp ra chung cuộc)
				for n in (2 if args[5] == "end2" else 1):
					if n > 0: await get_tree().create_timer(9.0).timeout
					match_view.eng._end({"winners": [0], "reason": Lang.t("Test round end")})
				await get_tree().create_timer(2.0).timeout
				print("RP=", lobby.profile.rp, " coins=", lobby.profile.coins, " wins=", lobby.profile.wins)
	if what == "world":   # bản đồ lớn: --test world <cỡ đội> <giây> [zoom] <ảnh>
		var want_map := 0
		var want_items := args.has("items")
		args.erase("items")
		var want_kick := args.has("kick")
		args.erase("kick")
		var want_behind := args.has("behind")
		args.erase("behind")
		var want_brain := args.has("brain")   # kéo 8 máy tới quanh mình (thử BotBrain ở bản đồ thế giới)
		args.erase("brain")
		var want_ufo := args.has("ufo")   # cưỡi Đĩa Bay, bay sang phải qua hộp tới khối cứng
		args.erase("ufo")
		var want_mapzoom := args.has("mapzoom")   # mở bản đồ to, lăn chuột + chụm 2 ngón
		args.erase("mapzoom")
		var want_conv := -1   # conv / conv2: đứng lên vùng băng chuyền thứ 1 / 2
		if args.has("conv"): want_conv = 0; args.erase("conv")
		if args.has("conv2"): want_conv = 1; args.erase("conv2")
		if args.has("map2"):   # --test world ... map2 <ảnh>: vào thẳng Bản đồ 2
			args.erase("map2")
			want_map = 2
		var want_mode := "arena_world"   # mode=w_survival: chế độ Đại Chiến khác
		var ff := -1.0                   # ff=<giây>: tua nhanh mô phỏng tới giây đấu thứ n của vòng (mình bất tử)
		var want_edge := false           # edge: đứng ngay ngoài vùng an toàn (Sinh Tồn) để thấy ô nháy đỏ
		for a2 in args.duplicate():
			if String(a2).begins_with("mode="): want_mode = String(a2).substr(5); args.erase(a2)
			elif String(a2).begins_with("ff="): ff = float(String(a2).substr(3)); args.erase(a2)
			elif a2 == "edge": want_edge = true; args.erase(a2)
			elif a2 == "altkey" or a2 == "altgold": args.erase(a2); _test_flags[a2] = true   # thử bảng Alt ở bản đồ thế giới
			elif a2 == "monblock": args.erase(a2); _test_flags[a2] = true   # đặt 1 quái ngay trên khối cao cạnh mình (kiểm tra chiều sâu)
			elif a2 == "nearz" or a2 == "house" or a2 == "infectme" or a2 == "holdbomb" or a2 == "pad" or a2 == "zombieme" or a2 == "flag" or a2 == "hero8" or a2 == "bossnow" or a2 == "nest" or a2 == "loot": args.erase(a2); _test_flags[a2] = true
		_start_world({"mode": want_mode, "team_size": int(args[2]), "seed": 7, "map": want_map,
			"players": [{"name": Lang.t("Tester"), "char": "giot", "test_bag": true, "outfit": _test_outfit(), "bar": ["needle", "shield", "potion", "banana", "spring", "dart", "", "", ""],
				"bag": {"needle": 1, "shield": 5, "potion": 1, "banana": 3, "spring": 2, "dart": 1}}]})
		if args.size() > 5: world_view._zoom = float(args[4]); world_view.cam.zoom = Vector2.ONE * world_view._zoom
		if args.size() > 7:   # dời mình tới ô (c, r) để chụp vùng khác: --test world 2 6 1.0 250 250 <ảnh>
			var me := world_view.me
			me.x = int(args[5]) * WorldDef.T + 20; me.y = int(args[6]) * WorldDef.T + 20; me.px = me.x; me.py = me.y
			world_view.cam.position = Vector2(me.x, me.y); world_view.cam.reset_smoothing()
		if ff >= 0.0:
			var wsim: WorldSim = world_view.sim
			var wme: WPlayer = world_view.me
			var guard := 0
			while guard < 30 * 1200:
				guard += 1
				wme.invuln = 99.0
				if wme.state != WPlayer.ALIVE and wsim.mode is SurvivalMode:
					var smc: Vector2i = wsim.mode.center
					var fc := wsim.free_cell_near(smc.x, smc.y, wme)
					if fc >= 0: wsim._place(wme, fc)
				wsim.step()
				var md = wsim.mode
				if md is RoundMode and md.rphase == "play" and md.play_t >= ff: break
				if not (md is RoundMode) and wsim.time >= ff: break
			wsim.events.clear()
			if want_edge and wsim.mode is SurvivalMode:
				var sm: SurvivalMode = wsim.mode
				var wr := sm.warn_r()
				var base_a := (Vector2(wsim.map.center) - Vector2(sm.center)).angle()   # hướng vào trong đảo
				for ang in 64:
					var a3 := base_a + (ang / 2) * 0.1 * (1 if ang % 2 == 0 else -1)
					var cc := sm.center.x + int(cos(a3) * (wr - 4.0))
					var rr := sm.center.y + int(sin(a3) * (wr - 4.0))
					if WorldMap.inside(cc, rr) and wsim.map.tiles[rr * WorldDef.W + cc] == WorldDef.EMPTY:
						wsim._place(wme, rr * WorldDef.W + cc); break
			if _test_flags.has("nearz") or _test_flags.has("zombieme"):   # đứng cạnh xác sống gần nhất (Xác Sống)
				for z in wsim.players:
					if z.zombie and z != wme:
						var fc2 := wsim.free_cell_near(z.col() + 2, z.row(), wme)
						if fc2 >= 0: wsim._place(wme, fc2)
						break
			if wsim.mode is BossMode:
				var bm: BossMode = wsim.mode
				if _test_flags.has("bossnow"):   # đội mình mở khoá, hạ hết tinh anh → boss ra; mình đứng gần đấu trường
					for q in wsim.players: bm.kills[q.team] = 100 if q.team == wme.team else 37; if q.team == wme.team: bm.unlocked[q.team] = true
					bm.mons = bm.mons.filter(func(m): return not m.elite)
					bm._spawn_boss()
					var bb := bm.boss(); bb.hp = int(bb.max_hp * 0.62)
					if _test_flags.has("loot"):   # boss ngã ngay → mưa xu
						bb.hp = 1
						wsim._flame(int(bb.y / 40) * WorldDef.W + int(bb.x / 40), "center", false, wme.id)
					var fc8 := wsim.free_cell_near(bm.arena.x + 4, bm.arena.y + 3, wme)
					if fc8 >= 0: wsim._place(wme, fc8)
				elif _test_flags.has("nest"):   # đứng cạnh ổ quái có tinh anh
					var hv := Vector2(bm.nests[0].c, bm.nests[0].r)
					for m in bm.mons:
						if m.elite: hv = m.home; break
					bm.kills[wme.team] = 33
					var fc9 := wsim.free_cell_near(int(hv.x) + 3, int(hv.y) + 2, wme)
					if fc9 >= 0: wsim._place(wme, fc9)
			if _test_flags.has("hero8") and wsim.mode is HeroMode:   # mình cấp 8, kỹ năng R đang hồi, đứng cạnh đền đầu
				var hm: HeroMode = wsim.mode
				hm.lv[wme.id] = 8; hm.xp[wme.id] = 40
				hm._cd(wme)[1] = 7.0
				var fc7 := wsim.free_cell_near(hm.shrines[1].c + 1, hm.shrines[1].r, wme)
				if fc7 >= 0: wsim._place(wme, fc7)
				hm.shrines[1].by = wme.team; hm.shrines[1].prog = 5.0
			if _test_flags.has("flag") and wsim.mode is SuperMode:   # đứng trong vùng cờ giữa, cờ đang bị kéo dở
				var spm: SuperMode = wsim.mode
				var fl: Dictionary = spm.flags[1]
				fl.cap = -45.0 if spm.fac(wme) == 0 else 45.0
				var fc6 := wsim.free_cell_near(fl.c + 1, fl.r + 1, wme)
				if fc6 >= 0: wsim._place(wme, fc6)
			if _test_flags.has("house") and wsim.mode is ZombieMode:   # đứng mép nhà an toàn đầu tiên
				var hh: Dictionary = wsim.mode.houses[0]
				var fc3 := wsim.free_cell_near(hh.c + 5, hh.r + 3, wme)
				if fc3 >= 0: wsim._place(wme, fc3)
			if _test_flags.has("infectme"): wme.infect = 4.2
			if wsim.mode is TimeBombMode:
				var tbm: TimeBombMode = wsim.mode
				if _test_flags.has("pad"):   # đứng cạnh bệ phóng đầu tiên
					var fc4 := wsim.free_cell_near(tbm.pads[0].c + 3, tbm.pads[0].r, wme)
					if fc4 >= 0: wsim._place(wme, fc4)
				if _test_flags.has("holdbomb"):   # mình cầm 1 quả, đứng cạnh một người đội khác
					if tbm.bombs_tb.is_empty(): tbm.bombs_tb.append({"holder": wme.id, "t": 7.4})
					else: tbm.bombs_tb[0].holder = wme.id; tbm.bombs_tb[0].t = 7.4
					tbm._joined[wme.id] = -99.0
					for q in wsim.players:
						if q.team != wme.team and q.state == WPlayer.ALIVE:
							var fc5 := wsim.free_cell_near(q.col() + 3, q.row(), wme)
							if fc5 >= 0: wsim._place(wme, fc5)
							break
			if _test_flags.has("zombieme") and wsim.mode is ZombieMode: wsim.mode._zombify(wme); wme.zombie_t = 1.0
			wme.invuln = 0.0
			world_view.cam.position = Vector2(wme.x, wme.y); world_view.cam.reset_smoothing()
		if want_items:   # rải Kim, Khiên, Bóng, Thuốc giải cạnh mình để xem có nằm giữa ô không
			var me2 = world_view.me
			var mc := int(me2.x / WorldDef.T); var mr := int(me2.y / WorldDef.T)
			var ts := ["needle", "shield", "bomb", "cure"]
			for k in ts.size(): world_view.sim.items[(mr + 1) * WorldDef.W + mc - 1 + k] = ts[k]
			world_view.debug_cells = Rect2i(mc - 1, mr + 1, ts.size(), 1)
		if want_behind:   # đứng / đặt bóng / vật phẩm ở 3 ô liền nhau ngay phía trên 3 khối (khối phải che chân)
			var sim = world_view.sim
			var me4 = world_view.me
			var W := WorldDef.W
			var mc0 := int(me4.x / WorldDef.T); var mr0 := int(me4.y / WorldDef.T)
			var found := Vector2i(-1, -1)
			for rad in range(1, 60):
				for r in range(mr0 - rad, mr0 + rad):
					for c in range(mc0 - rad, mc0 + rad):
						var ok := true
						for k in 3:   # mình ở ô giữa phải có khối cứng ngay dưới; 2 ô bên trống (có khối dưới càng tốt)
							if not sim.walkable(c + k, r, me4): ok = false
						if sim.map.tiles[(r + 1) * W + c] != WorldDef.SOLID or not WorldScreen.is_block(sim.map.tiles[(r + 1) * W + c + 2]): ok = false   # khối cứng (nhà / cột) cao hơn 1 ô
						if ok: found = Vector2i(c, r); break
					if found.x >= 0: break
				if found.x >= 0: break
			print("BEHIND at ", found)
			me4.x = found.x * WorldDef.T + 20; me4.y = found.y * WorldDef.T + 20; me4.px = me4.x; me4.py = me4.y
			sim.items[found.y * W + found.x + 1] = "fire"
			sim.bombs[found.y * W + found.x + 2] = {"c": found.x + 2, "r": found.y, "owner": 999, "power": 1, "fuse": 30.0, "walk_ok": {}, "remote": false, "slide": ""}
			world_view.cam.position = Vector2(me4.x, me4.y); world_view.cam.reset_smoothing()
		if want_conv >= 0:
			var mp = world_view.sim.map
			var zones: Array = mp.landmarks.filter(func(l): return l.name == Lang.t("Conveyor Belt"))
			print("CONV cells=", mp.conveyors.size(), " zones=", zones.map(func(z): return Vector2i(z.c, z.r)), " styles=", mp.conveyor_style.values().reduce(func(a, v): a[v] = a.get(v, 0) + 1; return a, {}))
			if zones.size() > want_conv:
				var z = zones[want_conv]
				var best := -1; var bd := 1e9
				for ci in mp.conveyors:
					var d: float = Vector2(ci % WorldDef.W, ci / WorldDef.W).distance_to(Vector2(z.c - 3, z.r - 2))
					if d < bd: bd = d; best = ci
				var me5 = world_view.me
				me5.x = (best % WorldDef.W) * WorldDef.T + 20; me5.y = (best / WorldDef.W) * WorldDef.T + 20; me5.px = me5.x; me5.py = me5.y
				world_view.cam.position = Vector2(z.c * WorldDef.T, z.r * WorldDef.T); world_view.cam.reset_smoothing()
				var sx: float = me5.x; var sy: float = me5.y
				await get_tree().create_timer(4.0).timeout
				print("CONV start dir=", mp.conveyors[best], " moved=", Vector2(me5.x - sx, me5.y - sy), " phase=", world_view.sim.phase)
		if want_brain:
			var me8 = world_view.me
			var k8 := 0
			for q in world_view.sim.players:
				if not q.bot or k8 >= 8: continue
				for tries in 80:
					var cc: int = me8.col() + randi_range(-7, 7); var rr: int = me8.row() + randi_range(-7, 7)
					if world_view.sim.map.tile(cc, rr) == WorldDef.EMPTY:
						q.x = cc * WorldDef.T + 20; q.y = rr * WorldDef.T + 20; q.px = q.x; q.py = q.y
						break
				k8 += 1
		if want_ufo:
			var mp7 = world_view.sim.map
			var me7 = world_view.me
			var c7: int = me7.col(); var r7: int = me7.row()
			var found := Vector2i(-1, -1)
			for rr in range(r7 - 30, r7 + 30):   # tìm hàng: trống, HỘP, trống, CỨNG
				for cc in range(c7 - 30, c7 + 30):
					if mp7.tile(cc, rr) == WorldDef.EMPTY and mp7.tile(cc + 1, rr) == WorldDef.BOX and mp7.tile(cc + 2, rr) == WorldDef.EMPTY and mp7.tile(cc + 3, rr) == WorldDef.SOLID:
						found = Vector2i(cc, rr); break
				if found.x >= 0: break
			print("UFO row at ", found)
			world_view.sim.items[found.y * WorldDef.W + found.x + 2] = "power"
			me7.mount = "ufo"; me7.x = found.x * WorldDef.T + 20; me7.y = found.y * WorldDef.T + 20; me7.px = me7.x; me7.py = me7.y
			var pw0: int = me7.power
			await get_tree().create_timer(3.6).timeout   # hết đếm ngược
			var ev7 := InputEventKey.new(); ev7.keycode = KEY_RIGHT; ev7.physical_keycode = KEY_RIGHT; ev7.pressed = true
			Input.parse_input_event(ev7)
			await get_tree().create_timer(1.2).timeout
			print("UFO col=", me7.col(), " start=", found.x, " (qua hộp ở +1, dừng trước khối cứng ở +3 → +2)  item_left=", world_view.sim.items.has(found.y * WorldDef.W + found.x + 2), " power ", pw0, "->", me7.power, " phase=", world_view.sim.phase)
			ev7.pressed = false; Input.parse_input_event(ev7)
			world_view.cam.position = Vector2(me7.x, me7.y); world_view.cam.reset_smoothing()
		if want_mapzoom:
			world_view._toggle(world_view._map_popup)
			await get_tree().process_frame
			var bm = world_view._big_map
			var o: Vector2 = bm.get_global_transform_with_canvas().origin
			var me6 = world_view.me
			var at: Vector2 = Vector2(me6.x, me6.y) / WorldDef.T / Vector2(WorldDef.W, WorldDef.H) * bm.size
			for k in 6:   # lăn chuột lên 6 nấc tại chỗ mình đứng
				var w := InputEventMouseButton.new(); w.button_index = MOUSE_BUTTON_WHEEL_UP; w.pressed = true; w.factor = 1.0
				w.position = o + at; w.global_position = w.position
				Input.parse_input_event(w)
				await get_tree().process_frame
			print("MAPZOOM wheel zoom=", bm.zoom, " src=", bm.src_rect())
			# chụm 2 ngón ra xa: 60px -> 180px
			var c: Vector2 = o + at
			for t in [[0, c - Vector2(30, 0)], [1, c + Vector2(30, 0)]]:
				var ev := InputEventScreenTouch.new(); ev.index = t[0]; ev.position = t[1]; ev.pressed = true
				Input.parse_input_event(ev)
			await get_tree().process_frame
			for st in range(1, 7):
				for t in [[0, -1], [1, 1]]:
					var dr := InputEventScreenDrag.new(); dr.index = t[0]; dr.position = c + Vector2(t[1] * (30 + st * 10), 0)
					Input.parse_input_event(dr)
				await get_tree().process_frame
			for t in [0, 1]:
				var ev2 := InputEventScreenTouch.new(); ev2.index = t; ev2.position = c; ev2.pressed = false
				Input.parse_input_event(ev2)
			await get_tree().process_frame
			print("MAPZOOM pinch zoom=", bm.zoom, " popup_open=", world_view._map_popup.visible, " small_zoom=", world_view.minimap.zoom)
		if want_kick: await get_tree().create_timer(3.5).timeout   # chờ hết đếm ngược
		if want_kick:   # giày đá bóng: tìm hướng có 5 ô trống, đặt giày ô kế bên, bóng cách 3 ô, giữ phím đi tới
			var sim = world_view.sim
			var me3 = world_view.me
			var mc := int(me3.x / WorldDef.T); var mr := int(me3.y / WorldDef.T)
			for dn in ["right", "left", "down", "up"]:
				var v: Vector2i = sim.DIRS[dn]
				var ok := true
				for k in range(1, 7): if not sim.walkable(mc + v.x * k, mr + v.y * k, me3): ok = false
				if not ok: continue
				sim.items[(mr + v.y) * WorldDef.W + mc + v.x] = "kick"
				var bc := mc + v.x * 3; var br := mr + v.y * 3
				sim.bombs[br * WorldDef.W + bc] = {"c": bc, "r": br, "owner": 999, "power": 1, "fuse": 30.0, "walk_ok": {}, "remote": false, "slide": ""}
				world_view.pad.dir = dn
				await get_tree().create_timer(1.6).timeout
				world_view.pad.dir = ""
				var at := []
				for bi in sim.bombs: if sim.bombs[bi].owner == 999: at.append(Vector2i(sim.bombs[bi].c, sim.bombs[bi].r))
				print("KICK dir=", dn, " can_kick=", me3.can_kick, " me=", Vector2i(int(me3.x / WorldDef.T), int(me3.y / WorldDef.T)), " bomb start=", Vector2i(bc, br), " now=", at)
				break
		await get_tree().create_timer(float(args[3])).timeout
		if args.size() > 8 and args[7] == "end": world_view.sim.time = 1e6
		for pop in ["board", "map", "settings"]:   # --test world 2 4 1.0 250 262 board <ảnh>: mở popup
			if args.size() > 8 and args[7] == pop: world_view._toggle({"board": world_view._board_popup, "map": world_view._map_popup, "settings": world_view._settings_popup}[pop])
		if args.size() > 8 and args[7] == "items":   # rải mọi vật phẩm quanh mình + cưỡi rùa
			var keys := WorldSim.ITEM_ODDS.keys()
			for k in keys.size():
				var c := world_view.me.col() - 4 + k % 9
				var r := world_view.me.row() + 1 + k / 9
				world_view.sim.items[r * WorldDef.W + c] = keys[k]
			world_view.me.mount = "turtle"
		if args.size() > 8 and args[7] == "run":   # chạy + đặt bóng: thấy vệt chạy, thú cưng, skin bóng
			var me2: WPlayer = world_view.me
			me2.speed = 9
			world_view.sim.place_bomb(me2)
			for k in range(1, 14): world_view.sim.map.set_tile(me2.col() + k, me2.row(), WorldDef.EMPTY)   # dọn đường chạy
			world_view.pad.dir = "right"   # giả lập kéo joystick
			await get_tree().create_timer(0.6).timeout
		if args.size() > 8 and args[7] == "shield":   # thử khiên bảo vệ
			world_view.me.shield_t = 2.0; world_view.me.invuln = 2.0
			await get_tree().create_timer(0.3).timeout
		if args.size() > 8 and args[7] == "trap":   # thử bong bóng nhốt người
			world_view.sim.trap(world_view.me, -1)
			await get_tree().create_timer(1.0).timeout
	if what == "timing":   # đo thời lượng hoạt cảnh gốc (giây)
		for n in ["Bomb/Bomb00", "Bomb/Bubble00", "Item/ItemBomb"]:
			var sp := OrigArt.sprite("fx", n)
			print("TIMING ", n, " ", OrigArt.seq_time(sp.seq) if sp.has("seq") else -1.0)
		print("TIMING BombDeco/Bomb001 ", OrigArt.seq_time(OrigArt.sprite("bombdeco", "Bomb001").seq))
		var bx := OrigArt.sprite("map/Tile00", "BoxRed")
		print("TIMING Tile00/BoxRed Broken ", OrigArt.seq_time(bx.brk))
		print("TIMING Tile00/Windmill ", OrigArt.seq_time(OrigArt.sprite("map/Tile00", "Windmill").def))
		for a in ["Blink", "Faint", "Die", "Hurrah", "Start"]: print("TIMING C01 ", a, " ", OrigArt.anim_length("C01", a))
	if (_test_flags.has("altkey") or _test_flags.has("altgold")) and world_view != null:
		var pv = world_view._pv
		var wm = world_view.me
		print("ALT bar=", wm.bar, " sel=", world_view.sim.sel_slot(wm))
		if _test_flags.has("altkey"):
			var ev := InputEventKey.new(); ev.keycode = KEY_ALT; ev.pressed = true
			Input.parse_input_event(ev)
			await get_tree().process_frame
			await get_tree().process_frame
			print("ALT key open=", pv.alt_board.open)
			for kk in [KEY_RIGHT]:
				var e2 := InputEventKey.new(); e2.keycode = kk; e2.pressed = true
				Input.parse_input_event(e2)
				await get_tree().process_frame
			print("ALT cursor=", pv.alt_board.cur, " slot=", pv.alt_slot_at(pv.alt_board.cur))
		else:
			var tp = world_view.pad
			tp._gold_board(100)
			var c: Vector2 = pv.alt_cell_rect(Vector2i(2, 3)).get_center()   # ô 3 (dưới X)
			print("ALT gold open=", pv.alt_board.open, " hover=", pv.alt_hover(c))
			pv.alt_pick(false)
			print("ALT picked sel=", wm.sel, " open=", pv.alt_board.open)
	if _test_flags.has("monblock") and world_view != null and world_view.sim.mode.get("mons") != null:
		var mo = world_view.sim.mode
		var mp = world_view.sim.map
		var me9 = world_view.me
		var done9 := false
		for rr in range(me9.row() - 4, me9.row() + 5):
			for cc in range(me9.col() - 6, me9.col() + 7):
				if done9: break
				if mp.tile(cc, rr) == WorldDef.SOLID and mp.tile(cc, rr - 1) == WorldDef.EMPTY and not mo.mons.is_empty():
					for k9 in mini(2, mo.mons.size()):
						var m9: Dictionary = mo.mons[k9]
						m9.x = cc * WorldDef.T + 20 + k9 * 28; m9.y = (rr - 1) * WorldDef.T + 24
						if "speed" in m9: m9.speed = 0.0
					world_view.cam.position = Vector2(cc * WorldDef.T, rr * WorldDef.T); world_view.cam.reset_smoothing()
					print("MONBLOCK monster at ", cc, ",", rr - 1, " above solid ", cc, ",", rr)
					done9 = true
	await get_tree().create_timer(0.5).timeout
	await RenderingServer.frame_post_draw
	if world_view != null and world_view.sim != null:   # thống kê bộ não máy (bản đồ thế giới)
		var bs: Dictionary = world_view.sim.brain_stat
		var near := world_view.sim.players.filter(func(q): return q.bot and q.ai_brain_on).size()
		print("WBRAIN thinks=%d avg %.2fms max %.1fms  bots_near=%d  tick=%.2fms ai=%.2fms | brain: nhốt %d tự nhốt %d | cũ: nhốt %d tự nhốt %d" % [bs.n, bs.us / 1000.0 / maxf(1, bs.n), bs.max / 1000.0, near, world_view.sim.perf.tick_ms, world_view.sim.perf.ai_ms, bs.get("traps", 0), bs.get("selfk", 0), bs.get("old_traps", 0), bs.get("old_selfk", 0)])
	get_viewport().get_texture().get_image().save_png(out)
	print("SAVED ", out)
	get_tree().quit()
