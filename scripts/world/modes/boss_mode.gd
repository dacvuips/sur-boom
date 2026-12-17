class_name BossMode
extends RoundMode
## SĂN BOSS — CHIẾN DỊCH 3 MÀN (Đại Chiến, docs/WORLD_MODES_PLAN.md mục 2). Đánh chung nhưng các đội VẪN nhốt được nhau.
## - Bố cục đồng tâm: Boss ở tâm bản đồ • 20 tinh anh rải trong vùng 100 ô • 8 ổ quái thường trên vòng 200 ô. Quái thường sinh liên tục.
##   Chạm quái = bị nhốt. Tia nước trúng quái → mất máu.
## - Màn 1: quái thường. Mỗi đội có bộ đếm riêng; hạ đủ 50 quái thường → MỞ KHOÁ (bóng mới gây sát thương lên tinh anh/boss).
## - Màn 2: 4 quái tinh anh canh 4 ổ ngẫu nhiên. Đội chưa mở khoá đánh vào: không mất máu, hiện "Cần 50 quái thường".
## - Màn 3: hạ hết tinh anh → ĐẠI BOSS ở đấu trường (cả 2 bản đồ: TÂM bản đồ, chỉ 1 boss). Tinh anh rải vòng tròn ~100 ô quanh boss. Máu theo số người,
##   20 giây đổi chiêu (lao tới / phun mực / gọi quái), còn 30% máu thì nổi giận. 
## - Boss bị hạ: thưởng theo % sát thương + số quái đã hạ, đòn cuối thêm thưởng. Chiến dịch sau quái +25% máu, bộ đếm về 0.
## - Bản đồ CHỈ tái tạo khi Đại Boss chết (boss không bỏ đi). Người mới vào bất cứ lúc nào, thả ở vành ngoài rìa.
## - Hồi sinh sau 4 giây cạnh đồng đội.

const UNLOCK := 50            # đội hạ đủ chừng này quái thường → mở khoá đánh tinh anh / boss
const NEST_N := 15            # quái thường mỗi ổ
const NEST_R := 9             # quái thường lang thang trong bán kính này quanh ổ
const WAVE := 120.0           # mỗi 2 phút một đợt hồi sinh: lấp đầy lại quái thường ở mọi ổ + tinh anh đã bị hạ
const ELITES := 20            # tinh anh mỗi đợt, rải khắp vùng quanh boss; cả bản đồ hạ đủ chừng này → Đại Boss xuất hiện
const ELITE_R := 100.0        # tinh anh rải dày trong vùng bán kính này quanh boss
const ELITE_IN := 22.0        # chừa trống quanh đấu trường boss
const ELITE_GAP := 5.0        # tinh anh cách nhau ít nhất chừng này ô
const NESTS := 16
const NEST_RING := 200.0
const RIM_MIN := 205.0        # người chơi được thả ở vành ngoài rìa: cách tâm 205–245 ô
const RIM_MAX := 245.0      # ổ quái thường trên vòng tròn bán kính này quanh tâm        # tinh anh đứng trên vòng tròn bán kính này quanh boss
const RESPAWN_B := 4.0
const HURT_T := 0.45
const TYPES := ["slime", "bat", "crab"]
const SPR := {
	"slime": {"src": "monsters/minion_slime_tier1_a.png", "down": [0, false], "up": [1, false], "right": [2, false], "left": [2, true], "hurt": [3, false], "size": 58.0, "ms": 180.0},
	"bat": {"src": "monsters/minion_bat.png", "down": [0, false], "up": [1, false], "right": [2, false], "left": [2, true], "hurt": [3, false], "size": 52.0, "ms": 110.0},
	"crab": {"src": "monsters/minion_starfish_pink.png", "down": [1, false], "up": [1, false], "right": [0, false], "left": [0, true], "hurt": [2, false], "size": 46.0, "ms": 200.0},
	"boss": {"src": "monsters/boss_octopus_move.png", "down": [0, false], "up": [1, false], "right": [2, false], "left": [3, false], "size": 96.0, "ms": 160.0},
}
const ATTACKS := ["charge", "ink", "summon"]

var nests: Array = []         # [{c, r, name, type, tint}]
var arena := Vector2i.ZERO
var arena_name := ""
var mons: Array = []          # [{id, type, nest, elite, boss, c, r, x, y, tc, tr, hp, max_hp, dir, phase, hurt, stun}]
var _next := 1
var _nest_t := {}             # ổ -> giây chờ sinh quái
var kills := {}               # đội -> số quái thường đã hạ (chiến dịch này)
var unlocked := {}            # đội -> true
var my_kills := {}            # id người -> quái đã hạ (chiến dịch này)
var dmg := {}                 # id người -> sát thương lên boss
var campaign := 1
var boss_t := 0.0
var attack := ""
var attack_t := 0.0
var _att_i := 0
var boss_spawned := false
var wave_t := WAVE
var elite_kills := 0
var _elite_slots: Array = []
var _tick := 0
var _next_campaign := false   # [Vector2 ô] vị trí tinh anh của đợt
var boss_dead := false
var last_info := {}
var fx: Array = []            # [{kind, x, y, t, text}]

