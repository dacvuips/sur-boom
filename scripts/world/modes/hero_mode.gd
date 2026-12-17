class_name HeroMode
extends RoundMode
## ANH HÙNG — LÊN CẤP MỞ KỸ NĂNG (Đại Chiến, docs/WORLD_MODES_PLAN.md mục 6). Mùa 15 phút, lặp mãi.
## - Đánh theo đội như Đấu Trường, có cấp anh hùng 1→10. EXP: phá hộp +1 (hộp vàng +5), hạ người +5 (+2 mỗi cấp
##   đối thủ cao hơn mình), cứu đồng đội +2. Vỡ bóng: hồi sinh sau 3 giây và MẤT 1 CẤP.
## - Vai chọn trong phòng: Chiến Binh / Pháp Sư. Phím E kỹ năng 1, R kỹ năng 2 (cấp 4), T chiêu cuối (cấp 8).
##   Cấp càng cao kỹ năng càng mạnh, hồi chiêu càng nhanh.
## - Đền thờ (Bản đồ 1: 9 công trình • Bản đồ 2: 8 công trình quanh tâm + tâm): đứng chiếm 8 giây (không có địch
##   trong đền) → cả đội +50% EXP trong 60 giây. Đội khác cướp được.
## - Đỉnh Anh Hùng ở tâm (Bản đồ 1: Đài phun nước r=12 • Bản đồ 2: Thị Trấn Đồ Chơi r=40): EXP ×2, không có bụi.
## - Hết mùa: vinh danh Top 3 (xu + danh hiệu 🥇🥈🥉 cạnh tên trong mùa sau), mọi người về cấp 1, tái tạo bản đồ.
## - Vào giữa mùa: cấp 1; mùa đã qua hơn nửa → cấp 3.

const SEASON := 900.0
const RESPAWN_H := 3.0
const MAX_LV := 10
const SHRINE_R := 2
const SHRINE_T := 8.0
const BUFF_T := 60.0
const GOLD_RATIO := 0.02
const SKILLS := {
	"warrior": ["Dash", "Iron Shield", "Shockwave"],
	"mage": ["Water Beam", "Frost", "Balloon Rain"],
}
const UNLOCK := [1, 4, 8]

var lv := {}                  # id -> cấp
var xp := {}                  # id -> EXP trong cấp hiện tại
var cd := {}                  # id -> [hồi chiêu E, R, T]
var buff := {}                # đội -> sim.time hết +50% EXP
var shrines: Array = []       # [{c, r, name, owner (đội, -1), prog, by}]
var gold := {}                # ô -> true: hộp vàng còn nguyên
var titles := {}              # id -> hạng mùa trước (1..3)
var last_top: Array = []      # [[tên, cấp]]
var hot_r := 12.0
var season_no := 1
var fx: Array = []            # hiệu ứng vẽ [{kind, c, r, t, col}]

func id() -> String: return "hero"
func title() -> String: return Lang.t("HEROES")
func result_time() -> float: return 15.0
func respawn_delay(_p: WPlayer) -> float: return RESPAWN_H if rphase == "play" else -1.0

func setup(s: WorldSim) -> void:
	super.setup(s)
	var m := s.map
	hot_r = 40.0 if m.layout == 1 else 12.0
	var C := Vector2(m.center)
	var lms: Array = m.landmarks.filter(func(l): return WorldMap.inside(l.c, l.r))
	var pick: Array = []
	if m.layout == 1:
		lms.sort_custom(func(a, b): return Vector2(a.c, a.r).distance_to(C) < Vector2(b.c, b.r).distance_to(C))
		pick = lms.slice(0, 9)   # tâm + 8 công trình gần nhất
	else:
		# 9 công trình rải xa nhau (tham lam: bắt đầu từ tâm)
		lms.sort_custom(func(a, b): return Vector2(a.c, a.r).distance_to(C) < Vector2(b.c, b.r).distance_to(C))
		var cand := lms.duplicate()
		while pick.size() < 9 and not cand.is_empty():
			var bi := 0
			var bd := -1.0
			for k in cand.size():
				var d := 1e9
				for q in pick: d = minf(d, Vector2(q.c, q.r).distance_to(Vector2(cand[k].c, cand[k].r)))
				if pick.is_empty(): d = -Vector2(cand[k].c, cand[k].r).distance_to(C)
				if d > bd: bd = d; bi = k
			pick.append(cand[bi]); cand.remove_at(bi)
	for l in pick:
		var cell := s.free_cell_near(l.c, l.r + 2, null)
		if cell < 0: continue
		shrines.append({"c": cell % WorldDef.W, "r": cell / WorldDef.W, "name": l.name, "owner": -1, "prog": 0.0, "by": -1})

