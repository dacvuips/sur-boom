class_name BoomTeam
## Màu đội của Survivor Boom. Bảng lấy từ Survivor Boom.exe (địa chỉ 0xdbd200): mỗi màu gồm
## (xoay sắc độ theo độ, % bão hoà, % độ sáng), áp lên lớp Adjust vốn màu đỏ.

const PARAMS: Array[Vector3] = [
	Vector3(0, 0, 0),        # 0 đỏ (gốc)
	Vector3(45, 5, 0),       # 1 vàng
	Vector3(27, 5, 20),      # 2 cam sáng
	Vector3(128, 0, -50),    # 3 xanh lá
	Vector3(-178, 0, -30),   # 4 xanh ngọc
	Vector3(-155, 0, 0),     # 5 xanh dương
	Vector3(-77, 0, 0),      # 6 tím
	Vector3(-40, 0, 0),      # 7 hồng
]
const NAMES: PackedStringArray = ["Đỏ", "Vàng", "Cam", "Xanh lá", "Xanh ngọc", "Xanh dương", "Tím", "Hồng"]

## Mảnh thường (Static): màu trắng = vẽ nguyên bản.
static func static_color(alpha := 1.0) -> Color:
	return Color(1, 1, 1, alpha)

## Mã hoá tham số màu đội vào màu đỉnh cho shader boom_team.gdshader.
## hue: -360..360 độ, sat: -100..100 %, light: -100..100 %.
static func encode(params: Vector3, alpha := 1.0) -> Color:
	return Color(
		clampf((params.x + 360.0) / 720.0, 0.0, 1.0) * 0.98,
		clampf((params.y + 100.0) / 200.0, 0.0, 1.0) * 0.98,
		clampf((params.z + 100.0) / 200.0, 0.0, 1.0) * 0.98,
		alpha)

static func params_of(team: int) -> Vector3:
	return PARAMS[posmod(team, PARAMS.size())]
