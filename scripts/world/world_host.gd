class_name WorldHost
extends Node
## Chạy nền MỌI bản đồ lớn (mỗi chế độ 2 bản đồ song song), 30 nhịp/giây, kể cả khi người chơi đang ở
## sảnh hay phòng chờ → bản đồ "luôn tồn tại", người vào là thấy trận đang diễn ra.
## Màn chơi (WorldScreen) chỉ ghi phím vào người của mình và đọc trạng thái để vẽ, không tự chạy mô phỏng.
## Trên máy chủ sau này: thay node này bằng vòng lặp của máy chủ gọi manager.tick_all().

var manager := WorldManager.new()
var alpha := 1.0          # tỉ lệ nội suy giữa 2 nhịp (cho bên vẽ)
var _acc := 0.0

func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS

func _process(delta: float) -> void:
	if manager.instances.is_empty(): return
	_acc += minf(delta, 0.25)
	var steps := 0
	while _acc >= WorldSim.TICK and steps < 4:
		manager.tick_all()
		_acc -= WorldSim.TICK
		steps += 1
	if steps == 4: _acc = 0.0          # máy quá chậm: bỏ nhịp tồn đọng thay vì dồn mãi
	alpha = clampf(_acc / WorldSim.TICK, 0.0, 1.0)
	# bản đồ không ai xem: xoá sự kiện để không tích lại
	for list in manager.instances.values():
		for inst in list:
			if not inst.has_meta("viewed") and inst.sim.events.size() > 256: inst.sim.events.clear()

## tắt game: giải phóng mọi bản đồ (sim <-> mode tham chiếu vòng)
func _exit_tree() -> void:
	manager.dispose_all()
