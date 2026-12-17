class_name WorldGen2
## Bộ sinh BẢN ĐỒ 2 (500×500) — cấu trúc khác hẳn Bản đồ 1:
##   • đảo TRÒN; giữa là Thị Trấn Đồ Chơi (tháp đồng hồ) bao quanh bởi HÀO NƯỚC tròn, 4 cầu vào
##   • 8 vùng HÌNH QUẠT quanh tâm (theo chiều kim đồng hồ từ bắc): Lễ Hội Tuyết, Hầm Mộ Ma Ám, Mỏ Pha Lê,
##     Đầm San Hô, Nông Trại Nắng, Căn Cứ Quân Sự, Phố Neon, Vương Quốc Kẹo
##   • SÔNG VÒNG ở bán kính ~150 ô + 4 kênh nan hoa chia vùng ngoài; Đầm San Hô có nước nông ven biển
##   • đường: 8 đại lộ nan hoa + 5 đường vòng + hẻm theo toạ độ cực (vòng / nan hoa) thay cho lưới ô vuông
##   • khối cứng xếp lưới KIM CƯƠNG (chéo), hộp theo cụm nhiễu; mỗi vùng có công trình riêng
## Bộ ô (hộp / khối / bụi) lấy từ WorldDef.BIOMES2 — không trùng Bản đồ 1. Cùng seed → cùng bản đồ.

const W := WorldDef.W
const H := WorldDef.H
const E := WorldDef.EMPTY
const S := WorldDef.SOLID
const B := WorldDef.BOX
const WA := WorldDef.WATER
const V := WorldDef.VOID

const CENTER := Vector2i(250, 250)
const ISLAND_R := 238.0     # bán kính đảo
const MOAT_R := 44.0        # mép trong hào nước quanh thị trấn đồ chơi
const MOAT_W := 5.0
const RIVER_R := 150.0      # sông vòng
const SECTORS := 8
const LANDMARK_D := 120.0   # công trình mỗi vùng cách tâm ngần này ô

## góc giữa vùng quạt k (0 = bắc, tăng theo chiều kim đồng hồ vì trục y hướng xuống)
static func sector_angle(k: int) -> float: return -PI / 2.0 + TAU * k / SECTORS

