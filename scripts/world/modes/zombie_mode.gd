class_name ZombieMode
extends RoundMode
## XÁC SỐNG — ĐẠI DỊCH (Đại Chiến, docs/WORLD_MODES_PLAN.md mục 3). Vòng 5 phút, lặp mãi.
## - Đầu vòng: 10% số người (ít nhất 1) thành xác sống, xuất hiện ở Ổ DỊCH (Bản đồ 1: Núi Lửa Đầu Lâu,
##   Bản đồ 2: Hầm Mộ Ma Ám). Ưu tiên người vòng trước chưa làm xác sống.
## - Xác sống chạm người → nhiễm độc 6 giây; có thuốc giải thì tự khỏi, không thì hoá xác sống.
##   Người bị nhốt trong bóng mà bị xác sống chạm / hết giờ bóng → hoá xác sống luôn. Không ai bị loại.
## - Bóng nước trúng xác sống: choáng 2,8 giây. Xác sống không đặt bóng, không nhặt đồ; Space = chạy nước rút.
## - 4 nhà an toàn ở 4 công trình: xác sống trong nhà chậm 50%. Phút 2, 3, 4 đóng dần mỗi phút 1 nhà.
## - Mỗi 30 giây rơi 6 lọ thuốc giải ở các quảng trường (Bản đồ 2: thêm 1 lọ cố định ở Tháp Đồng Hồ).
## - 60 giây cuối bản đồ tối dần. Hết người → XÁC SỐNG THẮNG; hết 5 phút còn người → NGƯỜI THẮNG.
## - Đầu màn hình luôn hiện số xác sống / số người còn lại.

const ROUND := 300.0
const RATIO := 0.10
const INFECT := 6.0
const STUN := 2.8
const BOOST := 1.2
const BOOST_CD := 5.0
const HOUSE_R := 6.0
const HOUSE_CLOSE := [120.0, 180.0, 240.0]
const CURE_EVERY := 30.0
const CURE_N := 6
const DARK := 60.0

var outbreak := Vector2i(250, 250)
var outbreak_name := ""
var houses: Array = []        # [{c, r, name, open}]
var plazas := PackedInt32Array()
var tower := -1               # ô thuốc giải cố định (Bản đồ 2: Tháp Đồng Hồ)
var cure_t := 0.0
var cures: Array = []         # [{c, r, t}] lọ vừa rơi (bản đồ nhỏ)
var _was_zombie := {}         # id -> true: vòng trước đã làm xác sống
var infections := {}          # id -> số người đã lây (cả trận)

func id() -> String: return "zombie"
func title() -> String: return Lang.t("ZOMBIE OUTBREAK")
func respawn_delay(_p: WPlayer) -> float: return -1.0
func late_join_ok() -> bool: return true

func setup(s: WorldSim) -> void:
	super.setup(s)
	var m := s.map
	var bl: Array = WorldDef.biomes(m.layout)
	var lms: Array = m.landmarks.filter(func(l): return WorldMap.inside(l.c, l.r))
	var ob: Dictionary = {}
	for l in lms:
		var bid: String = bl[m.biome[l.r * WorldDef.W + l.c]].id
		if bid == "volcano" or bid == "haunted": ob = l
	if ob.is_empty() and not lms.is_empty(): ob = lms[0]
	if not ob.is_empty():
		outbreak = Vector2i(ob.c, ob.r); outbreak_name = ob.name
	# 4 nhà an toàn: công trình xa ổ dịch, rải đều (chọn tham lam: xa ổ dịch + xa các nhà đã chọn)
	var cand: Array = lms.filter(func(l): return Vector2(l.c, l.r).distance_to(Vector2(outbreak)) > 40.0)
	while houses.size() < 4 and not cand.is_empty():
		var best: Dictionary = {}
		var bd := -1.0
		for l in cand:
			var d := Vector2(l.c, l.r).distance_to(Vector2(outbreak)) * 0.5
			for h in houses: d = minf(d, Vector2(l.c, l.r).distance_to(Vector2(h.c, h.r)))
			if d > bd: bd = d; best = l
		cand.erase(best)
		houses.append({"c": best.c, "r": best.r, "name": best.name, "open": true})
	for i in m.tiles.size():
		if m.floor_kind[i] == WorldDef.F_PLAZA: plazas.append(i)
	if m.layout == 1: tower = m.center.y * WorldDef.W + m.center.x