func level(p: WPlayer) -> int: return lv.get(p.id, 1)
func need(l: int) -> int: return 15 + 10 * l
func role_of(p: WPlayer) -> String: return p.role if SKILLS.has(p.role) else "warrior"

# ---------------------------------------------------------------- mùa
func on_round_start() -> void:
	lv.clear(); xp.clear(); cd.clear(); buff.clear(); fx.clear()
	for sh in shrines: sh.owner = -1; sh.prog = 0.0; sh.by = -1
	for p in sim.players:
		if not SKILLS.has(p.role): p.role = "warrior" if sim.rng.randf() < 0.5 else "mage"
	# Đỉnh Anh Hùng: dọn bụi
	var m := sim.map
	var C := m.center
	var R := int(hot_r)
	for r in range(C.y - R, C.y + R + 1):
		for c in range(C.x - R, C.x + R + 1):
			if WorldMap.inside(c, r) and m.tiles[r * WorldDef.W + c] == WorldDef.BUSH and Vector2(c - C.x, r - C.y).length() <= hot_r:
				m.set_tile(c, r, WorldDef.EMPTY)
	# hộp vàng: 2% số hộp
	gold.clear()
	for i in m.tiles.size():
		if m.tiles[i] == WorldDef.BOX and sim.rng.randf() < GOLD_RATIO: gold[i] = true

func on_join(p: WPlayer) -> void:
	super.on_join(p)
	if not SKILLS.has(p.role): p.role = "warrior" if sim.rng.randf() < 0.5 else "mage"
	if rphase == "play" and play_t > SEASON / 2.0: lv[p.id] = 3

# ---------------------------------------------------------------- EXP
func gain(p: WPlayer, n: int) -> void:
	if p == null or rphase != "play" or n <= 0: return
	var mul := 1.0
	if buff.get(p.team, 0.0) > sim.time: mul += 0.5
	if Vector2(p.x, p.y).distance_to((Vector2(sim.map.center) + Vector2(0.5, 0.5)) * WorldDef.T) <= hot_r * WorldDef.T: mul *= 2.0
	var l := level(p)
	if l >= MAX_LV: return
	var x: int = xp.get(p.id, 0) + roundi(n * mul)
	while l < MAX_LV and x >= need(l):
		x -= need(l)
		l += 1
		sim.events.append({"type": "hero_up", "p": p, "lv": l})
	lv[p.id] = l
	xp[p.id] = x if l < MAX_LV else 0

func on_box(i: int, owner: int) -> void:
	var p := sim.player_by_id_fast(owner)
	if gold.has(i):
		gold.erase(i)
		gain(p, 5)
	else:
		gain(p, 1)

func on_out(p: WPlayer, killer: WPlayer) -> void:
	super.on_out(p, killer)
	if rphase != "play": return
	if killer != null and killer != p and is_enemy(killer, p):
		gain(killer, 5 + 2 * maxi(0, level(p) - level(killer)))
	if level(p) > 1:
		lv[p.id] = level(p) - 1
		sim.events.append({"type": "hero_down", "p": p, "lv": lv[p.id]})
	xp[p.id] = 0

func on_rescue(_p: WPlayer, by: WPlayer) -> void:
	gain(by, 2)

# ---------------------------------------------------------------- kỹ năng
func skill_cd(p: WPlayer, k: int) -> float:
	var l := level(p)
	var base: float = [[9.0, 18.0, 45.0], [8.0, 20.0, 50.0]][0 if role_of(p) == "warrior" else 1][k]
	return base * (1.0 - 0.04 * (l - 1))

