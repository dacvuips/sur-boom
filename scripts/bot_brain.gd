class_name BotBrain
extends RefCounted
## Bộ não chung của máy (trận thường + bản đồ thế giới).
## Bên gọi chụp một "khung" ô quanh máy vào các mảng dưới đây (toạ độ trong khung: i = r * w + c) rồi gọi decide().
##   Tầng 1  bản đồ thời gian nổ: mỗi ô có khoảng nguy hiểm [d0, d1] (giây, tính cả nổ dây chuyền) và tìm đường
##           THEO THỜI GIAN (ô, lúc tới) — được băng qua ô sắp nổ nếu kịp, được đứng chờ tia tắt rồi đi.
##   Tầng 2  chấm điểm ô đặt bóng: mình còn đường thoát không + địch còn bao nhiêu ô trốn (0 = chắc bắt) → bẫy, combo
##           2 bóng (bóng cũ đã bịt bớt đường, bóng mới bịt nốt), đá bóng về phía địch.
##   Tầng 3  độ thoáng của ô + giả định địch gần đặt bóng ngay → không đứng ngõ cụt; trọng số theo giai đoạn trận.
##   Tầng 4  khiên khi hết đường, đá bóng cứu mình, kích nổ bóng điều khiển, nhặt đồ có chọn lọc.
##   Tầng 5  (bên gọi) độ trễ phản xạ, tính cách, đi mượt; ở đây: lề an toàn theo độ khó/tính cách.

const INF := 1e9
const DX := [1, -1, 0, 0]
const DY := [0, 0, 1, -1]

## độ khó: phản xạ (giây trễ trước khi "thấy" bóng mới của người khác), lề an toàn, tầm nhìn trước, các kỹ năng
const LEVELS := {
	"easy": {"react": 0.38, "margin": 0.24, "kill": false, "kick": false, "threat": false, "combo": false, "mistake": 0.10, "think": 0.42},
	"normal": {"react": 0.24, "margin": 0.17, "kill": true, "kick": false, "threat": false, "combo": false, "mistake": 0.03, "think": 0.24},
	"hard": {"react": 0.16, "margin": 0.12, "kill": true, "kick": true, "threat": true, "combo": true, "mistake": 0.0, "think": 0.14},
	"nightmare": {"react": 0.10, "margin": 0.09, "kill": true, "kick": true, "threat": true, "combo": true, "mistake": 0.0, "think": 0.08},
}

## tính cách ngẫu nhiên cho mỗi máy (cố định cả trận)
static func personality() -> Dictionary:
	var kinds := ["aggressive", "careful", "farmer", "trapper"]
	var k: String = kinds[randi() % kinds.size()]
	var p := {"kind": k, "aggr": 1.0, "greed": 1.0, "caution": 1.0, "boxes": 1.0}
	match k:
		"aggressive": p.aggr = 1.45; p.caution = 0.9; p.boxes = 0.8
		"careful": p.aggr = 0.75; p.caution = 1.3
		"farmer": p.aggr = 0.8; p.greed = 1.5; p.boxes = 1.4
		"trapper": p.aggr = 1.2; p.caution = 1.05
	p.aggr *= randf_range(0.9, 1.1)
	p.greed *= randf_range(0.85, 1.15)
	return p

# ---------------------------------------------------------------- khung ô (bên gọi điền)
var w := 0
var h := 0
var walk := PackedByteArray()       # 1 = máy này đứng được (không tính bóng)
var box := PackedByteArray()        # 1 = hộp phá được
var stop := PackedByteArray()       # 1 = chặn tia nước (khối cứng, hộp, nước…)
var block := PackedByteArray()      # 1 = bóng chặn đường máy này
var conv := PackedByteArray()       # 1 = băng chuyền: đứng yên sẽ bị đẩy trôi → không đứng chờ / trú ở đây
var bombs: Array = []               # [{c, r, power, t, mine, remote}]  t = giây tới lúc nổ
var flames: Array = []              # [[i, giây còn cháy]]
var hazards: Array = []             # [[i, t0, t1]] nguy hiểm khác (quái, xác sống, nước dâng…)
var items := {}                     # i -> giá trị (>0 nên nhặt)
var flame_time := 0.5
var fuse := 2.6
var margin := 0.15

