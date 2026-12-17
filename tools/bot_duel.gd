extends SceneTree
## Đấu thử bot mới (BotBrain) với bot cũ, không giao diện:
##   godot --headless --path . -s tools/bot_duel.gd -- <số trận> <độ khó> <chế độ> <bản đồ> [new|old]
## In tỉ lệ thắng, số lần tự nhốt mình, thời gian mô phỏng trung bình mỗi nhịp.
func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var n := int(args[0]) if args.size() > 0 else 10
	var level: String = args[1] if args.size() > 1 else "hard"
	var mode: String = args[2] if args.size() > 2 else "super_cup"
	var map_id: String = args[3] if args.size() > 3 else "village_1"
	var vs: String = args[4] if args.size() > 4 else "old"   # đối thủ: old = bot cũ, new = bot mới (đấu gương)
	var res := {"new": 0, "old": 0, "draw": 0}
	var selfk := {"new": 0, "old": 0}
	var traps := {"new": 0, "old": 0}
	var tick_ms := 0.0
	var ticks := 0
	var worst := 0.0
	var bn := 0; var bus := 0; var bmax := 0
	for g in n:
		var new_team := g % 2
		var pl := []
		for k in 4:
			var team := k % 2
			pl.append({"name": "B%d" % k, "char": ["dao", "giot", "kephi", "bazzi"][k % 4], "bot": true, "team": team, "slot": k,
				"old_ai": vs == "old" and team != new_team})
		var e := MatchEngine.new({"mode": mode, "map_id": map_id, "bot_level": level, "players": pl})
		var prev := {}
		var hist := {}
		var t := 0.0
		while e.phase != "over" and t < 260.0:
			var t0 := Time.get_ticks_usec()
			e.update(1.0 / 30.0)
			var dt := (Time.get_ticks_usec() - t0) / 1000.0
			tick_ms += dt; ticks += 1; worst = maxf(worst, dt)
			t += 1.0 / 30.0
			for p in e.players:
				if p.ai != null and p.ai.brain:
					var hh: Array = hist.get(p.id, [])
					hh.append("t=%.2f tile=%d,%d pos=%.0f,%.0f goal=%s path=%s wait=%.2f in=%s bomb=%s" % [t, MatchEngine.tile_of(p.x), MatchEngine.tile_of(p.y), p.x, p.y, p.ai.goal, str(p.ai.path.slice(0, 4)), p.ai.wait, p.input.dir, e.bombs.map(func(b): return "%d,%d:%.2f" % [b.c, b.r, b.timer])])
					if hh.size() > 50: hh.pop_front()
					hist[p.id] = hh
				var side := "new" if p.team == new_team else "old"
				if p.state == "TRAPPED" and prev.get(p.id, "") != "TRAPPED":
					traps[side] += 1
					if p.trapped_by == p.id:
						selfk[side] += 1
						if side == "new" and selfk.new <= 2:
							print("SELF-TRAP ", p.name, " level=", p.ai.level)
							for ln in hist.get(p.id, []).slice(-12): print("   ", ln)
							var pc := MatchEngine.tile_of(p.x); var pr := MatchEngine.tile_of(p.y)
							print("   flames here: ", e.flames.filter(func(f): return f.c == pc and f.r == pr).map(func(f): return [f.c, f.r, f.owner, f.timer]))
							for rr in range(maxi(0, pr - 3), mini(MatchEngine.ROWS, pr + 4)):
								var ln2 := ""
								for cc in range(maxi(0, pc - 5), mini(MatchEngine.COLS, pc + 6)):
									var ch := str(e.grid[rr][cc])
									if e.bomb_at(cc, rr) != null: ch = "B"
									if cc == pc and rr == pr: ch = "@"
									ln2 += ch
								print("   ", ln2)
				prev[p.id] = p.state
		bn += e.brain_stat.n; bus += e.brain_stat.us; bmax = maxi(bmax, e.brain_stat.max)
		var ov = e.over
		if ov == null or ov.get("draw", false): res.draw += 1
		elif ov.get("winners", []).has(new_team): res.new += 1
		else: res.old += 1
		print("game %d: %s  t=%.0fs" % [g + 1, "draw" if ov == null or ov.get("draw", false) else ("NEW" if ov.get("winners", []).has(new_team) else "old"), t])
	print("RESULT level=%s mode=%s map=%s vs=%s  new=%d old=%d draw=%d  | bị nhốt new=%d old=%d | tự nhốt new=%d old=%d | tick avg %.2fms max %.1fms" % [
		level, mode, map_id, vs, res.new, res.old, res.draw, traps.new, traps.old, selfk.new, selfk.old, tick_ms / maxf(1, ticks), worst])
	print("BRAIN think avg %.2fms max %.1fms (%d lượt)" % [bus / 1000.0 / maxf(1, bn), bmax / 1000.0, bn])
	quit()
