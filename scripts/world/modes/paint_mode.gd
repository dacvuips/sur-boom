class_name PaintMode
extends RoundMode
## TÔ MÀU SÀN — ĐẠI CHIẾN 4 MÀU (Đại Chiến, docs/WORLD_MODES_PLAN.md mục 4). Vòng 10 phút, lặp mãi.
## - 4 phe Đỏ / Xanh / Lục / Vàng. Mỗi đội (phòng 1–4 người) được chia NGẪU NHIÊN vào một phe nhưng luôn CÂN BẰNG
##   số người (đội lớn xếp trước, vào phe đang ít người nhất). Hết vòng chia lại. Người vào giữa vòng → phe ít người nhất.
## - Tia nước sơn nền theo màu phe của người đặt bóng (chỉ nền đi được; không sơn nước, vực, khối cứng).
## - Căn cứ 4 phe (Bản đồ 1: Xứ Tuyết, Núi Lửa, Công Nghệ, Hải Tặc • Bản đồ 2: Lễ Hội Tuyết, Mỏ Pha Lê, Nông Trại,
##   Phố Neon), sàn quanh căn cứ sơn sẵn bán kính 8 ô; vòng sau XOAY căn cứ theo chiều kim đồng hồ.
## - Vùng tâm (Bản đồ 1: Đài phun nước r=12, Bản đồ 2: Thị Trấn Đồ Chơi r=40) tính điểm gấp đôi.
## - Mỗi 45 giây có thùng sơn ở các công trình: nhặt được → quả bóng kế tiếp sơn cả ô vuông 5×5.
## - Vỡ bóng hồi sinh sau 3 giây cạnh đồng đội (không còn ai thì về căn cứ). Hết giờ: phe nhiều % sàn nhất thắng.

const ROUND := 600.0
const BASE_R := 8
const BUCKET_EVERY := 45.0
const COLORS := [Color("#ef4444"), Color("#3b82f6"), Color("#22c55e"), Color("#facc15")]
const NAMES := ["Red", "Blue", "Green", "Yellow"]
const ICONS := ["🔴", "🔵", "🟢", "🟡"]
const BASE_BIOMES := [["snow", "volcano", "pirate", "tech"], ["festive", "mine", "farm", "city"]]   # theo chiều kim đồng hồ

var faction := {}             # đội -> phe 0..3
var bases: Array = []         # [Vector2i] căn cứ theo chiều kim đồng hồ
var base_names: Array = []
var paint := PackedByteArray()   # ô -> 0 (chưa sơn) / phe + 1
var weight := PackedByteArray()  # ô -> 0 (không sơn được) / 1 / 2 (vùng tâm)
var score := PackedInt32Array()  # phe -> điểm sơn (đã nhân hệ số)
var total := 0
var hot_r := 12.0
var buckets := {}             # ô -> true (thùng sơn đang nằm trên sàn)
var big := {}                 # id người -> true: quả bóng kế tiếp sơn 5×5
var bucket_t := 0.0
var last_pct: Array = []
# ảnh bản đồ nhỏ (chỉ dựng khi có màn hình vẽ)
var _img: Image
var _tex: ImageTexture
var _img_pending := PackedInt32Array()
var _img_flush := 0.0
var _img_rebuild := true

func id() -> String: return "paint"
func title() -> String: return Lang.t("PAINT WAR")

func setup(s: WorldSim) -> void:
	super.setup(s)
	var m := s.map
	hot_r = 40.0 if m.layout == 1 else 12.0
	var bl: Array = WorldDef.biomes(m.layout)
	for want in BASE_BIOMES[m.layout]:
		var pos := Vector2i(-1, -1)
		var nm := ""
		for l in m.landmarks:
			if WorldMap.inside(l.c, l.r) and bl[m.biome[l.r * WorldDef.W + l.c]].id == want: pos = Vector2i(l.c, l.r); nm = l.name; break
		if pos.x < 0:   # không có công trình: lấy điểm thả gần tâm vùng nhất
			pos = m.center
			for k in bl.size():
				if bl[k].id != want: continue
				nm = bl[k].name
				if bl[k].has("cx"):
					var cell := s.free_cell_near(int(bl[k].cx * WorldDef.W), int(bl[k].cy * WorldDef.H), null)
					pos = Vector2i(cell % WorldDef.W, cell / WorldDef.W) if cell >= 0 else Vector2i(int(bl[k].cx * WorldDef.W), int(bl[k].cy * WorldDef.H))
		bases.append(pos); base_names.append(nm)
	paint.resize(WorldDef.W * WorldDef.H)
	weight.resize(WorldDef.W * WorldDef.H)
	var C := Vector2(m.center)
	for i in m.tiles.size():
		var t := m.tiles[i]
		if t == WorldDef.VOID or t == WorldDef.WATER or t == WorldDef.SOLID: continue
		var w := 2 if Vector2(i % WorldDef.W, i / WorldDef.W).distance_squared_to(C) <= hot_r * hot_r else 1
		weight[i] = w
		total += w
	score.resize(4)