# ---------------------------------------------------------------- vòng
func on_round_start() -> void:
	for h in houses: h.open = true
	cures.clear()
	for p in sim.players: _humanize(p)
	# chọn 10% làm xác sống, ưu tiên người vòng trước chưa làm
	var pool: Array = sim.players.duplicate()
	pool.shuffle()
	pool.sort_custom(func(a, b): return int(_was_zombie.has(a.id)) < int(_was_zombie.has(b.id)))
	var n := maxi(1, roundi(sim.players.size() * RATIO))
	_was_zombie.clear()
	for k in mini(n, pool.size()):
		var z: WPlayer = pool[k]
		_zombify(z, true)
		_was_zombie[z.id] = true
		var c := sim.free_cell_near(outbreak.x + sim.rng.randi_range(-2, 2), outbreak.y + sim.rng.randi_range(-2, 2), z)
		if c >= 0: sim._place(z, c)
		z.invuln = rt + 0.5

func on_play() -> void:
	cure_t = 2.0

func on_join(p: WPlayer) -> void:
	super.on_join(p)
	if rphase == "play" and play_t > ROUND * 0.5:
		_zombify(p, true)
		var c := sim.free_cell_near(outbreak.x, outbreak.y, p)
		if c >= 0: sim._place(p, c)

func _humanize(p: WPlayer) -> void:
	p.zombie = false; p.infect = 0.0; p.antidotes = 0; p.boost_t = 0.0; p.boost_cd = 0.0; p.speed_mul = 1.0; p.stun = 0.0
	if p.state == WPlayer.DEAD: p.state = WPlayer.ALIVE

func _zombify(p: WPlayer, initial := false) -> void:
	p.zombie = true
	p.infect = 0.0
	p.zombie_t = 0.0
	p.state = WPlayer.ALIVE
	p.mount = ""; p.shield_t = 0.0; p.potion_t = 0.0
	p.invuln = 1.5
	p.ai_path = PackedInt32Array()
	if not initial: sim.events.append({"type": "zombified", "p": p})

func is_enemy(a: WPlayer, b: WPlayer) -> bool:
	return a != b and a.zombie != b.zombie

## tia nước trúng xác sống → choáng, không nhốt
func on_hit(p: WPlayer, _by: int) -> bool:
	if not p.zombie: return false
	if p.stun <= 0.0:
		p.stun = STUN
		sim.events.append({"type": "stunned", "p": p})
	return true

func on_action(p: WPlayer) -> void:
	if p.zombie and p.boost_cd <= 0.0 and p.stun <= 0.0:
		p.boost_t = BOOST; p.boost_cd = BOOST_CD
		sim.events.append({"type": "boost", "p": p})

## người bị nhốt mà bị xác sống chạm / hết giờ bóng → hoá xác sống, không bị loại
func on_out(p: WPlayer, killer: WPlayer) -> void:
	super.on_out(p, killer)
	if killer != null and killer.zombie: infections[killer.id] = infections.get(killer.id, 0) + 1
	_zombify(p)

