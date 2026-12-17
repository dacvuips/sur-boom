class_name SuperMode
extends RoundMode
## SIÊU CẤP — CHIẾN TUYẾN HAI PHE (Đại Chiến, docs/WORLD_MODES_PLAN.md mục 1). Mỗi "vòng" của khung = 1 HIỆP.
## - 2 phe ĐỎ / XANH (đội chia ngẫu nhiên, cân bằng số người). Căn cứ: Bản đồ 1 Rừng Nhà Cây ↔ Sa Mạc Kim Tự Tháp,
##   Bản đồ 2 Phố Neon ↔ Mỏ Pha Lê. Căn cứ bán kính 12 ô: người phe địch bước vào bị đẩy ra.
## - 3 cờ ở chiến tuyến (Bản đồ 1: Lâu Đài – Đài phun nước – Vườn Anh Đào • Bản đồ 2: Cây Thông – Tháp Đồng Hồ – Kho Thóc).
##   Vùng cờ 5×5: phe đông người trong vùng hơn kéo thanh chiếm về phía mình; đầy thanh = chiếm cờ.
## - Điểm hiệp: hạ 1 người +1, giữ mỗi cờ +1 mỗi 5 giây. Hiệp hết khi một phe đủ 150 điểm hoặc hết 5 phút.
## - Vỡ bóng hồi sinh sau 5 giây cạnh đồng đội (không còn ai: về căn cứ).
## - Thắng 2 hiệp = thắng TRẬN: phe thắng +RP, phe thua −RP (dao động theo đóng góp). Giữa các hiệp đổi căn cứ;
##   hết trận chia lại phe rồi đấu trận mới. Không bao giờ dừng.

const ROUND := 300.0
const GOAL := 150
const RESPAWN_S := 5.0
const BASE_R := 12.0
const FLAG_R := 2
const CAP_SPEED := 18.0       # %/giây cho mỗi người hơn
const HOLD_EVERY := 5.0
const RP_WIN := 25
const RP_LOSE := 15
const COLORS := [Color("#ef4444"), Color("#3b82f6")]
const NAMES := ["Red", "Blue"]
const ICONS := ["🔴", "🔵"]
const BASE_BIOMES := [["forest", "desert"], ["city", "mine"]]
const FLAG_BIOMES := [["castle", "", "sakura"], ["festive", "", "farm"]]   # "" = tâm bản đồ

var faction := {}             # đội -> 0 (Đỏ) / 1 (Xanh)
var bases: Array = []         # [Vector2i, Vector2i]
var base_names: Array = []
var flags: Array = []         # [{c, r, name, cap (-100 Đỏ .. 100 Xanh), owner -1/0/1, hold_t}]
var pts := [0, 0]             # điểm hiệp
var sets := [0, 0]            # số hiệp thắng trong trận
var match_no := 1
var match_over := false
var contrib := {}             # id -> điểm đóng góp trong trận (hạ gục, cứu, giữ cờ)
var last_match: Dictionary = {}

func id() -> String: return "super"
func title() -> String: return Lang.t("SUPER WAR")
func result_time() -> float: return 15.0 if match_over else RESULT
func respawn_delay(_p: WPlayer) -> float: return RESPAWN_S if rphase == "play" else -1.0

func setup(s: WorldSim) -> void:
	super.setup(s)
	var m := s.map
	for b in BASE_BIOMES[m.layout]:
		var lm := _landmark(b)
		bases.append(Vector2i(lm.c, lm.r)); base_names.append(lm.name)
	for b in FLAG_BIOMES[m.layout]:
		var lm := _landmark(b) if b != "" else {"c": m.center.x, "r": m.center.y, "name": _center_name()}
		var cell := s.free_cell_near(lm.c, lm.r, null)
		if cell >= 0: lm = {"c": cell % WorldDef.W, "r": cell / WorldDef.W, "name": lm.name}
		flags.append({"c": lm.c, "r": lm.r, "name": lm.name, "cap": 0.0, "owner": -1, "hold_t": 0.0})