func can_use(p: WPlayer, k: int) -> bool:
	return rphase == "play" and p.state == WPlayer.ALIVE and level(p) >= UNLOCK[k] and _cd(p)[k] <= 0.0

func _cd(p: WPlayer) -> Array:
	if not cd.has(p.id): cd[p.id] = [0.0, 0.0, 0.0]
	return cd[p.id]

func use_skill(p: WPlayer, k: int) -> bool:
	if not can_use(p, k): return false
	var l := level(p)
	var v: Vector2i = WorldSim.DIRS.get(p.dir, Vector2i(0, 1))
	var c0 := p.col(); var r0 := p.row()
	var ok := true
	if role_of(p) == "warrior":
		match k:
			0:   # Lao Tới: lướt 3–6 ô theo hướng nhìn
				var best := -1
				for s in range(1, 3 + l / 3 + 1):
					var c := c0 + v.x * s; var r := r0 + v.y * s
					if not sim.walkable(c, r, p) or sim.bombs.has(r * WorldDef.W + c): break
					best = r * WorldDef.W + c
				if best < 0: ok = false
				else:
					sim._place(p, best)
					p.invuln = maxf(p.invuln, 0.3)
					p.ai_path = PackedInt32Array()
					fx.append({"kind": "dash", "c": c0, "r": r0, "c2": best % WorldDef.W, "r2": best / WorldDef.W, "t": 0.4})
			1:   # Khiên Thép
				var t := 2.0 + 0.2 * l
				p.shield_t = t; p.invuln = maxf(p.invuln, t)
				sim.events.append({"type": "shield", "p": p})
			2:   # Chấn Động: nhốt mọi kẻ địch trong 3 ô
				var rad := 3 + l / 5
				for q: WPlayer in sim.players_near(c0, r0, rad):
					if q != p and is_enemy(p, q) and q.state == WPlayer.ALIVE and absi(q.col() - c0) + absi(q.row() - r0) <= rad: sim.trap(q, p.id)
				fx.append({"kind": "ring", "c": c0, "r": r0, "rad": rad, "t": 0.6, "col": Color(1, 0.6, 0.1)})
	else:
		match k:
			0:   # Tia Nước: tia thẳng 3–8 ô theo hướng nhìn, không cần đặt bóng
				var n := 3 + l / 2
				sim._flame(r0 * WorldDef.W + c0, "center", false, p.id)
				for s in range(1, n + 1):
					var c := c0 + v.x * s; var r := r0 + v.y * s
					if not WorldMap.inside(c, r): break
					var i := r * WorldDef.W + c
					var t := sim.map.tiles[i]
					if t == WorldDef.BOX:
						sim._break_box(c, r); on_box(i, p.id); break
					if not WorldDef.open(t): break
					sim._flame(i, p.dir, s == n, p.id)
			1:   # Băng Giá: kẻ địch trong 4 ô bị choáng
				var t2 := 1.5 + 0.1 * l
				for q: WPlayer in sim.players_near(c0, r0, 4):
					if q != p and is_enemy(p, q) and q.state == WPlayer.ALIVE and Vector2(q.col() - c0, q.row() - r0).length() <= 4.0:
						q.stun = maxf(q.stun, t2); q.ai_path = PackedInt32Array()
				fx.append({"kind": "ring", "c": c0, "r": r0, "rad": 4, "t": 0.6, "col": Color(0.5, 0.85, 1.0)})
			2:   # Mưa Bóng: tia nước trên cả vùng tròn bán kính 3–4 quanh mình (trừ ô mình đứng)
				var rad := 3 + l / 8
				for dr in range(-rad, rad + 1):
					for dc in range(-rad, rad + 1):
						if (dc == 0 and dr == 0) or dc * dc + dr * dr > rad * rad: continue
						var c := c0 + dc; var r := r0 + dr
						if not WorldMap.inside(c, r): continue
						var i := r * WorldDef.W + c
						var t := sim.map.tiles[i]
						if t == WorldDef.BOX: sim._break_box(c, r); on_box(i, p.id)
						elif WorldDef.open(t): sim._flame(i, "center", false, p.id)
				p.invuln = maxf(p.invuln, 0.6)   # không tự dính chiêu của mình
				fx.append({"kind": "ring", "c": c0, "r": r0, "rad": rad, "t": 0.6, "col": Color(0.3, 0.6, 1.0)})
	if ok:
		_cd(p)[k] = skill_cd(p, k)
		sim.events.append({"type": "hero_skill", "p": p, "k": k, "name": SKILLS[role_of(p)][k]})
	return ok

