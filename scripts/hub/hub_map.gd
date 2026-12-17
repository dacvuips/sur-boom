class_name HubMap
extends RefCounted
## Dữ liệu + bộ sinh bản đồ sảnh chờ 150×150 (tất định: lần nào cũng ra cùng một bản đồ).
## Mảng phẳng như WorldMap: kind (VOID/OPEN/SOLID/PROP/NPC), chỉ số ảnh nền / ảnh khối, khu.

const W := HubDef.W
const H := HubDef.H

var kind := PackedByteArray()
var floor_ref := PackedInt32Array()   # chỉ số trong refs
var block_ref := PackedInt32Array()   # -1 = không có khối
var zone := PackedByteArray()         # 0 = ngoài khu, k + 1 = khu k
var path := PackedByteArray()         # 1 = đường / quảng trường (bản đồ nhỏ tô màu đá)
var falls := {}                       # cột thác nước ở mép đảo: c -> true
var refs := PackedStringArray()
var _ref_idx := {}
var props: Array = []                 # [{ref, c, r}] vật trang trí lớn, neo ở góc trên-trái ô (c, r)
var npcs: Array = []                  # [{zone, c, r, char, name, mode, pos}]
var bombs: Array = []                 # quả bóng trang trí (khu Bom Hẹn Giờ): Vector2 điểm ảnh
var spawn := Vector2i(75, 79)
var _rng := RandomNumberGenerator.new()

static func idx(c: int, r: int) -> int: return r * W + c
static func inside(c: int, r: int) -> bool: return c >= 0 and r >= 0 and c < W and r < H

func walkable(c: int, r: int) -> bool:
	return inside(c, r) and kind[r * W + c] == HubDef.OPEN

func ref_id(s: String) -> int:
	if _ref_idx.has(s): return _ref_idx[s]
	refs.append(s)
	_ref_idx[s] = refs.size() - 1
	return refs.size() - 1

func _set_floor(c: int, r: int, s: String) -> void: floor_ref[idx(c, r)] = ref_id(s)

func _set_block(c: int, r: int, s: String, k := HubDef.SOLID) -> void:
	var i := idx(c, r)
	kind[i] = k
	block_ref[i] = ref_id(s) if s != "" else -1

## bán kính đảo theo góc (mép gợn sóng như đảo nổi trong ảnh mẫu)
static func island_r(a: float) -> float:
	return HubDef.ISLAND_R + 2.2 * sin(a * 3.0 + 0.7) + 1.3 * sin(a * 7.0 + 2.1) + 0.8 * sin(a * 13.0)

func generate() -> void:
	_rng.seed = 20261216
	kind.resize(W * H); floor_ref.resize(W * H); block_ref.resize(W * H); zone.resize(W * H); path.resize(W * H)
	block_ref.fill(-1)
	var C := HubDef.CENTER
	var g0 := ref_id(HubDef.GRASS[0])
	# 1) đảo + cỏ
	for r in H:
		for c in W:
			var i := idx(c, r)
			var v := Vector2(c + 0.5, r + 0.5) - C
			if v.length() > island_r(v.angle()):
				kind[i] = HubDef.VOID
				continue
			kind[i] = HubDef.OPEN
			floor_ref[i] = g0
			var gl: Array = HubDef.GRASS_ACCENT if _rng.randf() < 0.025 else HubDef.GRASS
			_set_floor(c, r, HubDef.pick(gl, c, r))
	# 2) vành đai đường vòng + đường xuyên tâm từ quảng trường tới cửa từng khu
	for r in H:
		for c in W:
			if kind[idx(c, r)] != HubDef.OPEN: continue
			var v := Vector2(c + 0.5, r + 0.5) - C
			if absf(v.length() - HubDef.RING_ROAD_R) <= 1.45: _path(c, r)
	for k in HubDef.ZONES.size():
		var a := deg_to_rad(float(HubDef.ZONES[k].angle))
		var dir := Vector2(cos(a), sin(a))
		var nrm := Vector2(-dir.y, dir.x)
		var t := HubDef.PLAZA_R - 1.0
		while t < HubDef.ZONE_DIST - HubDef.ZONE_R + 1.5:
			for w in [-1.4, -0.7, 0.0, 0.7, 1.4]:
				var p: Vector2 = C + dir * t + nrm * w
				if inside(int(p.x), int(p.y)): _path(int(p.x), int(p.y))
			t += 0.5
	# 3) quảng trường giữa: đá kem, vòng hoa văn, ngôi sao xanh ở tâm, cột đèn
	for r in H:
		for c in W:
			var d := (Vector2(c + 0.5, r + 0.5) - C).length()
			if d > HubDef.PLAZA_R: continue
			var i := idx(c, r)
			path[i] = 1
			if d <= 1.0: _set_floor(c, r, HubDef.STAR)
			elif d <= 3.2: _set_floor(c, r, HubDef.pick(HubDef.STAR_BLUE, c, r))
			elif d <= 4.2: _set_floor(c, r, HubDef.pick(HubDef.STAR_RING, c, r))
			elif absf(d - 8.6) <= 0.6: _set_floor(c, r, HubDef.pick(HubDef.PLAZA_RING, c, r))
			else: _set_floor(c, r, HubDef.pick(HubDef.PLAZA, c, r))
	for k in 9:   # cột đèn nằm giữa 2 đường xuyên tâm
		var a := deg_to_rad(float(HubDef.ZONES[k].angle) + 20.0)
		var p := C + Vector2(cos(a), sin(a)) * (HubDef.PLAZA_R - 1.6)
		_prop(int(p.x), int(p.y), HubDef.LAMPS[k % 2])
	# 4) 9 khu
	for k in HubDef.ZONES.size(): _zone(k)
	# Chủ Chợ ở quảng trường
	var mc := HubDef.MARKET_CELL
	_set_block(mc.x, mc.y, "", HubDef.NPC)
	npcs.append({"zone": -1, "c": mc.x, "r": mc.y, "char": HubDef.MARKET_NPC, "name": "Market Keeper", "mode": "market",
		"pos": Vector2(mc.x + 0.5, mc.y + 0.5) * HubDef.T, "title": "Market"})
	# 5) cây, bụi hoa trên cỏ (không chắn đường, chừa khoảng trống quanh khu)
	_decorate()
	# 6) thác nước ở mép đảo phía nam
	for c in W:
		for r in range(H - 1, 0, -1):
			if kind[idx(c, r)] != HubDef.VOID:
				if c % 23 == 5 or c % 31 == 17: falls[c] = true
				break
	spawn = Vector2i(int(C.x), int(C.y) + 6)

