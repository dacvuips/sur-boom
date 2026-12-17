class_name WorldMode
extends RefCounted
## Lớp nền cho MỌI chế độ chơi trên bản đồ lớn. Mô phỏng (WorldSim) chỉ lo luật chung: đi, đặt bóng, nổ,
## nhốt, cứu, vật phẩm. Chế độ quyết định: chia đội, điểm thả, hồi sinh, tính điểm, khi nào hết trận.
## Thêm chế độ mới = tạo lớp con + đăng ký trong WorldManager.MODES; không phải sửa WorldSim hay bản đồ.

var sim: WorldSim
var cfg: Dictionary

func _init(config := {}) -> void:
	cfg = config

func id() -> String: return "base"
func title() -> String: return Lang.t("World")
func team_size() -> int: return clampi(int(cfg.get("team_size", 1)), 1, 4)
func max_players() -> int: return WorldDef.MAX_PLAYERS
## giây của trận; <= 0 = KHÔNG BAO GIỜ HẾT GIỜ (chơi liên tục, vào/ra tuỳ ý)
func duration() -> float: return float(cfg.get("time", 600.0))
func endless() -> bool: return duration() <= 0.0
## giây chờ hồi sinh; < 0 = không hồi sinh (bị loại)
func respawn_delay(_p: WPlayer) -> float: return -1.0
func invuln_after_spawn() -> float: return 2.5

func setup(s: WorldSim) -> void:
	sim = s

## ô thả lúc vào trận (theo đội: cả đội đứng chung một điểm thả)
func spawn_cell(_p: WPlayer) -> int: return sim.map.spawns[0]
## ô hồi sinh
func respawn_cell(p: WPlayer) -> int: return spawn_cell(p)

func on_tick(_dt: float) -> void: pass
## người vừa vào bản đồ (sau khi được thả); Đại Chiến: vào giữa vòng có thể phải chờ (xem) tới vòng sau
func on_join(_p: WPlayer) -> void: pass
## hộp vỡ có mọc lại sau 3 phút không
func regrow() -> bool: return true
## tia nước trúng p (đã qua kiểm tra bất tử); true = chế độ đã xử lý, không nhốt
func on_hit(_p: WPlayer, _by: int) -> bool: return false
## tia nước vừa phủ ô i (Tô Màu Sàn: sơn ô) / bóng vừa nổ ở (c, r)
func on_flame(_i: int, _owner: int) -> void: pass
## tia nước của owner vừa phá hộp ở ô i (Anh Hùng: +EXP)
func on_box(_i: int, _owner: int) -> void: pass
func on_explode(_c: int, _r: int, _owner: int) -> void: pass
## nút hành động (Space) của người không đặt bóng được (xác sống: chạy nước rút)
func on_action(_p: WPlayer) -> void: pass
## máy: chế độ tự quyết hành động (true = đã đặt đường đi, bỏ qua AI chung)
func ai_think(_p: WPlayer, _here: int, _danger: Dictionary) -> bool: return false
## màu chấm trên bản đồ nhỏ (Color(0,0,0,0) = mặc định: đồng đội xanh, địch đỏ)
func dot_color(_viewer: WPlayer, _p: WPlayer) -> Color: return Color(0, 0, 0, 0)
## máy: đích bắt buộc (bỏ qua săn/nhặt đồ) — Vector2.INF = không; đích thường khi rảnh — INF = kẻ địch gần nhất
func ai_force_goal(_p: WPlayer) -> Vector2: return Vector2.INF
func ai_goal(_p: WPlayer) -> Vector2: return Vector2.INF
## HUD: dòng trạng thái dưới tên chế độ, chữ lớn giữa màn ("" = mặc định của màn chơi)
func hud_status(_me: WPlayer) -> String: return ""
func hud_center(_me: WPlayer) -> String: return ""
## vẽ thêm trên bản đồ lớn (vùng ô đang nhìn) / bản đồ nhỏ (k = điểm ảnh mỗi ô)
func draw_world(_ci: CanvasItem, _view: Rect2i, _now: float) -> void: pass
## hình đứng trên sàn cần xếp chiều sâu với nhân vật / khối cao (quái…): [[khoá y, Callable vẽ, vị trí px], ...]
func world_sprites(_ci: CanvasItem, _view: Rect2i, _now: float) -> Array: return []
func draw_minimap(_ci: CanvasItem, _k: Vector2, _big: bool) -> void: pass
## vẽ thêm trên đầu từng nhân vật (Bom Hẹn Giờ: quả bom + số giây)
func draw_player_extra(_ci: CanvasItem, _p: WPlayer, _pp: Vector2, _now: float, _font: Font) -> void: pass
## viền cảnh báo quanh màn hình của người chơi (Color(0,0,0,0) = không)
func hud_alert(_me: WPlayer) -> Color: return Color(0, 0, 0, 0)
## điểm hiện + sắp xếp bảng xếp hạng (INT_MIN = dùng số hạ gục như Đấu Trường)
func board_score(_p: WPlayer) -> int: return -2147483648
func on_trapped(_p: WPlayer, _by: int) -> void: pass
func on_out(_p: WPlayer, _killer: WPlayer) -> void: pass
func on_rescue(_p: WPlayer, _by: WPlayer) -> void: pass
func is_enemy(a: WPlayer, b: WPlayer) -> bool: return a != b and a.team != b.team
## {} = còn chơi; {"winner_team": t, "reason": "..."} = hết trận
func check_end() -> Dictionary: return {}
## bảng xếp hạng: [{team, name, kills, deaths, score, members}]
func scoreboard() -> Array: return []
