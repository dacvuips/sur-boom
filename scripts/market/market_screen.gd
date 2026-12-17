class_name MarketScreen
extends Node
## Giao diện chợ: Món hàng | Gian hàng | Gian hàng của tôi | Hộp thu. Gắn vào lớp phủ hộp thoại.

const PAGE := 40
const COLS := 5
const TABS := [["items", "Listings"], ["stalls", "Stalls"], ["mine", "My stall"], ["mail", "Collect"]]
const GROUPS := [["all", "All"], ["costume", "OUTFITS"], ["avatar", "AVATAR GEAR"], ["character", "CHARACTERS"], ["slot", "SLOT DECOR"], ["item", "ITEMS"], ["other", "OTHER"]]
const SORTS := [["new", "Newest"], ["cheap", "Cheapest"], ["dear", "Most expensive"]]

var lobby: LobbyScreen
var dim: ColorRect
var user := ""
var tab := "items"
var f := {"group": "all", "text": "", "min": 0, "max": 0, "sort": "new", "char": ""}
var page := 0
var db := {}
var _wallet: Label
var _tabs: HBoxContainer
var _body: VBoxContainer
var _grid: GridContainer
var _pager: HBoxContainer

static func open(lobby: LobbyScreen, seller := "") -> MarketScreen:
	var m := MarketScreen.new()
	m.lobby = lobby
	m.user = lobby.acc.username.to_lower()
	if seller != "": m.f.seller = seller
	MarketService.restock()
	m._build()
	return m

func _build() -> void:
	var md := UI.modal(lobby, Lang.t("MARKET"), 1060)
	dim = md[0]
	dim.add_child(self)
	_wallet = UI.label(md[1], "", 13, UI.YELLOW, false, "black")
	_wallet.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tabs = UI.hbox(md[1], 6)
	_tabs.alignment = BoxContainer.ALIGNMENT_CENTER
	_body = UI.vbox(md[1], 8)
	_body.custom_minimum_size = Vector2(1030, 470)
	UI.button(UI.acts(md[1]), Lang.t("CLOSE"), func(): dim.queue_free(); lobby.render(), "ghost")
	show_tab(tab)

func show_tab(id: String) -> void:
	tab = id
	page = 0
	db = MarketService.load_db()
	_wallet.text = Lang.t("Your Coins: %s") % Shop.fmt_num(int(lobby.profile.get("xu", 0)))
	UI.clear(_tabs)
	for t in TABS:
		var tid: String = t[0]
		UI.button(_tabs, Lang.t(t[1]), func(): f.erase("seller"); show_tab(tid), "gold" if tid == tab else "dark", 14, Vector2(150, 34))
	UI.clear(_body)
	match tab:
		"items": _items_tab()
		"stalls": _stalls_tab()
		"mine": _mine_tab()
		"mail": _mail_tab()

func _scroll(height: float) -> GridContainer:
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(1030, height)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_body.add_child(sc)
	var grid := GridContainer.new()
	grid.columns = COLS
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	sc.add_child(grid)
	return grid

func _option(parent: Node, items: Array, current: String, on_pick: Callable) -> void:
	var o := OptionButton.new()
	o.focus_mode = Control.FOCUS_NONE
	for i in items.size():
		o.add_item(Lang.t(items[i][1]), i)
		if items[i][0] == current: o.select(i)
	o.item_selected.connect(func(i): on_pick.call(items[i][0]))
	parent.add_child(o)

# ---------------------------------------------------------------- món hàng
func _items_tab() -> void:
	var cats := HFlowContainer.new()
	cats.add_theme_constant_override("h_separation", 5)
	_body.add_child(cats)
	for g in GROUPS:
		var gid: String = g[0]
		UI.button(cats, Lang.t(g[1]), func(): f.group = gid; show_tab("items"), "yellow" if f.group == gid else "dark", 12)
	var row := UI.hbox(_body, 8)
	var search := UI.input(row, Lang.t("Search item, seller or stall topic..."), 40)
	search.custom_minimum_size = Vector2(300, 0)
	search.text = f.text
	search.text_changed.connect(func(t): f.text = t; page = 0; _fill_items())
	for k in ["min", "max"]:
		var e := UI.input(row, Lang.t("Min price") if k == "min" else Lang.t("Max price"), 7)
		e.custom_minimum_size = Vector2(96, 0)
		if int(f[k]) > 0: e.text = str(f[k])
		e.text_changed.connect(func(t): f[k] = int(t); page = 0; _fill_items())
	_option(row, SORTS, f.sort, func(v): f.sort = v; page = 0; _fill_items())
	var fit := CheckBox.new()
	fit.text = Lang.t("Fits my character")
	fit.button_pressed = f.char != ""
	fit.toggled.connect(func(on): f.char = Chars.by_id(lobby.profile.character).get("orig", "") if on else ""; page = 0; _fill_items())
	row.add_child(fit)
	if f.has("seller"):
		var st: Dictionary = MarketService.stalls(db).get(f.seller, {})
		var head := UI.hbox(_body, 8)
		var title: String = st.get("title", "")
		UI.h3(head, "🏪 %s%s" % [st.get("name", String(f.seller).trim_prefix("bot:")), (" — " + title) if title != "" else ""], 17)
		UI.button(head, Lang.t("See all stalls"), func(): f.erase("seller"); show_tab("stalls"), "dark", 12)
	_grid = _scroll(300 if f.has("seller") else 345)
	_pager = UI.hbox(_body, 6)
	_pager.alignment = BoxContainer.ALIGNMENT_CENTER
	_fill_items()