func _path(c: int, r: int) -> void:
	var i := idx(c, r)
	if kind[i] != HubDef.OPEN or zone[i] != 0: return
	path[i] = 1
	_set_floor(c, r, HubDef.pick(HubDef.PATH, c, r))

## vật trang trí lớn neo ở ô (c, r): chân rộng theo nửa giữa bề ngang ảnh, chặn đường
func _prop(c: int, r: int, ref: String) -> bool:
	var parts := ref.split("/")
	var sp := OrigArt.sprite("map/" + parts[0], parts[1])
	if sp.is_empty():
		push_warning("HubMap: thiếu ảnh " + ref)
		return false
	var f: Array = sp.f[0]
	var c0 := c + floori((float(f[5]) + float(f[3]) * 0.3) / HubDef.T)
	var c1 := c + floori((float(f[5]) + float(f[3]) * 0.7) / HubDef.T)
	for cc in range(c0, c1 + 1):
		if not walkable(cc, r): return false
	for cc in range(c0, c1 + 1): _set_block(cc, r, "", HubDef.PROP)
	props.append({"ref": ref, "i": ref_id(ref), "c": c, "r": r})
	return true

func _zone(k: int) -> void:
	var z: Dictionary = HubDef.ZONES[k]
	var zc := HubDef.zone_center(k)
	var to_center := (HubDef.CENTER - zc).normalized()
	var R := HubDef.ZONE_R
	var fl: Array = z.floor
	var quad: bool = z.get("pattern", "") == "quad"
	var carpet: Array = z.get("carpet", [])
	# nền + viền (chừa cửa hướng về quảng trường)
	for r in range(int(zc.y - R) - 1, int(zc.y + R) + 2):
		for c in range(int(zc.x - R) - 1, int(zc.x + R) + 2):
			if not inside(c, r) or kind[idx(c, r)] == HubDef.VOID: continue
			var v := Vector2(c + 0.5, r + 0.5) - zc
			var d := v.length()
			if d > R: continue
			var i := idx(c, r)
			zone[i] = k + 1
			path[i] = 0
			if kind[i] != HubDef.OPEN:   # đè lên cột đèn / đường
				kind[i] = HubDef.OPEN; block_ref[i] = -1
			var ref: String
			if quad: ref = fl[(int(c / 2) + int(r / 2) * 2) % fl.size()]
			else: ref = fl[(c + r) % 2]
			if not z.accent.is_empty() and _rng.randf() < 0.08: ref = z.accent.pick_random()
			var gate := absf(v.angle_to(to_center)) < HubDef.GATE_HALF
			if not carpet.is_empty() and absf(v.cross(to_center)) <= 1.2 and v.dot(to_center) > -R * 0.35: ref = HubDef.pick(carpet, c, r)
			if gate and d > R - 4.0 and carpet.is_empty(): ref = HubDef.pick(HubDef.PATH, c, r)
			_set_floor(c, r, ref)
			if d > R - 1.05 and not gate: _set_block(c, r, HubDef.pick(z.wall, c, r))
	# NPC: lệch về phía cửa 3 ô
	var np := zc + to_center * 3.0
	var nc := int(np.x); var nr := int(np.y)
	_set_block(nc, nr, "", HubDef.NPC)
	var m := Modes.mode_by_id(z.mode)
	npcs.append({"zone": k, "c": nc, "r": nr, "char": z.npc, "name": z.npc_name, "mode": z.mode, "pos": Vector2(nc + 0.5, nr + 0.5) * HubDef.T, "title": m.short})
	# vật trong khu: chừa trống quanh NPC và lối từ cửa tới NPC
	var keep := func(c: int, r: int) -> bool:
		var p := Vector2(c + 0.5, r + 0.5)
		if p.distance_to(np) < 2.6: return false
		var v := p - zc
		if v.dot(to_center) > -1.0 and absf(v.cross(to_center)) < 2.2: return false   # lối vào
		return walkable(c, r) and walkable(c - 1, r) and walkable(c + 1, r) and walkable(c, r - 1) and walkable(c, r + 1)
	var spots: Array = []
	for r in range(int(zc.y - R) + 2, int(zc.y + R) - 1):
		for c in range(int(zc.x - R) + 2, int(zc.x + R) - 1):
			if Vector2(c + 0.5, r + 0.5).distance_to(zc) < R - 3.0: spots.append(Vector2i(c, r))
	spots.sort_custom(func(a, b): return (a.x * 73856093 ^ a.y * 19349663) % 1000 < (b.x * 73856093 ^ b.y * 19349663) % 1000)
	var want := {"props": z.props.size(), "solid": 3, "box": 8}
	var n_props := 0; var n_solid := 0; var n_box := 0
	for s in spots:
		if not keep.call(s.x, s.y): continue
		if n_props < want.props:
			if _prop(s.x, s.y, z.props[n_props]): n_props += 1
			continue
		if n_solid < want.solid:
			_set_block(s.x, s.y, z.solid[n_solid % z.solid.size()]); n_solid += 1
			continue
		if n_box < want.box:
			_set_block(s.x, s.y, z.box[n_box % z.box.size()]); n_box += 1
			if n_box % 3 == 0 and walkable(s.x + 1, s.y) and keep.call(s.x + 1, s.y): _set_block(s.x + 1, s.y, z.box[(n_box + 1) % z.box.size()])   # hộp đi theo cặp cho tự nhiên
			continue
		break
	if z.get("bombs", false):   # bóng nước trang trí (đứng yên, không nổ) quanh NPC
		for off in [Vector2(-2, 1), Vector2(2, 1), Vector2(0, -2)]:
			var bp: Vector2 = np + off.rotated(to_center.angle() + PI / 2)
			if walkable(int(bp.x), int(bp.y)):
				_set_block(int(bp.x), int(bp.y), "", HubDef.PROP)
				bombs.append(Vector2(int(bp.x), int(bp.y)) * HubDef.T)

