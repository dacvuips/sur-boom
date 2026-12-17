class_name SurvivalMode
extends RoundMode
## SINH TỒN — ĐẢO SỤP (Đại Chiến, docs/WORLD_MODES_PLAN.md mục 7)
## - Không hồi sinh. Mỗi vòng chọn ngẫu nhiên một công trình làm TÂM vùng an toàn cuối.
## - Nền sụp theo lớp tròn từ ngoài vào tâm (ô thành vực). Ô sắp sụp nháy đỏ WARN giây trước. Đứng trên vực = rơi, bị loại.
## - Bản đồ 1 (đảo vuông bo góc): góc xa tâm nhất sụp trước. Bản đồ 2 (đảo tròn): sụp đều, sông vòng cạn dần.
## - Còn 1 đội → công bố đội thắng, nền sụp NHANH tới hết. Hết người sống → tổng kết → tái tạo bản đồ →
##   rải đều các đội cách nhau ≥ 25 ô → vòng mới. Không bao giờ kết thúc trận.
## - Đầu vòng: 4 khiên + 2 kim. Mỗi 45 giây rơi 5 thùng tiếp tế trong vùng an toàn. Hộp không mọc lại.

const WARN := 8.0
## lịch bán kính sụp (giây đấu, bán kính ô). Trước giây 60 không sụp; bán kính đầu = xa nhất của bản đồ.
const SCHEDULE := [[60.0, -1.0], [120.0, 200.0], [180.0, 150.0], [240.0, 100.0], [300.0, 60.0], [360.0, 30.0], [420.0, 12.0], [480.0, 12.0], [510.0, 0.0]]
const FAST := 22.0            # ô/giây khi đã có đội thắng
const SUPPLY_EVERY := 45.0
const SUPPLY_N := 5
const SUPPLY_ITEMS := ["shield", "needle", "speed", "bomb", "fire", "shield", "needle", "ultra_potion"]
const JOIN_GRACE := 30.0

var center := Vector2i(250, 250)
var center_name := ""
var rings: Array = []         # [order, start]: ô có bán kính nguyên d = order[start[d] .. start[d + 1]) (không tính vực)
var max_d := 0
var cur_d := 0                # các ô có bán kính > cur_d đã sụp
var fast_r := -1.0            # >= 0: đang sụp nhanh (đã có đội thắng)
var winner := -1
var teams_start := 0
var supply_t := 0.0
var supplies: Array = []      # [{c, r, t}] thùng vừa rơi (hiện trên bản đồ nhỏ)
var _ring_cache := {}         # tâm -> [rings, max_d]

func id() -> String: return "survival"
func title() -> String: return Lang.t("ISLAND COLLAPSE")
func regrow() -> bool: return false
func late_join_ok() -> bool: return play_t < JOIN_GRACE
func respawn_delay(_p: WPlayer) -> float: return -1.0

func setup(s: WorldSim) -> void:
	super.setup(s)
	_pick_center()

func on_round_start() -> void:
	_pick_center()

func on_play() -> void:
	supply_t = SUPPLY_EVERY
	fast_r = -1.0
	winner = -1
	teams_start = _alive_teams().size()

func on_respawned(p: WPlayer) -> void:
	p.shields = 4
	p.needles = 2

func on_join(p: WPlayer) -> void:
	super.on_join(p)
	if p.state != WPlayer.DEAD: on_respawned(p)

# ---------------------------------------------------------------- tâm + các lớp tròn
func _pick_center() -> void:
	var lms: Array = sim.map.landmarks.filter(func(l): return WorldMap.inside(l.c, l.r))
	if lms.is_empty():
		center = sim.map.center
		center_name = ""
	else:
		var lm: Dictionary = lms[sim.rng.randi_range(0, lms.size() - 1)]
		center = Vector2i(lm.c, lm.r)
		center_name = lm.name
	var key := center.y * WorldDef.W + center.x
	if not _ring_cache.has(key): _ring_cache[key] = _build_rings(center)
	rings = _ring_cache[key][0]
	max_d = _ring_cache[key][1]
	cur_d = max_d

