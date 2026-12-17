class_name WorldGen
## Bộ sinh bản đồ lớn 500×500 theo bố cục ảnh mẫu:
##   tây bắc Xứ Tuyết • bắc Lâu Đài • đông bắc Núi Lửa • tây Rừng Nhà Cây • giữa Thảo Nguyên + đài phun nước
##   đông Sa Mạc Kim Tự Tháp • tây nam Thành Phố Công Nghệ • nam Vườn Anh Đào • đông nam Cảng Hải Tặc
## Hai con sông lớn chảy dọc từ bắc xuống nam (thác ở mép đảo), sông nhánh đổ ra vịnh hải tặc, cầu gỗ ở chỗ
## đường cắt sông. Đường cát vàng nối các vùng; khối cứng chỉ chiếm đúng WorldDef.SOLID_RATIO (20%) số khối; trung tâm có bụi ẩn thân.
## Cùng seed → cùng bản đồ (mọi máy/máy chủ sinh ra giống hệt, chỉ cần gửi seed).

const W := WorldDef.W
const H := WorldDef.H
const E := WorldDef.EMPTY
const S := WorldDef.SOLID
const B := WorldDef.BOX
const WA := WorldDef.WATER
const V := WorldDef.VOID

## sông: đường gấp khúc theo toạ độ 0..1, bán kính (ô)
const RIVERS := [
	{"pts": [[0.27, 0.15], [0.30, 0.30], [0.28, 0.45], [0.31, 0.60], [0.30, 0.76], [0.33, 1.02]], "rad": 1.6},
	{"pts": [[0.73, 0.16], [0.70, 0.30], [0.72, 0.45], [0.69, 0.60], [0.70, 0.74], [0.66, 1.02]], "rad": 1.6},
	{"pts": [[-0.02, 0.53], [0.12, 0.56], [0.21, 0.61], [0.30, 0.61]], "rad": 1.3},
	{"pts": [[0.69, 0.60], [0.78, 0.63], [0.86, 0.70], [0.92, 0.76]], "rad": 1.4},
	{"pts": [[0.06, 0.26], [0.17, 0.24], [0.27, 0.19]], "rad": 1.2},
	{"pts": [[0.73, 0.16], [0.80, 0.25], [0.90, 0.27], [1.02, 0.30]], "rad": 1.2},
	{"pts": [[0.50, 0.28], [0.50, 0.38]], "rad": 0.8},
	{"pts": [[0.50, 0.56], [0.50, 0.70]], "rad": 0.8},
]
const CENTER := Vector2i(250, 235)

## layout 0 = Bản đồ 1 (bố cục theo ảnh mẫu, bên dưới); layout 1 = Bản đồ 2 (WorldGen2: đảo tròn 8 vùng quạt)
## các ô của 1 vùng băng chuyền dựng ở góc (c0, r0): [[c, r, hướng], ...]
##   lanes: 2 làn dài 8 ô cách nhau 4 hàng, chạy ngược chiều (như bản đồ cát của web)
##   loop : vòng 8×6 chạy theo chiều kim đồng hồ (như factory_12 / space_12)
static func conveyor_shape(kind: String, c0: int, r0: int) -> Array:
	var out := []
	if kind == "lanes":
		for k in 8: out.append([c0 + k, r0, "right"])
		for k in 8: out.append([c0 + 7 - k, r0 + 4, "left"])
	else:
		var w := 8; var h := 6
		for k in w - 1: out.append([c0 + k, r0, "right"])
		for k in h - 1: out.append([c0 + w - 1, r0 + k, "down"])
		for k in w - 1: out.append([c0 + w - 1 - k, r0 + h - 1, "left"])
		for k in h - 1: out.append([c0, r0 + h - 1 - k, "up"])
	return out

