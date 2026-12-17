extends SceneTree
## Kiểm thử bản đồ lớn không cần màn hình:
##   Godot_console.exe --headless --path E:\bom-godot -s tools/world_bench.gd -- gen <seed> <ảnh.png>
##   Godot_console.exe --headless --path E:\bom-godot -s tools/world_bench.gd -- sim <số giây> [cỡ đội]
## gen: sinh map, in thống kê (thời gian, tỉ lệ khối cứng, số điểm thả), lưu ảnh xem trước 1 điểm ảnh / ô
## sim: chạy 100 máy trên map Đấu Trường, in thời gian mỗi nhịp mô phỏng (ms) để đo tải

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var what: String = args[0] if args.size() > 0 else "gen"
	if what == "gen":
		var m := WorldGen.generate(int(args[1]) if args.size() > 1 else 1, "test", int(args[3]) if args.size() > 3 else 0)   # gen <seed> [png] [layout 0|1]
		print(JSON.stringify(m.stats))
		if args.size() > 2:
			var img := WorldMinimap.build_image(m)
			if not args.has("clean"):   # "clean": ảnh xem trước không chấm điểm thả
				for s in m.spawns:
					img.set_pixel(s % WorldDef.W, s / WorldDef.W, Color.RED)
			img.save_png(args[2])
	elif what == "sim":
		var secs := float(args[1]) if args.size() > 1 else 30.0
		var ts := int(args[2]) if args.size() > 2 else 2
		var t0 := Time.get_ticks_msec()
		var inst := WorldManager.new().join("arena", {"name": "Bench", "char": "", "bot": true}, {"team_size": ts, "fill_bots": true, "seed": 7})
		var sim: WorldSim = inst.sim
		print("setup ms ", Time.get_ticks_msec() - t0, " players ", sim.players.size())
		var steps := int(secs / WorldSim.TICK)
		var worst := 0.0
		var total := 0.0
		for k in steps:
			var a := Time.get_ticks_usec()
			sim.step()
			var d := (Time.get_ticks_usec() - a) / 1000.0
			total += d
			worst = maxf(worst, d)
			if k % int(10.0 / WorldSim.TICK) == 0:
				print("t=%5.1fs avg %.3f ms/tick, worst %.2f, bombs %d flames %d boxes_left %d kills %d" % [sim.time, total / (k + 1), worst, sim.bombs.size(), sim.flames.size(), sim.map.count_tiles().box, sim.total_kills])
		print("DONE avg %.3f ms/tick (budget 33.3 ms) worst %.2f ms" % [total / steps, worst])
		var sb: Array = sim.mode.scoreboard()
		print("top3 ", sb.slice(0, 3).map(func(r): return [r.name, r.kills]))
		var ratio: Dictionary = sim.map.count_tiles()
		print("solid_ratio after play %.4f (solid ratio grows as boxes break)" % ratio.solid_ratio)
		sim.dispose()
	elif what == "spawn":   # kiểm tra: số máy, khoảng cách điểm thả giữa các đội (lúc vào + lúc hồi sinh)
		var mgr := WorldManager.new()
		var ts := int(args[1]) if args.size() > 1 else 2
		var inst := mgr.join("arena", [{"name": "Player 1", "char": ""}], {"team_size": ts, "seed": 7})
		for k in 3: mgr.join("arena", [{"name": "Guest %d" % k, "char": ""}], {"team_size": ts})
		var sim: WorldSim = inst.sim
		print("players ", sim.players.size(), " bots ", inst.bots(), " instances ", mgr.instances.arena.size())
		print("min gap at start: %.1f tiles" % _min_gap(sim, null))
		var worst := 1e9
		var n := 0
		var mates := 0
		for k in int(180.0 / WorldSim.TICK):
			sim.step()
			for e in sim.events:
				if e.type != "respawn": continue
				var p: WPlayer = e.p
				var near_mate := false
				for q in sim.players:
					if q != p and q.team == p.team and q.state == WPlayer.ALIVE and absf(q.x - p.x) + absf(q.y - p.y) < 6 * WorldDef.T: near_mate = true
				if near_mate: mates += 1; continue
				n += 1
				worst = minf(worst, _min_gap(sim, p))
			sim.events.clear()
		print("solo respawns %d (next to teammate %d), min distance to other teams: %.1f tiles" % [n, mates, worst])
		print("bots after 3 min ", inst.bots())
		sim.dispose()
	elif what == "speed":   # đo tốc độ chạy thật (ô/giây) theo cấp giày trên đường trống
		var mgr := WorldManager.new()
		var inst := mgr.join("arena", [{"name": "Measure", "char": "giot"}], {"seed": 7})
		var sim: WorldSim = inst.sim
		var me: WPlayer = null
		for p in sim.players:
			if not p.bot: me = p
		sim.phase = "play"
		var r0 := 300
		for lv in [4, 5, 6, 7, 8, 9, 10]:
			for c in range(100, 160): sim.map.tiles[r0 * WorldDef.W + c] = WorldDef.EMPTY
			me.x = 100 * WorldDef.T + 20; me.y = r0 * WorldDef.T + 20; me.state = WPlayer.ALIVE; me.invuln = 99.0
			me.speed = lv; me.max_speed = 10
			for k in 30:
				me.in_dir = "right"
				sim._update_player(me)
			print("shoe level %2d: %.0f px/s = %.2f tiles/s" % [lv, (me.x - (100 * WorldDef.T + 20)), (me.x - (100 * WorldDef.T + 20)) / WorldDef.T])
		mgr.dispose_all()
	elif what == "regrow":   # 2 bản đồ song song chạy liên tục: hộp mọc lại sau 3 phút, đồ rơi ngẫu nhiên, rời map chỉ xoá đội mình
		var mins := float(args[1]) if args.size() > 1 else 8.0
		var mgr := WorldManager.new()
		var inst := mgr.join("arena", [{"name": "Player 1", "char": ""}, {"name": "Player 2", "char": ""}], {"seed": 7})
		var other := mgr.join("arena", [{"name": "Guest", "char": ""}], {})
		print("instances ", mgr.instances.arena.size(), " | my map #", inst.id, " (", inst.sim.players.size(), " players), guest joined #", other.id)
		var sim: WorldSim = inst.sim
		var box0: int = sim.map.count_tiles().box
		var regrown := 0
		var drops := {}
		var t0 := Time.get_ticks_msec()
		for k in int(mins * 60.0 / WorldSim.TICK):
			var seen := sim.items.duplicate()
			mgr.tick_all()
			for i in sim.items:
				if not seen.has(i): drops[sim.items[i]] = drops.get(sim.items[i], 0) + 1
			for e in sim.events:
				if e.type == "regrow": regrown += 1
			sim.events.clear()
			other.sim.events.clear()
			if k % int(60.0 / WorldSim.TICK) == 0:
				print("minute %d: boxes %d (start %d), regrown %d, pending %d, phase %s" % [k * WorldSim.TICK / 60, sim.map.count_tiles().box, box0, regrown, sim.regrow_pending, sim.phase])
		print("after %.0f min: phase %s (no end), regrown boxes %d, drops %s" % [mins, sim.phase, regrown, drops])
		print("2 maps ran %.0f simulated min in %d real ms" % [mins, Time.get_ticks_msec() - t0])
		var my_team := -1
		for p in sim.players:
			if not p.bot: my_team = p.team
		var before := sim.players.size()
		mgr.leave(inst, my_team)
		print("left map: %d -> %d players, bots %d, maps still %d" % [before, sim.players.size(), inst.bots(), mgr.instances.arena.size()])
		mgr.dispose_all()
	quit()

## khoảng cách nhỏ nhất (ô) giữa người của các đội khác nhau; only = chỉ xét người này
func _min_gap(sim: WorldSim, only: WPlayer) -> float:
	var best := 1e9
	for a in sim.players:
		if only != null and a != only: continue
		if a.state == WPlayer.DEAD: continue
		for b in sim.players:
			if b.team == a.team or b.state == WPlayer.DEAD: continue
			best = minf(best, Vector2(a.x - b.x, a.y - b.y).length() / WorldDef.T)
	return best
