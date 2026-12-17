class_name ConveyorArt
## Vẽ 1 ô băng chuyền như bản web (bnb-crazy): 3 kiểu
##   "image"   ảnh map/factory/conveyor.webp — dải sọc trên/dưới đứng yên, phần giữa trượt 1,4 vòng/giây
##   "xmas"    băng xanh băng, mép kẹo trắng-đỏ, mũi tên đỏ viền vàng trượt
##   "village" băng xám xanh, mép bạc gạch vàng, mũi tên vàng trượt
## (dự phòng khi thiếu ảnh: nền vàng mờ + "»" trượt). Toạ độ: ci đang dùng đơn vị ô T (px).

const ANG := {"right": 0.0, "left": PI, "up": -PI / 2, "down": PI / 2}

## kiểu theo chủ đề bản đồ trận thường / vùng của bản đồ thế giới
static func style_for(theme: String) -> String:
	match theme:
		"candy", "festive", "snow", "ice": return "xmas"
		"village", "plains", "farm": return "village"
	return "image"

static func draw(ci: CanvasItem, center: Vector2, dir: String, style: String, now: float, t: float, img: Texture2D, font: Font = null) -> void:
	ci.draw_set_transform(center, ANG.get(dir, 0.0))
	match style:
		"xmas": _xmas(ci, now, t)
		"village": _village(ci, now, t)
		_:
			if img != null: _image(ci, now, t, img)
			else: _fallback(ci, now, t, font)
	ci.draw_set_transform_matrix(Transform2D.IDENTITY)

static func _image(ci: CanvasItem, now: float, t: float, img: Texture2D) -> void:
	var iw := float(img.get_width()); var ih := float(img.get_height())
	var k := 0.21
	var bh := ih * k; var oh := t * k
	ci.draw_texture_rect_region(img, Rect2(-t / 2, -t / 2, t, oh), Rect2(0, 0, iw, bh))
	ci.draw_texture_rect_region(img, Rect2(-t / 2, t / 2 - oh, t, oh), Rect2(0, ih - bh, iw, bh))
	var ph := fmod(now * 0.0014, 1.0)
	var x := ph * t
	var my := -t / 2 + oh; var mh := t - oh * 2
	if x > 0.5: ci.draw_texture_rect_region(img, Rect2(-t / 2, my, x, mh), Rect2(iw - ph * iw, bh, ph * iw, ih - bh * 2))
	if t - x > 0.5: ci.draw_texture_rect_region(img, Rect2(-t / 2 + x, my, t - x, mh), Rect2(0, bh, (1 - ph) * iw, ih - bh * 2))

## 3 mũi tên ">" trượt theo chiều băng (số đo theo ô web 48px, k = t / 48)
static func _chevrons(ci: CanvasItem, now: float, k: float, speed: float, period: float, xs: Array, h: float, col: Color, w: float) -> void:
	var sh := fmod(now * speed, period) - period / 2
	for bx in xs:
		var o: float = bx + sh
		if o < -21 or o > 21: continue
		ci.draw_polyline(PackedVector2Array([Vector2(o - 6, -h) * k, Vector2(o + 3, 0) * k, Vector2(o - 6, h) * k]), col, w * k, true)

static func _xmas(ci: CanvasItem, now: float, t: float) -> void:
	var F := t / 2
	var k := t / 48.0
	var top := Color(0.055, 0.647, 0.914, 0.52); var mid := Color(0.729, 0.902, 0.992, 0.65)
	var r := Rect2(-F, -F + 3 * k, t, t - 6 * k)
	var hh := r.size.y / 2
	ci.draw_polygon(PackedVector2Array([r.position, r.position + Vector2(t, 0), r.position + Vector2(t, hh), r.position + Vector2(0, hh)]), PackedColorArray([top, top, mid, mid]))
	ci.draw_polygon(PackedVector2Array([r.position + Vector2(0, hh), r.position + Vector2(t, hh), r.end, r.position + Vector2(0, r.size.y)]), PackedColorArray([mid, mid, top, top]))
	for by in [-F + 2 * k, F - 6 * k]:
		ci.draw_rect(Rect2(-F, by, t, 4 * k), Color.WHITE)
		var ox := -F
		while ox < F:
			ci.draw_rect(Rect2(ox, by, minf(6 * k, F - ox), 4 * k), Color("#ef4444"))
			ox += 12 * k
	_chevrons(ci, now, k, 0.055, 16.0, [-14, 2, 18], 9, Color("#ef4444"), 3.2)
	_chevrons(ci, now, k, 0.055, 16.0, [-14, 2, 18], 9, Color("#fef08a"), 1.6)

static func _village(ci: CanvasItem, now: float, t: float) -> void:
	var F := t / 2
	var k := t / 48.0
	ci.draw_rect(Rect2(-F, -F + 2 * k, t, t - 4 * k), Color("#334155"))
	ci.draw_rect(Rect2(-F, -F + 1 * k, t, 4 * k), Color("#cbd5e1"))
	ci.draw_rect(Rect2(-F, F - 5 * k, t, 4 * k), Color("#cbd5e1"))
	var ox := -F
	while ox < F:
		ci.draw_rect(Rect2(ox, -F + 2 * k, minf(8 * k, F - ox), 2 * k), Color("#facc15"))
		ci.draw_rect(Rect2(ox, F - 4 * k, minf(8 * k, F - ox), 2 * k), Color("#facc15"))
		ox += 16 * k
	_chevrons(ci, now, k, 0.05, 18.0, [-15, 3, 21], 8, Color("#fde047"), 3.0)

static func _fallback(ci: CanvasItem, now: float, t: float, font: Font) -> void:
	ci.draw_rect(Rect2(-t / 2 + 2, -t / 2 + 5, t - 4, t - 10), Color(0.918, 0.702, 0.031, 0.45))
	if font == null: return
	var sh := (fmod(now * 0.04, 12.0) - 6.0) * t / 48.0
	ci.draw_string(font, Vector2(sh - 8, 6), "»", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color("#38bdf8"))
