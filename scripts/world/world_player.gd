class_name WPlayer
extends RefCounted
## Người chơi trên bản đồ lớn. Dùng lớp có kiểu cố định (không phải Dictionary) → truy cập trường nhanh hơn,
## ít cấp phát hơn khi 100 người cập nhật 30 lần/giây.

const ALIVE := 0
const TRAPPED := 1
const DEAD := 2

var id := 0
var name := ""
var char_id := ""
var outfit := {}
var team := 0
var bot := true
var local_slot := -1        # người chơi thật trên máy này: 0..3 (chơi chung đội), -1 = máy/người ở xa

var x := 0.0
var y := 0.0
var px := 0.0               # vị trí nhịp trước → nội suy khi vẽ (mô phỏng 30 Hz, vẽ 60+ Hz)
var py := 0.0
var dir := "down"
var moving := false
var walk := 0.0

var state := ALIVE
var trapped_t := 0.0
var trapped_by := -1
var dead_t := 0.0
var respawn_t := 0.0
var invuln := 0.0

var bombs_max := 1
var bombs_out := 0
var power := 1
var speed := 4
var max_bombs := 6
var max_power := 7
var max_speed := 8
var base_stats: Array = []   # [bóng, độ dài, tốc độ] mặc định của nhân vật

var kills := 0
var deaths := 0
var rescues := 0
var score := 0
var streak := 0

# vật phẩm (giống trận thường): nhặt trên sàn + túi đồ mang vào
var needles := 0
var shields := 0
var shield_t := 0.0
var auto_shield := 0
var potion_t := 0.0
var cloak := 0.0
var reveal := 0.0           # Kính soi / Ra đa: thấy người ẩn trong bụi, tàng hình
var stun := 0.0
var role := ""                 # Anh Hùng: "warrior" / "mage" (máy: ngẫu nhiên)
# Xác Sống (Đại Chiến)
var zombie := false
var infect := 0.0             # > 0: đang nhiễm độc, hết giờ thành xác sống
var antidotes := 0            # thuốc giải đang mang (nhiễm độc là tự uống)
var boost_t := 0.0            # xác sống chạy nước rút
var boost_cd := 0.0
var zombie_t := 0.0           # giây kể từ lúc thành xác sống (hiện chữ hướng dẫn vài giây)
var speed_mul := 1.0          # chế độ chỉnh tốc độ (xác sống trong nhà an toàn: 0,5)
var mount := ""             # "", slow_turtle, turtle, owl, ufo
var can_kick := false
var remote := false
var punch := false          # Găng (Item/ItemPunch): đứng trên bóng bấm Space → ném bóng qua tường
var ghost := 0.0            # Ma (Item/ItemHollow, cờ "gh" của bản gốc): tàng hình (thú cưỡi vẫn hiện)
var scan := 0.0             # Kính soi: thấy món giấu trong hộp
var curse := 0.0            # Quỷ Xanh (V/Item/GreenDevil): phím di chuyển bị đảo ngược
var bar: Array = []         # thanh vật phẩm (mã BagItems), ô 0..5 dùng trên cảm ứng / phím 1–6
var bag := {}               # số món túi đồ mang vào
var sel := -1
var ext_blocks: Array = []  # khối ô mở rộng đã mở (bảng Alt)
var coin_b := 0             # xu nhặt được trên bản đồ (3 cỡ, quy ra Xu bằng money())
var coin_s := 0
var coin_g := 0

# đầu vào (người: bàn phím; máy: AI ghi vào)
var in_dir := ""
var in_bomb := false
var in_skill := 0               # Anh Hùng: 1/2/3 = kỹ năng E/R/T (chế độ đọc rồi xoá)
var in_bag := -1            # dùng ô túi đồ i
var in_ctrl := false        # dùng món đang chọn
var in_remote := false      # kích nổ bóng điều khiển

# AI
var ai_think := 0.0
var ai_path := PackedInt32Array()
var ai_goal := -1
var ai_mode := ""           # "flee", "hunt", "farm", "wander", "rescue"
var ai_target := -1
var ai_stuck := 0.0
var ai_last := -1
var ai_skill := 0.7         # 0..1: độ "khôn" (tầm nhìn, tần suất nghĩ)
var ai_wait := 0.0          # đứng chờ (giây) — đường theo thời gian của BotBrain: chờ tia nước tắt rồi đi
var ai_pers := {}           # tính cách BotBrain (hiếu chiến / cẩn thận / lượm đồ / chuyên bẫy)
var ai_brain_on := false    # lượt nghĩ vừa rồi dùng BotBrain (máy ở gần người chơi thật)

func cell() -> int: return int(floor(y / WorldDef.T)) * WorldDef.W + int(floor(x / WorldDef.T))
func col() -> int: return int(floor(x / WorldDef.T))
func row() -> int: return int(floor(y / WorldDef.T))
func alive() -> bool: return state == ALIVE
func speed_px() -> float:
	if state == TRAPPED: return 26.0
	if zombie: return (108.0 + (110.0 if boost_t > 0.0 else 0.0)) * speed_mul   # như Xác Sống trận thường
	var sp := speed
	match mount:
		"slow_turtle": sp = mini(sp, 3)
		"turtle": sp = maxi(sp, 7)
		"owl": sp = maxi(sp, 8)
		"ufo": sp = maxi(sp, 9)
	return (sp * MatchEngine.PX_PER_LEVEL + (60.0 if potion_t > 0.0 else 0.0)) * speed_mul   # như game gốc: cấp N = N × 33,3 px/giây

## tiền nhặt được (xu): đồng = 1, bạc = 3, vàng = 10 (túi xu = 5 vàng)
func money() -> int: return CoinIcon.xu_of(coin_b, coin_s, coin_g)
