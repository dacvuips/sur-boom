class_name CoinIcon
extends Control
## Biểu tượng xu gốc (V/Item/CoinBronze|CoinSilver|CoinGold|CoinPocketGold, bản HD ×2, 8 khung xoay).
## kind: "b" đồng, "s" bạc, "g" vàng, "pocket" túi vàng. spin: xoay theo nhịp gốc.

const DIR := "res://assets/ui/coins/"
const FILE := {"b": "CoinBronze", "s": "CoinSilver", "g": "CoinGold", "pocket": "CoinPocketGold"}
## Game chỉ có MỘT loại tiền là Xu (profile.xu). "b" | "s" | "g" chỉ còn là cỡ xu quái rớt, quy ra số Xu:
const TIER := {"b": 1, "s": 5, "g": 20}
const XU_DROPS := 10        # HỆ SỐ QUY ĐỔI: 10 💧 = 1 Xu (chỉ đổi một chiều 💧 → Xu)
const COLOR := "#fde047"
## Coin (profile.cash): tiền nạp, KHÔNG nhặt được trong game, không giao dịch. Đổi một chiều Coin → Xu.
const XU_PER_CASH := 100    # 1 Coin = 100 Xu
const CASH_COLOR := "#f0abfc"
const TOPUP := [10, 50, 100, 500, 1000]   # gói nạp (Coin)

static func xu_of(b: int, s: int, g: int) -> int: return b * TIER.b + s * TIER.s + g * TIER.g

static var _tex := {}

var kind := "g"
var spin := false

static func texture(k: String) -> Texture2D:
	if not _tex.has(k):
		var p: String = DIR + FILE.get(k, "CoinGold") + ".png"
		_tex[k] = load(p) if ResourceLoader.exists(p) else null
	return _tex[k]

## vùng ảnh của khung f (đã cắt sát hình xu)
static func src_rect(k: String, f: int) -> Rect2:
	var x0 := 2.0 + 84.0 * (f % 8)
	if k == "pocket": return Rect2(x0 + 4, 2 + 8, 72, 78)
	return Rect2(x0 + 14, 2 + 36, 50, 50)

## khung theo thời gian (game gốc 30 tick/giây, mỗi khung ~3 tick)
static func frame_at(sec: float) -> int: return int(sec * OrigArt.TPS / 3.0) % 8

## vẽ xu vào ô dst của canvas bất kỳ
static func draw_coin(ci: CanvasItem, k: String, dst: Rect2, f := 0, mod := Color.WHITE) -> void:
	var t := texture(k)
	if t != null: ci.draw_texture_rect_region(t, dst, src_rect(k, f), mod)

static func make(k: String, sz := 20.0, spinning := false) -> CoinIcon:
	var c := CoinIcon.new()
	c.kind = k; c.spin = spinning
	c.custom_minimum_size = Vector2(sz, sz)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c

func _process(_d: float) -> void:
	if spin: queue_redraw()

func _draw() -> void:
	var f := frame_at(Time.get_ticks_msec() / 1000.0) if spin else 0
	var s := minf(size.x, size.y)
	draw_coin(self, kind, Rect2((size - Vector2(s, s)) / 2, Vector2(s, s)), f)
