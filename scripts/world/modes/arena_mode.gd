class_name ArenaMode
extends WorldMode
## ĐẤU TRƯỜNG: 100 người trên bản đồ 500×500, đội 1–4 người. Vỡ bóng → hồi sinh sau 3 giây
## NGAY CẠNH đồng đội còn sống gần mình nhất (không còn ai thì điểm thả ngẫu nhiên cách người đội khác ≥ 25 ô).
## Trận KHÔNG BAO GIỜ kết thúc (mặc định): không hết giờ, không mốc hạ gục; bảng xếp hạng chạy liên tục.
## Muốn có giới hạn thì truyền cfg {"time": giây > 0} và/hoặc {"kill_goal": n > 0}.

const RESPAWN := 3.0

var team_spawn := {}          # đội -> ô thả lúc vào trận
var team_kills := {}
var kill_goal := 0

func id() -> String: return "arena"
func title() -> String: return Lang.t("ARENA")
func respawn_delay(_p: WPlayer) -> float: return RESPAWN
func duration() -> float: return float(cfg.get("time", 0.0))   # 0 = không bao giờ hết giờ

func setup(s: WorldSim) -> void:
	super.setup(s)
	kill_goal = int(cfg.get("kill_goal", 0))   # 0 = không có mốc

## điểm thả cho đội mới: chọn NGẪU NHIÊN trong danh sách điểm thả, cách mọi người chơi đội khác
## (còn trên bản đồ) ít nhất WorldDef.SPAWN_GAP = 25 ô. Không còn điểm nào đủ xa thì lấy điểm xa nhất.
func _team_spawn(team: int) -> int:
	if team_spawn.has(team): return team_spawn[team]
	var s := random_spawn(team)
	team_spawn[team] = s
	return s

func random_spawn(team: int) -> int:
	var pts := sim.map.spawns
	var n := pts.size()
	var start := sim.rng.randi_range(0, n - 1)
	var step := 1 + 2 * sim.rng.randi_range(0, 50)   # bước lẻ: duyệt hết điểm theo thứ tự xáo trộn
	while n % step == 0 and step > 1: step -= 2
	var best := pts[start]
	var best_d := -1.0
	var gap2 := WorldDef.SPAWN_GAP * WorldDef.SPAWN_GAP
	for k in n:
		var s := pts[(start + k * step) % n]
		var d := _nearest_other2(team, s)
		if d >= gap2: return s
		if d > best_d: best_d = d; best = s
	return best

## bình phương khoảng cách (ô) từ ô s tới người gần nhất thuộc đội khác (người đã vỡ bóng không tính)
func _nearest_other2(team: int, s: int) -> float:
	var sc := float(s % WorldDef.W) + 0.5
	var sr := float(s / WorldDef.W) + 0.5
	var near := 1e18
	for e in sim.players:
		if e.team == team or e.state == WPlayer.DEAD: continue
		var dx := e.x / WorldDef.T - sc
		var dy := e.y / WorldDef.T - sr
		near = minf(near, dx * dx + dy * dy)
	return near

func spawn_cell(p: WPlayer) -> int:
	var base := _team_spawn(p.team)
	# thành viên thứ k của đội đứng lệch trong ô 3×3 đã dọn sẵn quanh điểm thả
	const OFF := [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]
	var k := 0
	for q in sim.players:
		if q == p: break
		if q.team == p.team: k += 1
	var o: Vector2i = OFF[k % OFF.size()]
	return base + o.y * WorldDef.W + o.x

## hồi sinh: cạnh đồng đội còn sống gần chỗ mình vừa vỡ bóng nhất
func respawn_cell(p: WPlayer) -> int:
	var best: WPlayer = null
	var bd := 1e18
	for q in sim.players:
		if q == p or q.team != p.team or q.state != WPlayer.ALIVE: continue
		var d := Vector2(q.x - p.x, q.y - p.y).length_squared()
		if d < bd: bd = d; best = q
	if best != null:
		var c := sim.free_cell_near(best.col(), best.row(), p)
		if c >= 0: return c
	return _safe_spawn(p)

## không còn đồng đội sống: thả ngẫu nhiên cách người đội khác ≥ 25 ô
func _safe_spawn(p: WPlayer) -> int:
	return random_spawn(p.team)

func on_out(p: WPlayer, killer: WPlayer) -> void:
	if killer != null and killer != p and is_enemy(killer, p):
		team_kills[killer.team] = team_kills.get(killer.team, 0) + 1

func check_end() -> Dictionary:
	for t in team_kills:
		if kill_goal > 0 and team_kills[t] >= kill_goal: return {"winner_team": t, "reason": Lang.t("Reached %d kills") % kill_goal}
	if not endless() and sim.time >= duration():
		var sb := scoreboard()
		return {"winner_team": sb[0].team if not sb.is_empty() else -1, "reason": Lang.t("Time up")}
	return {}

func scoreboard() -> Array:
	var rows := {}
	for p in sim.players:
		if not rows.has(p.team):
			rows[p.team] = {"team": p.team, "name": "", "kills": 0, "deaths": 0, "members": []}
		var r: Dictionary = rows[p.team]
		r.deaths += p.deaths
		r.members.append(p.name)
		if r.name == "" or not p.bot: r.name = p.name
	var out := rows.values()
	for r in out: r.kills = team_kills.get(r.team, 0)
	out.sort_custom(func(a, b): return a.kills > b.kills or (a.kills == b.kills and a.deaths < b.deaths))
	return out