## đặt vùng băng chuyền gần tâm từng vùng đất: zones = [[mã vùng, kiểu hình], ...].
## Ô băng phải là đất (không nước / trời / cầu / quảng trường công trình / điểm thả); dọn khối trên băng
## và 1 ô hai đầu làn để người bị đẩy ra không kẹt. Dùng rng riêng → máy chủ và máy khách ra giống nhau.
static func _conveyors(m: WorldMap, zones: Array) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = m.seed * 31 + 777
	var spawn_set := {}
	for i in m.spawns: spawn_set[i] = true
	var bl := WorldDef.biomes(m.layout)
	for z in zones:
		var b := -1
		for k in bl.size(): if bl[k].id == z[0]: b = k
		if b < 0: continue
		# tâm vùng: trung bình các ô của vùng (lấy mẫu thưa)
		var sum := Vector2.ZERO; var n := 0
		for r in range(0, H, 5):
			for c in range(0, W, 5):
				var i := r * W + c
				if m.biome[i] == b and m.tiles[i] != V and m.tiles[i] != WA: sum += Vector2(c, r); n += 1
		if n == 0: continue
		var ctr := Vector2i(sum / n)
		var done := false
		for tries in 600:
			var rad := 4 + tries / 8
			var c0 := ctr.x + rng.randi_range(-rad, rad) - 4
			var r0 := ctr.y + rng.randi_range(-rad, rad) - 3
			var cells := conveyor_shape(z[1], c0, r0)
			var extra := []   # ô dọn thêm ở hai đầu làn
			if z[1] == "lanes": extra = [[c0 - 1, r0], [c0 + 8, r0], [c0 - 1, r0 + 4], [c0 + 8, r0 + 4]]
			var ok := true
			for e in cells + extra:
				if not WorldMap.inside(e[0], e[1]): ok = false; break
				var i: int = e[1] * W + e[0]
				var fk := m.floor_kind[i]
				if m.tiles[i] == V or m.tiles[i] == WA or fk == WorldDef.F_BRIDGE or fk == WorldDef.F_PLAZA or spawn_set.has(i) or m.biome[i] != b or m.conveyors.has(i):
					ok = false; break
			if not ok: continue
			var style := ConveyorArt.style_for(z[0])
			for e in cells + extra:
				var i: int = e[1] * W + e[0]
				m.tiles[i] = E
			for e in cells:
				var i: int = e[1] * W + e[0]
				m.conveyors[i] = e[2]
				m.conveyor_style[i] = style
			m.landmarks.append({"name": Lang.t("Conveyor Belt"), "c": c0 + 4, "r": r0 + 2})
			done = true
			break
		if not done: push_warning("WorldGen: không đặt được băng chuyền ở " + str(z[0]))