func _center_name() -> String:
	var best := ""
	var bd := 1e9
	for l in sim.map.landmarks:
		var d := Vector2(l.c, l.r).distance_to(Vector2(sim.map.center))
		if d < bd: bd = d; best = l.name
	return best

## công trình trong vùng (theo id vùng); không có thì ô trống gần tâm vùng
func _landmark(biome_id: String) -> Dictionary:
	var m := sim.map
	var bl: Array = WorldDef.biomes(m.layout)
	for l in m.landmarks:
		if WorldMap.inside(l.c, l.r) and bl[m.biome[l.r * WorldDef.W + l.c]].id == biome_id: return l
	for b in bl:
		if b.id == biome_id and b.has("cx"):
			var cell := sim.free_cell_near(int(b.cx * WorldDef.W), int(b.cy * WorldDef.H), null)
			if cell >= 0: return {"c": cell % WorldDef.W, "r": cell / WorldDef.W, "name": b.name}
	return {"c": m.center.x, "r": m.center.y, "name": ""}

func fac(p: WPlayer) -> int: return faction.get(p.team, 0)
func is_enemy(a: WPlayer, b: WPlayer) -> bool: return a != b and fac(a) != fac(b)
## hiệp chẵn đổi căn cứ
func base_of(f: int) -> Vector2i: return bases[(f + round_no - 1) % 2]
func base_name_of(f: int) -> String: return base_names[(f + round_no - 1) % 2]

# ---------------------------------------------------------------- chia phe
func _assign() -> void:
	var teams := {}
	for p in sim.players: teams[p.team] = teams.get(p.team, 0) + 1
	var order := teams.keys()
	order.shuffle()
	order.sort_custom(func(a, b): return teams[a] > teams[b])
	var cnt := [0, 0]
	faction.clear()
	for t in order:
		var f := 0 if cnt[0] < cnt[1] else (1 if cnt[1] < cnt[0] else sim.rng.randi_range(0, 1))
		faction[t] = f
		cnt[f] += teams[t]

func _counts() -> Array:
	var cnt := [0, 0]
	for p in sim.players:
		if faction.has(p.team): cnt[faction[p.team]] += 1
	return cnt

func on_join(p: WPlayer) -> void:
	if not faction.has(p.team):
		var c := _counts()
		faction[p.team] = 0 if c[0] <= c[1] else 1
	super.on_join(p)

# ---------------------------------------------------------------- hiệp
func on_round_start() -> void:
	if match_over or faction.is_empty():   # trận mới: chia lại phe
		match_over = false
		sets = [0, 0]
		contrib.clear()
		_assign()
	pts = [0, 0]
	for f in flags: f.cap = 0.0; f.owner = -1; f.hold_t = 0.0
	var teams := {}
	for p in sim.players:
		if not teams.has(p.team): teams[p.team] = []
		teams[p.team].append(p)
	for t in teams:
		var b := base_of(faction[t])
		var a := sim.rng.randf() * TAU
		var d := sim.rng.randf_range(2.0, 8.0)
		for p: WPlayer in teams[t]:
			var cell := sim.free_cell_near(b.x + int(cos(a) * d), b.y + int(sin(a) * d), p)
			if cell < 0: cell = sim.free_cell_near(b.x, b.y, p)
			if cell >= 0: sim._place(p, cell)
			p.invuln = rt + 0.5

func respawn_cell(p: WPlayer) -> int:
	for q in sim.players:
		if q != p and q.team == p.team and q.state == WPlayer.ALIVE:
			var c := sim.free_cell_near(q.col(), q.row(), p)
			if c >= 0: return c
	var b := base_of(fac(p))
	var c2 := sim.free_cell_near(b.x, b.y, p)
	return c2 if c2 >= 0 else super.respawn_cell(p)

func on_out(p: WPlayer, killer: WPlayer) -> void:
	super.on_out(p, killer)
	if rphase == "play" and killer != null and killer != p and is_enemy(killer, p):
		pts[fac(killer)] += 1
		contrib[killer.id] = contrib.get(killer.id, 0) + 2

func on_rescue(_p: WPlayer, by: WPlayer) -> void:
	contrib[by.id] = contrib.get(by.id, 0) + 1