func play_tick(dt: float) -> void:
	var T := WorldDef.T
	# nhà an toàn đóng dần
	for k in HOUSE_CLOSE.size():
		if play_t >= HOUSE_CLOSE[k] and k < houses.size() and houses[k].open:
			houses[k].open = false
			sim.events.append({"type": "house_closed", "name": houses[k].name})
	for p in sim.players:
		if p.state == WPlayer.DEAD: continue
		if p.zombie:
			p.zombie_t += dt
			p.boost_t = maxf(0.0, p.boost_t - dt); p.boost_cd = maxf(0.0, p.boost_cd - dt)
			p.speed_mul = 0.5 if _in_house(p) else 1.0
			if p.state != WPlayer.ALIVE or p.stun > 0.0 or p.invuln > 0.0: continue
			# xác sống chạm người → nhiễm độc
			for h: WPlayer in sim.players_near(p.col(), p.row(), 1):
				if h.zombie or h.state != WPlayer.ALIVE or h.infect > 0.0 or h.invuln > 0.0: continue
				if absf(h.x - p.x) < T * 0.7 and absf(h.y - p.y) < T * 0.7:
					h.infect = INFECT
					p.kills += 1
					infections[p.id] = infections.get(p.id, 0) + 1
					sim.events.append({"type": "infected", "p": h, "by": p})
		elif p.infect > 0.0:
			if p.antidotes > 0:
				p.antidotes -= 1; p.infect = 0.0; p.invuln = maxf(p.invuln, 1.5)   # vừa giải độc: 1,5 giây không bị lây lại
				sim.events.append({"type": "cured", "p": p})
				continue
			p.infect -= dt
			if p.infect <= 0.0: _zombify(p)
	# thuốc giải
	cure_t -= dt
	if cure_t <= 0.0:
		cure_t = CURE_EVERY
		_drop_cures()
	for c in cures: c.t -= dt
	cures = cures.filter(func(c): return c.t > 0.0)

func _in_house(p: WPlayer) -> bool:
	for h in houses:
		if h.open and absf(p.col() - h.c) <= HOUSE_R and absf(p.row() - h.r) <= HOUSE_R: return true
	return false

func _drop_cures() -> void:
	var placed := 0
	if tower >= 0:
		var tc := sim.free_cell_near(tower % WorldDef.W, tower / WorldDef.W, null)
		if tc >= 0 and not sim.items.has(tc): sim.items[tc] = "cure"; cures.append({"c": tc % WorldDef.W, "r": tc / WorldDef.W, "t": 25.0})
	if plazas.is_empty(): return
	for attempt in 60:
		if placed >= CURE_N: break
		var i := plazas[sim.rng.randi_range(0, plazas.size() - 1)]
		if sim.map.tiles[i] != WorldDef.EMPTY or sim.items.has(i) or sim.bombs.has(i): continue
		sim.items[i] = "cure"
		cures.append({"c": i % WorldDef.W, "r": i / WorldDef.W, "t": 25.0})
		placed += 1
	sim.events.append({"type": "cure_drop"})

func counts() -> Vector2i:
	var z := 0
	var h := 0
	for p in sim.players:
		if p.state == WPlayer.DEAD: continue
		if p.zombie: z += 1
		else: h += 1
	return Vector2i(z, h)

func round_over() -> Dictionary:
	var n := counts()
	if n.y == 0: return {"winner_team": -1, "side": "zombie", "reason": Lang.t("ZOMBIES INFECTED EVERYONE")}
	if play_t >= ROUND: return {"winner_team": -1, "side": "human", "reason": Lang.t("%d survivors held out for 5 minutes") % n.y}
	return {}

func on_round_end(res: Dictionary) -> void:
	for p in sim.players:   # thưởng: người sống sót / xác sống lây nhiều
		if res.side == "human" and not p.zombie: p.coin_s += 1; p.score += 3
		elif res.side == "zombie" and p.zombie and p.kills > 0: p.coin_b += 1; p.score += 1
	cures.clear()

func result_tick(_dt: float) -> void:
	for p in sim.players: p.speed_mul = 1.0