# ---------------------------------------------------------------- máy + người khác (bên gọi điền)
var me := 0                         # ô của máy
var step := 0.3                     # giây đi 1 ô
var power := 1
var bombs_left := 0
var can_kick := false
var shields := 0
var has_remote := false
var lv: Dictionary = LEVELS.normal
var pers := {"aggr": 1.0, "greed": 1.0, "caution": 1.0, "boxes": 1.0}
var foes: Array = []                # [{i, step, power, bombs_left, value, trapped}]
var mates: Array = []               # [{i, step, trapped}]
var box_phase := 1.0                # tỉ lệ hộp còn lại (1 = đầu trận, 0 = hết hộp)
var hunt_far := Vector2i(-1, -1)    # hướng kẻ địch ngoài khung (ô trong khung gần nhất phía đó), -1 = không

var d0 := PackedFloat32Array()
var d1 := PackedFloat32Array()

func setup(ww: int, hh: int) -> void:
	w = ww; h = hh
	var n := w * h
	walk.resize(n); walk.fill(0)
	box.resize(n); box.fill(0)
	stop.resize(n); stop.fill(1)
	block.resize(n); block.fill(0)
	conv.resize(n); conv.fill(0)

# ================================================================ Tầng 1: thời gian nổ
## [d0, d1] của mọi ô với danh sách bóng hiện có + extra (bóng giả định) + moved (bóng k bị đá tới ô mới)
func compute(extra: Array = [], moved := {}, override_t := {}) -> Array:
	var list: Array = []
	for k in bombs.size():
		var b: Dictionary = bombs[k]
		var bi: int = moved.get(k, b.r * w + b.c)
		list.append([bi, b.power, override_t.get(k, b.t)])
	for e in extra: list.append([e.i, e.power, e.t])
	var n := w * h
	var a0 := PackedFloat32Array(); a0.resize(n); a0.fill(INF)
	var a1 := PackedFloat32Array(); a1.resize(n); a1.fill(-1.0)
	var nb := list.size()
	if nb > 0:
		var at := {}
		for k in nb: at[list[k][0]] = k
		var rays: Array = []
		for k in nb: rays.append(ray(list[k][0], list[k][1], at))
		var changed := true
		var guard := 0
		while changed and guard < 10:   # nổ dây chuyền: bóng trong tia của bóng nổ sớm hơn nổ theo
			changed = false; guard += 1
			for k in nb:
				for i in rays[k]:
					var o = at.get(i)
					if o != null and list[o][2] > list[k][2]:
						list[o][2] = list[k][2]; changed = true
		for k in nb:
			var t: float = maxf(0.0, list[k][2])
			for i in rays[k]:
				if t < a0[i]: a0[i] = t
				if t + flame_time > a1[i]: a1[i] = t + flame_time
	for f in flames:
		a0[f[0]] = 0.0
		a1[f[0]] = maxf(a1[f[0]], f[1])
	for hz in hazards:
		a0[hz[0]] = minf(a0[hz[0]], hz[1])
		a1[hz[0]] = maxf(a1[hz[0]], hz[2])
	return [a0, a1]

## các ô tia nước của bóng ở ô i (dừng trước khối chặn, dừng SAU ô có bóng khác)
func ray(i: int, pw: int, at := {}) -> PackedInt32Array:
	var out := PackedInt32Array([i])
	var c := i % w
	var r := i / w
	for m in 4:
		for s in range(1, pw + 1):
			var x: int = c + DX[m] * s
			var y: int = r + DY[m] * s
			if x < 0 or y < 0 or x >= w or y >= h: break
			var j := y * w + x
			if stop[j]: break
			out.append(j)
			if at.has(j): break
	return out