func play_tick(dt: float) -> void:
	var T := WorldDef.T
	# căn cứ: người phe địch bị đẩy ra ngoài
	for p in sim.players:
		if p.state != WPlayer.ALIVE: continue
		var eb := base_of(1 - fac(p))
		var v := Vector2(p.x, p.y) / T - (Vector2(eb) + Vector2(0.5, 0.5))
		if v.length() < BASE_R:
			var out := Vector2(eb) + v.normalized() * (BASE_R + 1.5) if v.length() > 0.1 else Vector2(eb) + Vector2(BASE_R + 1.5, 0)
			var cell := sim.free_cell_near(int(out.x), int(out.y), p)
			if cell >= 0:
				sim._place(p, cell); p.invuln = 0.0
				sim.events.append({"type": "pushed", "p": p})
	# cờ
	for f in flags:
		var n := [0, 0]
		for p: WPlayer in sim.players_near(f.c, f.r, FLAG_R + 1):
			if p.state == WPlayer.ALIVE and absi(p.col() - f.c) <= FLAG_R and absi(p.row() - f.r) <= FLAG_R: n[fac(p)] += 1
		var diff: int = n[1] - n[0]
		if diff != 0:
			var before: int = f.owner
			f.cap = clampf(f.cap + diff * CAP_SPEED * dt, -100.0, 100.0)
			if f.cap <= -100.0: f.owner = 0
			elif f.cap >= 100.0: f.owner = 1
			elif (f.owner == 0 and f.cap > 0.0) or (f.owner == 1 and f.cap < 0.0): f.owner = -1
			if f.owner != before and f.owner >= 0:
				sim.events.append({"type": "flag", "name": f.name, "side": f.owner})
				for p: WPlayer in sim.players_near(f.c, f.r, FLAG_R + 1):
					if fac(p) == f.owner and p.state == WPlayer.ALIVE: contrib[p.id] = contrib.get(p.id, 0) + 3
		if f.owner >= 0:
			f.hold_t += dt
			if f.hold_t >= HOLD_EVERY:
				f.hold_t -= HOLD_EVERY
				pts[f.owner] += 1

func round_over() -> Dictionary:
	var w := -1
	if pts[0] >= GOAL or pts[1] >= GOAL: w = 0 if pts[0] >= pts[1] else 1
	elif play_t >= ROUND: w = 0 if pts[0] > pts[1] else (1 if pts[1] > pts[0] else -2)
	if w == -1: return {}
	if w == -2:   # hoà điểm: phe giữ nhiều cờ hơn thắng, vẫn hoà thì Đỏ/Xanh ngẫu nhiên
		var held := [0, 0]
		for f in flags:
			if f.owner >= 0: held[f.owner] += 1
		w = 0 if held[0] > held[1] else (1 if held[1] > held[0] else sim.rng.randi_range(0, 1))
	return {"winner_team": -1, "side": w, "reason": Lang.t("%s %d – %d %s") % [ICONS[0], pts[0], pts[1], ICONS[1]]}

func on_round_end(res: Dictionary) -> void:
	var w: int = res.side
	sets[w] += 1
	if sets[w] >= 2:
		match_over = true
		last_match = {"side": w, "sets": sets.duplicate(), "match": match_no}
		match_no += 1
		for p in sim.players:
			var c: int = contrib.get(p.id, 0)
			var bonus := mini(10, c / 3)
			var d := (RP_WIN + bonus) if fac(p) == w else -maxi(5, RP_LOSE - bonus)
			if fac(p) == w: p.coin_s += 2
			sim.events.append({"type": "rp", "p": p, "delta": d, "win": fac(p) == w})
	rt = result_time()