static func generate(seed: int, map_name := "", layout := 0) -> WorldMap:
	if layout == 1: return WorldGen2.generate(seed, map_name)
	var t0 := Time.get_ticks_msec()
	var m := WorldMap.new()
	m.seed = seed
	m.name = map_name
	m.layout = 0
	m.center = CENTER
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var n_edge := _noise(seed + 1, 0.011)
	var n_wx := _noise(seed + 2, 0.006)
	var n_wy := _noise(seed + 3, 0.006)
	var n_box := _noise(seed + 4, 0.05)
	var n_acc := _noise(seed + 5, 0.09)
	var locked := PackedByteArray()   # ô thuộc công trình: không đổi khi cân tỉ lệ khối
	locked.resize(W * H)

	# 1) hình đảo + vùng
	var bio := WorldDef.BIOMES
	var centers: Array[Vector2] = []
	var weights: Array[float] = []
	for b in bio:
		centers.append(Vector2(b.cx, b.cy))
		weights.append(b.weight)
	for r in H:
		var v0 := float(r) / H
		var vy := v0 * 2.0 - 1.0
		for c in W:
			var i := r * W + c
			var u0 := float(c) / W
			var ux := u0 * 2.0 - 1.0
			var d := pow(pow(absf(ux), 5.0) + pow(absf(vy), 5.0), 0.2)
			if d > 0.95 + n_edge.get_noise_2d(c, r) * 0.05:
				m.tiles[i] = V
				continue
			var p := Vector2(u0 + n_wx.get_noise_2d(c, r) * 0.07, v0 + n_wy.get_noise_2d(c, r) * 0.07)
			var best := 0
			var bs := 1e9
			for k in centers.size():
				var s := p.distance_squared_to(centers[k]) / (weights[k] * weights[k])
				if s < bs: bs = s; best = k
			m.biome[i] = best
	# vịnh hải tặc (nước nông) góc đông nam
	var pir := WorldDef.biome_index("pirate")
	_disc_fn(m, Vector2(W * 1.0, H * 0.98), W * 0.2, func(i, c, r):
		if m.tiles[i] != V and m.biome[i] == pir and n_edge.get_noise_2d(c * 3, r * 3) > -0.45: m.tiles[i] = WA)

	# 2) sông (thả đĩa nước dọc đường gấp khúc, lượn theo nhiễu)
	var river_pts: Array = []
	for rv in RIVERS:
		var pts: Array = rv.pts
		for k in pts.size() - 1:
			var a := Vector2(pts[k][0] * W, pts[k][1] * H)
			var b := Vector2(pts[k + 1][0] * W, pts[k + 1][1] * H)
			var n := int(a.distance_to(b) * 2.0)
			var dirv := (b - a).normalized()
			var nrm := Vector2(-dirv.y, dirv.x)
			for s in n + 1:
				var p := a.lerp(b, float(s) / maxf(1, n))
				p += nrm * n_wx.get_noise_2d(p.x * 4.0, p.y * 4.0) * 5.0
				_disc(m, p, rv.rad, WA, -1, true)
				if s % 2 == 0: river_pts.append([p, dirv, rv.rad])

	# 3) đường cát: đường xuyên tâm tới từng vùng + vành đai + lưới đường trong vùng
	var ctr := Vector2(CENTER)
	for b in bio:
		if b.id == "plains": continue
		_road(m, ctr, Vector2(b.cx * W, b.cy * H), 1.5, n_wx)
	_ring_road(m, ctr, 92.0, 1.5)
	_ring_road(m, ctr, 165.0, 1.2)
	var seg_rng := RandomNumberGenerator.new()
	seg_rng.seed = seed + 77
	var skip := {}
	for r in range(0, H, 22):
		for c in range(0, W, 22):
			skip[Vector2i(c, r)] = seg_rng.randf()
	for r in H:
		var on_r := posmod(r - 11, 22) <= 1
		for c in W:
			var on_c := posmod(c - 11, 22) <= 1
			if not on_r and not on_c: continue
			# bỏ ngẫu nhiên ~30% đoạn đường → lưới thành mê cung chứ không phải bàn cờ
			var key := Vector2i(c - posmod(c, 22), r - posmod(r, 22))
			var sk: float = skip.get(key, 0.0)
			if on_r and not on_c and sk < 0.3: continue
			if on_c and not on_r and sk > 0.7: continue
			var i := r * W + c
			if m.tiles[i] == V: continue
			if m.tiles[i] == WA:
				continue   # lưới đường phụ không bắc cầu (chỉ đường chính mới có cầu)
			m.floor_kind[i] = WorldDef.F_PATH

	# cầu thêm mỗi ~40 ô dọc sông
	for k in range(10, river_pts.size(), 40):
		var p: Vector2 = river_pts[k][0]
		var dv: Vector2 = river_pts[k][1]
		var nv := Vector2(-dv.y, dv.x)
		for t in range(-6, 7):
			for w: float in [-0.5, 0.5]:
				var q := p + nv * t + dv * w
				_set_bridge(m, int(q.x), int(q.y))

	# 4) công trình (khớp ảnh): quảng trường đá + khối cứng tạo dáng công trình
	_landmarks(m, locked)

	# 5) lấp khối: khối cứng xếp cột thưa, hộp theo cụm nhiễu; đường chỉ lác đác hộp
	for r in H:
		for c in W:
			var i := r * W + c
			if m.tiles[i] != E or locked[i]: continue
			var fk := m.floor_kind[i]
			if fk == WorldDef.F_BRIDGE or fk == WorldDef.F_PLAZA: continue
			if fk == WorldDef.F_PATH:
				if rng.randf() < 0.035: m.tiles[i] = B
				continue
			if n_acc.get_noise_2d(c, r) > 0.42: m.floor_kind[i] = WorldDef.F_ACCENT
			if c % 4 == 2 and r % 4 == 2 and rng.randf() < 0.55:
				m.tiles[i] = S
			elif n_box.get_noise_2d(c, r) > -0.3 and rng.randf() < 0.66:
				m.tiles[i] = B

	# 6) mọi vùng đất đều tới được (sông chia cắt → bắc cầu), xoá ốc đảo tí hon
	_connect(m)

	# 7) điểm thả nhân vật
	_spawns(m, rng)

	# 8) trung tâm: 50% hộp thành bụi ẩn thân; rồi cân đúng tỉ lệ khối cứng = 20% (cứng + hộp, không tính bụi)
	_bushes(m, rng, [WorldDef.biome_index("plains")])
	_balance(m, locked, rng)
	# 9) bớt đúng 20% hộp phá được; bớt khối cứng theo cùng tỉ lệ để khối cứng vẫn = 20% số khối
	_thin(m, locked, rng)
	# 10) 2 vùng băng chuyền (như bản web): 2 làn ngược chiều ở Thành Phố Công Nghệ, vòng băng ở Đồng Bằng
	_conveyors(m, [["tech", "lanes"], ["plains", "loop"]])

	m.stats = m.count_tiles()
	m.stats.gen_ms = Time.get_ticks_msec() - t0
	m.stats.spawns = m.spawns.size()
	m.dirty.clear()
	m.changed_cells.clear()
	return m

