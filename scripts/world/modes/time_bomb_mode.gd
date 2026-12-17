class_name TimeBombMode
extends RoundMode
## BOM HẸN GIỜ — CHUYỀN BOM (Đại Chiến, docs/WORLD_MODES_PLAN.md mục 8)
## - Số bom = 10% số người đang có trên bản đồ (ít nhất 1), phát ngẫu nhiên — ưu tiên người đứng giữa cụm đông.
## - Mỗi quả đếm 25 giây. Người cầm chạm người ĐỘI KHÁC → chuyền (người nhận có ít nhất 4 giây; người vừa đưa
##   không nhận lại được trong 2 giây). Người cầm chạy nhanh hơn 20% và hiện trên bản đồ nhỏ cho mọi người.
## - Hết giờ: nổ 5×5 — người cầm vỡ bóng (hồi sinh sau 5 giây), ai trong vùng nổ bị nhốt. 3 giây sau có bom mới.
## - Vùng tâm (Bản đồ 1: Đài phun nước, Bản đồ 2: Thị Trấn Đồ Chơi): bom đếm nhanh gấp 2.
## - Bệ phóng ở cầu (Bản đồ 1: 4 cầu lớn, Bản đồ 2: 8 cầu vào Thị Trấn): người cầm bom đứng lên bị bắn sang bệ đối diện.
## - Điểm: sống 10 giây không cầm bom +1 • chuyền bom +2 • nổ khi đang cầm −5 • bị vụ nổ nhốt −1.
## - Vòng 5 phút: chốt bảng điểm vòng, thưởng Top 3, điểm vòng về 0 (điểm tổng vẫn giữ). Người mới vào được miễn bom 10 giây.

const FUSE := 25.0
const MIN_ON_PASS := 4.0
const NO_PASSBACK := 2.0
const REARM := 3.0
const ROUND := 300.0
const BLAST := 2              # bán kính vùng nổ (5×5)
const RESPAWN_TB := 5.0
const SPEED_BOOST := 1.2
const NEWCOMER := 10.0
const PAD_CD := 3.0

var bombs_tb: Array = []      # [{holder: id, t: giây còn lại}]
var rearm: Array = []         # [giây chờ] → hết thì phát 1 quả mới
var round_score := {}         # id -> điểm vòng
var total_score := {}         # id -> điểm tổng
var _alive_t := {}            # id -> giây sống liên tục không cầm bom (đủ 10 → +1)
var _no_recv := {}            # id -> giây không được nhận lại bom
var _joined := {}             # id -> sim.time lúc vào
var _pad_cd := {}             # id -> giây chờ bệ phóng
var pads: Array = []          # [{c, r, to}] bệ phóng ở cầu, to = chỉ số bệ đối diện
var hot_r := 12.0             # bán kính vùng tâm đếm nhanh
var last_top: Array = []      # Top 3 vòng vừa xong [[tên, điểm]]

func id() -> String: return "time_bomb"
func title() -> String: return Lang.t("TIME BOMB")
func prep_time() -> float: return 5.0
func respawn_delay(_p: WPlayer) -> float: return RESPAWN_TB if rphase == "play" else -1.0

func setup(s: WorldSim) -> void:
	super.setup(s)
	hot_r = 40.0 if s.map.layout == 1 else 12.0
	_find_pads()

