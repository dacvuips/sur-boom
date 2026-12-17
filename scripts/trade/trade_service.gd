class_name TradeSession
extends RefCounted
## Một phiên giao dịch giữa 2 bên (0 = mình, 1 = đối phương). Không đụng tới giao diện.
## Đổi nội dung → cả hai tự mở khoá. Cả hai khoá → chờ CONFIRM_DELAY → cả hai xác nhận → đổi một lần.

const SLOTS := 8
const CONFIRM_DELAY := 3.0

var profiles: Array = []                 # [hồ sơ mình, hồ sơ đối phương]
var items: Array = [[], []]              # đồ đặt lên bàn (tối đa SLOTS)
var money: Array = [0, 0]                # số Xu mỗi bên đưa
var locked := [false, false]
var confirmed := [false, false]
var wait := 0.0                          # giây còn lại trước khi được xác nhận
var done := false

func _init(mine: Dictionary, other: Dictionary) -> void:
	profiles = [mine, other]

static func xu_goods(n: int) -> Dictionary: return Inventory.goods("xu", "", n)

func _changed() -> void:
	locked = [false, false]
	confirmed = [false, false]
	wait = 0.0

func index_of(side: int, g: Dictionary) -> int:
	for i in items[side].size():
		if items[side][i].k == g.k and items[side][i].id == g.id: return i
	return -1

## đặt / đổi số lượng một món; trả về chuỗi lỗi hoặc ""
func put(side: int, g: Dictionary) -> String:
	if done: return Lang.t("The trade is over")
	if g.n <= 0 or Inventory.count(profiles[side], g) < g.n: return Lang.t("You don't have enough")
	if g.k == "own" and profiles[1 - side].owned.has(g.id): return Lang.t("The other player already owns this item")
	var i := index_of(side, g)
	if i < 0 and items[side].size() >= SLOTS: return Lang.t("All %d slots are full") % SLOTS
	if i < 0: items[side].append(g.duplicate())
	else: items[side][i] = g.duplicate()
	_changed()
	return ""

func remove(side: int, i: int) -> void:
	if done or i < 0 or i >= items[side].size(): return
	items[side].remove_at(i)
	_changed()

func set_money(side: int, n: int) -> void:
	if done: return
	n = clampi(n, 0, Inventory.count(profiles[side], xu_goods(1)))
	if money[side] == n: return
	money[side] = n
	_changed()

func offer(side: int) -> Array:
	var out: Array = items[side].duplicate()
	if money[side] > 0: out.append(xu_goods(money[side]))
	return out

func value(side: int) -> int:
	var v := 0
	for g in offer(side): v += Inventory.value(g)
	return v

func is_empty() -> bool: return offer(0).is_empty() and offer(1).is_empty()

func lock(side: int) -> void:
	if done or is_empty() or locked[side]: return
	locked[side] = true
	if locked[0] and locked[1]: wait = CONFIRM_DELAY

func tick(delta: float) -> void:
	if wait > 0.0: wait = maxf(0.0, wait - delta)

func can_confirm(side: int) -> bool:
	return not done and locked[0] and locked[1] and wait <= 0.0 and not confirmed[side]

## trả về "" nếu chưa lỗi; `done` = true khi đã đổi xong
func confirm(side: int) -> String:
	if not can_confirm(side): return ""
	confirmed[side] = true
	if not (confirmed[0] and confirmed[1]): return ""
	if not Inventory.swap(profiles[0], offer(0), profiles[1], offer(1)):
		_changed()
		return Lang.t("Trade failed: items or money changed")
	done = true
	return ""

## hồ sơ giả cho máy: vài món ngẫu nhiên + ít tiền
static func bot_profile(exclude: Array = []) -> Dictionary:
	var p := {"owned": [], "equip": {}, "stock": {}, "coins": 0, "xu": randi_range(50, 600)}
	var pool := Shop.catalog().filter(func(i): return i.slot != "item" and not exclude.has(i.id))
	for k in 10:
		if pool.is_empty(): break
		var id: String = pool.pick_random().id
		if not p.owned.has(id): p.owned.append(id)
	for k in 4: p.stock[BagItems.LIST.pick_random()[0]] = randi_range(1, 6)
	return p

## máy chỉ đồng ý khi giá trị nhận được không thấp hơn giá trị đưa ra
func bot_happy() -> bool: return value(0) >= value(1)

## máy bày 1–3 món ngẫu nhiên
func bot_offer() -> void:
	var mine: Array = Inventory.list_goods(profiles[1]).filter(func(g): return g.k != "own" or not profiles[0].owned.has(g.id))
	mine.shuffle()
	for g in mine.slice(0, randi_range(1, 3)):
		if g.k == "stock": g.n = randi_range(1, g.n)
		put(1, g)