func id() -> String: return "boss"
func title() -> String: return Lang.t("BOSS CAMPAIGN")
func result_time() -> float: return 15.0
func late_join_ok() -> bool: return true
func respawn_delay(_p: WPlayer) -> float: return RESPAWN_B if rphase == "play" else -1.0
func mul() -> float: return 1.0 + 0.25 * (campaign - 1)

func setup(s: WorldSim) -> void:
	super.setup(s)
	var m := s.map
	# đấu trường boss: luôn ở TÂM bản đồ (cả 2 bản đồ chỉ có 1 boss)
	arena = m.center
	arena_name = ""
	var bd0 := 1e9
	for l in m.landmarks:
		var d0 := Vector2(l.c, l.r).distance_to(Vector2(m.center))
		if d0 < bd0: bd0 = d0; arena_name = l.name
	var ac := s.free_cell_near(arena.x, arena.y + 3, null)
	if ac >= 0: arena = Vector2i(ac % WorldDef.W, ac / WorldDef.W)
	# ổ quái thường: 8 ổ rải đều trên vòng tròn bán kính ~200 ô quanh tâm (ngoài vòng tinh anh 100 ô)
	var bl2: Array = WorldDef.biomes(m.layout)
	for k in NESTS:
		var ang := TAU * k / NESTS + 0.3
		var want := Vector2(arena) + Vector2(cos(ang), sin(ang)) * NEST_RING
		var cell := -1
		for shrink: float in [0.0, 10.0, 20.0, 30.0, 45.0]:   # mép đảo / biển: lùi dần vào trong tới khi có ô trống
			var w2: Vector2 = Vector2(arena) + Vector2(cos(ang), sin(ang)) * (NEST_RING - shrink)
			cell = s.free_cell_near(int(w2.x), int(w2.y), null)
			if cell >= 0 and Vector2(cell % WorldDef.W, cell / WorldDef.W).distance_to(w2) < 12.0: break
			cell = -1
		if cell < 0: continue
		var c := cell % WorldDef.W; var r := cell / WorldDef.W
		var tint: Color = Color.from_hsv(fmod(k * 0.13 + 0.05, 1.0), 0.35, 1.0)
		nests.append({"c": c, "r": r, "name": Lang.t(bl2[m.biome[cell]].name), "type": TYPES[k % TYPES.size()], "tint": tint})

# ---------------------------------------------------------------- chiến dịch
func on_round_start() -> void:
	if _next_campaign: campaign += 1; _next_campaign = false
	mons.clear(); kills.clear(); unlocked.clear(); my_kills.clear(); dmg.clear(); fx.clear()
	_nest_t.clear()
	boss_spawned = false; boss_dead = false; boss_t = 0.0; attack = ""
	for k in nests.size():
		for j in NEST_N: _spawn(k, false)
	# tinh anh: rải dày, đều theo diện tích trong vành 22–100 ô quanh boss (tâm bản đồ)
	_elite_slots.clear()
	var used: Array[Vector2] = []
	var tries := 0
	while _elite_slots.size() < ELITES and tries < ELITES * 30:
		tries += 1
		var rad := sqrt(sim.rng.randf_range(ELITE_IN * ELITE_IN, ELITE_R * ELITE_R))
		var ang := sim.rng.randf() * TAU
		var want := Vector2(arena) + Vector2(cos(ang), sin(ang)) * rad
		var cell := sim.free_cell_near(int(want.x), int(want.y), null)
		if cell < 0: continue
		var v := Vector2(cell % WorldDef.W, cell / WorldDef.W)
		if v.distance_to(want) > 4.0: continue
		var ok := true
		for u in used:
			if u.distance_squared_to(v) < ELITE_GAP * ELITE_GAP: ok = false; break
		if not ok: continue
		used.append(v)
		_elite_slots.append(cell)
	_wave()
	_place_teams_rim()
	elite_kills = 0
	wave_t = WAVE