static func generate(seed: int, map_name := "") -> WorldMap:
	var t0 := Time.get_ticks_msec()
	var m := WorldMap.new()
	m.seed = seed
	m.name = map_name
	m.layout = 1
	m.center = CENTER
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var n_edge := WorldGen._noise(seed + 11, 0.012)
	var n_w := WorldGen._noise(seed + 12, 0.008)
	var n_box := WorldGen._noise(seed + 13, 0.06)
	var n_acc := WorldGen._noise(seed + 14, 0.09)
	var locked := PackedByteArray()
	locked.resize(W * H)
	var ctr := Vector2(CENTER)
	var coral := 4   # chỉ số vùng Đầm San Hô trong BIOMES2

	# 1) đảo tròn + vùng (tâm = đồ chơi, ngoài chia 8 quạt, ranh giới lượn theo nhiễu)
	for r in H:
		for c in W:
			var i := r * W + c
			var dv := Vector2(c + 0.5, r + 0.5) - ctr
			var d := dv.length()
			var ang := dv.angle()
			var edge := ISLAND_R * (0.97 + n_edge.get_noise_2d(c, r) * 0.07 + sin(ang * 5.0 + 0.7) * 0.02)
			if d > edge:
				m.tiles[i] = V
				continue
			if d < MOAT_R + MOAT_W + n_w.get_noise_2d(c, r) * 4.0:
				m.biome[i] = 0
				continue
			var a2 := ang + PI / 2.0 + PI / SECTORS + n_w.get_noise_2d(c * 1.3, r * 1.3) * 0.22
			m.biome[i] = 1 + posmod(int(floor(a2 / (TAU / SECTORS))), SECTORS)

	# 2) nước: hào tròn quanh thị trấn, sông vòng, 4 kênh nan hoa ở vùng ngoài, đầm nước nông ven San Hô
	for r in H:
		for c in W:
			var i := r * W + c
			if m.tiles[i] == V: continue
			var dv := Vector2(c + 0.5, r + 0.5) - ctr
			var d := dv.length()
			var wob := n_w.get_noise_2d(c * 2.0, r * 2.0)
			if d >= MOAT_R + wob * 1.5 and d <= MOAT_R + MOAT_W + wob * 1.5:
				m.tiles[i] = WA
				continue
			if absf(d - (RIVER_R + wob * 9.0)) < 1.9:
				m.tiles[i] = WA
				continue
			if d > RIVER_R:
				for k in range(1, SECTORS, 2):
					var ab := sector_angle(k) + PI / SECTORS + wob * 0.03
					var da := absf(wrapf(dv.angle() - ab, -PI, PI))
					if da * d < 1.6: m.tiles[i] = WA
			if m.biome[i] == coral and d > 192.0 and n_edge.get_noise_2d(c * 3, r * 3) > 0.05:
				m.tiles[i] = WA

	# 3) đường: đại lộ nan hoa, đường vòng, hẻm toạ độ cực; thị trấn giữa dùng lưới phố 8 ô
	for k in SECTORS:
		var dir := Vector2.from_angle(sector_angle(k))
		WorldGen._road(m, ctr + dir * 8.0, ctr + dir * (ISLAND_R + 4.0), 1.5, n_w)
	for rr: float in [62.0, 104.0, 138.0, 172.0, 210.0]:
		WorldGen._ring_road(m, ctr, rr, 1.3)
	var skip_rng := RandomNumberGenerator.new()
	skip_rng.seed = seed + 99
	var skip := {}
	for r in H:
		for c in W:
			var i := r * W + c
			var t := m.tiles[i]
			if t == V or t == WA: continue
			var dv := Vector2(c + 0.5, r + 0.5) - ctr
			var d := dv.length()
			if d < MOAT_R - 2.0:
				# thị trấn đồ chơi: phố ô bàn cờ 8 ô
				if posmod(c - CENTER.x, 8) == 0 or posmod(r - CENTER.y, 8) == 0: m.floor_kind[i] = WorldDef.F_PATH
				continue
			if d < MOAT_R + MOAT_W + 2.0 or d > ISLAND_R - 6.0: continue
			var band := int(d / 16.0)
			var on_ring := fmod(d, 16.0) < 1.0
			var n_sp := maxi(8, int(round(TAU * (band * 16.0 + 8.0) / 21.0)))
			var a := fposmod(dv.angle(), TAU)
			var sp := int(round(a / TAU * n_sp))
			var on_spoke := absf(a - sp * TAU / n_sp) * d < 0.8
			if not on_ring and not on_spoke: continue
			# bỏ ngẫu nhiên ~1/3 đoạn → mạng hẻm thành mê cung
			var key := Vector3i(band, sp % n_sp, 1 if on_ring else 0)
			if not skip.has(key): skip[key] = skip_rng.randf()
			if skip[key] < 0.33: continue
			m.floor_kind[i] = WorldDef.F_PATH

	# 4) công trình
	_landmarks(m, locked)

	# 5) lấp khối: khối cứng theo lưới kim cương (chéo), hộp theo cụm nhiễu; đường chỉ lác đác hộp
	for r in H:
		for c in W:
			var i := r * W + c
			if m.tiles[i] != E or locked[i]: continue
			var fk := m.floor_kind[i]
			if fk == WorldDef.F_BRIDGE or fk == WorldDef.F_PLAZA: continue
			if fk == WorldDef.F_PATH:
				if rng.randf() < 0.03: m.tiles[i] = B
				continue
			if n_acc.get_noise_2d(c, r) > 0.45: m.floor_kind[i] = WorldDef.F_ACCENT
			if posmod(c + r, 6) == 0 and posmod(c - r, 6) == 0 and rng.randf() < 0.6:
				m.tiles[i] = S
			elif n_box.get_noise_2d(c, r) > -0.25 and rng.randf() < 0.64:
				m.tiles[i] = B

	# 6) nối liền mọi vùng đất, 7) điểm thả, 8) bụi ẩn thân vùng tâm + cân tỉ lệ khối cứng, 9) bớt hộp
	WorldGen._connect(m)
	WorldGen._spawns(m, rng)
	WorldGen._bushes(m, rng)
	WorldGen._balance(m, locked, rng)
	WorldGen._thin(m, locked, rng)
	# 10) 2 vùng băng chuyền: vòng băng ở Thị Trấn Đồ Chơi (tâm), 2 làn ngược chiều ở Lễ Hội Mùa Đông
	WorldGen._conveyors(m, [["toy", "loop"], ["festive", "lanes"]])

	m.stats = m.count_tiles()
	m.stats.gen_ms = Time.get_ticks_msec() - t0
	m.stats.spawns = m.spawns.size()
	m.dirty.clear()
	m.changed_cells.clear()
	return m

