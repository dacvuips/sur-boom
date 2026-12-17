class_name LevelIcon
extends Control
## Huy hiệu Level của game gốc Survivor Boom (sheet V/Etc/LevelIcons, bản HD 92 ô 32×28).
## Cách ghép lấy từ Survivor Boom.exe (hàm ở 0x429bf0), với n = level - 1 (0…719):
##   bộ   = n / 225            → mỗi bộ 23 ô: 0-2 vạch, 3-7 thanh màu, 8-22 huy chương
##   thanh = bộ·23 + 3 + (n/3) % 5    (xám, xanh lá, xanh dương, cam, đỏ)
##   vạch  = bộ·23 + n % 3            (1, 2, 3 vạch)
##   huy chương = bộ·23 + 8 + (n/15) % 15
## Vẽ chồng theo thứ tự thanh → vạch → huy chương, cùng một gốc toạ độ. Level tối đa 720.

const MAX_LEVEL := 720
const SHEET := "res://boomviet/data/orig/ui/LevelIcons.png"
const CELL := Vector2(32, 28)

static var _tex: Texture2D

var level := 1

static func texture() -> Texture2D:
	if _tex == null and ResourceLoader.exists(SHEET): _tex = load(SHEET)
	return _tex

## 3 ô cần vẽ (thanh, vạch, huy chương) cho một level
static func frames(lv: int) -> Array:
	var n := clampi(lv - 1, 0, MAX_LEVEL - 1)
	var base := 23 * (n / 225)
	return [base + 3 + (n / 3) % 5, base + n % 3, base + 8 + (n / 15) % 15]

## tạo icon cao h điểm ảnh (mặc định 14 = cỡ gốc của game)
static func make(lv: int, h := 14.0) -> LevelIcon:
	var c := LevelIcon.new()
	c.level = lv
	c.custom_minimum_size = Vector2(h * CELL.x / CELL.y, h)
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.tooltip_text = "Lv.%d" % lv
	return c

## dòng "[icon] Lv.x • chữ" thay cho nhãn chữ cũ
static func row(parent: Node, lv: int, text: String, font_size: int, col: Color, center := false) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 3)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if center: h.alignment = BoxContainer.ALIGNMENT_CENTER
	parent.add_child(h)
	h.add_child(make(lv, font_size + 4))
	UI.label(h, text, font_size, col)
	return h

func _draw() -> void:
	var t := texture()
	if t == null: return
	var dst := Rect2(Vector2.ZERO, size)
	for f in frames(level):
		draw_texture_rect_region(t, dst, Rect2(Vector2(2 + 36 * f, 2), CELL))