## đợt hồi sinh: mỗi ổ đủ NEST_N quái thường, mỗi chỗ tinh anh trống có lại tinh anh
func _wave() -> void:
	var per := {}
	var taken := {}
	for m in mons:
		if m.nest >= 0 and not m.elite and not m.boss: per[m.nest] = per.get(m.nest, 0) + 1
		if m.elite: taken[m.slot] = true
	for k in nests.size():
		for j in NEST_N - per.get(k, 0): _spawn(k, false)
	for k in _elite_slots.size():
		if taken.has(k): continue
		var cell: int = sim.free_cell_near(_elite_slots[k] % WorldDef.W, _elite_slots[k] / WorldDef.W, null)
		if cell < 0: continue
		var e := _add_mon({"type": TYPES[k % TYPES.size()], "nest": -1, "elite": true, "boss": false, "hp": roundi(4.0 * mul())}, cell)
		e.home = Vector2(_elite_slots[k] % WorldDef.W, _elite_slots[k] / WorldDef.W)
		e.slot = k

func _spawn(nest: int, elite: bool) -> void:
	var n: Dictionary = nests[nest]
	var cell := sim.free_cell_near(n.c + sim.rng.randi_range(-NEST_R + 2, NEST_R - 2), n.r + sim.rng.randi_range(-NEST_R + 2, NEST_R - 2), null)
	if cell < 0: return
	var hp := roundi((4.0 if elite else 1.0) * mul()) + (0 if elite else (campaign - 1) / 2)
	_add_mon({"type": n.type, "nest": nest, "elite": elite, "boss": false, "hp": hp}, cell)

func _add_mon(d: Dictionary, cell: int) -> Dictionary:
	var c := cell % WorldDef.W; var r := cell / WorldDef.W
	d.merge({"id": _next, "c": c, "r": r, "tc": c, "tr": r, "x": (c + 0.5) * WorldDef.T, "y": (r + 0.5) * WorldDef.T,
		"max_hp": d.hp, "dir": "down", "phase": sim.rng.randf() * 4.0, "hurt": 0.0, "stun": 0.0})
	_next += 1
	mons.append(d)
	return d

func _spawn_boss() -> void:
	boss_spawned = true
	boss_t = 0.0
	var hp := roundi((20.0 + 2.0 * sim.players.size()) * mul() * 10.0)   # boss rất trâu: gấp 10 lần
	var cell := sim.free_cell_near(arena.x, arena.y, null)
	_add_mon({"type": "boss", "nest": -1, "elite": false, "boss": true, "hp": hp}, cell if cell >= 0 else arena.y * WorldDef.W + arena.x)
	attack = "charge"; attack_t = 20.0; _att_i = 0
	sim.events.append({"type": "boss_spawn", "name": arena_name})

func boss() -> Dictionary:
	for m in mons:
		if m.boss: return m
	return {}

func elites_left() -> int:
	var n := 0
	for m in mons:
		if m.elite: n += 1
	return n

func stage() -> int:
	if boss_spawned: return 3
	return 2 if not unlocked.is_empty() else 1

func respawn_cell(p: WPlayer) -> int:
	for q in sim.players:
		if q != p and q.team == p.team and q.state == WPlayer.ALIVE:
			var c := sim.free_cell_near(q.col(), q.row(), p)
			if c >= 0: return c
	return rim_cell(p, sim.rng.randf() * TAU)

## người chơi vào bản đồ: thả ở vành ngoài rìa
func spawn_cell(p: WPlayer) -> int:
	return rim_cell(p, sim.rng.randf() * TAU)

## ô trống ở VÀNH NGOÀI RÌA bản đồ (cách tâm ≥ RIM_MIN, ngoài vòng ổ quái 200 ô) theo hướng góc ang
func rim_cell(p: WPlayer, ang: float) -> int:
	var C := Vector2(arena)
	for k in 12:
		var a := ang + (0.0 if k == 0 else sim.rng.randf_range(-0.4, 0.4) * k)
		var dir := Vector2(cos(a), sin(a))
		var rad := RIM_MAX
		while rad >= RIM_MIN:
			var want := C + dir * rad
			if WorldMap.inside(int(want.x), int(want.y)):
				var cell := sim.free_cell_near(int(want.x), int(want.y), p)
				if cell >= 0:
					var v := Vector2(cell % WorldDef.W, cell / WorldDef.W)
					if v.distance_to(want) < 8.0 and v.distance_to(C) >= RIM_MIN: return cell
			rad -= 4.0
	return super.spawn_cell(p)

## mở chiến dịch: mỗi đội một điểm thả ở vành ngoài, các đội rải đều quanh vành
func _place_teams_rim() -> void:
	var teams := {}
	for p in sim.players:
		if not teams.has(p.team): teams[p.team] = []
		teams[p.team].append(p)
	var order := teams.keys()
	order.shuffle()
	var a0 := sim.rng.randf() * TAU
	for k in order.size():
		var ang := a0 + TAU * k / maxi(1, order.size())
		var first: WPlayer = teams[order[k]][0]
		var base := rim_cell(first, ang)
		for p: WPlayer in teams[order[k]]:
			var cell := sim.free_cell_near(base % WorldDef.W, base / WorldDef.W, p)
			if cell >= 0: sim._place(p, cell)