func _fill_items() -> void:
	var list := MarketService.search(db, f)
	var pages := maxi(1, ceili(list.size() / float(PAGE)))
	page = clampi(page, 0, pages - 1)
	UI.clear(_grid)
	UI.clear(_pager)
	if list.is_empty(): UI.label(_grid, Lang.t("Nothing matches"), 13, UI.MUTED)
	for l in list.slice(page * PAGE, (page + 1) * PAGE): _card(_grid, l)
	UI.label(_pager, Lang.t("%d listings") % list.size(), 12, UI.SKY)
	if pages > 1:
		UI.button(_pager, "◀", func(): page -= 1; _fill_items(), "dark", 12)
		UI.label(_pager, "%d/%d" % [page + 1, pages], 12, UI.SKY)
		UI.button(_pager, "▶", func(): page += 1; _fill_items(), "dark", 12)

func _card(grid: GridContainer, l: Dictionary) -> void:
	var pc := PanelContainer.new()
	pc.custom_minimum_size = Vector2(198, 0)
	pc.add_theme_stylebox_override("panel", UI.grad(UI.DARK, UI.DARK, 12, 2, Color("#3fa9ff55"), Color.TRANSPARENT, 0, Color.TRANSPARENT, 5))
	grid.add_child(pc)
	var v := UI.vbox(pc, 2)
	var c := CenterContainer.new()
	v.add_child(c)
	c.add_child(GoodsView.thumb(lobby, l.goods))
	var nm := Inventory.name_of(l.goods) + ("  x%d" % l.goods.n if l.goods.n > 1 else "")
	for row in [[nm, 11, Color.WHITE], [GoodsView.price_text(l.price) + (Lang.t(" each") if l.goods.n > 1 else ""), 13, UI.YELLOW], [l.name, 11, UI.SKY]]:
		var lb := UI.label(v, row[0], row[1], row[2], false, "black")
		lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lb.clip_text = true
		lb.custom_minimum_size = Vector2(188, 0)
	var pitch := UI.label(v, "“%s”" % l.pitch if l.get("pitch", "") != "" else " ", 11, Color("#bbf7d0"), false, "black")   # lời rao (một dòng, đủ chữ ở hộp xem món)
	pitch.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pitch.clip_text = true
	pitch.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	pitch.custom_minimum_size = Vector2(188, 0)
	if l.seller == user: UI.button(v, Lang.t("Remove"), func(): _cancel(l.id), "red", 11)
	else: UI.button(v, Lang.t("View / Buy"), func(): _detail(l), "gold", 11)

