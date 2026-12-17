class_name VipMode
extends RoundMode
## BẢO VỆ VIP — 4 ĐỘI TRƯỞNG (Đại Chiến, docs/WORLD_MODES_PLAN.md mục 5). Vòng tới khi còn 1 VIP, tối đa 8 phút.
## - 4 phe (chia như Tô Màu Sàn: ngẫu nhiên, cân bằng số người). Mỗi phe 1 Đội Trưởng (VIP): có vương miện, hiện trên
##   bản đồ nhỏ cho mọi người, thêm 1 khiên, chạy chậm 10%. Ưu tiên người thật; không ai làm VIP 2 vòng liền.
## - 4 pháo đài ở 4 căn cứ (giống Tô Màu Sàn): tường hộp vuông cạnh 17 ô, 3 cổng (cạnh quay ra ngoài kín).
##   Tường bị phá mọc lại sau 60 giây. Vòng sau xoay pháo đài theo chiều kim đồng hồ.
## - Trạm hồi khiên ở tâm (Bản đồ 1: Đài phun nước • Bản đồ 2: Tháp Đồng Hồ): VIP đứng 10 giây → +1 khiên.
## - Lính vỡ bóng hồi sinh sau 3,5 giây cạnh VIP phe mình. VIP vỡ bóng → CẢ PHE BỊ LOẠI (thành người xem).
## - Còn 1 VIP → phe đó thắng. Hết 8 phút: phe hạ nhiều VIP nhất thắng, hoà → nhiều hạ gục hơn.
## - Thưởng: hạ VIP +5 xu bạc • VIP sống sót tới cuối: "Đội Trưởng Thép" +3 • cả phe thắng +2.

const ROUND := 480.0
const RESPAWN_V := 3.5
const FORT := 8               # nửa cạnh pháo đài (tường ở vòng cách tâm 8 ô)
const GATE := 1               # cổng rộng 3 ô
const WALL_REGROW := 60.0
const STATION_R := 3
const STATION_T := 10.0
const VIP_SLOW := 0.9
const COLORS := [Color("#ef4444"), Color("#3b82f6"), Color("#22c55e"), Color("#facc15")]
const NAMES := ["Red", "Blue", "Green", "Yellow"]
const ICONS := ["🔴", "🔵", "🟢", "🟡"]
const BASE_BIOMES := [["snow", "volcano", "pirate", "tech"], ["festive", "mine", "farm", "city"]]

var faction := {}             # đội -> phe 0..3
var bases: Array = []
var base_names: Array = []
var vip := [-1, -1, -1, -1]   # phe -> id VIP
var last_vip := {}            # id -> true: vòng trước đã làm VIP
var out_f := [false, false, false, false]   # phe đã bị loại
var vip_kills := [0, 0, 0, 0]
var kills_f := [0, 0, 0, 0]
var wall_cells: Array = []    # ô tường pháo đài (vòng hiện tại)
var _wall_broken := {}        # ô tường -> giây vỡ
var _station_t := {}          # id VIP -> giây đứng trong trạm
var station := Vector2i.ZERO
var last_res_info := {}

func id() -> String: return "vip"
func title() -> String: return Lang.t("PROTECT THE CAPTAIN")

func setup(s: WorldSim) -> void:
	super.setup(s)
	var m := s.map
	var bl: Array = WorldDef.biomes(m.layout)
	for want in BASE_BIOMES[m.layout]:
		var pos := Vector2i(-1, -1)
		var nm := ""
		for l in m.landmarks:
			if WorldMap.inside(l.c, l.r) and bl[m.biome[l.r * WorldDef.W + l.c]].id == want: pos = Vector2i(l.c, l.r); nm = l.name; break
		if pos.x < 0:
			for b in bl:
				if b.id == want and b.has("cx"):
					nm = b.name
					var cell := s.free_cell_near(int(b.cx * WorldDef.W), int(b.cy * WorldDef.H), null)
					if cell >= 0: pos = Vector2i(cell % WorldDef.W, cell / WorldDef.W)
		if pos.x < 0: pos = m.center
		bases.append(pos); base_names.append(nm)
	# trạm hồi khiên: công trình gần tâm nhất
	station = m.center
	var bd := 1e9
	for l in m.landmarks:
		var d := Vector2(l.c, l.r).distance_to(Vector2(m.center))
		if d < bd: bd = d; station = Vector2i(l.c, l.r)
	var sc := s.free_cell_near(station.x, station.y + 2, null)
	if sc >= 0: station = Vector2i(sc % WorldDef.W, sc / WorldDef.W)