# ---------------------------------------------------------------- quái mỗi nhịp
func play_tick(dt: float) -> void:
	var T := WorldDef.T
	# đợt hồi sinh mỗi 2 phút
	wave_t -= dt
	if wave_t <= 0.0:
		wave_t = WAVE
		_wave()
		sim.events.append({"type": "mon_wave"})
	for k in range(fx.size() - 1, -1, -1):
		fx[k].t -= dt
		if fx[k].t <= 0.0: fx.remove_at(k)
	# boss: chiêu + giờ
	var B := boss()
	if boss_spawned and not B.is_empty():
		boss_t += dt
		attack_t -= dt
		var enraged: bool = B.hp <= B.max_hp * 0.3
		if attack_t <= 0.0:
			_att_i += 1
			attack = ATTACKS[_att_i % ATTACKS.size()]
			attack_t = 10.0 if enraged else 20.0
			_boss_attack(B, enraged)
		elif attack == "ink" and fmod(attack_t, 4.0) < dt:
			_boss_attack(B, enraged)
	# di chuyển + trúng nước + chạm người
	_tick += 1
	for m in mons.duplicate():
		# quái không có người chơi nào trong 24 ô: "ngủ" (không đi, không xét nước) — xét lại mỗi nửa giây, lệch nhịp theo id
		if (_tick + m.id) % 15 == 0: m.sleep = not m.boss and sim.players_near(int(m.x / T), int(m.y / T), 24).is_empty()
		if m.get("sleep", false): continue
		m.hurt = maxf(0.0, m.hurt - dt)
		m.stun = maxf(0.0, m.stun - dt)
		_hit_check(m)
		if m.get("dead", false): continue
		if m.stun <= 0.0: _move(m, dt)
		var rad := T * (1.0 if m.boss else (0.7 if m.elite else 0.6))
		for p: WPlayer in sim.players_near(int(m.x / T), int(m.y / T), 2 if m.boss else 1):
			if p.state == WPlayer.ALIVE and absf(p.x - m.x) < rad and absf(p.y - m.y) < rad:
				sim.trap(p, -1)

func _speed(m: Dictionary) -> float:
	if m.boss:
		var s := 1.0 if attack != "charge" else 2.2
		return s * (1.3 if m.hp <= m.max_hp * 0.3 else 1.0)
	return 1.0 if m.elite else 2.0

func _move(m: Dictionary, dt: float) -> void:
	var T := WorldDef.T
	var goal := Vector2((m.tc + 0.5) * T, (m.tr + 0.5) * T)
	var pos := Vector2(m.x, m.y)
	var step := _speed(m) * T * dt
	if pos.distance_to(goal) > step:
		pos += (goal - pos).normalized() * step
		m.x = pos.x; m.y = pos.y
		return
	m.x = goal.x; m.y = goal.y
	m.c = m.tc; m.r = m.tr
	# ô kế tiếp: đuổi người gần trong 6 ô (boss 14), không thì lang thang quanh ổ / đấu trường
	var tgt := Vector2.INF
	var see := 8 if m.boss else 6
	var bd := 1e9
	for p: WPlayer in sim.players_near(m.c, m.r, see):
		if p.state != WPlayer.ALIVE: continue
		var d := float(absi(p.col() - m.c) + absi(p.row() - m.r))
		if d < bd: bd = d; tgt = Vector2(p.col(), p.row())
	var home: Vector2 = Vector2(arena) if m.boss else (m.home if m.has("home") else (Vector2(nests[m.nest].c, nests[m.nest].r) if m.nest >= 0 else Vector2(m.c, m.r)))
	var leash := 16.0 if m.boss else (3.0 if m.elite else float(NEST_R + 4))
	if tgt != Vector2.INF and tgt.distance_to(home) > leash + 4.0: tgt = Vector2.INF
	var opts: Array = []
	for d in WorldSim.DIR_LIST:
		var v: Vector2i = WorldSim.DIRS[d]
		var c: int = m.c + v.x; var r: int = m.r + v.y
		if not WorldMap.inside(c, r) or not WorldDef.open(sim.map.tiles[r * WorldDef.W + c]) or sim.bombs.has(r * WorldDef.W + c): continue
		if Vector2(c, r).distance_to(home) > leash and Vector2(c, r).distance_to(home) > Vector2(m.c, m.r).distance_to(home): continue
		opts.append([d, c, r])
	if opts.is_empty(): return
	var pick: Array = opts[sim.rng.randi_range(0, opts.size() - 1)]
	if tgt != Vector2.INF and sim.rng.randf() < 0.8:
		var best := 1e9
		for o in opts:
			var dd := Vector2(o[1], o[2]).distance_to(tgt)
			if dd < best: best = dd; pick = o
	m.tc = pick[1]; m.tr = pick[2]; m.dir = pick[0]

