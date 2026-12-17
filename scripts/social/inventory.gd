class_name Inventory
## Thêm / bớt đồ và tiền trong hồ sơ, dùng chung cho Chợ và Giao dịch.
## Một "món" = {"k": loại, "id": mã, "n": số lượng}
##   own   : đồ trang trí / thú cưng / biểu cảm… (profile.owned), mã món trong Shop, n = 1
##   stock : vật phẩm dùng được (profile.stock), mã BagItems
##   xu    : Xu (profile.xu), mã "" — loại tiền duy nhất để giao dịch / mua bán
##   drops : 💧 giọt nước (profile.coins), mã ""

## true = chặn tài khoản GM bán / giao dịch. Đang cho phép (GM mua miễn phí nên bán lại được ra 💧).
## Khi có máy chủ (người chơi thật) nên xem lại.
const BLOCK_GM := false
const KEYS := ["owned", "equip", "stock", "coins", "xu"]

static func goods(k: String, id := "", n := 1) -> Dictionary:
	return {"k": k, "id": id, "n": n}

static func gm_blocked(username: String) -> bool:
	return BLOCK_GM and SaveData.is_gm(username)

static func count(p: Dictionary, g: Dictionary) -> int:
	match String(g.k):
		"own": return 1 if p.owned.has(g.id) else 0
		"stock": return int(p.stock.get(g.id, 0))
		"xu": return int(p.get("xu", 0))
		"drops": return int(p.coins)
	return 0

## lấy món ra khỏi hồ sơ; không đủ thì trả false và không đổi gì
static func take(p: Dictionary, g: Dictionary) -> bool:
	var n := int(g.n)
	if n <= 0 or count(p, g) < n: return false
	match String(g.k):
		"own":
			p.owned.erase(g.id)
			for key in p.equip.keys():   # đang mặc thì tự tháo
				if p.equip[key] == g.id: p.equip[key] = null
		"stock": p.stock[g.id] = count(p, g) - n
		"xu": p.xu = count(p, g) - n
		"drops": p.coins = int(p.coins) - n
	return true

static func can_give(p: Dictionary, g: Dictionary) -> bool:
	if int(g.n) <= 0: return false
	return String(g.k) != "own" or not p.owned.has(g.id)

static func give(p: Dictionary, g: Dictionary) -> bool:
	if not can_give(p, g): return false
	var n := int(g.n)
	match String(g.k):
		"own": p.owned.append(g.id)
		"stock": p.stock[g.id] = count(p, g) + n
		"xu": p.xu = count(p, g) + n
		"drops": p.coins = int(p.coins) + n
		_: return false
	return true

## mục Siêu Thị của món (rỗng với xu / 💧)
static func item_of(g: Dictionary) -> Dictionary:
	match String(g.k):
		"own": return Shop.item(g.id)
		"stock": return Shop.item("item_" + String(g.id))
	return {}

static func name_of(g: Dictionary) -> String:
	match String(g.k):
		"xu": return Lang.t("Coins")
		"drops": return "💧"
	var it := item_of(g)
	return String(it.get("name", g.id))

## giá trị ước tính theo 💧 của CẢ số lượng (giá Siêu Thị / tỉ giá đổi xu)
static func value(g: Dictionary) -> int:
	var n := int(g.n)
	match String(g.k):
		"drops": return n
		"xu": return n * CoinIcon.XU_DROPS
	return n * int(item_of(g).get("price", 0))

## mọi món đang có, trừ tiền (để chọn đem bán / đem đổi)
static func list_goods(p: Dictionary) -> Array:
	var out := []
	for id in p.owned:
		if not Shop.item(id).is_empty(): out.append(goods("own", id))
	for key in p.stock:
		var n := int(p.stock[key])
		if n > 0 and not BagItems.get_item(key).is_empty(): out.append(goods("stock", key, n))
	return out

## đổi một lúc: a đưa `from_a`, b đưa `from_b`. Làm trên bản sao trước, lỗi thì không bên nào mất gì
static func swap(a: Dictionary, from_a: Array, b: Dictionary, from_b: Array) -> bool:
	var ca := a.duplicate(true)
	var cb := b.duplicate(true)
	for g in from_a:
		if not take(ca, g): return false
	for g in from_b:
		if not take(cb, g): return false
	for g in from_a:
		if not give(cb, g): return false
	for g in from_b:
		if not give(ca, g): return false
	for k in KEYS:
		if ca.has(k): a[k] = ca[k]
		if cb.has(k): b[k] = cb[k]
	return true