# ---------------------------------------------------------------- máy
func ai_goal(p: WPlayer) -> Vector2:
	if rphase != "play": return Vector2.INF
	if p.id % 5 >= 3: return Vector2.INF   # 40% săn địch (mặc định: kẻ địch gần nhất)
	var f := fac(p)
	var best: Dictionary = {}
	var bd := 1e18
	for fl in flags:
		var want: bool = fl.owner != f or (fl.owner == f and absf(fl.cap) < 100.0)
		var d := Vector2(fl.c - p.col(), fl.r - p.row()).length_squared()
		if not want: d *= 6.0   # cờ phe mình giữ chắc: ít ưu tiên (vẫn có người canh)
		if d < bd: bd = d; best = fl
	if best.is_empty(): return Vector2.INF
	return Vector2(best.c + sim.rng.randi_range(-FLAG_R, FLAG_R), best.r + sim.rng.randi_range(-FLAG_R, FLAG_R))

## đang đứng trong vùng cờ chưa chiếm xong → đứng lại giữ (vẫn đặt bóng nếu địch thẳng hàng: AI chung lo)
func ai_think(p: WPlayer, _here: int, _danger: Dictionary) -> bool:
	if rphase != "play" or p.id % 5 >= 3: return false
	for fl in flags:
		if absi(p.col() - fl.c) <= FLAG_R and absi(p.row() - fl.r) <= FLAG_R:
			var mine: bool = (fac(p) == 0 and fl.cap <= -100.0) or (fac(p) == 1 and fl.cap >= 100.0)
			if not mine and sim.rng.randf() < 0.7:
				p.ai_path = PackedInt32Array(); p.ai_mode = "hold"
				return true
	return false

# ---------------------------------------------------------------- HUD + vẽ
func hud_status(me: WPlayer) -> String:
	var flag_s := ""
	for f in flags: flag_s += ICONS[f.owner] if f.owner >= 0 else "⚪"
	var s := Lang.t("Match %d • Round %d • %s %d – %d %s (goal %d) • Sets %d–%d • Flags %s") % [match_no, sets[0] + sets[1] + (1 if rphase != "result" else 0), ICONS[0], pts[0], pts[1], ICONS[1], GOAL, sets[0], sets[1], flag_s]
	if rphase == "play":
		var left := maxi(0, int(ROUND - play_t))
		s += Lang.t(" • %d:%02d left") % [left / 60, left % 60]
	return s

func hud_center(me: WPlayer) -> String:
	var f := fac(me)
	if rphase == "prep":
		return Lang.t("SET %d\nStarts in %d") % [sets[0] + sets[1] + 1, ceili(rt)] + "\n" + Lang.t("You are %s %s • Base: %s") % [ICONS[f], Lang.t(NAMES[f]), base_name_of(f)]
	if rphase == "result":
		var w: int = last_result.get("side", 0)
		var head := Lang.t("%s %s WINS THE ROUND!") % [ICONS[w], Lang.t(NAMES[w]).to_upper()]
		if match_over:
			var mw: int = last_match.side
			head = (Lang.t("YOUR SIDE WINS THE MATCH %d–%d! 🏆") if mw == f else Lang.t("%s %s WINS THE MATCH %d–%d")) % ([last_match.sets[mw], last_match.sets[1 - mw]] if mw == f else [ICONS[mw], Lang.t(NAMES[mw]).to_upper(), last_match.sets[mw], last_match.sets[1 - mw]])
			return "%s\n%s\n%s" % [head, String(last_result.get("reason", "")), Lang.t("New match in %d — sides reshuffled") % ceili(rt)]
		return "%s\n%s\n%s" % [head, String(last_result.get("reason", "")), Lang.t("Next round in %d — bases swap") % ceili(rt)]
	return ""

func dot_color(_viewer: WPlayer, p: WPlayer) -> Color: return COLORS[fac(p)]

func draw_player_extra(ci: CanvasItem, p: WPlayer, pp: Vector2, _now: float, _font: Font) -> void:
	if p.state == WPlayer.DEAD: return
	var col: Color = COLORS[fac(p)]
	ci.draw_arc(pp + Vector2(0, 14), 15, 0, TAU, 20, Color(col.r, col.g, col.b, 0.9), 3.0)

func _flag_color(f: Dictionary) -> Color:
	return COLORS[f.owner] if f.owner >= 0 else Color(0.9, 0.9, 0.9)