# ---------------------------------------------------------------- bệ phóng: nhóm ô cầu (BFS), lấy tâm nhóm
func _find_pads() -> void:
	var m := sim.map
	var seen := {}
	var groups: Array = []
	for i in m.floor_kind.size():
		if m.floor_kind[i] != WorldDef.F_BRIDGE or seen.has(i) or not WorldDef.open(m.tiles[i]): continue
		var q := [i]
		seen[i] = true
		var cells: Array = []
		while not q.is_empty():
			var j: int = q.pop_back()
			cells.append(j)
			for d in WorldSim.STEP:
				var n: int = j + d
				if n < 0 or n >= m.floor_kind.size() or seen.has(n) or m.floor_kind[n] != WorldDef.F_BRIDGE: continue
				seen[n] = true
				q.append(n)
		var sum := Vector2.ZERO
		for j in cells: sum += Vector2(j % WorldDef.W, j / WorldDef.W)
		var ctr := sum / cells.size()
		var best: int = cells[0]
		for j in cells:
			if Vector2(j % WorldDef.W, j / WorldDef.W).distance_to(ctr) < Vector2(best % WorldDef.W, best / WorldDef.W).distance_to(ctr): best = j
		groups.append({"c": best % WorldDef.W, "r": best / WorldDef.W, "n": cells.size()})
	var C := Vector2(m.center)
	var pick: Array = []
	if m.layout == 1:
		# 8 cầu bắc qua hào quanh Thị Trấn (gần tâm nhất)
		groups.sort_custom(func(a, b): return Vector2(a.c, a.r).distance_to(C) < Vector2(b.c, b.r).distance_to(C))
		pick = groups.slice(0, 8)
	else:
		# 4 cầu lớn rải xa nhau (chọn tham lam: cầu dài, xa các cầu đã chọn)
		groups.sort_custom(func(a, b): return a.n > b.n)
		var cand := groups.slice(0, 40)
		while pick.size() < 4 and not cand.is_empty():
			var bi := 0
			var bd := -1.0
			for k in cand.size():
				var d := 1e9 if pick.is_empty() else 1e9
				for q in pick: d = minf(d, Vector2(q.c, q.r).distance_to(Vector2(cand[k].c, cand[k].r)))
				if pick.is_empty(): d = float(cand[k].n)
				if d > bd: bd = d; bi = k
			pick.append(cand[bi])
			cand.remove_at(bi)
	pads = []
	for g in pick: pads.append({"c": g.c, "r": g.r, "to": -1})
	for a in pads.size():   # bệ đối diện = bệ xa nhất
		var far := -1.0
		for b in pads.size():
			var d := Vector2(pads[a].c, pads[a].r).distance_to(Vector2(pads[b].c, pads[b].r))
			if d > far: far = d; pads[a].to = b

# ---------------------------------------------------------------- vòng
func on_round_start() -> void:
	bombs_tb.clear(); rearm.clear(); round_score.clear(); _alive_t.clear(); _no_recv.clear()
	for p in sim.players: p.speed_mul = 1.0

func on_play() -> void:
	for k in _target_bombs(): _give_new()

func on_join(p: WPlayer) -> void:
	super.on_join(p)
	_joined[p.id] = sim.time

func _target_bombs() -> int:
	return maxi(1, roundi(sim.players.size() * 0.1))

func holding(p: WPlayer) -> Dictionary:
	for b in bombs_tb:
		if b.holder == p.id: return b
	return {}

## phát 1 quả bom mới: chọn trong vài người ngẫu nhiên, ưu tiên người có nhiều người đội khác quanh mình nhất
func _give_new() -> void:
	var cand: Array = []
	for p in sim.players:
		if p.state != WPlayer.ALIVE or not holding(p).is_empty(): continue
		if sim.time - _joined.get(p.id, -99.0) < NEWCOMER: continue
		cand.append(p)
	if cand.is_empty(): rearm.append(1.0); return
	var best: WPlayer = null
	var bn := -1
	for k in mini(8, cand.size()):
		var p: WPlayer = cand[sim.rng.randi_range(0, cand.size() - 1)]
		var n := 0
		for q: WPlayer in sim.players_near(p.col(), p.row(), 12):
			if q.team != p.team and q.state == WPlayer.ALIVE: n += 1
		if n > bn: bn = n; best = p
	bombs_tb.append({"holder": best.id, "t": FUSE})
	sim.events.append({"type": "tb_new", "p": best})

func _add(id: int, n: int) -> void:
	round_score[id] = round_score.get(id, 0) + n
	total_score[id] = total_score.get(id, 0) + n