# ---------------------------------------------------------------- máy
func ai_think(p: WPlayer, here: int, danger: Dictionary) -> bool:
	if rphase != "play": return false
	var T := WorldDef.T
	if p.zombie:
		if p.stun > 0.0: p.ai_path = PackedInt32Array(); return true
		var tgt: WPlayer = null
		var bd := 1e18
		for h in sim.players:
			if h.zombie or h.state == WPlayer.DEAD or sim.hidden_from(p, h): continue
			var d := Vector2(h.x - p.x, h.y - p.y).length_squared()
			if d < bd: bd = d; tgt = h
		if tgt == null:
			p.ai_path = sim._step_toward(p, here, Vector2(outbreak), danger)
			return true
		var dist := sqrt(bd) / T
		if dist < 5.0 and p.boost_cd <= 0.0: on_action(p)
		if dist < 12.0:
			var tc := tgt.cell()
			var path := sim._bfs(p, here, danger, func(i): return i == tc or (absi(i % WorldDef.W - tc % WorldDef.W) + absi(i / WorldDef.W - tc / WorldDef.W) <= 1), 16)
			if not path.is_empty(): p.ai_mode = "hunt"; p.ai_path = path; return true
		var st := sim._step_toward(p, here, Vector2(tgt.x, tgt.y) / T, danger)
		if st.is_empty(): st = _random_step(p, here)
		p.ai_mode = "hunt"; p.ai_path = st
		return true
	# người: nhiễm độc → tìm thuốc giải
	if p.infect > 0.0 and p.antidotes == 0:
		var cp := sim._bfs(p, here, danger, func(i): return sim.items.get(i, "") == "cure", 14)
		if not cp.is_empty(): p.ai_mode = "item"; p.ai_path = cp; return true
	# xác sống gần → chạy ngược hướng (hoặc vào nhà an toàn gần nhất đang mở)
	var near: WPlayer = null
	var nd := 1e18
	for z: WPlayer in sim.players_near(p.col(), p.row(), 6):
		if not z.zombie or z.state == WPlayer.DEAD: continue
		var d := Vector2(z.x - p.x, z.y - p.y).length_squared()
		if d < nd: nd = d; near = z
	# xác sống thẳng hàng trong tầm bóng → đặt bóng cho nó choáng (nếu chạy thoát được)
	if near != null and near.stun <= 0.0 and p.bombs_out < p.bombs_max:
		var zc := near.col(); var zr := near.row()
		var c := p.col(); var r := p.row()
		if (zc == c or zr == r) and absi(zc - c) + absi(zr - r) <= p.power + 1 and sim._can_escape(p, c, r):
			sim.place_bomb(p)
			p.ai_think = 0.0
	if near != null and nd < (4.5 * T) * (4.5 * T) and (near.stun <= 0.0):
		var away := Vector2(p.x - near.x, p.y - near.y).normalized()
		var goal := Vector2(p.x, p.y) / T + away * 10.0
		var hs := _nearest_house(p)
		if hs != Vector2.INF and hs.distance_to(Vector2(p.col(), p.row())) < 25.0 and (hs - Vector2(p.col(), p.row())).dot(away) > 0.0: goal = hs
		var fl := sim._step_toward(p, here, goal, danger)
		if fl.is_empty(): fl = _random_step(p, here)
		p.ai_mode = "flee"; p.ai_path = fl
		return true
	return false

## người rảnh: đi về nhà an toàn gần nhất còn mở
func ai_goal(p: WPlayer) -> Vector2:
	if p.zombie: return Vector2.INF
	var hs := _nearest_house(p)
	if hs == Vector2.INF: return Vector2.INF
	return hs + Vector2(sim.rng.randf_range(-5, 5), sim.rng.randf_range(-5, 5))

func _nearest_house(p: WPlayer) -> Vector2:
	var best := Vector2.INF
	var bd := 1e18
	for h in houses:
		if not h.open: continue
		var d := Vector2(h.c - p.col(), h.r - p.row()).length_squared()
		if d < bd: bd = d; best = Vector2(h.c, h.r)
	return best

func _random_step(p: WPlayer, here: int) -> PackedInt32Array:
	var opts: Array = []
	for k in 4:
		var ni: int = here + WorldSim.STEP[k]
		if sim.walkable(ni % WorldDef.W, ni / WorldDef.W, p): opts.append(ni)
	if opts.is_empty(): return PackedInt32Array()
	return PackedInt32Array([opts[sim.rng.randi_range(0, opts.size() - 1)]])

# ---------------------------------------------------------------- HUD + vẽ
func hud_status(_me: WPlayer) -> String:
	var n := counts()
	var s := Lang.t("Round %d • 🧟 %d zombies • 🙂 %d humans") % [round_no, n.x, n.y]
	if rphase == "play":
		var left := maxi(0, int(ROUND - play_t))
		s += Lang.t(" • %d:%02d left") % [left / 60, left % 60]
	return s

