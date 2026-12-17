class_name TradeWindow
extends Node
## Cửa sổ giao dịch (đối phương hiện là máy giả lập). Gắn vào lớp phủ hộp thoại, đóng hộp thoại = huỷ.

const ACCEPT_CHANCE := 0.85

static var bot_profiles := {}   # tên máy → hồ sơ (giữ trong phiên để giao dịch nhiều lần vẫn nhất quán)

var lobby: LobbyScreen
var nick := ""
var session: TradeSession
var dim: ColorRect
var _slots: Array = [null, null]
var _money_label: Label
var _spin: SpinBox
var _status: Array = [null, null]
var _inv: GridContainer
var _lock_btn: Button
var _ok_btn: Button
var _msg: Label
var _seen: Array = [{}, {}]      # để tô sáng ô vừa đổi
var _marks := {}
var _bot_t := 1.2                # giây tới lần máy hành động kế tiếp
var _bot_offered := false
var _shown := ""

## gửi lời mời; máy trả lời sau một lúc
static func invite(lobby: LobbyScreen, who) -> void:
	var nick: String = who.name
	if Inventory.gm_blocked(lobby.acc.username):
		UI.toast(lobby, Lang.t("GM accounts cannot sell or trade"))
		return
	var md := UI.modal(lobby, Lang.t("TRADE"), 420)
	UI.label(md[1], Lang.t("Waiting for %s to accept...") % nick, 15, UI.SKY).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UI.button(UI.acts(md[1]), Lang.t("CANCEL"), func(): md[0].queue_free(), "ghost")
	var wait := Timer.new()   # con của hộp thoại → huỷ lời mời thì không còn gọi
	wait.one_shot = true
	wait.wait_time = randf_range(1.0, 2.5)
	wait.autostart = true
	md[0].add_child(wait)
	wait.timeout.connect(func():
		md[0].queue_free()
		if randf() > ACCEPT_CHANCE: UI.toast(lobby, Lang.t("%s declined the trade") % nick)
		else: open(lobby, nick))

static func open(lobby: LobbyScreen, nick: String) -> TradeWindow:
	if not bot_profiles.has(nick): bot_profiles[nick] = TradeSession.bot_profile(lobby.profile.owned)
	var w := TradeWindow.new()
	w.lobby = lobby
	w.nick = nick
	w.session = TradeSession.new(lobby.profile, bot_profiles[nick])
	w._build()
	return w

func _build() -> void:
	var md := UI.modal(lobby, Lang.t("TRADE with %s") % nick, 900)
	dim = md[0]
	dim.add_child(self)
	var cols := UI.hbox(md[1], 14)
	for side in 2:
		var v := UI.vbox(cols, 6)
		v.custom_minimum_size = Vector2(430, 0)
		UI.label(v, Lang.t("You give") if side == 0 else Lang.t("%s gives") % nick, 14, UI.YELLOW, false, "black")
		var grid := GridContainer.new()
		grid.columns = 4
		grid.add_theme_constant_override("h_separation", 6)
		grid.add_theme_constant_override("v_separation", 6)
		v.add_child(grid)
		_slots[side] = grid
		var mr := UI.hbox(v, 8)
		mr.add_child(CoinIcon.make("g", 24))
		UI.label(mr, Lang.t("Coins"), 13, Color(CoinIcon.COLOR), false, "black")
		if side == 0:
			_spin = SpinBox.new()
			_spin.max_value = Inventory.count(lobby.profile, TradeSession.xu_goods(1))
			_spin.custom_minimum_size = Vector2(130, 0)
			_spin.value_changed.connect(func(n): session.set_money(0, int(n)))
			mr.add_child(_spin)
		else:
			_money_label = UI.label(mr, "0", 16, Color.WHITE, false, "black")
		var have: int = Inventory.count(session.profiles[side], TradeSession.xu_goods(1))
		UI.label(mr, Lang.t("(has %s)") % Shop.fmt_num(have), 12, UI.SKY)
		_status[side] = UI.label(v, "", 12, UI.MUTED, false, "black")
	UI.label(md[1], Lang.t("Your bag — tap to put on the table, tap a slot to take it back"), 12, UI.SKY)
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(0, 118)
	sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	md[1].add_child(sc)
	_inv = GridContainer.new()
	_inv.columns = 999
	sc.add_child(_inv)
	for g in Inventory.list_goods(lobby.profile):
		var one: Dictionary = g
		GoodsView.cell(_inv, lobby, one, ("x%d" % one.n) if one.k == "stock" else Inventory.name_of(one), func(): _put(one))
	_msg = UI.label(md[1], "", 13, Color("#fca5a5"), false, "black")
	_msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var acts := UI.acts(md[1])
	UI.button(acts, Lang.t("CANCEL"), _close, "ghost", 14)
	_lock_btn = UI.button(acts, Lang.t("🔒 LOCK"), _lock, "blue", 14, Vector2(150, 36))
	_ok_btn = UI.button(acts, Lang.t("CONFIRM"), _confirm, "gold", 14, Vector2(170, 36))
	_refresh()