func _build_rings(ctr: Vector2i) -> Array:
	var tiles := sim.map.tiles
	var md := 0
	var dist := PackedInt32Array()
	dist.resize(WorldDef.W * WorldDef.H)
	for r in WorldDef.H:
		var dy := float(r - ctr.y)
		for c in WorldDef.W:
			var i := r * WorldDef.W + c
			if tiles[i] == WorldDef.VOID: dist[i] = -1; continue
			var dx := float(c - ctr.x)
			var d := int(sqrt(dx * dx + dy * dy))
			dist[i] = d
			if d > md: md = d
	# sắp ô theo bán kính bằng đếm (counting sort): order = mọi ô, ring d = order[start[d] .. start[d + 1])
	var start := PackedInt32Array()
	start.resize(md + 2)
	for d in dist:
		if d >= 0: start[d + 1] += 1
	for d in md + 1: start[d + 1] += start[d]
	var order := PackedInt32Array()
	order.resize(start[md + 1])
	var fill := start.duplicate()
	for i in dist.size():
		var d := dist[i]
		if d < 0: continue
		order[fill[d]] = i
		fill[d] += 1
	return [[order, start], md]

## bán kính sụp ở giây t của vòng (theo lịch); ô có bán kính > giá trị này là vực
func collapse_r(t: float) -> float:
	if fast_r >= 0.0: return fast_r
	if t <= SCHEDULE[0][0]: return float(max_d) + 1.0
	var prev_t: float = SCHEDULE[0][0]
	var prev_r := float(max_d) + 1.0
	for st in SCHEDULE:
		var tt: float = st[0]
		var rr: float = minf(st[1], float(max_d) + 1.0) if st[1] >= 0.0 else float(max_d) + 1.0
		if t <= tt:
			var k := (t - prev_t) / maxf(0.001, tt - prev_t)
			return lerpf(prev_r, rr, clampf(k, 0.0, 1.0))
		prev_t = tt; prev_r = rr
	return 0.0

## bán kính vùng an toàn sau WARN giây nữa: ô ngoài bán kính này đang nháy đỏ
func warn_r() -> float:
	if rphase != "play": return float(max_d) + 1.0
	if fast_r >= 0.0: return maxf(0.0, fast_r - FAST * 2.0)
	return collapse_r(play_t + WARN)

# ---------------------------------------------------------------- mỗi nhịp
func play_tick(dt: float) -> void:
	if fast_r >= 0.0: fast_r = maxf(-0.5, fast_r - FAST * dt)
	_collapse_to(collapse_r(play_t))
	_falls()
	supply_t -= dt
	if supply_t <= 0.0:
		supply_t = SUPPLY_EVERY
		_drop_supplies()
	for s in supplies: s.t -= dt
	supplies = supplies.filter(func(s): return s.t > 0.0)
	# còn 1 đội (vòng bắt đầu có ≥ 2 đội) → công bố thắng, cho nền sụp nhanh tới hết
	if winner < 0 and teams_start >= 2:
		var alive := _alive_teams()
		if alive.size() == 1:
			winner = alive[0]
			fast_r = minf(collapse_r(play_t), float(max_d))
			sim.events.append({"type": "round_winner", "team": winner})

func result_tick(_dt: float) -> void:
	_collapse_to(-1.0)

func _collapse_to(radius: float) -> void:
	var tiles := sim.map.tiles
	var budget := 2500   # tối đa ô sụp / nhịp (sụp nhanh rải ra vài nhịp, không giật)
	var order: PackedInt32Array = rings[0]
	var start: PackedInt32Array = rings[1]
	while cur_d >= 0 and float(cur_d) > radius and budget > 0:
		for k in range(start[cur_d], start[cur_d + 1]):
			var i := order[k]
			if tiles[i] != WorldDef.VOID:
				sim.map.set_tile(i % WorldDef.W, i / WorldDef.W, WorldDef.VOID)
				sim.items.erase(i); sim.traps.erase(i); sim.breaking.erase(i)
		budget -= start[cur_d + 1] - start[cur_d]
		cur_d -= 1

## đứng trên vực → rơi, bị loại
func _falls() -> void:
	var tiles := sim.map.tiles
	for p in sim.players:
		if p.state == WPlayer.DEAD: continue
		if tiles[p.cell()] == WorldDef.VOID:
			sim.events.append({"type": "fall", "p": p})
			sim._out(p, null)

func _alive_teams() -> Array:
	var t := {}
	for p in sim.players:
		if p.state != WPlayer.DEAD: t[p.team] = true
	return t.keys()

func _drop_supplies() -> void:
	var r := warn_r()
	if r < 3.0: return
	for k in SUPPLY_N:
		for attempt in 30:
			var a := sim.rng.randf() * TAU
			var d := sqrt(sim.rng.randf()) * (r - 2.0)
			var c := center.x + int(cos(a) * d)
			var rr := center.y + int(sin(a) * d)
			if not WorldMap.inside(c, rr): continue
			var i := rr * WorldDef.W + c
			if sim.map.tiles[i] != WorldDef.EMPTY or sim.items.has(i) or sim.bombs.has(i): continue
			sim.items[i] = SUPPLY_ITEMS[sim.rng.randi_range(0, SUPPLY_ITEMS.size() - 1)]
			supplies.append({"c": c, "r": rr, "t": 20.0})
			break
	sim.events.append({"type": "supply"})