func fac(p: WPlayer) -> int: return faction.get(p.team, 0)
func is_enemy(a: WPlayer, b: WPlayer) -> bool: return a != b and fac(a) != fac(b)
func base_of(f: int) -> Vector2i: return bases[(f + round_no - 1) % bases.size()]
func is_vip(p: WPlayer) -> bool: return vip[fac(p)] == p.id
func vip_of(f: int) -> WPlayer: return sim.player_by_id_fast(vip[f]) if vip[f] >= 0 else null
func alive_factions() -> Array:
	var out: Array = []
	for f in 4:
		if not out_f[f] and vip[f] >= 0: out.append(f)
	return out

# ---------------------------------------------------------------- chia phe (giống Tô Màu Sàn)
func _assign() -> void:
	var teams := {}
	for p in sim.players: teams[p.team] = teams.get(p.team, 0) + 1
	var order := teams.keys()
	order.shuffle()
	order.sort_custom(func(a, b): return teams[a] > teams[b])
	var cnt := [0, 0, 0, 0]
	faction.clear()
	for t in order:
		var f := _least(cnt)
		faction[t] = f
		cnt[f] += teams[t]

func _least(cnt: Array) -> int:
	var low := 1 << 30
	var opts: Array = []
	for f in 4:
		if out_f[f] and rphase == "play": continue
		if cnt[f] < low: low = cnt[f]; opts = [f]
		elif cnt[f] == low: opts.append(f)
	if opts.is_empty(): return 0
	return opts[sim.rng.randi_range(0, opts.size() - 1)]

func _counts() -> Array:
	var cnt := [0, 0, 0, 0]
	for p in sim.players:
		if faction.has(p.team): cnt[faction[p.team]] += 1
	return cnt

func late_join_ok() -> bool: return true
func on_join(p: WPlayer) -> void:
	if not faction.has(p.team): faction[p.team] = _least(_counts())
	super.on_join(p)
	var f := fac(p)
	if rphase == "play" and out_f[f]: _spectate(p)   # phe đã bị loại: xem tới vòng sau
	elif rphase == "play" and vip[f] < 0: _make_vip(p)

# ---------------------------------------------------------------- vòng
func on_round_start() -> void:
	out_f = [false, false, false, false]
	vip_kills = [0, 0, 0, 0]; kills_f = [0, 0, 0, 0]
	_station_t.clear(); _wall_broken.clear()
	for p in sim.players: p.speed_mul = 1.0
	_assign()
	_build_forts()
	var teams := {}
	for p in sim.players:
		if not teams.has(p.team): teams[p.team] = []
		teams[p.team].append(p)
	for t in teams:
		var b := base_of(faction[t])
		for p: WPlayer in teams[t]:
			var cell := sim.free_cell_near(b.x + sim.rng.randi_range(-4, 4), b.y + sim.rng.randi_range(-4, 4), p)
			if cell < 0: cell = sim.free_cell_near(b.x, b.y, p)
			if cell >= 0: sim._place(p, cell)
			p.invuln = rt + 0.5
	# chọn VIP: người thật trước, không ai làm 2 vòng liền
	var prev := last_vip.duplicate()
	last_vip.clear()
	vip = [-1, -1, -1, -1]
	for f in 4:
		var humans: Array = []
		var others: Array = []
		for p in sim.players:
			if fac(p) != f or prev.has(p.id): continue
			if not p.bot: humans.append(p)
			else: others.append(p)
		var pool: Array = humans if not humans.is_empty() else others
		if pool.is_empty():
			for p in sim.players:
				if fac(p) == f: pool.append(p)
		if not pool.is_empty(): _make_vip(pool[sim.rng.randi_range(0, pool.size() - 1)])

func _make_vip(p: WPlayer) -> void:
	var f := fac(p)
	vip[f] = p.id
	last_vip[p.id] = true
	p.shields = mini(4, p.shields + 1)
	p.speed_mul = VIP_SLOW
	sim.events.append({"type": "vip_new", "p": p, "f": f})

## tường hộp vòng vuông quanh mỗi căn cứ; 3 cổng ở 3 cạnh, cạnh quay ra mép bản đồ (xa tâm nhất) kín
func _build_forts() -> void:
	wall_cells.clear()
	var m := sim.map
	var C := Vector2(m.center)
	for f in 4:
		var b := base_of(f)
		var out := Vector2(b) - C
		var closed := ""   # cạnh kín
		if absf(out.x) > absf(out.y): closed = "E" if out.x > 0 else "W"
		else: closed = "S" if out.y > 0 else "N"
		for k in range(-FORT, FORT + 1):
			for side in ["N", "S", "W", "E"]:
				var c := b.x + (k if side in ["N", "S"] else (-FORT if side == "W" else FORT))
				var r := b.y + (k if side in ["W", "E"] else (-FORT if side == "N" else FORT))
				if side in ["W", "E"] and absi(k) == FORT: continue   # góc đã có ở N/S
				if side != closed and absi(k) <= GATE: continue       # cổng
				if not WorldMap.inside(c, r): continue
				var t := m.tiles[r * WorldDef.W + c]
				if t == WorldDef.EMPTY or t == WorldDef.BOX:
					m.set_tile(c, r, WorldDef.BOX)
					wall_cells.append(r * WorldDef.W + c)