## tia nước ở ô quái (boss: cả 3×3) → mất 1 máu (tinh anh/boss: chỉ đội đã mở khoá)
func _hit_check(m: Dictionary) -> void:
	if m.hurt > 0.0: return
	var T := WorldDef.T
	var c := int(m.x / T); var r := int(m.y / T)
	var R := 1 if m.boss or m.elite else 0   # tinh anh / boss to: tia nước trúng vùng 3×3
	var owner := -2
	for dr in range(-R, R + 1):
		for dc in range(-R, R + 1):
			var f = sim.flames.get((r + dr) * WorldDef.W + c + dc)
			if f != null: owner = f.owner; break
		if owner != -2: break
	if owner == -2: return
	var p := sim.player_by_id_fast(owner)
	if p == null: return
	if (m.elite or m.boss) and not unlocked.has(p.team):
		m.hurt = HURT_T
		fx.append({"kind": "text", "x": m.x, "y": m.y - 50, "t": 1.0, "text": Lang.t("🔒 Need %d monsters") % UNLOCK})
		return
	m.hp -= 1
	m.hurt = HURT_T
	if m.boss: dmg[p.id] = dmg.get(p.id, 0) + 1
	if m.hp > 0: return
	m.dead = true
	mons.erase(m)
	if sim.rng.randf() < (1.0 if m.elite else 0.15):
		var cell := c + r * WorldDef.W
		if WorldDef.open(sim.map.tiles[cell]) and not sim.items.has(cell): sim.items[cell] = sim._random_item()
	if m.boss:
		boss_dead = true
		last_info = {"last": p.name}
		_loot(c, r)
		sim.events.append({"type": "boss_down", "p": p})
	elif m.elite:
		p.coin_s += 2
		elite_kills += 1
		sim.events.append({"type": "elite_down", "p": p, "left": maxi(0, ELITES - elite_kills)})
		if elite_kills >= ELITES and not boss_spawned: _spawn_boss()
	else:
		my_kills[p.id] = my_kills.get(p.id, 0) + 1
		kills[p.team] = kills.get(p.team, 0) + 1
		if kills[p.team] >= UNLOCK and not unlocked.has(p.team):
			unlocked[p.team] = true
			sim.events.append({"type": "unlock", "team": p.team, "who": team_label(p.team)})

## Đại Boss ngã: mưa xu VÀNG cực lớn quanh chỗ ngã (100% xu vàng), ai nhặt được là của người đó
const LOOT := 400           # số túi / đồng xu rơi ra
const LOOT_R := 50          # rải đều trên các ô trống trong bán kính này quanh chỗ boss ngã
func _loot(c0: int, r0: int) -> void:
	var cells: Array = []
	for dr in range(-LOOT_R, LOOT_R + 1):
		for dc in range(-LOOT_R, LOOT_R + 1):
			if dc * dc + dr * dr > LOOT_R * LOOT_R or not WorldMap.inside(c0 + dc, r0 + dr): continue
			var i := (r0 + dr) * WorldDef.W + c0 + dc
			if sim.map.tiles[i] == WorldDef.EMPTY and not sim.bombs.has(i): cells.append(i)
	cells.shuffle()
	var n := 0
	for i in cells.slice(0, LOOT):
		sim.items[i] = "coin_gold"   # 100% xu vàng
		n += 1
	sim.flames.clear()   # dọn tia nước còn sót để xu không bị cuốn mất
	sim.events.append({"type": "boss_loot", "n": n})

func _boss_attack(B: Dictionary, enraged: bool) -> void:
	var T := WorldDef.T
	var c := int(B.x / T); var r := int(B.y / T)
	match attack:
		"ink":   # phun mực: tia nước hình chữ thập dài 5 (nổi giận: 7) quanh boss
			var n := 7 if enraged else 5
			for d in WorldSim.DIR_LIST:
				var v: Vector2i = WorldSim.DIRS[d]
				for s in range(2, n + 1):
					var cc := c + v.x * s; var rr := r + v.y * s
					if not WorldMap.inside(cc, rr): break
					var i := rr * WorldDef.W + cc
					var t := sim.map.tiles[i]
					if t == WorldDef.BOX: sim._break_box(cc, rr); break
					if not WorldDef.open(t): break
					sim._flame(i, d, s == n, -1)
		"summon":   # gọi 4 (nổi giận: 6) quái thường quanh mình
			for k in (6 if enraged else 4):
				var cell := sim.free_cell_near(c + sim.rng.randi_range(-4, 4), r + sim.rng.randi_range(-4, 4), null)
				if cell >= 0: _add_mon({"type": TYPES[k % 3], "nest": -1, "elite": false, "boss": false, "hp": 1}, cell)
	sim.events.append({"type": "boss_attack", "attack": attack})