func round_over() -> Dictionary:
	if _alive_teams().is_empty():
		if winner >= 0: return {"winner_team": winner, "reason": Lang.t("Last team standing")}
		return {"winner_team": -1, "reason": Lang.t("Everyone fell")}
	return {}

# ---------------------------------------------------------------- máy: chạy vào vùng an toàn
func ai_force_goal(p: WPlayer) -> Vector2:
	if rphase != "play": return Vector2.INF
	var w := warn_r()
	if w > float(max_d): return Vector2.INF
	var d := Vector2(p.x, p.y).distance_to(Vector2(center) * WorldDef.T + Vector2(WorldDef.T, WorldDef.T) * 0.5) / WorldDef.T
	if d > w - 5.0: return Vector2(center)
	return Vector2.INF

func ai_goal(_p: WPlayer) -> Vector2:
	return Vector2.INF

# ---------------------------------------------------------------- HUD + vẽ
func hud_status(_me: WPlayer) -> String:
	var teams := _alive_teams().size()
	var ppl := 0
	for p in sim.players:
		if p.state != WPlayer.DEAD: ppl += 1
	var s := Lang.t("Round %d • %d teams / %d players alive") % [round_no, teams, ppl]
	if rphase == "play":
		var nxt := -1.0
		for st in SCHEDULE:
			if st[0] > play_t: nxt = st[0] - play_t; break
		if fast_r >= 0.0: s += Lang.t(" • ISLAND COLLAPSING!")
		elif nxt > 0.0: s += Lang.t(" • Next collapse %d:%02d") % [int(nxt) / 60, int(nxt) % 60]
	return s

func hud_center(me: WPlayer) -> String:
	var base := super.hud_center(me)
	if base != "": return base
	if rphase != "play": return ""
	if me.state == WPlayer.DEAD:
		if winner >= 0 and me.team == winner: return Lang.t("YOUR TEAM WON THIS ROUND!\nWaiting for the island to sink…")
		return Lang.t("You are out — spectating\nNew round when no one is left")
	if winner >= 0:
		return Lang.t("YOUR TEAM WON THIS ROUND!") if me.team == winner else ""
	var d := Vector2(me.x, me.y).distance_to(Vector2(center) * WorldDef.T) / WorldDef.T
	if d > warn_r(): return Lang.t("⚠ THE FLOOR IS COLLAPSING!\nRun to the safe zone (%s)") % center_name
	if play_t < 5.0: return Lang.t("Safe zone: %s") % center_name
	return ""

## ô sắp sụp (giữa bán kính an toàn và bán kính sụp) nháy đỏ
func draw_world(ci: CanvasItem, view: Rect2i, now: float) -> void:
	if rphase != "play" and rphase != "result": return
	var w := warn_r()
	if w > float(max_d): return
	var a := 0.32 + 0.28 * (0.5 + 0.5 * sin(now / 110.0))
	var col := Color(0.9, 0.0, 0.05, a)
	var T := WorldDef.T
	var tiles := sim.map.tiles
	var w2 := w * w
	for r in range(view.position.y, view.end.y + 1):
		var dy := float(r - center.y)
		for c in range(view.position.x, view.end.x + 1):
			var dx := float(c - center.x)
			if dx * dx + dy * dy <= w2: continue
			var i := r * WorldDef.W + c
			if tiles[i] == WorldDef.VOID: continue
			ci.draw_rect(Rect2(c * T, r * T, T, T), col)

func draw_minimap(ci: CanvasItem, k: Vector2, big: bool) -> void:
	var w := warn_r()
	var cp := (Vector2(center) + Vector2(0.5, 0.5)) * k
	if w <= float(max_d):
		ci.draw_arc(cp, maxf(0.5, w) * k.x, 0, TAU, 96, Color(1, 1, 1, 0.95), 2.0 if big else 1.2)
	ci.draw_circle(cp, 3.5 if big else 2.0, Color("#f43f5e"))
	for s in supplies:
		ci.draw_rect(Rect2(Vector2(s.c, s.r) * k - Vector2(2, 2) * (2.0 if big else 1.0), Vector2(4, 4) * (2.0 if big else 1.0)), Color("#facc15"))