func hud_center(me: WPlayer) -> String:
	if rphase == "prep":
		return Lang.t("ROUND %d\nStarts in %d") % [round_no, ceili(rt)] + "\n" + (Lang.t("You are a ZOMBIE! Touch humans to infect them") if me.zombie else Lang.t("Survive 5 minutes! Zombies come from %s") % outbreak_name)
	if rphase == "result":
		var zw: bool = last_result.get("side", "") == "zombie"
		var head := Lang.t("ZOMBIES WIN!") if zw else Lang.t("SURVIVORS WIN!")
		var mine := Lang.t("Your side won 🎉") if (zw == me.zombie) else Lang.t("Your side lost")
		return "%s\n%s • %s\n%s" % [head, String(last_result.get("reason", "")), mine, Lang.t("New round in %d") % ceili(rt)]
	if me.zombie and me.zombie_t < 4.0:
		return Lang.t("YOU BECAME A ZOMBIE!\nTouch humans to infect • Space: sprint")
	if me.infect > 0.0:
		return Lang.t("☣ YOU ARE INFECTED! %.1fs\nGrab an antidote 💊 to recover") % me.infect
	return ""

## 60 giây cuối: bản đồ tối dần; nhà an toàn: viền xanh (đóng: xám)
func draw_world(ci: CanvasItem, view: Rect2i, now: float) -> void:
	var T := WorldDef.T
	for h in houses:
		var r := Rect2((h.c - HOUSE_R) * T, (h.r - HOUSE_R) * T, (HOUSE_R * 2 + 1) * T, (HOUSE_R * 2 + 1) * T)
		if not r.intersects(Rect2(view.position * T, view.size * T).grow(T)): continue
		if h.open:
			ci.draw_rect(r, Color(0.3, 1.0, 0.5, 0.10))
			ci.draw_rect(r, Color(0.3, 1.0, 0.5, 0.75), false, 3.0)
		else:
			ci.draw_rect(r, Color(0.5, 0.5, 0.5, 0.5), false, 2.0)
	var ob := Rect2((outbreak.x - 4) * T, (outbreak.y - 4) * T, 9 * T, 9 * T)
	ci.draw_rect(ob, Color(0.55, 0.1, 0.7, 0.12 + 0.06 * sin(now / 300.0)))
	if rphase == "play" and play_t > ROUND - DARK:
		var k := clampf((play_t - (ROUND - DARK)) / DARK, 0.0, 1.0)
		ci.draw_rect(Rect2((view.position - Vector2i(2, 2)) * T, (view.size + Vector2i(5, 5)) * T), Color(0.02, 0.0, 0.08, 0.45 * k))

func draw_minimap(ci: CanvasItem, k: Vector2, big: bool) -> void:
	var s := 2.0 if big else 1.0
	for h in houses:
		var r := Rect2(Vector2(h.c - HOUSE_R, h.r - HOUSE_R) * k, Vector2(HOUSE_R * 2 + 1, HOUSE_R * 2 + 1) * k)
		ci.draw_rect(r.grow(1.5 * s), Color("#4ade80") if h.open else Color("#94a3b8"), false, 1.5 * s)
	var op := Vector2(outbreak) * k
	ci.draw_circle(op, 4.0 * s, Color("#a855f7"))
	ci.draw_circle(op, 2.0 * s, Color.BLACK)
	for c in cures:
		ci.draw_rect(Rect2(Vector2(c.c, c.r) * k - Vector2(1.5, 1.5) * s, Vector2(3, 3) * s), Color("#facc15"))

func dot_color(viewer: WPlayer, p: WPlayer) -> Color:
	if p.zombie: return Color("#84cc16") if viewer.zombie else Color("#a855f7")
	return Color("#4ade80") if not viewer.zombie else Color("#ef4444")

func scoreboard() -> Array:
	var rows: Array = []
	for p in sim.players:
		rows.append({"team": p.team, "name": p.name, "kills": infections.get(p.id, 0), "deaths": 0, "members": [("🧟 " if p.zombie else "🙂 ") + p.name], "score": p.score})
	rows.sort_custom(func(a, b): return a.score > b.score or (a.score == b.score and a.kills > b.kills))
	return rows
