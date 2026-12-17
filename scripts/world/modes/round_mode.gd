class_name RoundMode
extends ArenaMode
## KHUNG VÒNG LẶP cho mọi chế độ ĐẠI CHIẾN (docs/WORLD_MODES_PLAN.md mục 0): bản đồ chạy mãi, chia thành các vòng
##   CHUẨN BỊ (thả theo đội, bất tử, chưa đặt bóng) → ĐẤU (luật riêng) → TỔNG KẾT (thắng/xếp hạng) → TÁI TẠO BẢN ĐỒ → …
## Lớp con chỉ cần viết: round_over() (khi nào hết vòng), và tuỳ chọn on_round_start / on_play / play_tick /
## on_round_end / late_join_ok / hud_status / hud_center.

const PREP := 10.0
const RESULT := 10.0

var rphase := "prep"       # prep / play / result
var rt := PREP             # giây còn lại của pha chuẩn bị / tổng kết
var play_t := 0.0          # giây đã đấu trong vòng
var round_no := 1
var last_result := {}      # {winner_team, reason, ...} của vòng vừa xong
var round_kills := {}      # đội -> hạ gục trong vòng này
var round_wins := {}       # đội -> số vòng đã thắng (từ lúc vào bản đồ)
var spectating := {}       # id người -> true: vào giữa vòng / bị loại, chờ vòng sau
var _first := true

func duration() -> float: return 0.0       # không bao giờ hết trận
func check_end() -> Dictionary: return {}
func prep_time() -> float: return PREP
func result_time() -> float: return RESULT
## vào giữa vòng được chơi ngay không (false = xem tới vòng sau)
func late_join_ok() -> bool: return true

func setup(s: WorldSim) -> void:
	super.setup(s)
	s.bombs_locked = true

func on_join(p: WPlayer) -> void:
	if rphase == "prep":
		p.invuln = rt + 1.0
	elif rphase == "play" and not late_join_ok():
		_spectate(p)

func _spectate(p: WPlayer) -> void:
	p.state = WPlayer.DEAD
	p.respawn_t = -1.0
	spectating[p.id] = true

# ---------------------------------------------------------------- vòng lặp
func on_tick(dt: float) -> void:
	if _first:   # vòng 1: người đã vào đủ (lúc setup bản đồ còn trống) → chuẩn bị vòng như mọi vòng sau
		_first = false
		on_round_start()
	match rphase:
		"prep":
			rt -= dt
			for p in sim.players:
				if p.state == WPlayer.ALIVE: p.invuln = maxf(p.invuln, rt + 0.5)
			if rt <= 0.0: _begin_play()
		"play":
			play_t += dt
			play_tick(dt)
			var res := round_over()
			if not res.is_empty(): _end_round(res)
		"result":
			rt -= dt
			result_tick(dt)
			if rt <= 0.0: _new_round()

func _begin_play() -> void:
	rphase = "play"
	play_t = 0.0
	sim.bombs_locked = false
	for p in sim.players:
		if p.state == WPlayer.ALIVE: p.invuln = 0.0
	on_play()
	sim.events.append({"type": "round", "phase": "play", "round": round_no})

func _end_round(res: Dictionary) -> void:
	rphase = "result"
	rt = result_time()
	last_result = res
	sim.bombs_locked = true
	var w: int = res.get("winner_team", -1)
	if w >= 0: round_wins[w] = round_wins.get(w, 0) + 1
	for p in sim.players:
		p.invuln = rt + 2.0
	on_round_end(res)
	sim.events.append({"type": "round", "phase": "result", "round": round_no, "res": res})

func _new_round() -> void:
	round_no += 1
	round_kills.clear()
	spectating.clear()
	last_result = {}
	sim.reset_world()
	spread_teams()
	rphase = "prep"
	rt = prep_time()
	sim.bombs_locked = true
	on_round_start()
	sim.events.append({"type": "round", "phase": "prep", "round": round_no})

## RẢI ĐỀU các đội khắp bản đồ: cả đội đứng chung một điểm thả, các đội cách nhau ≥ SPAWN_GAP (25) ô
func spread_teams() -> void:
	var teams := {}
	for p in sim.players:
		if not teams.has(p.team): teams[p.team] = []
		teams[p.team].append(p)
	var order := teams.keys()
	order.shuffle()
	var chosen: Array[Vector2] = []
	var pts := sim.map.spawns
	team_spawn.clear()
	for t in order:
		var best := pts[sim.rng.randi_range(0, pts.size() - 1)]
		var best_d := -1.0
		var start := sim.rng.randi_range(0, pts.size() - 1)
		for k in pts.size():
			var s := pts[(start + k * 7) % pts.size()]
			var v := Vector2(s % WorldDef.W, s / WorldDef.W)
			var near := 1e18
			for q in chosen: near = minf(near, v.distance_squared_to(q))
			if near >= WorldDef.SPAWN_GAP * WorldDef.SPAWN_GAP: best = s; break
			if near > best_d: best_d = near; best = s
		chosen.append(Vector2(best % WorldDef.W, best / WorldDef.W))
		team_spawn[t] = best
		const OFF := [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]
		var k2 := 0
		for p: WPlayer in teams[t]:
			var o: Vector2i = OFF[k2 % OFF.size()]
			k2 += 1
			sim._place(p, best + o.y * WorldDef.W + o.x)
			p.respawn_t = 0.0
			p.invuln = prep_time() + 0.5
			sim.reset_stats(p)
			on_respawned(p)

# ---------------------------------------------------------------- móc cho lớp con
func on_round_start() -> void: pass
func on_play() -> void: pass
func play_tick(_dt: float) -> void: pass
func result_tick(_dt: float) -> void: pass
func on_round_end(_res: Dictionary) -> void: pass
## người vừa được thả lại đầu vòng (lớp con phát hành trang…)
func on_respawned(_p: WPlayer) -> void: pass
## {} = vòng còn chạy; {"winner_team": t, "reason": "..."} = hết vòng
func round_over() -> Dictionary: return {}

func on_out(p: WPlayer, killer: WPlayer) -> void:
	super.on_out(p, killer)
	if killer != null and killer != p and is_enemy(killer, p):
		round_kills[killer.team] = round_kills.get(killer.team, 0) + 1

func respawn_delay(p: WPlayer) -> float:
	return RESPAWN if rphase == "play" else -1.0

# ---------------------------------------------------------------- HUD
func team_label(t: int) -> String:
	for p in sim.players:
		if p.team == t and not p.bot: return p.name
	for p in sim.players:
		if p.team == t: return p.name
	return "?"

func hud_center(me: WPlayer) -> String:
	match rphase:
		"prep":
			return Lang.t("ROUND %d\nStarts in %d") % [round_no, ceili(rt)]
		"result":
			var w: int = last_result.get("winner_team", -1)
			var head := Lang.t("NO WINNER") if w < 0 else (Lang.t("YOUR TEAM WINS THE ROUND!") if w == me.team else Lang.t("%s's team wins the round!") % team_label(w))
			return "%s\n%s\n%s" % [head, String(last_result.get("reason", "")), Lang.t("New round in %d") % ceili(rt)]
	if spectating.has(me.id) and me.state == WPlayer.DEAD:
		return Lang.t("Spectating — you join next round")
	return ""

func scoreboard() -> Array:
	var out := super.scoreboard()
	for r in out:
		r["round_kills"] = round_kills.get(r.team, 0)
		r["wins"] = round_wins.get(r.team, 0)
	return out