func play_tick(dt: float) -> void:
	for id in cd:
		var a: Array = cd[id]
		for k in 3: a[k] = maxf(0.0, a[k] - dt)
	for k in range(fx.size() - 1, -1, -1):
		fx[k].t -= dt
		if fx[k].t <= 0.0: fx.remove_at(k)
	for p in sim.players:
		if p.in_skill > 0:
			use_skill(p, p.in_skill - 1)
			p.in_skill = 0
	# đền thờ: chỉ một đội trong đền → tiến độ của đội đó tăng; có địch thì đứng yên
	for sh in shrines:
		var teams := {}
		for q: WPlayer in sim.players_near(sh.c, sh.r, SHRINE_R + 1):
			if q.state == WPlayer.ALIVE and absi(q.col() - sh.c) <= SHRINE_R and absi(q.row() - sh.r) <= SHRINE_R: teams[q.team] = true
		if teams.size() != 1:
			if teams.is_empty(): sh.prog = maxf(0.0, sh.prog - dt * 0.5)
			continue
		var t: int = teams.keys()[0]
		if t == sh.owner: sh.prog = 0.0; continue
		if sh.by != t: sh.by = t; sh.prog = 0.0
		sh.prog += dt
		if sh.prog >= SHRINE_T:
			sh.owner = t; sh.prog = 0.0
			buff[t] = sim.time + BUFF_T
			sim.events.append({"type": "shrine", "team": t, "name": sh.name, "who": team_label(t)})

func round_over() -> Dictionary:
	if play_t < SEASON: return {}
	var ps: Array = sim.players.duplicate()
	ps.sort_custom(func(a, b): return level(a) * 1000 + xp.get(a.id, 0) > level(b) * 1000 + xp.get(b.id, 0))
	last_top = []
	titles.clear()
	var reward := [5, 3, 1]
	for k in mini(3, ps.size()):
		last_top.append([ps[k].name, level(ps[k])])
		titles[ps[k].id] = k + 1
		ps[k].coin_s += reward[k]
	return {"winner_team": ps[0].team if not ps.is_empty() else -1, "reason": Lang.t("Season %d over") % season_no}

func on_round_end(_res: Dictionary) -> void:
	season_no += 1

# ---------------------------------------------------------------- máy
func ai_think(p: WPlayer, _here: int, _danger: Dictionary) -> bool:
	if rphase != "play" or p.state != WPlayer.ALIVE: return false
	var near: WPlayer = null
	var nd := 1e9
	for q: WPlayer in sim.players_near(p.col(), p.row(), 6):
		if q == p or not is_enemy(p, q) or q.state != WPlayer.ALIVE: continue
		var d := float(absi(q.col() - p.col()) + absi(q.row() - p.row()))
		if d < nd: nd = d; near = q
	if near == null: return false
	if role_of(p) == "warrior":
		if nd <= 3 and can_use(p, 2): return use_skill(p, 2)
		if nd <= 2 and can_use(p, 1) and sim._danger_at(p.col(), p.row()) < 1.5: return use_skill(p, 1)
		if can_use(p, 0) and nd >= 3 and (near.col() == p.col() or near.row() == p.row()):
			p.dir = ("right" if near.col() > p.col() else "left") if near.row() == p.row() else ("down" if near.row() > p.row() else "up")
			return use_skill(p, 0)
	else:
		if nd <= 3 and can_use(p, 2) and sim.rng.randf() < 0.5: return use_skill(p, 2)
		if nd <= 4 and can_use(p, 1): use_skill(p, 1); return false
		if can_use(p, 0) and (near.col() == p.col() or near.row() == p.row()) and nd <= 3 + level(p) / 2:
			p.dir = ("right" if near.col() > p.col() else "left") if near.row() == p.row() else ("down" if near.row() > p.row() else "up")
			return use_skill(p, 0)
	return false