static func _noise(s: int, f: float) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = s
	n.frequency = f
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.fractal_octaves = 3
	return n

static func _disc_fn(m: WorldMap, p: Vector2, rad: float, fn: Callable) -> void:
	for r in range(maxi(0, int(p.y - rad)), mini(H, int(p.y + rad) + 1)):
		for c in range(maxi(0, int(p.x - rad)), mini(W, int(p.x + rad) + 1)):
			if Vector2(c + 0.5, r + 0.5).distance_to(p) <= rad: fn.call(r * W + c, c, r)

## đĩa ô: tile = -1 giữ nguyên ô; fk = -1 giữ nguyên nền
static func _disc(m: WorldMap, p: Vector2, rad: float, tile: int, fk: int, keep_void := false) -> void:
	for r in range(maxi(0, int(p.y - rad)), mini(H, int(p.y + rad) + 1)):
		for c in range(maxi(0, int(p.x - rad)), mini(W, int(p.x + rad) + 1)):
			if Vector2(c + 0.5, r + 0.5).distance_to(p) > rad: continue
			var i := r * W + c
			if keep_void and m.tiles[i] == V: continue
			if tile >= 0: m.tiles[i] = tile
			if fk >= 0: m.floor_kind[i] = fk

static func _set_bridge(m: WorldMap, c: int, r: int) -> void:
	if not WorldMap.inside(c, r): return
	var i := r * W + c
	if m.tiles[i] == WA:
		m.tiles[i] = E
		m.floor_kind[i] = WorldDef.F_BRIDGE

## đường cát lượn nhẹ; qua sông thì thành cầu
static func _road(m: WorldMap, a: Vector2, b: Vector2, rad: float, n: FastNoiseLite) -> void:
	var steps := int(a.distance_to(b) * 2.0)
	var dv := (b - a).normalized()
	var nv := Vector2(-dv.y, dv.x)
	for s in steps + 1:
		var t := float(s) / maxf(1, steps)
		var p := a.lerp(b, t) + nv * n.get_noise_2d(t * 300.0, a.x) * 10.0 * sin(t * PI)
		_road_disc(m, p, rad)

static func _ring_road(m: WorldMap, ctr: Vector2, rad: float, w: float) -> void:
	var steps := int(TAU * rad * 2.0)
	for s in steps:
		var a := TAU * s / steps
		_road_disc(m, ctr + Vector2(cos(a), sin(a)) * rad, w)