func fac(p: WPlayer) -> int: return faction.get(p.team, 0)
func is_enemy(a: WPlayer, b: WPlayer) -> bool: return a != b and fac(a) != fac(b)
func base_of(f: int) -> Vector2i: return bases[(f + round_no - 1) % bases.size()]

# ---------------------------------------------------------------- chia phe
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
		if cnt[f] < low: low = cnt[f]; opts = [f]
		elif cnt[f] == low: opts.append(f)
	return opts[sim.rng.randi_range(0, opts.size() - 1)]

func _counts() -> Array:
	var cnt := [0, 0, 0, 0]
	for p in sim.players:
		if faction.has(p.team): cnt[faction[p.team]] += 1
	return cnt

func on_join(p: WPlayer) -> void:
	if not faction.has(p.team): faction[p.team] = _least(_counts())
	super.on_join(p)

# ---------------------------------------------------------------- vòng
func on_round_start() -> void:
	paint.fill(0)
	score.fill(0)
	buckets.clear(); big.clear()
	_img_rebuild = true
	_assign()
	# thả mỗi đội quanh căn cứ phe mình
	var teams := {}
	for p in sim.players:
		if not teams.has(p.team): teams[p.team] = []
		teams[p.team].append(p)
	for t in teams:
		var b := base_of(faction[t])
		var a := sim.rng.randf() * TAU
		var d := sim.rng.randf_range(2.0, 7.0)
		for p: WPlayer in teams[t]:
			var cell := sim.free_cell_near(b.x + int(cos(a) * d), b.y + int(sin(a) * d), p)
			if cell < 0: cell = sim.free_cell_near(b.x, b.y, p)
			if cell >= 0: sim._place(p, cell)
			p.invuln = rt + 0.5
	# sơn sẵn quanh căn cứ
	for f in 4:
		var b := base_of(f)
		for dr in range(-BASE_R, BASE_R + 1):
			for dc in range(-BASE_R, BASE_R + 1):
				if dc * dc + dr * dr > BASE_R * BASE_R or not WorldMap.inside(b.x + dc, b.y + dr): continue
				_paint((b.y + dr) * WorldDef.W + b.x + dc, f)

func on_play() -> void:
	bucket_t = 20.0

func respawn_cell(p: WPlayer) -> int:
	for q in sim.players:
		if q != p and q.team == p.team and q.state == WPlayer.ALIVE:
			var c := sim.free_cell_near(q.col(), q.row(), p)
			if c >= 0: return c
	var b := base_of(fac(p))
	var c2 := sim.free_cell_near(b.x, b.y, p)
	return c2 if c2 >= 0 else super.respawn_cell(p)

# ---------------------------------------------------------------- sơn
func _paint(i: int, f: int) -> void:
	var w := weight[i]
	if w == 0 or sim.map.tiles[i] == WorldDef.SOLID: return
	var old := paint[i]
	if old == f + 1: return
	if old > 0: score[old - 1] -= w
	paint[i] = f + 1
	score[f] += w
	if _img != null: _img_pending.append(i)

func on_flame(i: int, owner: int) -> void:
	if rphase != "play": return
	var p := sim.player_by_id_fast(owner)
	if p != null: _paint(i, fac(p))

func on_explode(c: int, r: int, owner: int) -> void:
	if rphase != "play" or not big.has(owner): return
	big.erase(owner)
	var p := sim.player_by_id_fast(owner)
	if p == null: return
	for dr in range(-2, 3):
		for dc in range(-2, 3):
			if WorldMap.inside(c + dc, r + dr):
				var i := (r + dr) * WorldDef.W + c + dc
				if WorldDef.open(sim.map.tiles[i]): _paint(i, fac(p))
	sim.events.append({"type": "paint_splash", "c": c, "r": r})

func pct(f: int) -> float: return 100.0 * score[f] / maxf(1.0, float(total))