## rảnh: đền chưa phải của đội mình gần nhất (30% máy), không thì mặc định (đi săn)
func ai_goal(p: WPlayer) -> Vector2:
	if rphase != "play" or p.id % 10 >= 3: return Vector2.INF
	var best := Vector2.INF
	var bd := 1e18
	for sh in shrines:
		if sh.owner == p.team: continue
		var d := Vector2(sh.c - p.col(), sh.r - p.row()).length_squared()
		if d < bd: bd = d; best = Vector2(sh.c, sh.r)
	return best

# ---------------------------------------------------------------- HUD + vẽ
func board_score(p: WPlayer) -> int: return level(p)

func hud_status(me: WPlayer) -> String:
	var l := level(me)
	var s := Lang.t("Season %d • %s Lv.%d") % [season_no, "⚔️" if role_of(me) == "warrior" else "🔮", l]
	s += (" • EXP %d/%d" % [xp.get(me.id, 0), need(l)]) if l < MAX_LV else " • MAX"
	if buff.get(me.team, 0.0) > sim.time: s += Lang.t(" • ⛩ +50%% EXP %ds") % ceili(buff[me.team] - sim.time)
	if rphase == "play":
		var left := maxi(0, int(SEASON - play_t))
		s += Lang.t(" • %d:%02d left") % [left / 60, left % 60]
	return s

func hud_center(me: WPlayer) -> String:
	if rphase == "prep":
		return Lang.t("SEASON %d\nStarts in %d") % [season_no, ceili(rt)] + "\n" + Lang.t("Role: %s • E / R (Lv.4) / T (Lv.8)") % Lang.t("⚔️ Warrior" if role_of(me) == "warrior" else "🔮 Mage")
	if rphase == "result":
		var lines := [Lang.t("SEASON %d HEROES") % (season_no - 1)]
		var medals := ["🥇", "🥈", "🥉"]
		for k in last_top.size(): lines.append("%s %s — Lv.%d" % [medals[k], last_top[k][0], last_top[k][1]])
		lines.append(Lang.t("New season in %d — everyone back to Lv.1") % ceili(rt))
		return "\n".join(lines)
	return ""

## thanh kỹ năng (vẽ trên HUD bởi world_screen): [{key, name, cd, max, locked, lv}]
func skill_bar(me: WPlayer) -> Array:
	var out: Array = []
	var keys := ["E", "R", "T"]
	for k in 3:
		out.append({"key": keys[k], "name": Lang.t(SKILLS[role_of(me)][k]), "cd": _cd(me)[k], "max": skill_cd(me, k), "locked": level(me) < UNLOCK[k], "lv": UNLOCK[k]})
	return out

func draw_player_extra(ci: CanvasItem, p: WPlayer, pp: Vector2, _now: float, font: Font) -> void:
	if p.state == WPlayer.DEAD: return
	var s := "Lv.%d" % level(p)
	if titles.has(p.id): s = ["🥇", "🥈", "🥉"][titles[p.id] - 1] + s
	var fp := pp + Vector2(-20, -68)
	var col := Color("#fde047") if level(p) >= 8 else (Color("#86efac") if level(p) >= 4 else Color.WHITE)
	ci.draw_string_outline(font, fp, s, HORIZONTAL_ALIGNMENT_CENTER, 40, 13, 4, Color(0, 0, 0, 0.9))
	ci.draw_string(font, fp, s, HORIZONTAL_ALIGNMENT_CENTER, 40, 13, col)

func _team_color(t: int) -> Color:
	return Color.from_hsv(fmod(t * 0.137, 1.0), 0.75, 1.0)