func play_tick(dt: float) -> void:
	var T := WorldDef.T
	# số bom theo số người hiện có
	while bombs_tb.size() + rearm.size() < _target_bombs(): rearm.append(REARM)
	for k in range(rearm.size() - 1, -1, -1):
		rearm[k] -= dt
		if rearm[k] <= 0.0:
			rearm.remove_at(k)
			if bombs_tb.size() < _target_bombs(): _give_new()
	for id in _no_recv.keys():
		_no_recv[id] -= dt
		if _no_recv[id] <= 0.0: _no_recv.erase(id)
	for id in _pad_cd.keys():
		_pad_cd[id] -= dt
		if _pad_cd[id] <= 0.0: _pad_cd.erase(id)
	var holders := {}
	for b in bombs_tb: holders[b.holder] = b
	for p in sim.players:
		p.speed_mul = SPEED_BOOST if holders.has(p.id) and p.state == WPlayer.ALIVE else 1.0
		# điểm sống sót: 10 giây liên tục còn sống, không cầm bom → +1
		if p.state == WPlayer.ALIVE and not holders.has(p.id):
			_alive_t[p.id] = _alive_t.get(p.id, 0.0) + dt
			if _alive_t[p.id] >= 10.0: _alive_t[p.id] -= 10.0; _add(p.id, 1)
		else:
			_alive_t[p.id] = 0.0
	var C := Vector2(sim.map.center)
	for b in bombs_tb.duplicate():
		var h := sim.player_by_id_fast(b.holder)
		if h == null:   # người cầm rời bản đồ → bom chuyển người khác
			bombs_tb.erase(b); rearm.append(0.5); continue
		var fast := Vector2(h.x, h.y).distance_to(C * T) / T <= hot_r
		b.t -= dt * (2.0 if fast else 1.0)
		if b.t <= 0.0:
			_explode(h, b)
			continue
		if h.state != WPlayer.ALIVE: continue
		# chạm người đội khác → chuyền
		for q: WPlayer in sim.players_near(h.col(), h.row(), 1):
			if q == h or q.team == h.team or q.state != WPlayer.ALIVE or holders.has(q.id) or _no_recv.has(q.id): continue
			if sim.time - _joined.get(q.id, -99.0) < NEWCOMER: continue
			if absf(q.x - h.x) < T * 0.75 and absf(q.y - h.y) < T * 0.75:
				b.holder = q.id
				b.t = maxf(b.t, MIN_ON_PASS)
				holders.erase(h.id); holders[q.id] = b
				_no_recv[h.id] = NO_PASSBACK
				_add(h.id, 2)
				q.ai_path = PackedInt32Array(); h.ai_path = PackedInt32Array()
				sim.events.append({"type": "tb_pass", "p": q, "by": h})
				break
		# bệ phóng
		if not _pad_cd.has(h.id):
			for pd in pads:
				if absi(h.col() - pd.c) <= 1 and absi(h.row() - pd.r) <= 1:
					var to: Dictionary = pads[pd.to]
					var cell := sim.free_cell_near(to.c, to.r, h)
					if cell >= 0:
						sim._place(h, cell)
						h.invuln = 0.0
						_pad_cd[h.id] = PAD_CD
						sim.events.append({"type": "tb_launch", "p": h})
					break

## nổ: người cầm vỡ bóng, vùng 5×5 có tia nước (nhốt người, như bóng thường)
func _explode(h: WPlayer, b: Dictionary) -> void:
	bombs_tb.erase(b)
	rearm.append(REARM)
	var c0 := h.col(); var r0 := h.row()
	for dr in range(-BLAST, BLAST + 1):
		for dc in range(-BLAST, BLAST + 1):
			var c := c0 + dc; var r := r0 + dr
			if not WorldMap.inside(c, r): continue
			var i := r * WorldDef.W + c
			var t := sim.map.tiles[i]
			if t == WorldDef.BOX: sim._break_box(c, r)
			elif WorldDef.open(t): sim._flame(i, "center", false, h.id)
	for q: WPlayer in sim.players_near(c0, r0, BLAST + 1):
		if q != h and q.state == WPlayer.ALIVE and absi(q.col() - c0) <= BLAST and absi(q.row() - r0) <= BLAST and q.invuln <= 0.0:
			_add(q.id, -1)
	_add(h.id, -5)
	if h.state != WPlayer.DEAD:
		h.invuln = 0.0
		sim._out(h, null)
	sim.events.append({"type": "tb_boom", "p": h, "c": c0, "r": r0})

func on_out(p: WPlayer, killer: WPlayer) -> void:
	super.on_out(p, killer)
	# người cầm bom bị bắn vỡ bóng (không phải do bom nổ) → bom sang người bắn
	var b := holding(p)
	if b.is_empty(): return
	if killer != null and killer != p and killer.state == WPlayer.ALIVE and holding(killer).is_empty():
		b.holder = killer.id
		b.t = maxf(b.t, MIN_ON_PASS)
		sim.events.append({"type": "tb_pass", "p": killer, "by": p})
	elif b.t > 0.0:
		bombs_tb.erase(b); rearm.append(REARM)