func play_tick(dt: float) -> void:
	bucket_t -= dt
	if bucket_t <= 0.0:
		bucket_t = BUCKET_EVERY
		for l in sim.map.landmarks:
			if not WorldMap.inside(l.c, l.r): continue
			var cell := sim.free_cell_near(l.c, l.r + 2, null)
			if cell >= 0: buckets[cell] = true
		sim.events.append({"type": "bucket_drop"})
	if not buckets.is_empty():
		for p in sim.players:
			if p.state != WPlayer.ALIVE: continue
			var i := p.cell()
			if buckets.has(i):
				buckets.erase(i)
				big[p.id] = true
				sim.events.append({"type": "bucket", "p": p})

func round_over() -> Dictionary:
	if play_t < ROUND: return {}
	var best := 0
	for f in 4:
		if score[f] > score[best]: best = f
	last_pct = []
	for f in 4: last_pct.append(pct(f))
	return {"winner_team": -1, "faction": best, "reason": Lang.t("%s %s covers %.1f%% of the floor") % [ICONS[best], Lang.t(NAMES[best]), pct(best)]}

func on_round_end(res: Dictionary) -> void:
	for p in sim.players:
		if fac(p) == res.faction: p.coin_s += 2; p.score += 2
	buckets.clear(); big.clear()

# ---------------------------------------------------------------- máy: đặt bóng chỗ chưa có màu phe mình
func ai_think(p: WPlayer, here: int, danger: Dictionary) -> bool:
	if rphase != "play" or p.state != WPlayer.ALIVE: return false
	var f1 := fac(p) + 1
	if p.bombs_out < p.bombs_max and sim.rng.randf() < 0.6:
		var gain := 0
		for k in 4:
			for s in range(1, p.power + 1):
				var j: int = here + WorldSim.STEP[k] * s
				if j < 0 or j >= paint.size() or not WorldDef.open(sim.map.tiles[j]): break
				if weight[j] > 0 and paint[j] != f1: gain += weight[j]
		if paint[here] != f1: gain += weight[here]
		if gain >= 3 and sim._can_escape(p, p.col(), p.row()):
			sim.place_bomb(p)
			p.ai_think = 0.0
			return true
	# thùng sơn gần → nhặt
	if not big.has(p.id) and not buckets.is_empty():
		var bp := sim._bfs(p, here, danger, func(i): return buckets.has(i), 10)
		if not bp.is_empty(): p.ai_mode = "item"; p.ai_path = bp; return true
	return false

## rảnh: đi tới vùng sàn chưa phải màu mình gần đó (thử vài điểm ngẫu nhiên), ưu tiên vùng tâm điểm gấp đôi
func ai_goal(p: WPlayer) -> Vector2:
	var f1 := fac(p) + 1
	var best := Vector2.INF
	var bs := -1
	for k in 6:
		var c := clampi(p.col() + sim.rng.randi_range(-30, 30), 0, WorldDef.W - 1)
		var r := clampi(p.row() + sim.rng.randi_range(-30, 30), 0, WorldDef.H - 1)
		var i := r * WorldDef.W + c
		if weight[i] == 0: continue
		var s := weight[i] * (3 if paint[i] != f1 else 0) + sim.rng.randi_range(0, 2)
		if s > bs: bs = s; best = Vector2(c, r)
	return best

# ---------------------------------------------------------------- HUD + vẽ
func hud_status(me: WPlayer) -> String:
	var parts: Array = []
	for f in 4: parts.append("%s %.0f%%" % [ICONS[f], pct(f)])
	var s := Lang.t("Round %d • You: %s %s • ") % [round_no, ICONS[fac(me)], Lang.t(NAMES[fac(me)])] + "  ".join(parts)
	if rphase == "play":
		var left := maxi(0, int(ROUND - play_t))
		s += Lang.t(" • %d:%02d left") % [left / 60, left % 60]
	return s

func hud_center(me: WPlayer) -> String:
	if rphase == "prep":
		return Lang.t("ROUND %d\nStarts in %d") % [round_no, ceili(rt)] + "\n" + Lang.t("Your color: %s %s • Base: %s") % [ICONS[fac(me)], Lang.t(NAMES[fac(me)]), base_names[(fac(me) + round_no - 1) % bases.size()]]
	if rphase == "result":
		var f: int = last_result.get("faction", 0)
		var head := Lang.t("YOUR COLOR WINS! 🎉") if f == fac(me) else Lang.t("%s %s WINS!") % [ICONS[f], Lang.t(NAMES[f]).to_upper()]
		var parts: Array = []
		for k in 4: parts.append("%s %.1f%%" % [ICONS[k], last_pct[k] if k < last_pct.size() else 0.0])
		return "%s\n%s\n%s" % [head, "   ".join(parts), Lang.t("New round in %d") % ceili(rt)]
	if big.has(me.id): return Lang.t("🪣 Paint bucket! Your next balloon paints a 5×5 area")
	return ""