# ---------------------------------------------------------------- công trình
static func _at(k: int, dist := LANDMARK_D) -> Vector2i:
	var p := Vector2(CENTER) + Vector2.from_angle(sector_angle(k)) * dist
	return Vector2i(int(p.x), int(p.y))

static func _ring(m: WorldMap, ctr: Vector2i, rad: float, n: int, locked: PackedByteArray, gap_every := 0) -> void:
	for k in n:
		if gap_every > 0 and k % gap_every == 0: continue
		var a := TAU * k / n
		WorldGen._solid(m, ctr.x + int(round(cos(a) * rad)), ctr.y + int(round(sin(a) * rad)), locked)

static func _square(m: WorldMap, ctr: Vector2i, h: int, locked: PackedByteArray, gate_side: int) -> void:
	# viền vuông nửa cạnh h, cổng rộng 3 ở cạnh gate_side (0 bắc, 1 đông, 2 nam, 3 tây)
	for t in range(-h, h + 1):
		var g := absi(t) <= 1
		if not (g and gate_side == 0): WorldGen._solid(m, ctr.x + t, ctr.y - h, locked)
		if not (g and gate_side == 2): WorldGen._solid(m, ctr.x + t, ctr.y + h, locked)
		if not (g and gate_side == 3): WorldGen._solid(m, ctr.x - h, ctr.y + t, locked)
		if not (g and gate_side == 1): WorldGen._solid(m, ctr.x + h, ctr.y + t, locked)