## số hộp bóng ở i phá được
func ray_boxes(i: int, pw: int) -> int:
	var n := 0
	var c := i % w
	var r := i / w
	for m in 4:
		for s in range(1, pw + 1):
			var x: int = c + DX[m] * s
			var y: int = r + DY[m] * s
			if x < 0 or y < 0 or x >= w or y >= h: break
			var j := y * w + x
			if stop[j]:
				if box[j]: n += 1
				break
	return n

func safe_from(i: int, t: float, a0: PackedFloat32Array, a1: PackedFloat32Array, mg: float) -> bool:
	return (a0[i] >= INF or a1[i] + mg < t) and not conv[i]

## tìm đường theo thời gian: trạng thái (ô, bước k), lúc tới = t0 + k*st; được đứng chờ.
## goal(i, t) -> bool. Trả về {"path": [ô...] (lặp ô = đứng chờ), "t": lúc tới} hoặc {} nếu không có.
## extra_block: ô bị chặn thêm; ignore_block: ô được đi qua dù có bóng (bóng mình vừa đặt dưới chân).
func search(start: int, st: float, a0: PackedFloat32Array, a1: PackedFloat32Array, goal: Callable, max_t := 4.0,
		t0 := 0.0, extra_block := -1, mg := -1.0, collect = null) -> Dictionary:
	if mg < 0.0: mg = margin
	var n := w * h
	var kmax := mini(int(ceil(max_t / st)) + 1, 40)
	var parent := PackedInt32Array()   # khoá k*n+i -> khoá cha (+1; 0 = chưa tới)
	parent.resize(kmax * n)
	var reached := PackedByteArray()   # ô luôn an toàn đã tới (lần sớm nhất)
	reached.resize(n)
	parent[start] = -1
	if a0[start] >= INF: reached[start] = 1
	if collect == null and goal.call(start, t0): return {"path": [], "t": t0}
	if collect != null: collect.call(start, t0)
	var layer := PackedInt32Array([start])
	var lo_mv := st * 0.6
	var hi_pad := st * 0.45
	for k in range(1, kmax):
		var t := t0 + k * st
		var nl := PackedInt32Array()
		var base := k * n
		for i in layer:
			var pk := (k - 1) * n + i
			var c := i % w
			for m in 5:
				var j := i
				if m == 4 and conv[i]: continue   # trên băng chuyền không đứng chờ được
				if m < 4:
					var nc: int = c + DX[m]
					if nc < 0 or nc >= w: continue
					j = i + DX[m] + DY[m] * w
					if j < 0 or j >= n: continue
					if not walk[j] or j == extra_block or (block[j] and j != start) or reached[j]: continue
				var key := base + j
				if parent[key] != 0: continue
				var aj := a0[j]
				if aj < INF:
					var lo := t - (st if j == i else lo_mv)
					if lo < a1[j] + mg and t + hi_pad > aj - mg: continue
				parent[key] = pk + 1
				if aj >= INF and j != i: reached[j] = 1
				if collect != null:
					if j != i: collect.call(j, t)
				elif j != i and goal.call(j, t):
					return {"path": _path(parent, key, n, start), "t": t}
				nl.append(j)
		if nl.is_empty(): break
		layer = nl
	return {}

func _path(parent: PackedInt32Array, key: int, n: int, start: int) -> Array:
	var out := []
	while key != start and parent[key] > 0:
		out.push_front(key % n)
		key = parent[key] - 1
	return out

## đường tới ô an toàn sớm nhất
func flee_path(start: int, st: float, a0: PackedFloat32Array, a1: PackedFloat32Array, t0 := 0.0, mg := -1.0) -> Dictionary:
	var m2 := margin if mg < 0.0 else mg
	return search(start, st, a0, a1, func(i, t): return safe_from(i, t, a0, a1, m2), 5.0, t0, -1, mg)