func round_over() -> Dictionary:
	if boss_dead: return {"winner_team": -1, "ok": true, "reason": Lang.t("The Big Boss is down! Last hit: %s") % last_info.get("last", "?")}
	return {}

func on_round_end(res: Dictionary) -> void:
	var total := 0
	for k in dmg: total += dmg[k]
	var top: Array = []
	for p in sim.players:
		var coins: int = int(my_kills.get(p.id, 0)) / 10
		if res.ok and total > 0:
			var share := float(dmg.get(p.id, 0)) / total
			coins += roundi(share * 20.0)
			if p.name == last_info.get("last", ""): coins += 3
		if coins > 0: p.coin_s += coins
		top.append([p.name, dmg.get(p.id, 0), my_kills.get(p.id, 0)])
	top.sort_custom(func(a, b): return a[1] * 1000 + a[2] > b[1] * 1000 + b[2])
	last_info.top = top.slice(0, 3)
	last_info.total = total
	_next_campaign = res.ok
	mons.clear()

# ---------------------------------------------------------------- máy
## né quái sát bên; quái thẳng hàng trong tầm → đặt bóng (khi chạy thoát được)
func ai_think(p: WPlayer, here: int, danger: Dictionary) -> bool:
	if rphase != "play" or p.state != WPlayer.ALIVE: return false
	var T := WorldDef.T
	var near: Dictionary = {}
	var nd := 1e9
	var unl := unlocked.has(p.team)
	for m in mons:
		var d := absf(m.x - p.x) / T + absf(m.y - p.y) / T
		if unl and (m.elite or m.boss): d -= 4.0   # đã mở khoá: nhắm tinh anh / boss trước
		if d < nd: nd = d; near = m
	if not near.is_empty(): nd = absf(near.x - p.x) / T + absf(near.y - p.y) / T
	if near.is_empty() or nd > 8.0: return false
	var mc := int(near.x / T); var mr := int(near.y / T)
	var hurtable: bool = not (near.elite or near.boss) or unl
	var big := 1 if near.elite or near.boss else 0
	var aligned := absi(mc - p.col()) <= big or absi(mr - p.row()) <= big
	if hurtable and p.bombs_out < p.bombs_max and aligned and absi(mc - p.col()) + absi(mr - p.row()) <= p.power + big and sim._can_escape(p, p.col(), p.row()):
		sim.place_bomb(p); p.ai_think = 0.0
		return true
	if nd < 2.2:
		var away := Vector2(p.x - near.x, p.y - near.y).normalized()
		var st := sim._step_toward(p, here, Vector2(p.x, p.y) / T + away * 6.0, danger)
		if not st.is_empty(): p.ai_mode = "flee"; p.ai_path = st; return true
	return false

## đội đã mở khoá: đi thẳng tới tinh anh / boss gần nhất (xa hơn 5 ô), không bị đồ / hộp kéo đi chỗ khác
var _fg := {}                 # id máy -> [khoảng cách tốt nhất, sim.time lần cuối tiến gần hơn, tắt tới lúc]
func ai_force_goal(p: WPlayer) -> Vector2:
	if rphase != "play" or not unlocked.has(p.team): return Vector2.INF
	var st: Array = _fg.get(p.id, [1e9, sim.time, 0.0])
	if sim.time < st[2]: return Vector2.INF   # vừa bị kẹt (nước / vực chắn): để AI thường tự đi vòng một lúc
	var best: Dictionary = {}
	var bd := 1e18
	for m in mons:
		if not (m.elite or m.boss): continue
		var d := Vector2(m.x - p.x, m.y - p.y).length_squared()
		if d < bd: bd = d; best = m
	if best.is_empty(): return Vector2.INF
	# đích: ô thẳng hàng với quái, cách đúng tầm bóng (để ai_think đặt bóng trúng)
	var mc := Vector2(int(best.x / WorldDef.T), int(best.y / WorldDef.T))
	var me := Vector2(p.col(), p.row())
	var off := float(mini(p.power, 3) + 1)
	var goal := mc + (Vector2(signf(me.x - mc.x), 0) if absf(me.x - mc.x) >= absf(me.y - mc.y) else Vector2(0, signf(me.y - mc.y))) * off
	var dist := me.distance_to(goal)
	if dist <= 1.5: return Vector2.INF
	if dist < st[0] - 0.5: st[0] = dist; st[1] = sim.time
	elif sim.time - st[1] > 8.0: st = [1e9, sim.time, sim.time + 12.0]   # 8 giây không tiến gần hơn → nghỉ 12 giây
	_fg[p.id] = st
	return goal