func dot_color(_viewer: WPlayer, p: WPlayer) -> Color: return COLORS[fac(p)]

func draw_player_extra(ci: CanvasItem, p: WPlayer, pp: Vector2, _now: float, _font: Font) -> void:
	if p.state == WPlayer.DEAD: return
	var col: Color = COLORS[fac(p)]
	ci.draw_arc(pp + Vector2(0, 14), 15, 0, TAU, 20, Color(col.r, col.g, col.b, 0.9), 3.0)
	if big.has(p.id): ci.draw_string(ThemeDB.fallback_font, pp + Vector2(14, -40), "🪣", HORIZONTAL_ALIGNMENT_LEFT, -1, 16)

func draw_world(ci: CanvasItem, view: Rect2i, now: float) -> void:
	var T := WorldDef.T
	for r in range(maxi(0, view.position.y), mini(WorldDef.H - 1, view.end.y) + 1):
		for c in range(maxi(0, view.position.x), mini(WorldDef.W - 1, view.end.x) + 1):
			var v := paint[r * WorldDef.W + c]
			if v == 0: continue
			var col: Color = COLORS[v - 1]
			ci.draw_rect(Rect2(c * T, r * T, T, T), Color(col.r, col.g, col.b, 0.42))
	for i: int in buckets:
		var c: int = i % WorldDef.W; var r: int = i / WorldDef.W
		if not view.grow(1).has_point(Vector2i(c, r)): continue
		var pos := Vector2(c + 0.5, r + 0.5) * T
		ci.draw_circle(pos, T * 0.42, Color(1, 1, 1, 0.5 + 0.3 * sin(now / 150.0)))
		ci.draw_string(ThemeDB.fallback_font, pos + Vector2(-11, 8), "🪣", HORIZONTAL_ALIGNMENT_LEFT, -1, 22)
	var C := (Vector2(sim.map.center) + Vector2(0.5, 0.5)) * T
	if Rect2(view.position * T, view.size * T).grow(hot_r * T).has_point(C):
		ci.draw_arc(C, hot_r * T, 0, TAU, 96, Color(1, 0.85, 0.2, 0.7), 4.0)

## bản đồ nhỏ: lớp màu sơn (ảnh 500×500 riêng, chỉ sửa điểm ảnh ô vừa sơn, đẩy lên GPU 2 lần/giây)
func draw_minimap(ci: CanvasItem, k: Vector2, big_map: bool) -> void:
	if _img == null or _img_rebuild:
		_img_rebuild = false
		if _img == null: _img = Image.create(WorldDef.W, WorldDef.H, false, Image.FORMAT_RGBA8)
		_img.fill(Color(0, 0, 0, 0))
		for i in paint.size():
			if paint[i] > 0: _img.set_pixel(i % WorldDef.W, i / WorldDef.W, COLORS[paint[i] - 1])
		_img_pending = PackedInt32Array()
		if _tex == null: _tex = ImageTexture.create_from_image(_img)
		else: _tex.update(_img)
	if not big_map:
		var now := Time.get_ticks_msec() / 1000.0
		if not _img_pending.is_empty() and now - _img_flush > 0.5:
			_img_flush = now
			for i in _img_pending:
				var v := paint[i]
				_img.set_pixel(i % WorldDef.W, i / WorldDef.W, COLORS[v - 1] if v > 0 else Color(0, 0, 0, 0))
			_img_pending = PackedInt32Array()
			_tex.update(_img)
	ci.draw_texture_rect(_tex, Rect2(Vector2.ZERO, k * Vector2(WorldDef.W, WorldDef.H)), false, Color(1, 1, 1, 0.75))
	var s := 2.0 if big_map else 1.0
	for f in 4:
		var b := base_of(f)
		ci.draw_circle(Vector2(b) * k, 4.0 * s, Color.BLACK)
		ci.draw_circle(Vector2(b) * k, 3.0 * s, COLORS[f])
	ci.draw_arc((Vector2(sim.map.center) + Vector2(0.5, 0.5)) * k, hot_r * k.x, 0, TAU, 48, Color(1, 0.85, 0.2, 0.9), 1.0 * s)