## số ô an toàn khác nhau người ở start chạy tới kịp (tối đa cap)
func escapes(start: int, st: float, a0: PackedFloat32Array, a1: PackedFloat32Array, cap := 4, mg := 0.05) -> int:
	var found := {}
	search(start, st, a0, a1, func(i, t):
		if safe_from(i, t, a0, a1, mg): found[i] = true
		return found.size() >= cap, 4.0, 0.0, -1, mg)
	return found.size()

## mọi ô tới được an toàn (đứng lại được) trong max_t: ô -> [lúc tới, đường]
func reach(a0: PackedFloat32Array, a1: PackedFloat32Array, max_t: float) -> Dictionary:
	var out := {}
	var n := w * h
	# chạy search ghi nhận lúc tới sớm nhất; đường dựng lại bằng search riêng khi cần (chỉ cho ô được chọn)
	search(me, step, a0, a1, Callable(), max_t, 0.0, -1, -1.0, func(i, t):
		if not out.has(i) and safe_from(i, t, a0, a1, margin): out[i] = t)
	return out

func path_to(target: int, a0: PackedFloat32Array, a1: PackedFloat32Array, max_t := 6.0) -> Array:
	if target == me: return []
	var r := search(me, step, a0, a1, func(i, _t): return i == target, max_t)
	return r.get("path", [])

# ================================================================ Tầng 3: độ thoáng + mối đe doạ
## số ô đi được (không nguy hiểm) trong vòng rad bước từ i
func openness(i: int, rad := 4) -> int:
	var seen := {i: 0}
	var q := [i]
	var head := 0
	while head < q.size():
		var cur: int = q[head]; head += 1
		var dcur: int = seen[cur]
		if dcur >= rad: continue
		var c := cur % w
		var r := cur / w
		for m in 4:
			var nc: int = c + DX[m]
			var nr: int = r + DY[m]
			if nc < 0 or nr < 0 or nc >= w or nr >= h: continue
			var j := nr * w + nc
			if seen.has(j) or not walk[j] or block[j] or d0[j] < INF: continue
			seen[j] = dcur + 1
			q.append(j)
	return seen.size()

## đứng ở i: nếu một kẻ địch gần (còn bóng) đặt bóng NGAY tại chỗ nó, mình còn chạy thoát không
func survives_threat(i: int) -> bool:
	for f in foes:
		if f.trapped or f.bombs_left <= 0: continue
		var fi: int = f.i
		if absi(fi % w - i % w) + absi(fi / w - i / w) > f.power + 3: continue
		var ad := compute([{"i": fi, "power": f.power, "t": fuse}])
		var blk := block[fi]
		block[fi] = 1
		var ok := not flee_path(i, step, ad[0], ad[1], 0.0, margin * 0.7).is_empty()
		block[fi] = blk
		if not ok: return false
	return true

