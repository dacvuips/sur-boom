class_name Emotes
## Biểu cảm cho phím F1–F8: 8 biểu cảm cơ bản của game gốc (mọi nhân vật gốc đều có, ứng với 8 nhóm
## Vui/Tức/Yêu/Khóc/Chào/Ngại/Nhảy/Đặc biệt của Siêu Thị gốc). Nhân vật diễn bằng ảnh gốc (OrigArt.draw_emote);
## icon ô chọn là icon gốc. Hình khối vẽ tay bên dưới chỉ còn dùng cho dấu "đang chat" và khi thiếu dữ liệu gốc.

static var LIST := [
	{"id": "A000", "name": "Vui"}, {"id": "B000", "name": "Angry"}, {"id": "C000", "name": "Love"}, {"id": "D000", "name": "Cry"},
	{"id": "E000", "name": "Hello"}, {"id": "F000", "name": "Shy"}, {"id": "G000", "name": "Dance"}, {"id": "H015", "name": "Special"},
]
const CHAT := "chat"

## vẽ biểu cảm id trong ô vuông tâm c, bán kính r
static func draw(ci: CanvasItem, id: String, c: Vector2, r: float, alpha := 1.0) -> void:
	if id != CHAT and OrigArt.draw_emote_icon(ci, Rect2(c - Vector2(r, r) * 1.3, Vector2(r, r) * 2.6), id, Color(1, 1, 1, alpha)): return
	var a := alpha
	var ink := Color(0.12, 0.1, 0.3, a)
	var face := Color("#7dd3fc")
	match id:
		"angry": face = Color("#fb7185")
		"cool": face = Color("#fcd34d")
		"love": face = Color("#f9a8d4")
		"shock": face = Color("#c4b5fd")
	face.a = a
	if id == CHAT:
		for i in 3: ci.draw_circle(c + Vector2((i - 1) * r * 0.55, 0), r * 0.18, ink)
		return
	if id == "gg":
		var f := ThemeDB.fallback_font
		ci.draw_string_outline(f, c + Vector2(-r * 0.85, r * 0.38), "GG", HORIZONTAL_ALIGNMENT_LEFT, -1, int(r * 1.15), 4, Color(0.1, 0.25, 0.6, a))
		ci.draw_string(f, c + Vector2(-r * 0.85, r * 0.38), "GG", HORIZONTAL_ALIGNMENT_LEFT, -1, int(r * 1.15), Color(1, 0.85, 0.2, a))
		return
	if id == "splash":
		for i in 3:
			var p := c + Vector2((i - 1) * r * 0.6, (i % 2) * r * 0.2 - r * 0.1)
			ci.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -r * 0.55), p + Vector2(-r * 0.2, -r * 0.1), p + Vector2(r * 0.2, -r * 0.1)]), Color(0.3, 0.7, 1, a))
			ci.draw_circle(p, r * 0.22, Color(0.3, 0.7, 1, a))
		return
	ci.draw_circle(c, r, face.darkened(0.25))
	ci.draw_circle(c + Vector2(0, -r * 0.04), r * 0.9, face)
	ci.draw_circle(c + Vector2(-r * 0.35, -r * 0.4), r * 0.18, Color(1, 1, 1, 0.5 * a))
	var el := c + Vector2(-r * 0.35, -r * 0.1)
	var er := c + Vector2(r * 0.35, -r * 0.1)
	var w := maxf(1.5, r * 0.12)
	match id:
		"happy":
			for e in [el, er]: ci.draw_arc(e + Vector2(0, r * 0.08), r * 0.17, PI + 0.3, TAU - 0.3, 8, ink, w)
			ci.draw_arc(c + Vector2(0, r * 0.25), r * 0.3, 0.2, PI - 0.2, 10, ink, w)
		"angry":
			ci.draw_line(el + Vector2(-r * 0.2, -r * 0.25), el + Vector2(r * 0.15, -r * 0.08), ink, w)
			ci.draw_line(er + Vector2(r * 0.2, -r * 0.25), er + Vector2(-r * 0.15, -r * 0.08), ink, w)
			for e in [el, er]: ci.draw_circle(e + Vector2(0, r * 0.06), r * 0.1, ink)
			ci.draw_arc(c + Vector2(0, r * 0.55), r * 0.25, PI + 0.4, TAU - 0.4, 8, ink, w)
		"cry":
			for e in [el, er]:
				ci.draw_arc(e, r * 0.15, 0.3, PI - 0.3, 8, ink, w)
				ci.draw_rect(Rect2(e.x - r * 0.08, e.y + r * 0.15, r * 0.16, r * 0.6), Color(0.35, 0.75, 1, 0.9 * a))
			ci.draw_arc(c + Vector2(0, r * 0.55), r * 0.22, PI + 0.3, TAU - 0.3, 8, ink, w)
		"cool":
			ci.draw_rect(Rect2(el.x - r * 0.3, el.y - r * 0.15, r * 1.3, r * 0.32), ink)
			ci.draw_line(el + Vector2(-r * 0.3, 0), el + Vector2(-r * 0.55, -r * 0.1), ink, w)
			ci.draw_line(er + Vector2(r * 0.3, 0), er + Vector2(r * 0.55, -r * 0.1), ink, w)
			ci.draw_line(c + Vector2(-r * 0.15, r * 0.4), c + Vector2(r * 0.25, r * 0.32), ink, w)
		"shock":
			for e in [el, er]:
				ci.draw_circle(e, r * 0.18, Color(1, 1, 1, a))
				ci.draw_circle(e, r * 0.08, ink)
			ci.draw_circle(c + Vector2(0, r * 0.45), r * 0.17, ink)
		"love":
			for e in [el, er]: _heart(ci, e, r * 0.22, Color(0.9, 0.15, 0.35, a))
			ci.draw_arc(c + Vector2(0, r * 0.3), r * 0.25, 0.2, PI - 0.2, 10, ink, w)

static func _heart(ci: CanvasItem, c: Vector2, s: float, col: Color) -> void:
	ci.draw_circle(c + Vector2(-s * 0.5, -s * 0.2), s * 0.55, col)
	ci.draw_circle(c + Vector2(s * 0.5, -s * 0.2), s * 0.55, col)
	ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-s * 1.02, 0), c + Vector2(s * 1.02, 0), c + Vector2(0, s * 1.1)]), col)
