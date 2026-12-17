class_name MarketService
## Dữ liệu chợ (giai đoạn A: user://market.json, dùng chung mọi tài khoản trên máy + gian hàng của máy giả lập).
## Món đăng bán bị giữ lại khỏi túi; tiền bán được và đồ hết hạn nằm trong "hộp thu" của người bán.
## Hàm trả về chuỗi lỗi ("" = xong). Hàm nhận hồ sơ `p` thì SỬA p — bên gọi tự lưu hồ sơ.

const FEE := 0.05
const MAX_LISTINGS := 12
const LIFE := 48 * 3600.0
const PRICE_MIN := 0.3         # so với giá Siêu Thị
const PRICE_MAX := 5.0
const PRICE_CAP := 9999999
const TITLE_LEN := 40
const PITCH_LEN := 60        # lời rao kèm mỗi tin đăng bán (bắt buộc)
const BOT_STOCK := 48
const BOT_BUY_MAX := 1.2    # máy chỉ mua tin có giá ≤ 120% giá trị món
const BOT_BUY_CHANCE := 0.35

static var path := "user://market.json"   # bài thử đổi sang file khác

static func now() -> float: return Time.get_unix_time_from_system()

static func load_db() -> Dictionary:
	var db: Dictionary = SaveData._read(path, {})
	db.merge({"next": 1, "listings": [], "mail": {}, "stalls": {}})
	db.next = int(db.next)
	for l in db.listings:
		l.id = int(l.id); l.price = int(l.price); l.goods.n = int(l.goods.n)
	for u in db.mail:
		for g in db.mail[u].goods: g.n = int(g.n)
	_migrate(db)
	_sweep(db)
	return db

## dữ liệu chợ cũ (giá bằng 💧 / Xu Vàng, có bán xu) → mọi thứ tính bằng Xu
static func _migrate(db: Dictionary) -> void:
	for u in db.mail:
		var m: Dictionary = db.mail[u]
		m.xu = int(m.get("xu", 0)) + ceili(int(m.get("drops", 0)) / float(CoinIcon.XU_DROPS)) + int(m.get("xu_g", 0)) * CoinIcon.TIER.g
		m.erase("drops"); m.erase("xu_g")
		var left := []
		for g in m.goods:
			if g.k == "xu" and g.id != "": m.xu += g.n * int(CoinIcon.TIER.get(g.id, 1))
			else: left.append(g)
		m.goods = left
	var keep := []
	for l in db.listings:
		if l.has("cur"):
			l.price = l.price * CoinIcon.TIER.g if l.cur == "xu_g" else ceili(l.price / float(CoinIcon.XU_DROPS))
			l.erase("cur")
		if l.goods.k != "xu": keep.append(l)
		elif not is_bot(l.seller): mailbox(db, l.seller).xu += l.goods.n * int(CoinIcon.TIER.get(l.goods.id, 1))   # tin bán xu: trả lại người bán
	db.listings = keep

static func save_db(db: Dictionary) -> void: SaveData._write(path, db)

static func mailbox(db: Dictionary, user: String) -> Dictionary:
	if not db.mail.has(user): db.mail[user] = {"xu": 0, "goods": []}
	return db.mail[user]

static func is_bot(user: String) -> bool: return user.begins_with("bot:")

## tin hết hạn: trả đồ về hộp thu người bán (máy thì bỏ)
static func _sweep(db: Dictionary) -> void:
	var t := now()
	var keep := []
	for l in db.listings:
		if float(l.expires) > t: keep.append(l)
		elif not is_bot(l.seller): mailbox(db, l.seller).goods.append(l.goods)
	db.listings = keep

static func stall_title(db: Dictionary, user: String) -> String:
	return String(db.stalls.get(user, {}).get("title", ""))

static func set_title(user: String, nick: String, title: String) -> void:
	var db := load_db()
	db.stalls[user.to_lower()] = {"name": nick, "title": title.strip_edges().left(TITLE_LEN)}
	save_db(db)

static func listings_of(db: Dictionary, user: String) -> Array:
	return db.listings.filter(func(l): return l.seller == user)

## giá ước tính của một món theo Xu
static func xu_value(g: Dictionary) -> int: return maxi(1, roundi(Inventory.value(g) / float(CoinIcon.XU_DROPS)))