# ================================================================ Tầng 2: chấm điểm đặt bóng
## đặt bóng ở i lúc t_arr: {score, kill, flee: [đường thoát]} — score = -INF nếu tự sát / hại đồng đội
func eval_bomb(i: int, t_arr: float) -> Dictionary:
	var res := {"score": -INF, "kill": false, "flee": []}
	var ad := compute([{"i": i, "power": power, "t": fuse + t_arr}])
	var a0: PackedFloat32Array = ad[0]
	var a1: PackedFloat32Array = ad[1]
	# đường thoát của chính mình từ ô đặt bóng (được rời bóng dưới chân)
	var blk := block[i]
	block[i] = 0
	var fl := flee_path(i, step, a0, a1, t_arr, margin * pers.caution)
	block[i] = blk
	if fl.is_empty(): return res
	var tiles := ray(i, power)
	var score := 0.0
	var boxes := ray_boxes(i, power)
	score += boxes * (0.55 + 0.6 * box_phase) * pers.boxes
	for j in tiles:
		if items.has(j) and items[j] > 0: score -= 0.6 * pers.greed
	var kill := false
	block[i] = 1   # bóng mới chặn đường người khác
	for f in foes:
		if f.trapped: continue
		var fi: int = f.i
		var near := absi(fi % w - i % w) + absi(fi / w - i / w)
		if near > power + 3: continue
		var in_ray := tiles.has(fi)
		if lv.kill:
			var esc := escapes(fi, f.step, a0, a1, 4)
			if esc == 0: kill = true; score += 30.0 * f.value * pers.aggr
			elif esc <= 2 and lv.combo: score += (3 - esc) * 2.2 * pers.aggr
			elif in_ray: score += 1.2 * pers.aggr
		elif in_ray: score += 3.0 * pers.aggr
		elif near <= 1: score += 1.0 * pers.aggr
	for mt in mates:
		if mt.trapped: continue
		if tiles.has(mt.i) or absi(mt.i % w - i % w) + absi(mt.i / w - i / w) <= power:
			if escapes(mt.i, mt.step, a0, a1, 1) == 0: block[i] = blk; return res   # không nhốt đồng đội
	block[i] = blk
	res.score = score
	res.kill = kill
	res.flee = fl.path
	return res

# ================================================================ Tầng 2/4: đá bóng
## đá bóng ở ô kề theo hướng m: bóng trượt tới đâu → chấm điểm. {score, dir, cell}
func eval_kicks() -> Dictionary:
	var best := {"score": 0.0}
	var c := me % w
	var r := me / w
	for m in 4:
		var bc: int = c + DX[m]
		var br: int = r + DY[m]
		if bc < 0 or br < 0 or bc >= w or br >= h: continue
		var bi := br * w + bc
		var k := -1
		for q in bombs.size():
			if bombs[q].r * w + bombs[q].c == bi: k = q
		if k < 0: continue
		var x := bc
		var y := br
		while true:
			var nx: int = x + DX[m]
			var ny: int = y + DY[m]
			if nx < 0 or ny < 0 or nx >= w or ny >= h: break
			var nj := ny * w + nx
			if not walk[nj] or block[nj] or box[nj]: break
			if foes.any(func(f): return f.i == nj): break
			x = nx; y = ny
		if x == bc and y == br: continue
		var to := y * w + x
		var ad := compute([], {k: to})
		var a0: PackedFloat32Array = ad[0]
		var a1: PackedFloat32Array = ad[1]
		var mine_ok := not flee_path(me, step, a0, a1).is_empty() or safe_from(me, 0.0, a0, a1, margin)
		if not mine_ok: continue
		var s := 0.0
		var ob := block[bi]
		block[bi] = 0
		block[to] = 1
		for f in foes:
			if f.trapped: continue
			var esc := escapes(f.i, f.step, a0, a1, 3)
			if esc == 0: s += 25.0 * f.value
			elif esc == 1: s += 3.0
		block[to] = 0
		block[bi] = ob
		if s > best.score: best = {"score": s, "dir": m, "cell": bi}
	return best

## bóng kề có thể đá đi để tự cứu (đang hết đường chạy)
func rescue_kick() -> Dictionary:
	var c := me % w
	var r := me / w
	for m in 4:
		var bc: int = c + DX[m]
		var br: int = r + DY[m]
		if bc < 0 or br < 0 or bc >= w or br >= h: continue
		var bi := br * w + bc
		var k := -1
		for q in bombs.size():
			if bombs[q].r * w + bombs[q].c == bi: k = q
		if k < 0: continue
		var x := bc
		var y := br
		for s in 12:
			var nx: int = x + DX[m]
			var ny: int = y + DY[m]
			if nx < 0 or ny < 0 or nx >= w or ny >= h: break
			var nj := ny * w + nx
			if not walk[nj] or block[nj] or box[nj]: break
			x = nx; y = ny
		if x == bc and y == br: continue
		var ad := compute([], {k: y * w + x})
		var ob := block[bi]
		block[bi] = 0
		var fp := flee_path(me, step, ad[0], ad[1])
		block[bi] = ob
		if not fp.is_empty(): return {"cell": bi, "path": fp.path}
	return {}