## xem một món: mặc thử, so giá Siêu Thị, chọn số lượng, mua
func _detail(l: Dictionary) -> void:
	var g: Dictionary = l.goods
	var it := Inventory.item_of(g)
	var md := UI.modal(lobby, Inventory.name_of(g), 460)
	var close := func():
		lobby.shop_try = {}; lobby.shop_try_char = ""
		md[0].queue_free()
	var c := CenterContainer.new()
	md[1].add_child(c)
	lobby.shop_try = {}
	lobby.shop_try_char = ""
	if g.k == "own":   # mặc thử lên khung xem trước của Siêu Thị
		var note := UI.label(md[1], "", 1)
		lobby._shop_try(it, note)
		note.visible = false
		var pvw := CharArt.Art.new(lobby._draw_shop_preview, Vector2(206, 256), true)
		pvw.clip_contents = true
		c.add_child(pvw)
	else: c.add_child(GoodsView.thumb(lobby, g))
	var st: Dictionary = MarketService.stalls(db).get(l.seller, {})
	var lines := [Lang.t("Seller: %s") % l.name]
	if st.get("title", "") != "": lines.append("🏪 " + st.title)
	lines.append(Lang.t("Price: %s") % GoodsView.price_text(l.price))
	if not it.is_empty(): lines.append(Lang.t("Shop price: about %s") % GoodsView.price_text(MarketService.xu_value(Inventory.goods(g.k, g.id, 1))))
	if g.k == "own" and lobby.profile.owned.has(g.id): lines.append(Lang.t("You already own this item"))
	for line in lines: UI.label(md[1], line, 14, UI.SKY).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if l.get("pitch", "") != "":
		var say := UI.label(md[1], "“%s”" % l.pitch, 14, Color("#bbf7d0"), true, "black")
		say.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var qty: SpinBox = null
	if g.n > 1:
		var row := UI.hbox(md[1], 8)
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		UI.label(row, Lang.t("Quantity (max %d)") % g.n, 13, UI.SKY)
		qty = SpinBox.new()
		qty.min_value = 1
		qty.max_value = g.n
		row.add_child(qty)
	var err := UI.label(md[1], "", 13, Color("#fca5a5"), true, "black")
	err.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var acts := UI.acts(md[1])
	UI.button(acts, Lang.t("CANCEL"), close, "ghost")
	var buy := UI.button(acts, "", func():
		if qty != null: qty.apply()
		var n := 1 if qty == null else int(qty.value)
		var msg := MarketService.buy(lobby.profile, user, l.id, n)
		if msg != "": Sfx.play("error"); err.text = msg; return
		lobby.save()
		Sfx.play("buy")
		close.call()
		UI.toast(lobby, Lang.t("Bought %s!") % Inventory.name_of(g))
		show_tab(tab), "gold", 14, Vector2(200, 36))
	var label := func(n): buy.text = Lang.t("BUY — %s") % GoodsView.price_text(l.price * int(n))
	label.call(1)
	if qty != null: qty.value_changed.connect(label)
	buy.disabled = g.k == "own" and lobby.profile.owned.has(g.id)

func _cancel(id: int) -> void:
	var err := MarketService.cancel(lobby.profile, user, id)
	if err == "": lobby.save()
	UI.toast(lobby, err if err != "" else Lang.t("Listing removed"))
	show_tab(tab)

# ---------------------------------------------------------------- gian hàng
func _stalls_tab() -> void:
	var row := UI.hbox(_body, 8)
	var search := UI.input(row, Lang.t("Search stall topic or seller..."), 40)
	search.custom_minimum_size = Vector2(400, 0)
	var grid := _scroll(420)
	grid.columns = 3
	var all := MarketService.stalls(db)
	var fill := func(text: String):
		UI.clear(grid)
		var t := text.strip_edges().to_lower()
		for seller in all:
			var s: Dictionary = all[seller]
			if t != "" and not (String(s.name) + " " + String(s.title)).to_lower().contains(t): continue
			var sid: String = seller
			UI.button(grid, "🏪 %s\n%s\n%s" % [s.title if s.title != "" else Lang.t("(no topic)"), s.name, Lang.t("%d listings") % s.count],
				func(): f = {"group": "all", "text": "", "min": 0, "max": 0, "sort": "new", "char": "", "seller": sid}; show_tab("items"),
				"yellow" if sid == user else "dark", 13, Vector2(334, 76))
	search.text_changed.connect(fill)
	fill.call("")

# ---------------------------------------------------------------- gian hàng của tôi
func _mine_tab() -> void:
	if Inventory.gm_blocked(user):
		UI.label(_body, Lang.t("GM accounts cannot sell or trade"), 15, Color("#fca5a5"), false, "black")
		return
	var row := UI.hbox(_body, 8)
	UI.label(row, Lang.t("Stall topic"), 13, UI.SKY, false, "black")
	var title := UI.input(row, Lang.t("e.g. Cheap wings!"), MarketService.TITLE_LEN)
	title.custom_minimum_size = Vector2(380, 0)
	title.text = MarketService.stall_title(db, user)
	var save_title := func():
		MarketService.set_title(user, lobby.acc.nickname, title.text)
		db = MarketService.load_db()
		UI.toast(lobby, Lang.t("Stall topic saved"))
	title.text_submitted.connect(func(_t): save_title.call())
	UI.button(row, Lang.t("Save"), save_title, "blue", 13)
	UI.spacer(row)
	var mine := MarketService.listings_of(db, user)
	UI.label(row, "%d/%d" % [mine.size(), MarketService.MAX_LISTINGS], 13, UI.SKY)
	UI.button(row, Lang.t("➕ Sell an item"), _picker, "gold", 14)
	var grid := _scroll(405)
	if mine.is_empty(): UI.label(grid, Lang.t("You have nothing on sale"), 13, UI.MUTED)
	for l in mine: _card(grid, l)