static func _road_disc(m: WorldMap, p: Vector2, rad: float) -> void:
	for r in range(maxi(0, int(p.y - rad)), mini(H, int(p.y + rad) + 1)):
		for c in range(maxi(0, int(p.x - rad)), mini(W, int(p.x + rad) + 1)):
			if Vector2(c + 0.5, r + 0.5).distance_to(p) > rad: continue
			var i := r * W + c
			if m.tiles[i] == V: continue
			if m.tiles[i] == WA:
				m.tiles[i] = E
				m.floor_kind[i] = WorldDef.F_BRIDGE
			elif m.floor_kind[i] != WorldDef.F_BRIDGE:
				m.floor_kind[i] = WorldDef.F_PATH

# ---------------------------------------------------------------- công trình
static func _plaza(m: WorldMap, ctr: Vector2i, rx: int, ry: int, locked: PackedByteArray) -> void:
	for r in range(ctr.y - ry, ctr.y + ry + 1):
		for c in range(ctr.x - rx, ctr.x + rx + 1):
			if not WorldMap.inside(c, r): continue
			var dx := float(c - ctr.x) / rx
			var dy := float(r - ctr.y) / ry
			if dx * dx + dy * dy > 1.0: continue
			var i := r * W + c
			if m.tiles[i] == V: continue
			m.tiles[i] = E
			m.floor_kind[i] = WorldDef.F_PLAZA
			locked[i] = 1

static func _solid(m: WorldMap, c: int, r: int, locked: PackedByteArray, tile := S) -> void:
	if not WorldMap.inside(c, r): return
	var i := r * W + c
	if m.tiles[i] == V: return
	m.tiles[i] = tile
	locked[i] = 1

## tường chữ nhật có cổng ở giữa cạnh dưới (và trên nếu both)
static func _fort(m: WorldMap, ctr: Vector2i, hw: int, hh: int, gate: int, locked: PackedByteArray, both := false) -> void:
	for c in range(ctr.x - hw, ctr.x + hw + 1):
		var g := absi(c - ctr.x) <= gate
		if not (both and g): _solid(m, c, ctr.y - hh, locked)
		if not g: _solid(m, c, ctr.y + hh, locked)
	for r in range(ctr.y - hh, ctr.y + hh + 1):
		if absi(r - ctr.y) <= gate: continue   # cổng hai bên
		_solid(m, ctr.x - hw, r, locked)
		_solid(m, ctr.x + hw, r, locked)
	# tháp 4 góc 2×2
	for dx in [-hw, hw]:
		for dy in [-hh, hh]:
			for k in 2:
				_solid(m, ctr.x + dx + (k if dx < 0 else -k), ctr.y + dy, locked)
				_solid(m, ctr.x + dx, ctr.y + dy + (k if dy < 0 else -k), locked)

