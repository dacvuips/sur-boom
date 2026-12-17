extends SceneTree
## Kiểm thử túi đồ, giao dịch, chợ (không màn hình):
##   Godot_..._console.exe --headless --path E:\bom-godot -s tools/test_market_trade.gd

var fails := 0
var total := 0

func check(name: String, ok: bool) -> void:
	total += 1
	if not ok: fails += 1; print("FAIL ", name)

func profile() -> Dictionary:
	return {"coins": 100000, "xu": 100000, "owned": [], "equip": {}, "stock": {}}

func _init() -> void:
	MarketService.path = "user://market_test.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(MarketService.path))
	var wings := Shop.catalog().filter(func(i): return i.slot == "wing")
	var w1: String = wings[0].id
	var w2: String = wings[1].id

	# ---- túi đồ
	var a := profile()
	a.owned = [w1]; a.equip = {"wing": w1}
	check("take own", Inventory.take(a, Inventory.goods("own", w1)))
	check("take own unequips", a.equip.wing == null and a.owned.is_empty())
	check("take missing fails", not Inventory.take(a, Inventory.goods("own", w1)))
	check("take too many stock fails", not Inventory.take(a, Inventory.goods("stock", "needle", 1)))
	check("negative n rejected", not Inventory.take(a, Inventory.goods("drops", "", -5)) and a.coins == 100000)

	var w := {"coins": 1005, "xu": 0}
	check("drops to coins", SaveData.buy_xu(w, 30) == 30 and w.xu == 30 and w.coins == 705)
	check("exchange capped", SaveData.buy_xu(w, 999) == 70 and w.coins == 5 and SaveData.buy_xu(w, 1) == 0)

	var cw := {"cash": 3, "xu": 5}
	check("coin to xu", SaveData.cash_to_xu(cw, 2) == 200 and cw.cash == 1 and cw.xu == 205 and SaveData.cash_to_xu(cw, 9) == 100 and cw.cash == 0)
	SaveData.add_cash(cw, 10)
	check("top up", cw.cash == 10)

	# ---- giao dịch
	a = profile(); a.owned = [w1]; a.stock = {"needle": 3}
	var b := profile(); b.owned = [w2]
	var t := TradeSession.new(a, b)
	check("put own", t.put(0, Inventory.goods("own", w1)) == "")
	check("put stock", t.put(0, Inventory.goods("stock", "needle", 2)) == "")
	check("put more than owned", t.put(0, Inventory.goods("stock", "needle", 9)) != "")
	check("put other", t.put(1, Inventory.goods("own", w2)) == "")
	t.set_money(1, 500)
	t.lock(0); t.lock(1)
	check("no confirm before delay", not t.can_confirm(0))
	t.set_money(1, 600)
	check("change unlocks both", not t.locked[0] and not t.locked[1])
	t.lock(0); t.lock(1); t.tick(3.1)
	t.confirm(0)
	check("one side confirm does nothing", not t.done and a.owned == [w1])
	check("swap ok", t.confirm(1) == "" and t.done)
	check("a got", a.owned == [w2] and a.stock.needle == 1 and a.xu == 100600 and a.coins == 100000)
	check("b got", b.owned == [w1] and b.stock.needle == 2 and b.xu == 99400)

	a = profile(); a.owned = [w1]; b = profile()
	t = TradeSession.new(a, b)
	t.put(0, Inventory.goods("own", w1)); t.set_money(1, 100)
	t.lock(0); t.lock(1); t.tick(3.1)
	a.owned.clear()   # đồ biến mất giữa chừng
	t.confirm(0)
	check("failed swap reports", t.confirm(1) != "" and not t.done)
	check("failed swap changes nothing", a.xu == 100000 and b.xu == 100000 and b.owned.is_empty())
	b.owned = [w2]; a.owned = [w2]
	check("cannot offer item other owns", t.put(1, Inventory.goods("own", w2)) != "")

	# ---- chợ
	var seller := profile(); seller.owned = [w1]; seller.equip = {"wing": w1}; seller.stock = {"needle": 10}
	var buyer := profile()
	var price: int = MarketService.xu_value(Inventory.goods("own", w1))
	check("price too low", MarketService.post(seller, "sel", "Seller", Inventory.goods("own", w1), 1, "Rao") != "")
	check("price too high", MarketService.post(seller, "sel", "Seller", Inventory.goods("own", w1), price * 6, "Rao") != "")
	check("rejected post keeps item", seller.owned == [w1])
	check("pitch required", MarketService.post(seller, "sel", "Seller", Inventory.goods("own", w1), price, "  ") != "")
	check("post own", MarketService.post(seller, "sel", "Seller", Inventory.goods("own", w1), price, "Rao") == "")
	check("item escrowed", seller.owned.is_empty() and seller.equip.wing == null)
	var id: int = MarketService.load_db().listings[0].id
	check("cannot buy own", MarketService.buy(seller, "sel", id) != "")
	var poor := profile(); poor.xu = 0
	check("poor buyer", MarketService.buy(poor, "poor", id) != "" and poor.owned.is_empty())
	check("buy", MarketService.buy(buyer, "buy", id) == "")
	check("buyer got", buyer.owned == [w1] and buyer.xu == 100000 - price)
	check("cannot buy twice", MarketService.buy(buyer, "buy", id) != "")
	var before: int = seller.xu
	var got := MarketService.claim(seller, "sel")
	check("seller paid minus fee", seller.xu == before + price - MarketService.fee_of(price) and got.xu > 0)
	check("claim once", MarketService.claim(seller, "sel").xu == 0)

	check("post stack", MarketService.post(seller, "sel", "Seller", Inventory.goods("stock", "needle", 10), 20, "Rao") == "")
	id = MarketService.load_db().listings[0].id
	check("buy part", MarketService.buy(buyer, "buy", id, 4) == "" and buyer.stock.needle == 4)
	check("buy too many", MarketService.buy(buyer, "buy", id, 7) != "")
	check("cancel by stranger", MarketService.cancel(buyer, "buy", id) != "")
	check("cancel returns rest", MarketService.cancel(seller, "sel", id) == "" and seller.stock.needle == 6)

	check("coins cannot be listed", MarketService.post(seller, "sel", "Seller", Inventory.goods("xu", "", 5), 30, "Rao") != "")
	seller.stock = {"needle": 30}
	var one := Inventory.goods("stock", "needle", 1)
	var fair := MarketService.xu_value(one)
	var high: int = MarketService.price_bounds(one)[1]
	check("post", MarketService.post(seller, "sel", "Seller", one, high, "Rao") == "")
	var db := MarketService.load_db()
	db.listings[0].expires = MarketService.now() - 1.0
	MarketService.save_db(db)
	check("expired removed", MarketService.load_db().listings.is_empty())
	MarketService.save_db(MarketService.load_db())
	MarketService.claim(seller, "sel")
	check("expired returned", seller.stock.needle == 30)

	for i in MarketService.MAX_LISTINGS:
		MarketService.post(seller, "sel", "Seller", one, high, "Rao")
	check("max listings", MarketService.post(seller, "sel", "Seller", one, high, "Rao") != "")
	var gm := profile(); gm.stock = {"needle": 1}
	check("gm can sell", MarketService.post(gm, "dacvuip", "GM", one, high, "Rao") == "")
	for l in MarketService.listings_of(MarketService.load_db(), "dacvuip"): MarketService.cancel(profile(), "dacvuip", l.id)

	var sdb := MarketService.load_db()
	for l in sdb.listings: l.bot_check = 0.0
	var mail_before: int = MarketService.mailbox(sdb, "sel").xu
	check("bots skip dear listings", MarketService._bots_buy(sdb, 1.0) and sdb.listings.size() == MarketService.MAX_LISTINGS)
	for l in sdb.listings: l.price = fair; l.bot_check = 0.0
	MarketService._bots_buy(sdb, 1.0)
	check("bot money to mailbox", sdb.listings.is_empty() and MarketService.mailbox(sdb, "sel").xu == mail_before + MarketService.MAX_LISTINGS * (fair - MarketService.fee_of(fair)))
	for i in MarketService.MAX_LISTINGS: MarketService.post(seller, "sel", "Seller", one, high, "Rao")

	# dữ liệu cũ: giá 💧 / Xu Vàng, bán xu, hộp thu 2 loại tiền
	var old := {"next": 9, "stalls": {}, "mail": {"o": {"drops": 95, "xu_g": 2, "goods": []}}, "listings": [
		{"id": 1, "seller": "o", "name": "O", "goods": Inventory.goods("stock", "needle", 1), "cur": "drops", "price": 200, "created": 0, "expires": MarketService.now() + 999},
		{"id": 2, "seller": "o", "name": "O", "goods": Inventory.goods("xu", "g", 3), "cur": "drops", "price": 300, "created": 0, "expires": MarketService.now() + 999}]}
	MarketService._migrate(old)
	check("old market migrated", old.listings.size() == 1 and old.listings[0].price == 20 and not old.listings[0].has("cur") and old.mail.o.xu == 10 + 40 + 60)

	MarketService.set_title("sel", "Seller", "Gold for sale")
	db = MarketService.load_db()
	check("search by stall title", MarketService.search(db, {"text": "gold for"}).size() == MarketService.MAX_LISTINGS)
	check("search by group", MarketService.search(db, {"group": "costume"}).is_empty() and not MarketService.search(db, {"group": "item"}).is_empty())
	MarketService.restock("Tiny Tim")
	db = MarketService.load_db()
	check("bots stock the market", db.listings.size() >= MarketService.BOT_STOCK)
	check("bot stall on demand", not MarketService.listings_of(db, "bot:Tiny Tim").is_empty())

	DirAccess.remove_absolute(ProjectSettings.globalize_path(MarketService.path))
	print("RESULT %d/%d passed" % [total - fails, total])
	quit(1 if fails > 0 else 0)