func draw_world(ci: CanvasItem, view: Rect2i, now: float) -> void:
	var T := WorldDef.T
	var vr := Rect2(view.position * T, view.size * T).grow(T * 14)
	for k in 2:
		var b := base_of(k)
		var c := (Vector2(b) + Vector2(0.5, 0.5)) * T
		if not vr.has_point(c): continue
		var col: Color = COLORS[k]
		ci.draw_circle(c, BASE_R * T, Color(col.r, col.g, col.b, 0.10))
		ci.draw_arc(c, BASE_R * T, 0, TAU, 96, Color(col.r, col.g, col.b, 0.8), 4.0)
	for f in flags:
		var c := Vector2(f.c + 0.5, f.r + 0.5) * T
		if not vr.has_point(c): continue
		var col := _flag_color(f)
		var zone := Rect2((f.c - FLAG_R) * T, (f.r - FLAG_R) * T, (FLAG_R * 2 + 1) * T, (FLAG_R * 2 + 1) * T)
		ci.draw_rect(zone, Color(col.r, col.g, col.b, 0.16 + 0.06 * sin(now / 250.0)))
		ci.draw_rect(zone, Color(col.r, col.g, col.b, 0.9), false, 3.0)
		# cột cờ + lá cờ (đặt ở góc trên-trái vùng cờ cho khỏi bị người đứng che)
		var base := c + Vector2(-T * 1.6, -T * 0.4)
		ci.draw_line(base + Vector2(0, 8), base + Vector2(0, -78), Color("#374151"), 5.0)
		ci.draw_circle(base + Vector2(0, -80), 5, Color("#fbbf24"))
		var wave := sin(now / 180.0) * 4.0
		ci.draw_colored_polygon(PackedVector2Array([base + Vector2(3, -76), base + Vector2(46, -64 + wave), base + Vector2(3, -50)]), col)
		ci.draw_polyline(PackedVector2Array([base + Vector2(3, -76), base + Vector2(46, -64 + wave), base + Vector2(3, -50)]), Color(0, 0, 0, 0.6), 2.0)
		# thanh chiếm: trái Đỏ, phải Xanh
		var bar := Rect2(c + Vector2(-70, -(FLAG_R + 0.5) * T - 26), Vector2(140, 14))
		ci.draw_rect(bar.grow(3), Color(0, 0, 0, 0.75))
		ci.draw_rect(bar, Color(0.25, 0.25, 0.3))
		var mid := bar.position.x + bar.size.x / 2
		var w: float = f.cap / 100.0 * bar.size.x / 2
		if w < 0.0: ci.draw_rect(Rect2(mid + w, bar.position.y, -w, bar.size.y), COLORS[0])
		elif w > 0.0: ci.draw_rect(Rect2(mid, bar.position.y, w, bar.size.y), COLORS[1])
		ci.draw_line(Vector2(mid, bar.position.y - 3), Vector2(mid, bar.end.y + 3), Color.WHITE, 2.0)
		var font := ThemeDB.fallback_font
		var np := Vector2(bar.position.x, bar.position.y - 8)
		ci.draw_string_outline(font, np, "⚑ " + String(f.name), HORIZONTAL_ALIGNMENT_CENTER, bar.size.x, 16, 5, Color(0, 0, 0, 0.9))
		ci.draw_string(font, np, "⚑ " + String(f.name), HORIZONTAL_ALIGNMENT_CENTER, bar.size.x, 16, Color.WHITE)

func draw_minimap(ci: CanvasItem, k: Vector2, big: bool) -> void:
	var s := 2.0 if big else 1.0
	for i in 2:
		var b := base_of(i)
		ci.draw_arc((Vector2(b) + Vector2(0.5, 0.5)) * k, BASE_R * k.x, 0, TAU, 32, COLORS[i], 1.5 * s)
	for f in flags:
		var pos := Vector2(f.c, f.r) * k
		ci.draw_rect(Rect2(pos - Vector2(4, 4) * s, Vector2(8, 8) * s), Color.BLACK)
		ci.draw_rect(Rect2(pos - Vector2(3, 3) * s, Vector2(6, 6) * s), _flag_color(f))