static func _landmarks(m: WorldMap, locked: PackedByteArray) -> void:
	var L := m.landmarks
	# đài phun nước trung tâm: hồ nhỏ + 8 cột đá quanh quảng trường
	_plaza(m, CENTER, 15, 15, locked)
	WorldGen._disc(m, Vector2(CENTER) + Vector2(0.5, 0.5), 3.6, WA, -1)
	for k in 8:
		var a := TAU * k / 8.0 + PI / 8.0
		_solid(m, CENTER.x + int(round(cos(a) * 9)), CENTER.y + int(round(sin(a) * 9)), locked)
	L.append({"name": Lang.t("Fountain"), "c": CENTER.x, "r": CENTER.y})
	# lâu đài phía bắc
	var castle := Vector2i(250, 42)
	_plaza(m, castle + Vector2i(0, 4), 30, 20, locked)
	_fort(m, castle, 18, 10, 2, locked)
	_fort(m, castle + Vector2i(0, -2), 8, 5, 1, locked)
	L.append({"name": Lang.t("Castle"), "c": castle.x, "r": castle.y})
	# pháo đài đầu lâu (núi lửa)
	var skull := Vector2i(440, 52)
	_plaza(m, skull, 18, 13, locked)
	_fort(m, skull, 11, 7, 1, locked)
	L.append({"name": Lang.t("Skull Fortress"), "c": skull.x, "r": skull.y})
	# kim tự tháp + lâu đài cát (sa mạc)
	var pyr := Vector2i(458, 205)
	_plaza(m, pyr + Vector2i(0, 3), 14, 12, locked)
	for row in 7:
		for c in range(-row, row + 1):
			_solid(m, pyr.x + c, pyr.y - 3 + row, locked)
	var sand := Vector2i(405, 165)
	_plaza(m, sand, 12, 9, locked)
	_fort(m, sand, 6, 4, 1, locked, true)
	L.append({"name": Lang.t("Pyramid"), "c": pyr.x, "r": pyr.y})
	# nhà cây (rừng)
	var tree := Vector2i(45, 175)
	_plaza(m, tree, 12, 10, locked)
	for k in 12:
		var a := TAU * k / 12.0
		_solid(m, tree.x + int(round(cos(a) * 3)), tree.y + int(round(sin(a) * 3)), locked)
	L.append({"name": Lang.t("Treehouse"), "c": tree.x, "r": tree.y})
	# chùa anh đào + cổng torii
	var pag := Vector2i(250, 400)
	_plaza(m, pag + Vector2i(0, 4), 16, 14, locked)
	for r in range(-2, 3):
		for c in range(-3, 4):
			if absi(c) == 3 or r == -2: _solid(m, pag.x + c, pag.y + r, locked)
	_solid(m, pag.x - 3, pag.y + 9, locked); _solid(m, pag.x + 3, pag.y + 9, locked)
	L.append({"name": Lang.t("Cherry Pagoda"), "c": pag.x, "r": pag.y})
	# thành phố công nghệ: vòng tròn đài năng lượng
	var tech := Vector2i(60, 418)
	_plaza(m, tech, 16, 14, locked)
	for k in 20:
		if k % 5 == 0: continue
		var a := TAU * k / 20.0
		_solid(m, tech.x + int(round(cos(a) * 7)), tech.y + int(round(sin(a) * 7)), locked)
	WorldGen._disc(m, Vector2(tech) + Vector2(0.5, 0.5), 2.2, WA, -1)
	L.append({"name": Lang.t("Power Station"), "c": tech.x, "r": tech.y})
	# pháo đài hải tặc + bến tàu
	var fort := Vector2i(395, 405)
	_plaza(m, fort, 15, 11, locked)
	_fort(m, fort, 9, 6, 1, locked, true)
	L.append({"name": Lang.t("Pirate Harbor"), "c": fort.x, "r": fort.y})

# ---------------------------------------------------------------- liên thông
static func _passable(t: int) -> bool:
	if t == WorldDef.BUSH: return true
	return t == E or t == B

## gán nhãn mọi vùng đất liền (1 lượt), vùng chính = vùng chứa đài phun nước.
## Vùng khác: nhỏ (< 120 ô) thì thành nước; lớn thì BFS qua nước/khối cứng tới vùng chính rồi bắc cầu.
static func _connect(m: WorldMap) -> void:
	var label := PackedInt32Array()
	label.resize(W * H)
	label.fill(-1)
	var sizes: Array[int] = []
	var firsts: Array[int] = []
	for i in W * H:
		if label[i] >= 0 or not _passable(m.tiles[i]): continue
		var id := sizes.size()
		sizes.append(_flood_label(m, i, label, id))
		firsts.append(i)
	if sizes.is_empty(): return
	var root: Array[int] = []
	for k in sizes.size(): root.append(k)
	var main := label[_find_open(m, m.center.x, m.center.y + 16)]
	for comp in sizes.size():
		if comp == main: continue
		if sizes[comp] < 120:
			var q := PackedInt32Array([firsts[comp]])
			var head := 0
			m.tiles[firsts[comp]] = WA
			while head < q.size():
				var cur := q[head]; head += 1
				for ni in _nb(cur):
					if label[ni] == comp and m.tiles[ni] != WA: m.tiles[ni] = WA; q.append(ni)
			continue
		# BFS từ cả vùng comp qua nước/khối cứng/trời tới ô thuộc vùng chính
		var prev := PackedInt32Array()
		prev.resize(W * H)
		prev.fill(-2)
		var q2 := PackedInt32Array()
		for k in W * H:
			if label[k] == comp: prev[k] = -1; q2.append(k)
		var head2 := 0
		var hit := -1
		while head2 < q2.size() and hit < 0:
			var cur := q2[head2]; head2 += 1
			for ni in _nb(cur):
				if prev[ni] != -2: continue
				prev[ni] = cur
				if label[ni] >= 0 and root[label[ni]] == main: hit = ni; break
				var t := m.tiles[ni]
				if t == WA or t == S or t == V: q2.append(ni)
		if hit < 0: continue
		var k2 := prev[hit]
		while k2 >= 0 and label[k2] != comp:
			if m.tiles[k2] == WA or m.tiles[k2] == V:
				m.floor_kind[k2] = WorldDef.F_BRIDGE
				if m.tiles[k2] == V: m.biome[k2] = m.biome[hit]
			m.tiles[k2] = E
			label[k2] = main
			k2 = prev[k2]
		root[comp] = main