func draw_world(ci: CanvasItem, view: Rect2i, now: float) -> void:
	var T := WorldDef.T
	var vr := Rect2(view.position * T, view.size * T).grow(T * 4)
	# hộp vàng
	for r in range(maxi(0, view.position.y), mini(WorldDef.H - 1, view.end.y) + 1):
		for c in range(maxi(0, view.position.x), mini(WorldDef.W - 1, view.end.x) + 1):
			var i := r * WorldDef.W + c
			if not gold.has(i): continue
			if sim.map.tiles[i] != WorldDef.BOX: gold.erase(i); continue
			var rc := Rect2(c * T, r * T - 8, T, T)
			ci.draw_rect(rc, Color(1, 0.8, 0.1, 0.45 + 0.15 * sin(now / 200.0 + c)))
			ci.draw_rect(rc, Color(1, 0.85, 0.2), false, 3.0)
	for sh in shrines:
		var rc := Rect2((sh.c - SHRINE_R) * T, (sh.r - SHRINE_R) * T, (SHRINE_R * 2 + 1) * T, (SHRINE_R * 2 + 1) * T)
		if not vr.intersects(rc): continue
		var col := _team_color(sh.owner) if sh.owner >= 0 else Color(0.85, 0.75, 1.0)
		ci.draw_rect(rc, Color(col.r, col.g, col.b, 0.14))
		ci.draw_rect(rc, Color(col.r, col.g, col.b, 0.9), false, 3.0)
		var font := ThemeDB.fallback_font
		var np := Vector2(rc.position.x - 20, rc.position.y - 22)
		var label := "⛩ " + String(sh.name)
		ci.draw_string_outline(font, np, label, HORIZONTAL_ALIGNMENT_CENTER, rc.size.x + 40, 15, 5, Color(0, 0, 0, 0.9))
		ci.draw_string(font, np, label, HORIZONTAL_ALIGNMENT_CENTER, rc.size.x + 40, 15, Color.WHITE)
		if sh.prog > 0.0:
			var bar := Rect2(rc.position.x, rc.position.y - 14, rc.size.x, 8)
			ci.draw_rect(bar.grow(2), Color(0, 0, 0, 0.7))
			ci.draw_rect(Rect2(bar.position, Vector2(bar.size.x * sh.prog / SHRINE_T, bar.size.y)), _team_color(sh.by))
	var C := (Vector2(sim.map.center) + Vector2(0.5, 0.5)) * T
	if vr.grow(hot_r * T).has_point(C):
		ci.draw_arc(C, hot_r * T, 0, TAU, 96, Color(1, 0.85, 0.2, 0.75), 4.0)
	for f in fx:
		var a: float = clampf(f.t / 0.6, 0.0, 1.0)
		if f.kind == "ring":
			var cc := Vector2(f.c + 0.5, f.r + 0.5) * T
			var col2: Color = f.col
			ci.draw_arc(cc, (f.rad + 0.5) * T * (1.2 - a * 0.4), 0, TAU, 48, Color(col2.r, col2.g, col2.b, a), 6.0)
		elif f.kind == "dash":
			ci.draw_line(Vector2(f.c + 0.5, f.r + 0.5) * T, Vector2(f.c2 + 0.5, f.r2 + 0.5) * T, Color(1, 1, 1, a), 10.0)

func draw_minimap(ci: CanvasItem, k: Vector2, big: bool) -> void:
	var s := 2.0 if big else 1.0
	ci.draw_arc((Vector2(sim.map.center) + Vector2(0.5, 0.5)) * k, hot_r * k.x, 0, TAU, 48, Color(1, 0.85, 0.2, 0.9), 1.0 * s)
	for sh in shrines:
		var col := _team_color(sh.owner) if sh.owner >= 0 else Color(0.85, 0.75, 1.0)
		var pos := Vector2(sh.c, sh.r) * k
		ci.draw_rect(Rect2(pos - Vector2(3.5, 3.5) * s, Vector2(7, 7) * s), Color.BLACK)
		ci.draw_rect(Rect2(pos - Vector2(2.5, 2.5) * s, Vector2(5, 5) * s), col)