# ================================================================ Quyết định
## trả về {goal, path: [ô trong khung], bomb: bool, shield: bool, remote: bool}
## goal: flee / cornered / kill / kick / bombspot / item / hunt / reposition / "" (không có việc → bên gọi tự đi)
func decide() -> Dictionary:
	var base := compute()
	d0 = base[0]
	d1 = base[1]
	var out := {"goal": "", "path": [], "bomb": false, "shield": false, "remote": false}
	var mg: float = margin * pers.caution
	# kích nổ bóng điều khiển của mình khi bắt được địch mà mình an toàn
	if has_remote:
		var ov := {}
		for k in bombs.size():
			if bombs[k].mine and bombs[k].remote: ov[k] = 0.0
		if not ov.is_empty():
			var ad := compute([], {}, ov)
			if ad[0][me] >= INF and not mates.any(func(mt): return ad[0][mt.i] <= 0.01):   # không nổ trúng đồng đội
				for f in foes:
					if not f.trapped and ad[0][f.i] <= 0.01: out.remote = true; break
			if out.remote:   # vừa kích nổ: đứng yên chỗ an toàn (đường khác tính theo bản đồ cũ sẽ lao vào tia)
				out.goal = "remote"
				return out
	# 1) ô đang đứng sắp có tia (trong khoảng 1 ngòi nổ tới) → chạy tới ô an toàn sớm nhất (đường theo thời gian)
	#    ô còn lâu mới nổ (bóng điều khiển còn 6 giây) thì chưa cần chạy: các đích khác đều là ô an toàn
	if not safe_from(me, 0.0, d0, d1, mg) and d0[me] < fuse + 0.35:
		var fp := flee_path(me, step, d0, d1, 0.0, mg)
		if fp.is_empty(): fp = flee_path(me, step, d0, d1, 0.0, 0.02)   # lề sát hơn: liều còn hơn đứng chờ
		if not fp.is_empty():
			out.goal = "flee"; out.path = fp.path
			return out
		if can_kick:
			var rk := rescue_kick()
			if not rk.is_empty():
				out.goal = "kick"; out.path = [rk.cell]
				return out
		if shields > 0 and d0[me] < 0.45: out.shield = true
		# hết đường: sang ô nổ muộn nhất
		var best := -1
		var bt := d0[me]
		var c := me % w
		var r := me / w
		for m in 4:
			var nc: int = c + DX[m]
			var nr: int = r + DY[m]
			if nc < 0 or nr < 0 or nc >= w or nr >= h: continue
			var j := nr * w + nc
			if walk[j] and not block[j] and d0[j] > bt: bt = d0[j]; best = j
		out.goal = "cornered"
		if best >= 0: out.path = [best]
		return out
	var free_bomb := bombs_left > 0 and not block[me] and not bombs.any(func(b): return b.r * w + b.c == me)
	# 2) bóng ngay tại chỗ bắt chắc địch → đặt
	if free_bomb and lv.kill:
		var here := eval_bomb(me, 0.0)
		if here.kill:
			out.goal = "kill"; out.bomb = true; out.path = here.flee
			return out
	# 3) đá bóng về phía địch
	if can_kick and lv.kick:
		var kb := eval_kicks()
		if kb.score >= 3.0:
			out.goal = "kick"; out.path = [kb.cell]
			return out
	var rc := reach(d0, d1, 3.2)
	# 4) vật phẩm gần (nhặt nếu đường an toàn)
	var best_item := -1
	var bi_t: float = 1.6 * pers.greed
	for j in rc:
		if items.has(j) and items[j] > 0 and rc[j] < bi_t: bi_t = rc[j]; best_item = j
	if best_item >= 0:
		var ip := path_to(best_item, d0, d1)
		if not ip.is_empty():
			out.goal = "item"; out.path = ip
			return out
	# 5) chọn ô đặt bóng tốt nhất trong vùng tới được (lọc rẻ trước, chấm kỹ vài ô)
	if free_bomb or bombs_left > 0:
		var cand: Array = []
		for j in rc:
			if block[j] and j != me: continue
			if bombs.any(func(b): return b.r * w + b.c == j): continue
			var quick: float = ray_boxes(j, power) * (0.55 + 0.6 * box_phase) * pers.boxes
			var fn := 99
			for f in foes:
				if not f.trapped: fn = mini(fn, absi(f.i % w - j % w) + absi(f.i / w - j / w))
			if fn <= power + 1: quick += 2.5 * pers.aggr / (1.0 + fn * 0.5)
			if quick <= 0.0: continue
			cand.append([quick - rc[j] * 1.1, j])
		cand.sort_custom(func(a, b): return a[0] > b[0])
		var best_s := 0.35
		var best_j := -1
		var best_e := {}
		for q in mini(cand.size(), 6):
			var j: int = cand[q][1]
			if cand[q][0] + 32.0 < best_s: break   # điểm thô quá thấp, kể cả bắt được địch cũng không hơn
			var e := eval_bomb(j, rc[j])
			if e.score <= -INF: continue
			var s: float = e.score - rc[j] * 1.1
			if s <= best_s: continue
			if lv.threat and not survives_threat(j): s -= 2.5
			if s > best_s: best_s = s; best_j = j; best_e = e
		if best_j >= 0:
			if best_j == me:
				if free_bomb:
					out.goal = "kill" if best_e.kill else "bombspot"
					out.bomb = true; out.path = best_e.flee
					return out
			else:
				var bp := path_to(best_j, d0, d1)
				if not bp.is_empty():
					out.goal = "bombspot"; out.path = bp
					return out
	# 6) áp sát kẻ địch trong khung: ô gần địch nhất mà vẫn thoáng / không bị bẫy ngay
	var tgt := -1
	if not foes.is_empty() or hunt_far.x >= 0:
		var best_d := 1e9
		for j in rc:
			var dd := 1e9
			for f in foes:
				if not f.trapped: dd = minf(dd, absi(f.i % w - j % w) + absi(f.i / w - j / w))
			if foes.is_empty() and hunt_far.x >= 0: dd = absi(hunt_far.x - j % w) + absi(hunt_far.y - j / w)
			if dd < 2: dd = 4 - dd   # không lao vào sát mặt
			dd += rc[j] * 0.8 / maxf(0.5, pers.aggr)
			if lv.threat:
				if openness(j) < 4: dd += 3.0
			if dd < best_d: best_d = dd; tgt = j
		if tgt >= 0 and tgt != me:
			if lv.threat and not survives_threat(tgt):
				tgt = -1
			else:
				var hp := path_to(tgt, d0, d1)
				if not hp.is_empty():
					out.goal = "hunt"; out.path = hp.slice(0, 5)
					return out
	# 7) đứng chỗ hẹp khi địch gần → ra chỗ thoáng
	if lv.threat and not foes.is_empty() and (openness(me) < 4 or not survives_threat(me)):
		var bj := -1
		var bs := -1e9
		for j in rc:
			if rc[j] > 1.6: continue
			var s: float = float(openness(j)) - rc[j] * 2.0
			if not survives_threat(j): s -= 6.0
			if s > bs: bs = s; bj = j
		if bj >= 0 and bj != me:
			var rp := path_to(bj, d0, d1)
			if not rp.is_empty():
				out.goal = "reposition"; out.path = rp
				return out
	return out