static func _landmarks(m: WorldMap, locked: PackedByteArray) -> void:
	var L := m.landmarks
	# tâm: tháp đồng hồ — lõi 3×3 + vòng tường 8 ô có 4 cổng thẳng 4 đại lộ
	WorldGen._plaza(m, CENTER, 13, 13, locked)
	for dr in range(-1, 2):
		for dc in range(-1, 2):
			WorldGen._solid(m, CENTER.x + dc, CENTER.y + dr, locked)
	for k in 32:
		if k % 8 in [0, 7, 1]: continue   # cổng ở 4 hướng chính (góc 0, 90, 180, 270)
		if (k + 4) % 8 in [0, 7, 1]: continue
		var a := TAU * k / 32.0
		WorldGen._solid(m, CENTER.x + int(round(cos(a) * 8)), CENTER.y + int(round(sin(a) * 8)), locked)
	L.append({"name": Lang.t("Clock Tower"), "c": CENTER.x, "r": CENTER.y})
	# 1 Lễ Hội Tuyết: cây thông lớn (tam giác + gốc)
	var p := _at(0)
	WorldGen._plaza(m, p, 13, 11, locked)
	for row in 6:
		for c in range(-row, row + 1):
			if absi(c) == row or row == 5: WorldGen._solid(m, p.x + c, p.y - 4 + row, locked)
	WorldGen._solid(m, p.x, p.y + 2, locked)
	L.append({"name": Lang.t("Great Pine Tree"), "c": p.x, "r": p.y})
	# 2 Hầm Mộ: tường kín 2 cổng + thánh giá ở giữa
	p = _at(1)
	WorldGen._plaza(m, p, 13, 11, locked)
	WorldGen._fort(m, p, 8, 6, 1, locked, true)
	for t in range(-2, 3):
		WorldGen._solid(m, p.x + t, p.y - 1, locked)
		WorldGen._solid(m, p.x, p.y + t - 1, locked)
	L.append({"name": Lang.t("Old Crypt"), "c": p.x, "r": p.y})
	# 3 Mỏ Pha Lê: vòm nửa tròn mở về phía tâm + hồ ngầm
	p = _at(2)
	WorldGen._plaza(m, p, 12, 12, locked)
	for k in 24:
		var a := TAU * k / 24.0
		if cos(a) < -0.35: continue   # miệng hang hướng về tâm bản đồ (phía tây)
		WorldGen._solid(m, p.x + int(round(cos(a) * 7)), p.y + int(round(sin(a) * 7)), locked)
	WorldGen._disc(m, Vector2(p) + Vector2(0.5, 0.5), 2.2, WA, -1)
	L.append({"name": Lang.t("Crystal Cave"), "c": p.x, "r": p.y})
	# 4 Đầm San Hô: hải đăng (vòng tròn nhỏ 1 cửa) giữa cầu tàu
	p = _at(3)
	WorldGen._plaza(m, p, 11, 11, locked)
	_ring(m, p, 3.0, 14, locked, 7)
	_ring(m, p, 8.0, 36, locked, 4)
	L.append({"name": Lang.t("Lighthouse"), "c": p.x, "r": p.y})
	# 5 Nông Trại: kho thóc chữ nhật cổng đôi + 4 đống rơm
	p = _at(4)
	WorldGen._plaza(m, p, 14, 10, locked)
	WorldGen._fort(m, p, 9, 5, 1, locked, true)
	for o: Vector2i in [Vector2i(-4, -2), Vector2i(4, -2), Vector2i(-4, 2), Vector2i(4, 2)]:
		WorldGen._solid(m, p.x + o.x, p.y + o.y, locked)
	L.append({"name": Lang.t("Big Barn"), "c": p.x, "r": p.y})
	# 6 Căn Cứ: hầm chỉ huy 2 lớp tường lệch cổng
	p = _at(5)
	WorldGen._plaza(m, p, 14, 12, locked)
	_square(m, p, 8, locked, 0)
	_square(m, p, 4, locked, 2)
	L.append({"name": Lang.t("Command Bunker"), "c": p.x, "r": p.y})
	# 7 Phố Neon: tòa thị chính = 3×3 khu nhà 2×2 cách phố 4 ô
	p = _at(6)
	WorldGen._plaza(m, p, 13, 13, locked)
	for by in range(-1, 2):
		for bx in range(-1, 2):
			if bx == 0 and by == 0: continue
			for dy in 2:
				for dx in 2:
					WorldGen._solid(m, p.x + bx * 5 + dx - 1, p.y + by * 5 + dy - 1, locked)
	L.append({"name": Lang.t("City Hall"), "c": p.x, "r": p.y})
	# 8 Vương Quốc Kẹo: cung điện bánh kem — 2 vòng vuông lồng nhau, cổng so le
	p = _at(7)
	WorldGen._plaza(m, p, 13, 13, locked)
	_square(m, p, 7, locked, 1)
	_square(m, p, 3, locked, 3)
	L.append({"name": Lang.t("Cake Palace"), "c": p.x, "r": p.y})