## rảnh: chưa mở khoá → ổ quái gần nhất; đã mở → tinh anh / boss
func ai_goal(p: WPlayer) -> Vector2:
	if rphase != "play": return Vector2.INF
	var T := WorldDef.T
	if unlocked.has(p.team):
		var best := Vector2.INF
		var bd := 1e18
		for m in mons:
			if not (m.elite or m.boss): continue
			var d := Vector2(m.x - p.x, m.y - p.y).length_squared()
			if d < bd: bd = d; best = Vector2(m.x, m.y) / T
		if best != Vector2.INF: return best + Vector2(sim.rng.randi_range(-3, 3), sim.rng.randi_range(-3, 3))
	var bn := Vector2.INF
	var bdn := 1e18
	for n in nests:
		var d := Vector2(n.c - p.col(), n.r - p.row()).length_squared()
		if d < bdn: bdn = d; bn = Vector2(n.c, n.r)
	return bn + Vector2(sim.rng.randi_range(-5, 5), sim.rng.randi_range(-5, 5)) if bn != Vector2.INF else bn

# ---------------------------------------------------------------- HUD + vẽ
func board_score(p: WPlayer) -> int: return my_kills.get(p.id, 0)

func hud_status(me: WPlayer) -> String:
	var k: int = kills.get(me.team, 0)
	var s := Lang.t("Campaign %d • Stage %d • ") % [campaign, stage()]
	s += (Lang.t("Team monsters %d/%d 🔒") % [k, UNLOCK]) if not unlocked.has(me.team) else Lang.t("Team monsters %d ✅ unlocked") % k
	if not boss_spawned: s += Lang.t(" • Elites down %d/%d") % [mini(elite_kills, ELITES), ELITES]
	else:
		s += Lang.t(" • 👾 Boss at the center")
	s += Lang.t(" • Respawn in %d:%02d") % [int(wave_t) / 60, int(wave_t) % 60]
	return s

func hud_center(me: WPlayer) -> String:
	if rphase == "prep":
		return Lang.t("CAMPAIGN %d\nStarts in %d") % [campaign, ceili(rt)] + "\n" + Lang.t("Defeat %d monsters with your team to unlock elites & the boss") % UNLOCK
	if rphase == "result":
		var head := Lang.t("VICTORY! 🎉") if last_result.get("ok", false) else Lang.t("CAMPAIGN FAILED")
		var lines := [head, String(last_result.get("reason", ""))]
		var medals := ["🥇", "🥈", "🥉"]
		var top: Array = last_info.get("top", [])
		for k in top.size():
			if top[k][1] > 0 or top[k][2] > 0: lines.append(Lang.t("%s %s — %d boss damage • %d monsters") % [medals[k], top[k][0], top[k][1], top[k][2]])
		lines.append(Lang.t("New campaign in %d") % ceili(rt))
		return "\n".join(lines)
	var B := boss()
	if not B.is_empty():
		var n := 20
		var f := ceili(float(B.hp) / B.max_hp * n)
		var s := Lang.t("👾 BIG BOSS") + "  " + "█".repeat(f) + "░".repeat(n - f) + "  %d%%" % ceili(100.0 * B.hp / B.max_hp)
		if B.hp <= B.max_hp * 0.3: s += "  😡"
		return s
	return ""

func draw_world(ci: CanvasItem, view: Rect2i, now: float) -> void:
	var T := WorldDef.T
	var vr := Rect2(view.position * T, view.size * T).grow(T * 3)
	var font := ThemeDB.fallback_font
	for n in nests:
		var c := Vector2(n.c + 0.5, n.r + 0.5) * T
		if not vr.grow(NEST_R * T).has_point(c): continue
		ci.draw_arc(c, NEST_R * T, 0, TAU, 64, Color(0.75, 0.3, 1.0, 0.35), 3.0)
	if boss_spawned and vr.grow(16 * T).has_point((Vector2(arena) + Vector2(0.5, 0.5)) * T):
		ci.draw_arc((Vector2(arena) + Vector2(0.5, 0.5)) * T, 16 * T, 0, TAU, 96, Color(1, 0.2, 0.3, 0.6 + 0.2 * sin(now / 200.0)), 5.0)
	for f in fx:
		var a2: float = clampf(f.t, 0.0, 1.0)
		ci.draw_string_outline(font, Vector2(f.x - 80, f.y - (1.0 - a2) * 20.0), f.text, HORIZONTAL_ALIGNMENT_CENTER, 160, 14, 4, Color(0, 0, 0, a2))
		ci.draw_string(font, Vector2(f.x - 80, f.y - (1.0 - a2) * 20.0), f.text, HORIZONTAL_ALIGNMENT_CENTER, 160, 14, Color(1, 0.8, 0.8, a2))