## bấm món trong túi: vật phẩm cộng thêm 1 mỗi lần
func _put(g: Dictionary) -> void:
	var one := g.duplicate()
	if one.k == "stock":
		var i := session.index_of(0, one)
		one.n = 1 if i < 0 else mini(int(session.items[0][i].n) + 1, g.n)
	_msg.text = session.put(0, one)

func _apply_money() -> void:
	if _spin.get_line_edit().has_focus(): _spin.apply()   # apply() lúc không gõ có thể đọc chữ cũ chưa vẽ lại

func _lock() -> void:
	_apply_money()
	if session.is_empty(): _msg.text = Lang.t("Nothing on the table yet")
	session.lock(0)

func _confirm() -> void:
	_apply_money()
	_msg.text = session.confirm(0)
	_bot_t = 0.8
	if session.done: _finish()

func _finish() -> void:
	lobby.save()
	Sfx.play("buy")
	UI.toast(lobby, Lang.t("Trade with %s complete!") % nick)
	_close()

func _close() -> void:
	if not is_instance_valid(dim) or dim.is_queued_for_deletion(): return
	dim.queue_free()
	lobby.render()

func _process(delta: float) -> void:
	if session.done or dim.is_queued_for_deletion(): return
	session.tick(delta)
	_bot_t -= delta
	if _bot_t <= 0.0: _bot_step()
	var state := str([session.items, session.money, session.locked, session.confirmed, ceili(session.wait)])
	if state != _shown: _refresh()

func _bot_step() -> void:
	_bot_t = 1.0
	if not _bot_offered:
		_bot_offered = true
		session.bot_offer()
	elif session.locked[0] and not session.locked[1]:
		if session.bot_happy(): session.lock(1)
		else: _msg.text = Lang.t("%s: that's not enough, add something and lock again") % nick
	elif session.confirmed[0] and session.can_confirm(1):
		_msg.text = session.confirm(1)
		if session.done: _finish()

func _refresh() -> void:
	_shown = str([session.items, session.money, session.locked, session.confirmed, ceili(session.wait)])
	for side in 2:
		var now := {}
		for g in session.offer(side): now["%s:%s" % [g.k, g.id]] = g.n
		for key in now:
			if _seen[side].get(key, 0) != now[key]: _marks["%d:%s" % [side, key]] = true
		_seen[side] = now
		if session.locked[0] and session.locked[1]: _marks.clear()
		UI.clear(_slots[side])
		for i in TradeSession.SLOTS:
			var g: Dictionary = session.items[side][i] if i < session.items[side].size() else {}
			var marked: bool = not g.is_empty() and _marks.has("%d:%s:%s" % [side, g.k, g.id])
			var caption := "" if g.is_empty() else (("x%d" % g.n) if g.k == "stock" else Inventory.name_of(g))
			var cb := Callable()
			if side == 0: cb = func(): session.remove(0, i)
			var edge := UI.YELLOW if marked else (Color("#4ade80") if session.locked[side] else Color("#3fa9ff55"))
			GoodsView.cell(_slots[side], lobby, g, caption, cb, edge)
		var st := Lang.t("Not locked")
		if session.confirmed[side]: st = Lang.t("✅ Confirmed")
		elif session.locked[side]: st = Lang.t("🔒 Locked")
		_status[side].text = st
		_status[side].add_theme_color_override("font_color", Color("#86efac") if session.locked[side] else UI.MUTED)
	_money_label.text = Shop.fmt_num(session.money[1])
	_lock_btn.disabled = session.locked[0]
	_ok_btn.disabled = not session.can_confirm(0)
	_ok_btn.text = Lang.t("CONFIRM") if session.wait <= 0.0 else "%s (%d)" % [Lang.t("CONFIRM"), ceili(session.wait)]