static func _nb(i: int) -> Array[int]:
	var c := i % W
	var out: Array[int] = []
	if c > 0: out.append(i - 1)
	if c < W - 1: out.append(i + 1)
	if i >= W: out.append(i - W)
	if i < W * (H - 1): out.append(i + W)
	return out

static func _flood_label(m: WorldMap, start: int, label: PackedInt32Array, id: int) -> int:
	var q := PackedInt32Array([start])
	label[start] = id
	var head := 0
	while head < q.size():
		var cur := q[head]; head += 1
		var c := cur % W
		if c > 0 and label[cur - 1] < 0 and _passable(m.tiles[cur - 1]): label[cur - 1] = id; q.append(cur - 1)
		if c < W - 1 and label[cur + 1] < 0 and _passable(m.tiles[cur + 1]): label[cur + 1] = id; q.append(cur + 1)
		if cur >= W and label[cur - W] < 0 and _passable(m.tiles[cur - W]): label[cur - W] = id; q.append(cur - W)
		if cur < W * (H - 1) and label[cur + W] < 0 and _passable(m.tiles[cur + W]): label[cur + W] = id; q.append(cur + W)
	return q.size()

static func _find_open(m: WorldMap, c: int, r: int) -> int:
	for rad in 40:
		for dr in range(-rad, rad + 1):
			for dc in range(-rad, rad + 1):
				if WorldMap.inside(c + dc, r + dr) and _passable(m.tiles[(r + dr) * W + c + dc]): return (r + dr) * W + c + dc
	return r * W + c

# ---------------------------------------------------------------- điểm thả nhân vật
## trên đường/quảng trường, cách nhau ≥ 18 ô; mỗi điểm dọn sạch 3×3 (đủ chỗ cả đội 4 người đứng)
static func _spawns(m: WorldMap, rng: RandomNumberGenerator) -> void:
	var cand := PackedInt32Array()
	for r in range(3, H - 3):
		for c in range(3, W - 3):
			var i := r * W + c
			var fk := m.floor_kind[i]
			if (fk == WorldDef.F_PATH or fk == WorldDef.F_PLAZA) and m.tiles[i] == E: cand.append(i)
	# xáo trộn tất định
	for k in range(cand.size() - 1, 0, -1):
		var j := rng.randi_range(0, k)
		var tmp := cand[k]; cand[k] = cand[j]; cand[j] = tmp
	var grid := {}
	const MIN_D := 18
	for i in cand:
		var c := i % W
		var r := i / W
		var gk := Vector2i(c / MIN_D, r / MIN_D)
		var ok := true
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				for o in grid.get(gk + Vector2i(dx, dy), []):
					if absi(o % W - c) + absi(o / W - r) < MIN_D: ok = false
		if not ok: continue
		# cả 3×3 phải là đất (không nước/không trời)
		var land := true
		for dr in range(-1, 2):
			for dc in range(-1, 2):
				var t := m.tiles[(r + dr) * W + c + dc]
				if t == WA or t == V: land = false
		if not land: continue
		for dr in range(-1, 2):
			for dc in range(-1, 2):
				m.tiles[(r + dr) * W + c + dc] = E
		if not grid.has(gk): grid[gk] = []
		grid[gk].append(i)
		m.spawns.append(i)
		if m.spawns.size() >= 400: break