## khoảng giá (Xu) cho phép của MỘT đơn vị
static func price_bounds(g: Dictionary) -> Array:
	var shop := int(Inventory.item_of(g).get("price", 0))
	if shop <= 0: return [1, PRICE_CAP]
	var a := maxi(1, ceili(shop * PRICE_MIN / CoinIcon.XU_DROPS - 0.001))
	return [a, maxi(a, floori(shop * PRICE_MAX / CoinIcon.XU_DROPS + 0.001))]

## phí trừ vào tiền người bán, làm tròn tới Xu gần nhất
static func fee_of(total: int) -> int: return roundi(total * FEE)

static func post(p: Dictionary, user: String, nick: String, g: Dictionary, price: int, pitch: String) -> String:
	user = user.to_lower()
	pitch = pitch.strip_edges().left(PITCH_LEN)
	if Inventory.gm_blocked(user): return Lang.t("GM accounts cannot sell or trade")
	if g.k == "drops" or g.k == "xu": return Lang.t("This cannot be sold")
	var b := price_bounds(g)
	if price < b[0] or price > b[1]: return Lang.t("Price must be between %s and %s") % [Shop.fmt_num(b[0]), Shop.fmt_num(b[1])]
	if pitch == "": return Lang.t("Write a sales pitch for your listing")
	var db := load_db()
	if listings_of(db, user).size() >= MAX_LISTINGS: return Lang.t("You can only have %d listings") % MAX_LISTINGS
	if not Inventory.take(p, g): return Lang.t("You don't have enough")
	db.listings.append({"id": db.next, "seller": user, "name": nick, "goods": g.duplicate(), "price": price, "pitch": pitch,
		"created": now(), "expires": now() + LIFE, "bot_check": now() + randf_range(60.0, 300.0)})
	db.next += 1
	if not db.stalls.has(user): db.stalls[user] = {"name": nick, "title": ""}
	save_db(db)
	return ""

static func _find(db: Dictionary, id: int) -> int:
	for i in db.listings.size():
		if db.listings[i].id == id: return i
	return -1

static func cancel(p: Dictionary, user: String, id: int) -> String:
	user = user.to_lower()
	var db := load_db()
	var i := _find(db, id)
	if i < 0 or db.listings[i].seller != user: return Lang.t("This listing is gone")
	var g: Dictionary = db.listings[i].goods
	if not Inventory.give(p, g): mailbox(db, user).goods.append(g)   # đã mua lại món đó → giữ trong hộp thu
	db.listings.remove_at(i)
	save_db(db)
	return ""

static func buy(p: Dictionary, user: String, id: int, n := 1) -> String:
	user = user.to_lower()
	var db := load_db()
	var i := _find(db, id)
	if i < 0: return Lang.t("This listing is gone")
	var l: Dictionary = db.listings[i]
	if l.seller == user: return Lang.t("This is your own listing")
	if n <= 0 or n > l.goods.n: return Lang.t("Invalid quantity")
	var g: Dictionary = l.goods.duplicate()
	g.n = n
	if not Inventory.can_give(p, g): return Lang.t("You already own this item")
	var total: int = l.price * n
	if not Inventory.take(p, Inventory.goods("xu", "", total)):
		return Lang.t("Not enough Coins (need %s)") % Shop.fmt_num(total)
	Inventory.give(p, g)
	if not is_bot(l.seller): mailbox(db, l.seller).xu += total - fee_of(total)
	l.goods.n -= n
	if l.goods.n <= 0: db.listings.remove_at(i)
	save_db(db)
	return ""

## nhận tiền + đồ trong hộp thu; đồ trang trí đã có rồi thì ở lại hộp
static func claim(p: Dictionary, user: String) -> Dictionary:
	user = user.to_lower()
	var db := load_db()
	var m := mailbox(db, user)
	var got := {"xu": m.xu, "goods": 0}
	p.xu = int(p.get("xu", 0)) + m.xu
	m.xu = 0
	var left := []
	for g in m.goods:
		if Inventory.give(p, g): got.goods += 1
		else: left.append(g)
	m.goods = left
	save_db(db)
	return got

# ---------------------------------------------------------------- tìm kiếm
## nhóm danh mục của món: nhóm Siêu Thị
static func group_of(g: Dictionary) -> String:
	var sid: String = Inventory.item_of(g).get("slot", "")
	for s in Shop.SLOTS:
		if s.id == sid: return s.get("group", "other")
	return "other"

