class_name PlayerMenu
## Menu nổi khi bấm vào người chơi khác trên bản đồ sảnh.

static func open(lobby: LobbyScreen, who, at: Vector2) -> void:
	var nick: String = who.name
	var hub := lobby.hub
	var layer := Control.new()   # phủ cả màn: bấm ra ngoài thì đóng
	layer.name = "PlayerMenu"
	lobby.add_child(layer)
	layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.gui_input.connect(func(e): if e is InputEventMouseButton and e.pressed: layer.queue_free())
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", UI.panel_box())
	layer.add_child(pc)
	var v := UI.vbox(pc, 4)
	UI.h3(v, "%s   Lv.%d" % [nick, who.level], 15).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var blocked := hub.is_blocked(nick)
	var rows := [
		[Lang.t("💬 Private chat"), func(): hub.start_whisper(nick), blocked],
		[Lang.t("🤝 Trade"), func(): TradeWindow.invite(lobby, who), blocked],
		[Lang.t("🏪 View stall"), func():
			MarketService.restock(nick)
			lobby.open_market("bot:" + nick), false],
		[Lang.t("👤 View profile"), func(): info(lobby, who), false],
		[Lang.t("✅ Unblock") if blocked else Lang.t("🚫 Block"), func(): toggle_block(lobby, nick), false],
	]
	for r in rows:
		var cb: Callable = r[1]
		var b := UI.button(v, r[0], func(): layer.queue_free(); cb.call(), "dark", 13, Vector2(190, 32))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.disabled = r[2]
	pc.reset_size()
	pc.position = (at + Vector2(14, -40)).clamp(Vector2(8, 8), Vector2(1272, 712) - pc.size)

static func toggle_block(lobby: LobbyScreen, nick: String) -> void:
	var list: Array = lobby.profile.get("blocked", [])
	if list.has(nick): list.erase(nick)
	else:
		list.append(nick)
		if lobby.hub.whisper_to == nick: lobby.hub.start_whisper("")
	lobby.profile.blocked = list
	lobby.save()
	UI.toast(lobby, (Lang.t("Blocked %s") if list.has(nick) else Lang.t("Unblocked %s")) % nick)

static func info(lobby: LobbyScreen, who) -> void:
	var md := UI.modal(lobby, who.name, 380)
	var c := CenterContainer.new()
	md[1].add_child(c)
	c.add_child(lobby._avatar(func(): return who.char_id, Vector2(150, 160), func(): return who.outfit, "pf"))
	var l := UI.label(md[1], "Lv.%d • %s" % [who.level, Chars.by_id(who.char_id).get("name", "")], 14, UI.SKY)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UI.button(UI.acts(md[1]), Lang.t("CLOSE"), func(): md[0].queue_free(), "ghost")