# ---------------------------------------------------------------- tỉ lệ khối cứng
static func _balance(m: WorldMap, locked: PackedByteArray, rng: RandomNumberGenerator) -> void:
	var solids := PackedInt32Array()
	var pillar_boxes := PackedInt32Array()   # hộp ở vị trí cột (ưu tiên đổi thành khối cứng)
	var other_boxes := PackedInt32Array()    # hộp không kề khối cứng nào (không tạo tường chắn)
	var ns := 0
	var nb := 0
	for i in W * H:
		var t := m.tiles[i]
		if t == S:
			ns += 1
			if not locked[i]: solids.append(i)
		elif t == B:
			nb += 1
			var c := i % W
			var r := i / W
			if c % 4 == 2 and r % 4 == 2: pillar_boxes.append(i)
			elif c % 2 == 0 and r % 2 == 0 and c > 0 and r > 0 and c < W - 1 and r < H - 1 \
				and m.tiles[i - 1] != S and m.tiles[i + 1] != S and m.tiles[i - W] != S and m.tiles[i + W] != S:
				other_boxes.append(i)
	var target := int(round((ns + nb) * WorldDef.SOLID_RATIO))
	var diff := ns - target
	if diff > 0:
		solids = _shuffle(solids, rng)
		for k in mini(diff, solids.size()): m.tiles[solids[k]] = B
	elif diff < 0:
		var cand := _shuffle(pillar_boxes, rng)
		cand.append_array(_shuffle(other_boxes, rng))
		for k in mini(-diff, cand.size()): m.tiles[cand[k]] = S

## hộp trong vùng tâm (bán kính BUSH_ZONE_R quanh m.center) → BUSH_SHARE thành bụi ẩn thân.
## only: chỉ số vùng được tính (rỗng = mọi vùng)
static func _bushes(m: WorldMap, rng: RandomNumberGenerator, only: Array = []) -> void:
	var rr := WorldDef.BUSH_ZONE_R
	var ctr := m.center
	for r in range(ctr.y - rr, ctr.y + rr + 1):
		for c in range(ctr.x - rr, ctr.x + rr + 1):
			if not WorldMap.inside(c, r): continue
			var i := r * W + c
			if m.tiles[i] == B and (only.is_empty() or only.has(m.biome[i])) and rng.randf() < WorldDef.BUSH_SHARE:
				m.tiles[i] = WorldDef.BUSH

static func _thin(m: WorldMap, locked: PackedByteArray, rng: RandomNumberGenerator) -> void:
	var boxes := PackedInt32Array()
	var solids := PackedInt32Array()
	var ns := 0
	for i in W * H:
		var t := m.tiles[i]
		if t == B and not locked[i]: boxes.append(i)
		elif t == S:
			ns += 1
			if not locked[i]: solids.append(i)
	var nb := boxes.size()
	var cut := int(round(nb * WorldDef.BOX_CUT))
	boxes = _shuffle(boxes, rng)
	for k in cut: m.tiles[boxes[k]] = E
	var nb2 := nb - cut
	var want := int(round(nb2 * WorldDef.SOLID_RATIO / (1.0 - WorldDef.SOLID_RATIO)))
	solids = _shuffle(solids, rng)
	for k in mini(maxi(0, ns - want), solids.size()): m.tiles[solids[k]] = E

static func _shuffle(src: PackedInt32Array, rng: RandomNumberGenerator) -> PackedInt32Array:
	var a := src.duplicate()
	for k in range(a.size() - 1, 0, -1):
		var j := rng.randi_range(0, k)
		var tmp := a[k]; a[k] = a[j]; a[j] = tmp
	return a