## quái xếp chiều sâu cùng nhân vật + khối cao (không bị cột / nhà phía dưới đè lên)
func world_sprites(ci: CanvasItem, view: Rect2i, now: float) -> Array:
	var T := WorldDef.T
	var vr := Rect2(view.position * T, view.size * T).grow(T * 3)
	var tnow := Time.get_ticks_msec()
	var out := []
	for m in mons:
		if not vr.has_point(Vector2(m.x, m.y)): continue
		out.append([m.y + 4.0, _draw_mon.bind(ci, m, now, tnow), Vector2(m.x, m.y)])
	return out

func _draw_mon(ci: CanvasItem, m: Dictionary, now: float, tnow: int) -> void:
	var T := WorldDef.T
	var font := ThemeDB.fallback_font
	if true:
		var spec: Dictionary = SPR[m.type]
		var sheet: Texture2D = Shop.tex(spec.src)
		var s: float = spec.size * (2.3 if m.elite else (2.6 if m.boss else 1.3))
		var a := 0.55 if m.hurt > 0.0 else 1.0
		var tint: Color = nests[m.nest].tint if m.nest >= 0 and not m.boss else (Color(1, 0.92, 0.6) if m.elite else Color.WHITE)
		if m.elite:
			ci.draw_circle(Vector2(m.x, m.y + 10), T * 0.9, Color(1, 0.8, 0.2, 0.25 + 0.1 * sin(now / 150.0)))
		ci.draw_set_transform(Vector2(m.x, m.y + 12), 0, Vector2(1, 0.35))
		ci.draw_circle(Vector2.ZERO, s * 0.32, Color(0, 0, 0, 0.25))
		ci.draw_set_transform_matrix(Transform2D.IDENTITY)
		if sheet != null:
			var cell := sheet.get_width() / 4.0
			var rf: Array = spec.hurt if m.hurt > 0.0 and spec.has("hurt") else spec.get(m.dir, spec.down)
			var col := int(tnow / spec.ms + m.phase) % 4
			var pos := Vector2(m.x, m.y + 10 - s * 0.4 + (sin(now / 200.0 + m.phase) * 2.0 - 8.0 if m.type == "bat" else 0.0))
			ci.draw_set_transform(pos, 0, Vector2(-1 if rf[1] else 1, 1))
			ci.draw_texture_rect_region(sheet, Rect2(-s / 2, -s / 2, s, s), Rect2(col * cell, rf[0] * cell, cell, cell), Color(tint.r, tint.g, tint.b, a))
			ci.draw_set_transform_matrix(Transform2D.IDENTITY)
		else:
			ci.draw_circle(Vector2(m.x, m.y), s * 0.4, Color(0.6, 0.2, 0.8, a))
		if m.max_hp > 1:
			var w := 120.0 if m.boss else 44.0
			var top: float = m.y - s * 0.72
			ci.draw_rect(Rect2(m.x - w / 2 - 1, top - 1, w + 2, 8), Color(0, 0, 0, 0.7))
			ci.draw_rect(Rect2(m.x - w / 2, top, w * m.hp / m.max_hp, 6), Color("#f43f5e"))
			if m.elite:
				ci.draw_string_outline(font, Vector2(m.x - 40, top - 4), Lang.t("ELITE"), HORIZONTAL_ALIGNMENT_CENTER, 80, 12, 4, Color.BLACK)
				ci.draw_string(font, Vector2(m.x - 40, top - 4), Lang.t("ELITE"), HORIZONTAL_ALIGNMENT_CENTER, 80, 12, Color("#fde047"))

func draw_minimap(ci: CanvasItem, k: Vector2, big: bool) -> void:
	var s := 2.0 if big else 1.0
	for n in nests:
		ci.draw_arc(Vector2(n.c, n.r) * k, NEST_R * k.x, 0, TAU, 16, Color(0.75, 0.3, 1.0, 0.8), 1.0 * s)
	for m in mons:
		if not (m.elite or m.boss): continue
		var pos := Vector2(m.x, m.y) / WorldDef.T * k
		ci.draw_circle(pos, (6.0 if m.boss else 3.5) * s, Color.BLACK)
		ci.draw_circle(pos, (5.0 if m.boss else 2.5) * s, Color("#f43f5e") if m.boss else Color("#fde047"))