func respawn_cell(p: WPlayer) -> int:
	var v := vip_of(fac(p))
	if v != null and v != p and v.state != WPlayer.DEAD:
		var c := sim.free_cell_near(v.col(), v.row(), p)
		if c >= 0: return c
	var b := base_of(fac(p))
	var c2 := sim.free_cell_near(b.x, b.y, p)
	return c2 if c2 >= 0 else super.respawn_cell(p)

func respawn_delay(p: WPlayer) -> float:
	if rphase != "play" or out_f[fac(p)]: return -1.0
	return RESPAWN_V

func on_out(p: WPlayer, killer: WPlayer) -> void:
	super.on_out(p, killer)
	if rphase != "play": return
	if killer != null and killer != p and is_enemy(killer, p): kills_f[fac(killer)] += 1
	if not is_vip(p): return
	var f := fac(p)
	out_f[f] = true
	p.speed_mul = 1.0
	if killer != null and killer != p and is_enemy(killer, p):
		vip_kills[fac(killer)] += 1
		killer.coin_s += 5
	# cả phe thành người xem
	for q in sim.players:
		if fac(q) == f:
			if q.state != WPlayer.DEAD: q.state = WPlayer.DEAD; q.dead_t = 0.0
			_spectate(q)
	sim.events.append({"type": "vip_down", "p": p, "f": f, "by": killer})

func play_tick(dt: float) -> void:
	# VIP rời bản đồ → chọn VIP khác trong phe
	for f in 4:
		if out_f[f] or vip[f] < 0: continue
		if sim.player_by_id_fast(vip[f]) == null:
			vip[f] = -1
			for p in sim.players:
				if fac(p) == f and p.state == WPlayer.ALIVE: _make_vip(p); break
			if vip[f] < 0: out_f[f] = true
	# trạm hồi khiên
	for f in 4:
		var v := vip_of(f)
		if v == null or out_f[f] or v.state != WPlayer.ALIVE: continue
		if absi(v.col() - station.x) <= STATION_R and absi(v.row() - station.y) <= STATION_R:
			_station_t[v.id] = _station_t.get(v.id, 0.0) + dt
			if _station_t[v.id] >= STATION_T:
				_station_t[v.id] = 0.0
				v.shields = mini(4, v.shields + 1)
				sim.events.append({"type": "vip_shield", "p": v})
		else:
			_station_t.erase(v.id)
	# tường mọc lại sau 60 giây (chỉ khi không ai đứng sát)
	var m := sim.map
	for i in wall_cells:
		var t := m.tiles[i]
		if t == WorldDef.BOX: continue
		if not _wall_broken.has(i):
			if t == WorldDef.EMPTY or t == WorldDef.BREAKING: _wall_broken[i] = sim.time
			continue
		if sim.time - _wall_broken[i] < WALL_REGROW or t != WorldDef.EMPTY: continue
		if sim.bombs.has(i) or sim.flames.has(i): continue
		var c: int = i % WorldDef.W; var r: int = i / WorldDef.W
		var busy := false
		for q: WPlayer in sim.players_near(c, r, 1):
			if q.state != WPlayer.DEAD and absi(q.col() - c) <= 1 and absi(q.row() - r) <= 1: busy = true; break
		if busy: continue
		sim.items.erase(i)
		m.set_tile(c, r, WorldDef.BOX)
		_wall_broken.erase(i)

func round_over() -> Dictionary:
	var al := alive_factions()
	if al.size() <= 1 and play_t > 1.0:
		var w: int = al[0] if al.size() == 1 else -1
		return {"winner_team": -1, "side": w, "reason": Lang.t("Last captain standing") if w >= 0 else Lang.t("No captain left")}
	if play_t >= ROUND:
		var best: int = al[0]
		for f in al:
			if vip_kills[f] > vip_kills[best] or (vip_kills[f] == vip_kills[best] and kills_f[f] > kills_f[best]): best = f
		return {"winner_team": -1, "side": best, "reason": Lang.t("8 minutes up — most captains taken down")}
	return {}