## f: {group, text, min, max, cur, sort: new|cheap|dear, char (mã gốc: chỉ món vừa nhân vật), seller}
static func search(db: Dictionary, f: Dictionary) -> Array:
	var text := String(f.get("text", "")).strip_edges().to_lower()
	var out: Array = db.listings.filter(func(l):
		var it := Inventory.item_of(l.goods)
		if it.is_empty(): return false
		if f.get("group", "all") != "all" and group_of(l.goods) != f.group: return false
		if f.has("seller") and l.seller != f.seller: return false
		if int(f.get("min", 0)) > 0 and l.price < int(f.min): return false
		if int(f.get("max", 0)) > 0 and l.price > int(f.max): return false
		if f.get("char", "") != "" and it.has("char") and it.char != f.char: return false
		if text == "": return true
		return (Inventory.name_of(l.goods) + " " + String(l.goods.id) + " " + String(l.name) + " " + stall_title(db, l.seller) + " " + String(l.get("pitch", ""))).to_lower().contains(text))
	match String(f.get("sort", "new")):
		"cheap": out.sort_custom(func(a, b): return a.price < b.price)
		"dear": out.sort_custom(func(a, b): return a.price > b.price)
		_: out.sort_custom(func(a, b): return float(a.created) > float(b.created))
	return out

## {người bán: {name, title, count}}
static func stalls(db: Dictionary) -> Dictionary:
	var out := {}
	for l in db.listings:
		if not out.has(l.seller): out[l.seller] = {"name": l.name, "title": stall_title(db, l.seller), "count": 0}
		out[l.seller].count += 1
	return out

# ---------------------------------------------------------------- máy giả lập mua hàng
## đến hạn xem (bot_check) thì máy có thể mua cả tin giá hợp lý; tiền vào hộp thu người bán
static func _bots_buy(db: Dictionary, chance := BOT_BUY_CHANCE) -> bool:
	var changed := false
	var t := now()
	var keep := []
	for l in db.listings:
		if is_bot(l.seller) or float(l.get("bot_check", 0.0)) > t:
			keep.append(l)
			continue
		changed = true
		var total: int = l.price * l.goods.n
		if total <= xu_value(l.goods) * BOT_BUY_MAX and randf() < chance:
			mailbox(db, l.seller).xu += total - fee_of(total)
		else:
			l.bot_check = t + randf_range(60.0, 300.0)
			keep.append(l)
	db.listings = keep
	return changed

# ---------------------------------------------------------------- gian hàng của máy giả lập
const BOT_PITCHES := ["Cheap today, grab it!", "Like new, barely used", "Only one deal like this", "Buy now before it's gone", "Good price for friends", "Clearing stock, come see"]
const BOT_TITLES := ["Cheap wings!", "Clearing out my bag", "Rare balloons", "Pets looking for a home", "Items for boss hunting", "Everything must go"]

static func _bot_listing(db: Dictionary, nick: String) -> void:
	var g: Dictionary
	var roll := randf()
	if roll < 0.7:
		var pool := Shop.catalog().filter(func(i): return i.slot != "item")
		g = Inventory.goods("own", pool.pick_random().id)
	else: g = Inventory.goods("stock", BagItems.LIST.pick_random()[0], randi_range(1, 10))
	var unit := g.duplicate()
	unit.n = 1
	var price := roundi(xu_value(unit) * randf_range(0.5, 1.5))
	var b := price_bounds(g)
	db.listings.append({"id": db.next, "seller": "bot:" + nick, "name": nick, "goods": g, "price": clampi(price, b[0], b[1]), "pitch": Lang.t(BOT_PITCHES.pick_random()),
		"created": now() - randf() * 3600.0, "expires": now() + randf_range(0.25, 1.0) * LIFE})
	db.next += 1
	if not db.stalls.has("bot:" + nick): db.stalls["bot:" + nick] = {"name": nick, "title": Lang.t(BOT_TITLES.pick_random())}

## giữ chợ luôn có hàng; `nick` != "" = bảo đảm người đó (máy) có gian hàng
static func restock(nick := "") -> void:
	var db := load_db()
	var bots: int = db.listings.filter(func(l): return is_bot(l.seller)).size()
	var names: Array = LobbyScreen.BOT_NAMES
	var changed := _bots_buy(db)
	if changed: bots = db.listings.filter(func(l): return is_bot(l.seller)).size()
	if bots < BOT_STOCK / 2:
		for k in BOT_STOCK - bots: _bot_listing(db, names[randi() % mini(10, names.size())])
		changed = true
	if nick != "" and listings_of(db, "bot:" + nick).is_empty():
		for k in randi_range(2, 6): _bot_listing(db, nick)
		changed = true
	if changed: save_db(db)