func _decorate() -> void:
	var C := HubDef.CENTER
	for r in range(2, H - 2):
		for c in range(2, W - 2):
			var i := idx(c, r)
			if kind[i] != HubDef.OPEN or path[i] == 1 or zone[i] != 0: continue
			var v := Vector2(c + 0.5, r + 0.5) - C
			var d := v.length()
			if d < HubDef.PLAZA_R + 2.0: continue
			# chừa 2 ô quanh khu và đường để không chắn lối
			var clear := true
			for dr in range(-2, 3):
				for dc in range(-2, 3):
					var j := idx(c + dc, r + dr)
					if zone[j] != 0 or path[j] == 1 or kind[j] == HubDef.PROP or kind[j] == HubDef.NPC: clear = false
			if not clear: continue
			var edge := d > island_r(v.angle()) - 5.0
			var roll := _rng.randf()
			if roll < (0.05 if edge else 0.018): _prop(c, r, HubDef.TREES[_rng.randi() % HubDef.TREES.size()])
			elif roll < (0.08 if edge else 0.04): _prop(c, r, HubDef.BUSHES[_rng.randi() % HubDef.BUSHES.size()])

## màu điểm ảnh bản đồ nhỏ của ô
func mini_color(c: int, r: int) -> Color:
	var i := idx(c, r)
	if kind[i] == HubDef.VOID: return Color(0, 0, 0, 0)
	if zone[i] != 0:
		var z: Dictionary = HubDef.ZONES[zone[i] - 1]
		if kind[i] == HubDef.SOLID and block_ref[i] >= 0: return Color(z.mini).darkened(0.35)
		return Color(z.mini)
	if path[i] == 1:
		var d := (Vector2(c + 0.5, r + 0.5) - HubDef.CENTER).length()
		return Color("#3b82f6") if d <= 4.2 else Color("#e8dcc0")
	if kind[i] == HubDef.PROP: return Color("#2f7d32")
	return Color("#5fbf3f")