func on_round_end(res: Dictionary) -> void:
	var w: int = res.side
	last_res_info = {"steel": ""}
	for p in sim.players:
		if w >= 0 and fac(p) == w: p.coin_s += 2
		p.speed_mul = 1.0
	for f in alive_factions():
		var v := vip_of(f)
		if v != null and v.state != WPlayer.DEAD:
			v.coin_s += 3
			last_res_info.steel = v.name
			sim.events.append({"type": "vip_steel", "p": v})

# ---------------------------------------------------------------- máy
## VIP: ở trong pháo đài; khiên còn ít và trạm gần → ra trạm. Lính: nửa canh VIP, nửa đi săn VIP địch gần nhất.
func ai_goal(p: WPlayer) -> Vector2:
	if rphase != "play": return Vector2.INF
	var f := fac(p)
	if is_vip(p):
		if p.shields < 2 and Vector2(p.col(), p.row()).distance_to(Vector2(station)) < 60.0:
			return Vector2(station)
		var b := base_of(f)
		return Vector2(b.x + sim.rng.randi_range(-5, 5), b.y + sim.rng.randi_range(-5, 5))
	if p.id % 2 == 0:
		var v := vip_of(f)
		if v != null and v.state != WPlayer.DEAD:
			return Vector2(v.col() + sim.rng.randi_range(-3, 3), v.row() + sim.rng.randi_range(-3, 3))
	var tgt: WPlayer = null
	var bd := 1e18
	for g in alive_factions():
		if g == f: continue
		var v2 := vip_of(g)
		if v2 == null or v2.state == WPlayer.DEAD: continue
		var d := Vector2(v2.x - p.x, v2.y - p.y).length_squared()
		if d < bd: bd = d; tgt = v2
	if tgt != null: return Vector2(tgt.col(), tgt.row())
	return Vector2.INF

## VIP mình bị nhốt ở gần → lao tới cứu ngay
func ai_think(p: WPlayer, here: int, danger: Dictionary) -> bool:
	if rphase != "play" or p.state != WPlayer.ALIVE: return false
	var v := vip_of(fac(p))
	if v == null or v == p or v.state != WPlayer.TRAPPED: return false
	if absi(v.col() - p.col()) + absi(v.row() - p.row()) > 14: return false
	var tc := v.cell()
	var path := sim._bfs(p, here, danger, func(i): return i == tc, 20)
	if path.is_empty(): return false
	p.ai_mode = "rescue"; p.ai_path = path
	return true

# ---------------------------------------------------------------- HUD + vẽ
func hud_status(me: WPlayer) -> String:
	var parts: Array = []
	for f in 4: parts.append(ICONS[f] + ("💀" if out_f[f] else "👑"))
	var s := Lang.t("Round %d • You: %s %s • ") % [round_no, ICONS[fac(me)], Lang.t(NAMES[fac(me)])] + " ".join(parts)
	if rphase == "play":
		var left := maxi(0, int(ROUND - play_t))
		s += Lang.t(" • %d:%02d left") % [left / 60, left % 60]
	return s

func hud_center(me: WPlayer) -> String:
	var f := fac(me)
	if rphase == "prep":
		var v := vip_of(f)
		var who := Lang.t("YOU are the captain! Stay alive 👑") if v == me else Lang.t("Your captain: %s — protect them!") % (v.name if v != null else "?")
		return Lang.t("ROUND %d\nStarts in %d") % [round_no, ceili(rt)] + "\n" + Lang.t("You are %s %s") % [ICONS[f], Lang.t(NAMES[f])] + " • " + who
	if rphase == "result":
		var w: int = last_result.get("side", -1)
		var head := Lang.t("NO WINNER") if w < 0 else (Lang.t("YOUR SIDE WINS THE ROUND! 🎉") if w == f else Lang.t("%s %s WINS THE ROUND!") % [ICONS[w], Lang.t(NAMES[w]).to_upper()])
		var lines := [head, String(last_result.get("reason", ""))]
		if String(last_res_info.get("steel", "")) != "": lines.append(Lang.t("🛡 Steel Captain: %s") % last_res_info.steel)
		lines.append(Lang.t("New round in %d") % ceili(rt))
		return "\n".join(lines)
	if spectating.has(me.id) and me.state == WPlayer.DEAD:
		return Lang.t("Your captain fell — spectating (Space: switch player)") if out_f[f] else Lang.t("Spectating — you join next round")
	if is_vip(me) and me.state == WPlayer.ALIVE and _station_t.has(me.id):
		return Lang.t("🛡 Shield station: %d s") % ceili(STATION_T - _station_t[me.id])
	return ""