func round_over() -> Dictionary:
	if play_t >= ROUND:
		var ids := round_score.keys()
		ids.sort_custom(func(a, b): return round_score[a] > round_score[b])
		last_top = []
		for id in ids.slice(0, 3):
			var p := sim.player_by_id_fast(id)
			if p != null: last_top.append([p.name, round_score[id]])
		var w := -1
		if not ids.is_empty() and sim.player_by_id_fast(ids[0]) != null: w = sim.player_by_id_fast(ids[0]).team
		return {"winner_team": w, "reason": Lang.t("5 minutes up")}
	return {}

func on_round_end(_res: Dictionary) -> void:
	bombs_tb.clear(); rearm.clear()
	var reward := [3, 2, 1]
	var k := 0
	var ids := round_score.keys()
	ids.sort_custom(func(a, b): return round_score[a] > round_score[b])
	for id in ids.slice(0, 3):
		var p := sim.player_by_id_fast(id)
		if p != null: p.coin_s += reward[k]
		k += 1
	for p in sim.players: p.speed_mul = 1.0

# ---------------------------------------------------------------- máy
func ai_think(p: WPlayer, here: int, danger: Dictionary) -> bool:
	if rphase != "play" or p.state != WPlayer.ALIVE: return false
	var T := WorldDef.T
	var b := holding(p)
	if not b.is_empty():
		# cầm bom: đuổi người đội khác gần nhất
		var tgt: WPlayer = null
		var bd := 1e18
		for q in sim.players:
			if q.team == p.team or q.state != WPlayer.ALIVE or _no_recv.has(q.id) or not holding(q).is_empty(): continue
			var d := Vector2(q.x - p.x, q.y - p.y).length_squared()
			if d < bd: bd = d; tgt = q
		if tgt == null: return false
		if sqrt(bd) / T < 12.0:
			var tc := tgt.cell()
			var path := sim._bfs(p, here, danger, func(i): return i == tc or (absi(i % WorldDef.W - tc % WorldDef.W) + absi(i / WorldDef.W - tc / WorldDef.W) <= 1), 16)
			if not path.is_empty(): p.ai_mode = "hunt"; p.ai_path = path; return true
		var st := sim._step_toward(p, here, Vector2(tgt.x, tgt.y) / T, danger)
		if st.is_empty() and p.bombs_out < p.bombs_max and sim._box_score(here) > 0 and sim._can_escape(p, p.col(), p.row()):
			sim.place_bomb(p); p.ai_think = 0.0; return true
		p.ai_mode = "hunt"; p.ai_path = st
		return true
	# không cầm: người cầm bom đội khác ở gần → chạy ngược hướng
	var near: WPlayer = null
	var nd := 1e18
	for q: WPlayer in sim.players_near(p.col(), p.row(), 7):
		if q.team == p.team or holding(q).is_empty() or q.state != WPlayer.ALIVE: continue
		var d := Vector2(q.x - p.x, q.y - p.y).length_squared()
		if d < nd: nd = d; near = q
	if near != null and nd < (6.0 * T) * (6.0 * T):
		var away := Vector2(p.x - near.x, p.y - near.y).normalized()
		var st2 := sim._step_toward(p, here, Vector2(p.x, p.y) / T + away * 10.0, danger)
		if st2.is_empty():
			var opts: Array = []
			for k in 4:
				var ni: int = here + WorldSim.STEP[k]
				if sim.walkable(ni % WorldDef.W, ni / WorldDef.W, p): opts.append(ni)
			if not opts.is_empty(): st2 = PackedInt32Array([opts[sim.rng.randi_range(0, opts.size() - 1)]])
		p.ai_mode = "flee"; p.ai_path = st2
		return true
	return false

# ---------------------------------------------------------------- HUD + vẽ
func board_score(p: WPlayer) -> int: return round_score.get(p.id, 0)

func hud_status(me: WPlayer) -> String:
	var s := Lang.t("Round %d • 💣 %d bombs • ⭐ %d pts (total %d)") % [round_no, bombs_tb.size(), round_score.get(me.id, 0), total_score.get(me.id, 0)]
	if rphase == "play":
		var left := maxi(0, int(ROUND - play_t))
		s += Lang.t(" • %d:%02d left") % [left / 60, left % 60]
	return s

