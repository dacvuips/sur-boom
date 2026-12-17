class_name GoodsView
## Ảnh một món (đồ / vật phẩm / Xu) dùng chung cho Giao dịch và Chợ.
## Ô 84×84 vì hàm vẽ của Siêu Thị (LobbyScreen._draw_thumb) canh theo cỡ đó.

const SIZE := Vector2(84, 84)

static func thumb(lobby: LobbyScreen, g: Dictionary) -> Control:
	var it := Inventory.item_of(g)
	var c := CharArt.Art.new(func(ci: Control, now: float):
		if not it.is_empty():
			lobby._draw_thumb(ci, it, now)
			return
		ci.draw_style_box(UI.grad(Color("#1e5aa8"), Color("#0b2550"), 10), Rect2(Vector2.ZERO, ci.size))
		if g.k == "xu": CoinIcon.draw_coin(ci, "g", Rect2(ci.size / 2 - Vector2(28, 28), Vector2(56, 56)), CoinIcon.frame_at(now / 1000.0))
		else: ci.draw_string(UI.font("black"), Vector2(0, ci.size.y / 2 + 14), "💧", HORIZONTAL_ALIGNMENT_CENTER, ci.size.x, 38), SIZE, true)
	c.clip_contents = true
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c

static func price_text(price: int) -> String:
	return "%s %s" % [Shop.fmt_num(price), Lang.t("Coins")]

## ô bấm được chứa ảnh + một dòng chữ dưới
static func cell(parent: Node, lobby: LobbyScreen, g: Dictionary, caption: String, cb: Callable, edge := Color("#3fa9ff55")) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(92, 106)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var box := UI.grad(UI.DARK, UI.DARK, 10, 2, edge)
	for k in ["normal", "pressed", "disabled", "focus"]: b.add_theme_stylebox_override(k, box)
	b.add_theme_stylebox_override("hover", UI.grad(Color("#0b2550"), Color("#0b2550"), 10, 2, UI.YELLOW))
	parent.add_child(b)
	if not g.is_empty():
		var t := thumb(lobby, g)
		t.position = Vector2(4, 4)
		t.size = SIZE
		b.add_child(t)
		b.tooltip_text = Inventory.name_of(g)
		var l := UI.label(b, caption, 11, Color.WHITE, false, "black")
		l.clip_text = true   # đặt trước size: không thì Label giãn theo cả dòng chữ
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		l.position = Vector2(2, 88)
		l.size = Vector2(88, 16)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		if cb.is_valid(): b.pressed.connect(func(): Sfx.play("click"); cb.call())
	return b