func hud_alert(me: WPlayer) -> Color:
	var v := vip_of(fac(me))
	if rphase == "play" and v != null and v != me and v.state == WPlayer.TRAPPED and me.state == WPlayer.ALIVE: return Color(1.0, 0.8, 0.1, 1.0)
	return Color(0, 0, 0, 0)

func dot_color(_viewer: WPlayer, p: WPlayer) -> Color: return COLORS[fac(p)]

func draw_player_extra(ci: CanvasItem, p: WPlayer, pp: Vector2, now: float, _font: Font) -> void:
	if p.state == WPlayer.DEAD: return
	var col: Color = COLORS[fac(p)]
	if not is_vip(p):
		ci.draw_arc(pp + Vector2(0, 14), 15, 0, TAU, 20, Color(col.r, col.g, col.b, 0.9), 3.0)
		return
	# VIP: quầng vàng lớn dưới chân + vương miện trên đầu
	ci.draw_circle(pp + Vector2(0, 14), 24, Color(1, 0.85, 0.2, 0.22 + 0.1 * sin(now / 200.0)))
	ci.draw_arc(pp + Vector2(0, 14), 24, 0, TAU, 28, Color(1, 0.84, 0.1), 4.0)
	ci.draw_arc(pp + Vector2(0, 14), 19, 0, TAU, 24, col, 3.0)
	var c := pp + Vector2(0, -84)
	var crown := PackedVector2Array()
	for v in [Vector2(-16, 8), Vector2(-16, -6), Vector2(-8, 2), Vector2(0, -10), Vector2(8, 2), Vector2(16, -6), Vector2(16, 8)]: crown.append(c + v * 1.5)
	ci.draw_colored_polygon(crown, Color("#facc15"))
	ci.draw_polyline(crown + PackedVector2Array([crown[0]]), Color("#92400e"), 2.0)
	ci.draw_circle(c + Vector2(0, 4), 4.5, col)

func draw_world(ci: CanvasItem, view: Rect2i, now: float) -> void:
	var T := WorldDef.T
	var vr := Rect2(view.position * T, view.size * T).grow(T * 10)
	for f in 4:
		var b := base_of(f)
		var r := Rect2((b.x - FORT) * T, (b.y - FORT) * T, (FORT * 2 + 1) * T, (FORT * 2 + 1) * T)
		if not vr.intersects(r): continue
		var col: Color = COLORS[f]
		ci.draw_rect(r, Color(col.r, col.g, col.b, 0.10 if not out_f[f] else 0.03))
		ci.draw_rect(r, Color(col.r, col.g, col.b, 0.8), false, 3.0)
	var sr := Rect2((station.x - STATION_R) * T, (station.y - STATION_R) * T, (STATION_R * 2 + 1) * T, (STATION_R * 2 + 1) * T)
	if vr.intersects(sr):
		ci.draw_rect(sr, Color(0.4, 0.9, 1.0, 0.14 + 0.08 * sin(now / 220.0)))
		ci.draw_rect(sr, Color(0.4, 0.9, 1.0, 0.9), false, 3.0)
		var font := ThemeDB.fallback_font
		var np := Vector2(sr.position.x, sr.position.y - 8)
		ci.draw_string_outline(font, np, Lang.t("🛡 Shield station"), HORIZONTAL_ALIGNMENT_CENTER, sr.size.x, 16, 5, Color(0, 0, 0, 0.9))
		ci.draw_string(font, np, Lang.t("🛡 Shield station"), HORIZONTAL_ALIGNMENT_CENTER, sr.size.x, 16, Color.WHITE)

func draw_minimap(ci: CanvasItem, k: Vector2, big: bool) -> void:
	var s := 2.0 if big else 1.0
	for f in 4:
		var b := base_of(f)
		ci.draw_rect(Rect2((Vector2(b) - Vector2(FORT, FORT)) * k, Vector2(FORT * 2 + 1, FORT * 2 + 1) * k), COLORS[f] if not out_f[f] else Color(0.4, 0.4, 0.4), false, 1.0 * s)
	ci.draw_rect(Rect2(Vector2(station) * k - Vector2(3, 3) * s, Vector2(6, 6) * s), Color("#67e8f9"))
	# VIP hiện cho mọi người
	for f in 4:
		var v := vip_of(f)
		if v == null or out_f[f] or v.state == WPlayer.DEAD: continue
		var pos := Vector2(v.x, v.y) / WorldDef.T * k
		ci.draw_circle(pos, 5.0 * s, Color("#facc15"))
		ci.draw_circle(pos, 3.5 * s, COLORS[f])