func hud_center(me: WPlayer) -> String:
	if rphase == "prep":
		return Lang.t("ROUND %d\nBombs armed in %d") % [round_no, ceili(rt)]
	if rphase == "result":
		var lines := [Lang.t("ROUND %d RESULTS") % round_no]
		var medals := ["🥇", "🥈", "🥉"]
		for k in last_top.size(): lines.append("%s %s — %d" % [medals[k], last_top[k][0], last_top[k][1]])
		lines.append(Lang.t("New round in %d") % ceili(rt))
		return "\n".join(lines)
	var b := holding(me)
	if not b.is_empty() and me.state == WPlayer.ALIVE:
		return Lang.t("💣 YOU ARE HOLDING THE TIME BOMB! %.1fs\nTouch a player from another team to pass it") % b.t
	if me.state == WPlayer.ALIVE and sim.time - _joined.get(me.id, -99.0) < NEWCOMER:
		return Lang.t("Newcomer: no bomb for %d s") % ceili(NEWCOMER - (sim.time - _joined.get(me.id, -99.0)))
	return ""

func hud_alert(me: WPlayer) -> Color:
	if rphase == "play" and me.state == WPlayer.ALIVE and not holding(me).is_empty(): return Color(1.0, 0.1, 0.05, 1.0)
	return Color(0, 0, 0, 0)

func draw_player_extra(ci: CanvasItem, p: WPlayer, pp: Vector2, now: float, font: Font) -> void:
	var b := holding(p)
	if b.is_empty() or p.state == WPlayer.DEAD: return
	var shake := Vector2(sin(now / 30.0), 0) * (2.0 if b.t < 5.0 else 0.0)
	var pos := pp + Vector2(-22, -104) + shake
	var tx: Texture2D = Shop.tex("modes/prop_time_bomb.webp")
	ci.draw_circle(pos + Vector2(22, 22), 24, Color(1, 0.2, 0.1, 0.25 + 0.2 * (0.5 + 0.5 * sin(now / 90.0))))
	if tx != null: ci.draw_texture_rect(tx, Rect2(pos, Vector2(44, 44)), false)
	else: ci.draw_circle(pos + Vector2(22, 22), 18, Color("#1f2937"))
	var s := str(ceili(b.t))
	var col := Color("#fca5a5") if b.t < 5.0 else Color.WHITE
	var fp := pos + Vector2(42, 34)
	ci.draw_string_outline(font, fp, s, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, 5, Color(0, 0, 0, 0.9))
	ci.draw_string(font, fp, s, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, col)

func draw_world(ci: CanvasItem, view: Rect2i, now: float) -> void:
	var T := WorldDef.T
	var vr := Rect2(view.position * T, view.size * T).grow(T * 2)
	for pd in pads:
		var c := Vector2(pd.c + 0.5, pd.r + 0.5) * T
		if not vr.has_point(c): continue
		var k := 0.5 + 0.5 * sin(now / 200.0)
		ci.draw_circle(c, T * 0.9, Color(0.2, 0.8, 1.0, 0.18 + 0.15 * k))
		ci.draw_arc(c, T * 0.9, 0, TAU, 28, Color(0.4, 0.9, 1.0, 0.9), 3.0)
		ci.draw_string(ThemeDB.fallback_font, c + Vector2(-7, 6), "➤", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color.WHITE)
	var C := (Vector2(sim.map.center) + Vector2(0.5, 0.5)) * T
	if vr.grow(hot_r * T).has_point(C):
		ci.draw_arc(C, hot_r * T, 0, TAU, 96, Color(1.0, 0.35, 0.1, 0.55 + 0.25 * sin(now / 150.0)), 4.0)

func draw_minimap(ci: CanvasItem, k: Vector2, big: bool) -> void:
	var s := 2.0 if big else 1.0
	ci.draw_arc((Vector2(sim.map.center) + Vector2(0.5, 0.5)) * k, hot_r * k.x, 0, TAU, 48, Color(1, 0.45, 0.1, 0.8), 1.0 * s)
	for pd in pads: ci.draw_circle(Vector2(pd.c, pd.r) * k, 2.0 * s, Color("#38bdf8"))
	for b in bombs_tb:
		var h := sim.player_by_id_fast(b.holder)
		if h == null or h.state == WPlayer.DEAD: continue
		var pos := Vector2(h.x, h.y) / WorldDef.T * k
		ci.draw_circle(pos, 4.5 * s, Color.BLACK)
		ci.draw_circle(pos, 3.5 * s, Color("#fb923c"))