## chọn món trong túi để đăng bán
func _picker() -> void:
	var md := UI.modal(lobby, Lang.t("Choose what to sell"), 800)
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(770, 400)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	md[1].add_child(sc)
	var grid := GridContainer.new()
	grid.columns = 8
	sc.add_child(grid)
	var list := Inventory.list_goods(lobby.profile)
	if list.is_empty(): UI.label(grid, Lang.t("Your bag is empty"), 13, UI.MUTED)
	for g in list:
		var one: Dictionary = g
		GoodsView.cell(grid, lobby, one, ("x%d" % one.n) if one.k != "own" else Inventory.name_of(one), func(): md[0].queue_free(); _sell_form(one))
	UI.button(UI.acts(md[1]), Lang.t("CANCEL"), func(): md[0].queue_free(), "ghost")

func _sell_form(g: Dictionary) -> void:
	var md := UI.modal(lobby, Lang.t("SELL: %s") % Inventory.name_of(g), 460)
	var c := CenterContainer.new()
	md[1].add_child(c)
	c.add_child(GoodsView.thumb(lobby, g))
	var form := GridContainer.new()
	form.columns = 2
	form.add_theme_constant_override("h_separation", 12)
	form.add_theme_constant_override("v_separation", 8)
	var fc := CenterContainer.new()
	fc.add_child(form)
	md[1].add_child(fc)
	UI.label(form, Lang.t("Quantity (max %d)") % g.n, 13, UI.SKY)
	var qty := SpinBox.new()
	qty.min_value = 1
	qty.max_value = g.n
	form.add_child(qty)
	var hint := Label.new()
	var price := SpinBox.new()
	price.custom_minimum_size = Vector2(150, 0)
	var unit := Inventory.goods(g.k, g.id, 1)
	var b := MarketService.price_bounds(unit)
	price.max_value = b[1]
	price.min_value = b[0]
	price.value = clampi(MarketService.xu_value(unit), b[0], b[1])
	hint.text = Lang.t("Allowed: %s – %s") % [Shop.fmt_num(b[0]), Shop.fmt_num(b[1])]
	UI.label(form, Lang.t("Price each (Coins)"), 13, UI.SKY)
	form.add_child(price)
	hint.add_theme_font_size_override("font_size", 12)
	hint.add_theme_color_override("font_color", UI.MUTED)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	md[1].add_child(hint)
	UI.label(md[1], Lang.t("5% fee when sold • the listing lasts 48 hours"), 12, UI.MUTED).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UI.label(md[1], Lang.t("Sales pitch (required)"), 13, UI.SKY).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var pitch := UI.input(md[1], Lang.t("e.g. Like new, great price!"), MarketService.PITCH_LEN)
	var err := UI.label(md[1], "", 13, Color("#fca5a5"), true, "black")
	err.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var acts := UI.acts(md[1])
	UI.button(acts, Lang.t("CANCEL"), func(): md[0].queue_free(), "ghost")
	UI.button(acts, Lang.t("LIST FOR SALE"), func():
		qty.apply(); price.apply()
		var goods := Inventory.goods(g.k, g.id, int(qty.value))
		var msg := MarketService.post(lobby.profile, user, lobby.acc.nickname, goods, int(price.value), pitch.text)
		if msg != "": Sfx.play("error"); err.text = msg; return
		lobby.save()
		Sfx.play("buy")
		md[0].queue_free()
		show_tab("mine"), "gold", 14, Vector2(180, 36))

# ---------------------------------------------------------------- hộp thu
func _mail_tab() -> void:
	var m := MarketService.mailbox(db, user)
	UI.label(_body, Lang.t("Money from sales: %s Coins") % Shop.fmt_num(m.xu), 16, UI.YELLOW, false, "black")
	UI.label(_body, Lang.t("Returned items (expired listings): %d") % m.goods.size(), 14, UI.SKY)
	var grid := _scroll(330)
	grid.columns = 10
	for g in m.goods: GoodsView.cell(grid, lobby, g, "x%d" % g.n, Callable())
	var b := UI.button(_body, Lang.t("COLLECT"), func():
		var got := MarketService.claim(lobby.profile, user)
		lobby.save()
		Sfx.play("buy")
		UI.toast(lobby, Lang.t("Collected %s Coins, %d items") % [Shop.fmt_num(got.xu), got.goods])
		show_tab("mail"), "gold", 15, Vector2(220, 40))
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.disabled = m.xu == 0 and m.goods.is_empty()
