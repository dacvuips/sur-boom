class_name WorldSim
extends RefCounted
## Mô phỏng bản đồ lớn (dùng cho mọi chế độ). Thiết kế để 100 người chạy mượt:
##  • nhịp cố định 30 Hz (TICK), tách khỏi khung hình vẽ; bên vẽ nội suy vị trí px/py → x/y
##  • bóng / tia nước / vật phẩm / hộp đang vỡ: Dictionary theo chỉ số ô → tra cứu O(1), không quét lưới
##  • lưới không gian (bucket 8×8 ô) cho người: tìm người gần (cứu, chọc bóng, AI) không phải duyệt 100×100
##  • AI chia lượt: mỗi nhịp chỉ ~1/10 số máy "suy nghĩ" (BFS giới hạn bán kính), còn lại chỉ đi theo đường đã tính
##  • mọi thay đổi ô qua WorldMap.set_tile → chỉ chunk bị đổi phải vẽ lại
## Mô phỏng không đụng tới Node/vẽ → chạy được trên máy chủ không màn hình (tools/world_bench.gd).

const T := WorldDef.T
const W := WorldDef.W
const TICK := 1.0 / 30.0
const FUSE := 2.6
const FLAME_TIME := 0.5
const TRAP_TIME := 4.2
const BOX_BREAK := 0.4
const ITEM_DROP := 0.40          # hộp vỡ: 40% rơi đồ, loại đồ ngẫu nhiên theo ITEM_ODDS (MỌI vật phẩm của trận thường + xu)
const ITEM_ODDS := {
	"bomb": 26, "fire": 26, "speed": 20, "maxfire": 2, "kick": 4, "remote": 3, "ultra_potion": 3, "red_devil": 3,
	"mount_slow_turtle": 2, "mount_turtle": 3, "mount_owl": 2, "mount_ufo": 2, "needle": 8, "shield": 7,
	"coin_bronze": 10, "coin_silver": 5, "coin_gold": 2, "coin_pocket": 1,
	# món của bản gốc (loại 6 Găng, 10 Ma, 17 Quỷ Xanh trong bảng vật phẩm sàn của Survivor Boom.exe) + đồ túi rơi sàn
	"punch": 3, "ghost": 2, "green_devil": 2, "scanner": 2, "dart": 2, "spring": 2,
}
## món túi đồ rơi sàn: nhặt = +1 món đó (cộng cả vào Túi Đồ của người chơi, qua sự kiện "bag_gain")
const FLOOR_BAG := ["scanner", "dart", "spring"]
const GHOST_TIME := 8.0          # Ma: đi xuyên hộp / bóng nước
const CURSE_TIME := 8.0          # Quỷ Xanh: đảo phím di chuyển
const THROW_MIN := 3             # Găng: bóng bay tối thiểu 3 ô, gặp vật cản thì bay tiếp tới ô trống…
const THROW_MAX := 10            # …tối đa 10 ô
const OPPOSITE := {"up": "down", "down": "up", "left": "right", "right": "left"}
const SHIELD_TIME := 2.0
const POTION_TIME := 5.0
const DART_RANGE := 7
const KICK_STEP := 0.06          # bóng bị đá trượt 1 ô / 0.06 giây
const REGROW_TIME := 180.0       # hộp mọc lại ở chỗ cũ sau đúng 3 phút…
const REGROW_CLEAR := 4          # …và chỉ khi không ai đứng trong vòng 4 ô (không mọc đè/nhốt người)
const REGROW_RETRY := 8.0
const COUNTDOWN := 3.0
const BUCKET := 8
const BW := (WorldDef.W + BUCKET - 1) / BUCKET
const AI_PERIOD := 0.33         # mỗi máy suy nghĩ lại khoảng 3 lần/giây
const AI_RADIUS := 9            # tầm BFS của máy (ô)
const AI_VIEW := 14             # tầm nhìn kẻ địch (ô)
const DIRS := {"up": Vector2i(0, -1), "down": Vector2i(0, 1), "left": Vector2i(-1, 0), "right": Vector2i(1, 0)}
const DIR_LIST := ["up", "down", "left", "right"]
const STEP := [-WorldDef.W, WorldDef.W, -1, 1]   # cùng thứ tự DIR_LIST

var map: WorldMap
var mode: WorldMode
var players: Array[WPlayer] = []
var bombs := {}        # ô -> {c, r, owner, power, fuse, walk_ok: {id: true}}
var flames := {}       # ô -> {t, part, end, owner}
var items := {}        # ô -> mã vật phẩm (ITEM_ODDS)
var traps := {}        # ô -> {owner, kind}: bẫy túi đồ đặt trên sàn
var breaking := {}     # ô -> thời gian còn lại của hoạt cảnh vỡ
var events: Array = [] # bên vẽ đọc rồi xoá
var time := 0.0
var phase := "countdown"
var countdown := COUNTDOWN
var over := {}
var rng := RandomNumberGenerator.new()
var _box_gen := {}   # ô → số lần hộp ở ô đó đã vỡ (để box_loot() ra món mới cho hộp mọc lại)
var _loot_cache := {}   # ô → [lần vỡ, món] (Kính soi vẽ mỗi khung, khỏi tính lại)
var total_kills := 0
var perf := {"tick_ms": 0.0, "ai_ms": 0.0, "ai_runs": 0}

var _buckets := {}     # bucket -> Array[WPlayer]
var _bomb_buckets := {}
var _ai_cursor := 0
var _think_budget := 0
var _next_id := 0
var _regrow := {}        # giây (làm tròn) -> [ô chờ mọc lại]  — chia "xô" theo giây: mỗi nhịp chỉ xem xô đến hạn
var _regrow_sec := 0
var regrow_pending := 0
var bombs_locked := false   # Đại Chiến: pha chuẩn bị / tổng kết vòng → không đặt được bóng

func _init(m: WorldMap, md: WorldMode, seed := 0) -> void:
	map = m
	mode = md
	rng.seed = seed if seed != 0 else m.seed
	map.take_snapshot()
	mode.setup(self)

## cắt vòng tham chiếu sim ↔ chế độ (RefCounted) khi rời trận → không rò bộ nhớ
func dispose() -> void:
	if mode != null: mode.sim = null
	players.clear()
	_buckets.clear()
	_id_cache.clear()

# ================================================================ người chơi
func add_player(info: Dictionary, team: int) -> WPlayer:
	var p := WPlayer.new()
	p.id = _next_id; _next_id += 1
	p.name = info.get("name", Lang.t("Bot %d") % p.id)
	p.char_id = info.get("char", "")
	if p.char_id == "": p.char_id = Chars.CHARS[rng.randi_range(0, mini(11, Chars.CHARS.size() - 1))].id
	p.outfit = info.get("outfit", {})
	if p.outfit.is_empty() and info.get("bot", true): p.outfit = Shop.random_outfit(p.char_id)   # máy mặc đồ như trận thường
	p.bot = info.get("bot", true)
	p.local_slot = info.get("local_slot", -1)
	p.team = team
	var st: Dictionary = Chars.by_id(p.char_id).get("stats", {})
	p.bombs_max = st.get("bombs", 1); p.max_bombs = st.get("max_bombs", 6)
	p.power = st.get("power", 1); p.max_power = st.get("max_power", 7)
	p.speed = st.get("speed", 4); p.max_speed = st.get("max_speed", 8)
	p.base_stats = [p.bombs_max, p.power, p.speed]   # chỉ số mặc định của nhân vật: chết là trả về đúng mức này
	p.ai_skill = info.get("skill", rng.randf_range(0.45, 0.95))
	p.ai_think = rng.randf() * AI_PERIOD
	p.bar = info.get("bar", [])
	p.ext_blocks = info.get("ext_blocks", [])
	p.bag = info.get("bag", {}).duplicate()
	p.role = info.get("role", "")
	players.append(p)
	_id_cache.clear()
	_place(p, mode.spawn_cell(p))
	p.invuln = 0.0
	mode.on_join(p)
	return p

func remove_player(p: WPlayer) -> void:
	players.erase(p)
	_id_cache.clear()
	for b in bombs.values():
		if b.owner == p.id: b.owner = -1

func player_by_id(id: int) -> WPlayer:
	for p in players:
		if p.id == id: return p
	return null

func _place(p: WPlayer, cell: int) -> void:
	var c := cell % W
	var r := cell / W
	if map.tiles[cell] == WorldDef.BOX:
		map.set_tile(c, r, WorldDef.EMPTY)
	p.x = c * T + T / 2; p.y = r * T + T / 2
	p.px = p.x; p.py = p.y
	p.state = WPlayer.ALIVE
	p.trapped_t = 0.0; p.dead_t = 0.0
	p.invuln = mode.invuln_after_spawn()
	p.ai_path = PackedInt32Array()
	p.ai_think = 0.0
	p.mount = ""; p.stun = 0.0; p.shield_t = 0.0; p.potion_t = 0.0; p.cloak = 0.0; p.ghost = 0.0; p.curse = 0.0; p.scan = 0.0

## ô trống gần (c, r) nhất (vòng xoắn 5 ô) để thả người hồi sinh cạnh đồng đội
func free_cell_near(c: int, r: int, _p: WPlayer) -> int:
	for rad in range(0, 5):
		for dr in range(-rad, rad + 1):
			for dc in range(-rad, rad + 1):
				if maxi(absi(dr), absi(dc)) != rad: continue
				var cc := c + dc
				var rr := r + dr
				if not WorldMap.inside(cc, rr): continue
				var i := rr * W + cc
				if WorldDef.open(map.tiles[i]) and not bombs.has(i) and not flames.has(i) and _danger_at(cc, rr) > 1.2:
					return i
	return -1

# ================================================================ vòng mô phỏng
func step() -> void:
	var t0 := Time.get_ticks_usec()
	if events.size() > 4000: events.clear()
	for p in players:
		p.px = p.x; p.py = p.y
	if phase == "over": return
	if phase == "countdown":
		countdown -= TICK
		if countdown <= 0.0:
			phase = "play"
			events.append({"type": "start"})
		return
	time += TICK
	_rebuild_buckets()
	var a0 := Time.get_ticks_usec()
	_ai_tick()
	perf.ai_ms = (Time.get_ticks_usec() - a0) / 1000.0
	for p in players: _update_player(p)
	_update_bombs()
	_update_flames()
	_update_breaking()
	_update_regrow()
	_touches()
	mode.on_tick(TICK)
	var end := mode.check_end()
	if not end.is_empty():
		over = end
		phase = "over"
		events.append({"type": "over", "res": end})
	perf.tick_ms = (Time.get_ticks_usec() - t0) / 1000.0

func _rebuild_buckets() -> void:
	_buckets.clear()
	for p in players:
		if p.state == WPlayer.DEAD: continue
		var k := (int(p.y / T) / BUCKET) * BW + int(p.x / T) / BUCKET
		if _buckets.has(k): _buckets[k].append(p)
		else: _buckets[k] = [p]

## người còn trong vòng rad ô quanh (c, r) — chỉ duyệt các bucket phủ vùng đó
func players_near(c: int, r: int, rad: int) -> Array:
	var out := []
	for by in range(maxi(0, (r - rad) / BUCKET), mini(BW - 1, (r + rad) / BUCKET) + 1):
		for bx in range(maxi(0, (c - rad) / BUCKET), mini(BW - 1, (c + rad) / BUCKET) + 1):
			var l = _buckets.get(by * BW + bx)
			if l != null: out.append_array(l)
	return out

# ================================================================ di chuyển (có trượt góc như trận thường)
func walkable(c: int, r: int, p: WPlayer) -> bool:
	if c < 0 or r < 0 or c >= W or r >= WorldDef.H: return false
	var i := r * W + c
	# Đĩa Bay (như web): bay qua hộp phá được; khối cứng, nước và bóng nước vẫn chặn
	var through := p != null and p.mount == "ufo"
	if not WorldDef.open(map.tiles[i]) and not (through and map.tiles[i] == WorldDef.BOX): return false
	var b = bombs.get(i)
	return b == null or b.walk_ok.has(p.id)

func _move(p: WPlayer, dir: String, d: float) -> bool:
	var v: Vector2i = DIRS[dir]
	var col := int(p.x / T)
	var row := int(p.y / T)
	var cx := col * T + T / 2
	var cy := row * T + T / 2
	p.dir = dir
	if v.x != 0:
		var off := p.y - cy
		if absf(off) > 0.5:
			if walkable(col + v.x, row, p):
				if absf(off) >= d: p.y -= signf(off) * d; return true
				d -= absf(off)   # canh làn xong còn dư quãng → đi tiếp (băng chuyền đẩy lệch vẫn rời được)
			else:
				var lane := row + int(signf(off))
				if absf(off) > T * 0.2 and walkable(col + v.x, lane, p) and walkable(col, lane, p):
					p.y += signf(off) * minf(d, T - absf(off)); return true
				return false
		p.y = cy
		var nx := p.x + v.x * d
		if not walkable(col + v.x, row, p) and (nx > cx if v.x > 0 else nx < cx): nx = cx
		var moved := nx != p.x
		p.x = nx
		return moved
	var off2 := p.x - cx
	if absf(off2) > 0.5:
		if walkable(col, row + v.y, p):
			if absf(off2) >= d: p.x -= signf(off2) * d; return true
			d -= absf(off2)
		else:
			var lane2 := col + int(signf(off2))
			if absf(off2) > T * 0.2 and walkable(lane2, row + v.y, p) and walkable(lane2, row, p):
				p.x += signf(off2) * minf(d, T - absf(off2)); return true
			return false
	p.x = cx
	var ny := p.y + v.y * d
	if not walkable(col, row + v.y, p) and (ny > cy if v.y > 0 else ny < cy): ny = cy
	var moved2 := ny != p.y
	p.y = ny
	return moved2

func _update_player(p: WPlayer) -> void:
	match p.state:
		WPlayer.DEAD:
			p.dead_t += TICK
			if p.respawn_t > 0.0:
				p.respawn_t -= TICK
				if p.respawn_t <= 0.0:
					var cell := mode.respawn_cell(p)
					_place(p, cell)
					events.append({"type": "respawn", "p": p})
			return
		WPlayer.TRAPPED:
			p.trapped_t -= TICK
			_use_inputs(p)
			if p.state != WPlayer.TRAPPED: return
			if p.in_dir != "": _move(p, p.in_dir, p.speed_px() * TICK)
			if p.trapped_t <= 0.0: _out(p, player_by_id(p.trapped_by))
			return
	if p.invuln > 0.0: p.invuln -= TICK
	if p.shield_t > 0.0: p.shield_t -= TICK
	if p.potion_t > 0.0: p.potion_t -= TICK
	if p.cloak > 0.0: p.cloak -= TICK
	if p.reveal > 0.0: p.reveal -= TICK
	if p.curse > 0.0: p.curse -= TICK
	if p.ghost > 0.0: p.ghost -= TICK
	if p.scan > 0.0: p.scan -= TICK
	p.moving = false
	if p.stun > 0.0:
		p.stun -= TICK
	elif p.in_dir != "":
		var dir: String = OPPOSITE[p.in_dir] if p.curse > 0.0 else p.in_dir   # Quỷ Xanh: đảo phím
		var spd := p.speed_px()
		if p.state == WPlayer.ALIVE and p.mount != "ufo" and map.conveyors.get(p.cell(), "") == dir:
			spd = spd * MatchEngine.CONV_BOOST + MatchEngine.CONV_BOOST_ADD   # đi cùng chiều băng chuyền
		p.moving = _move(p, dir, spd * TICK)
		if p.moving: p.walk += TICK
		elif p.can_kick: _try_kick(p, dir)
	if not map.conveyors.is_empty() and map.conveyors.has(p.cell()): _conveyor(p)
	if p.in_bomb:
		p.in_bomb = false
		if p.zombie: mode.on_action(p)          # xác sống: Space = chạy nước rút
		elif p.stun <= 0.0 and not (p.punch and _throw_bomb(p)): place_bomb(p)   # có Găng + đứng trên bóng: ném
	_use_inputs(p)
	var i := p.cell()
	if traps.has(i): _step_trap(p, i)
	if flames.has(i) and p.invuln <= 0.0:
		trap(p, flames[i].owner)
		return
	if items.has(i) and not p.zombie:
		var k: String = items[i]
		# cưỡi Đĩa Bay vẫn nhặt được tiền (xu) trên sàn, chỉ không nhặt vật phẩm khác (như web)
		if p.mount != "ufo" or k.begins_with("coin_"):
			_apply_item(p, k)
			items.erase(i)
			events.append({"type": "item", "p": p, "c": i % W, "r": i / W, "key": k})

## vật phẩm nhặt trên sàn (y như trận thường) + xu
func _apply_item(p: WPlayer, t: String) -> void:
	match t:
		"bomb": p.bombs_max = mini(p.max_bombs, p.bombs_max + 1)
		"fire": p.power = mini(p.max_power, p.power + 1)
		"speed": p.speed = mini(p.max_speed, p.speed + 1)
		"maxfire", "ultra_potion": p.power = p.max_power
		"kick": p.can_kick = true
		"remote": p.remote = true   # máy (BotBrain) biết kích nổ khi bắt được địch; máy ở xa để bóng tự nổ sau 8 giây
		"red_devil": p.speed = p.max_speed; p.can_kick = true
		"needle": p.needles = mini(3, p.needles + 1)
		"shield": p.shields = mini(4, p.shields + 1)
		"mount_slow_turtle": p.mount = "slow_turtle"
		"mount_turtle": p.mount = "turtle"
		"mount_owl": p.mount = "owl"
		"mount_ufo": p.mount = "ufo"
		"coin_bronze": p.coin_b += 1
		"coin_silver": p.coin_s += 1
		"coin_gold": p.coin_g += 1
		"coin_pocket": p.coin_g += 5
		"cure":   # thuốc giải: đang nhiễm độc thì khỏi ngay, không thì mang theo 1 lọ
			if p.infect > 0.0: p.infect = 0.0; p.invuln = maxf(p.invuln, 1.5); events.append({"type": "cured", "p": p})
			else: p.antidotes = 1
		# exe gốc ghi: "Space: đặt bóng nước (có găng: ném bom qua tường)"
		"punch": p.punch = true
		# Ma / Quỷ Xanh: bản gốc tính tác dụng trên máy chủ (exe chỉ nhận cờ gh/dev) → tác dụng tự đặt theo tên
		"ghost": p.ghost = GHOST_TIME
		"green_devil": p.curse = CURSE_TIME
		"scanner", "dart", "spring": _gain_bag(p, t)

## +1 món túi đồ nhặt dưới sàn: dùng được ngay trong trận (tự lên ô trống của thanh 8 ô nếu chưa gắn),
## và cộng vào Túi Đồ của người chơi (bên vẽ đọc sự kiện "bag_gain" → main cộng vào kho)
func _gain_bag(p: WPlayer, k: String) -> void:
	p.bag[k] = int(p.bag.get(k, 0)) + 1
	if not p.bar.has(k):
		p.bar = p.bar.duplicate()
		if p.bar.size() < BagItems.BAR_SIZE: p.bar.resize(BagItems.BAR_SIZE)
		for s in BagItems.BAR_SIZE:
			if p.bar[s] == null or p.bar[s] == "": p.bar[s] = k; break
	events.append({"type": "bag_gain", "p": p, "key": k})

## Găng: đứng trên bóng nước → ném bóng đó theo hướng đang nhìn, bay qua tường/hộp tới ô trống đầu tiên cách ≥ 3 ô
func _throw_bomb(p: WPlayer) -> bool:
	if p.state != WPlayer.ALIVE: return false
	var i := p.cell()
	var b = bombs.get(i)
	if b == null or b.get("slide", "") != "": return false
	var d: Vector2i = DIRS[p.dir]
	for st in range(THROW_MIN, THROW_MAX + 1):
		var c := p.col() + d.x * st
		var r := p.row() + d.y * st
		if not WorldMap.inside(c, r): return false
		var j := r * W + c
		if not WorldDef.open(map.tiles[j]) or bombs.has(j): continue
		bombs.erase(i)
		var bk: int = (b.r / BUCKET) * BW + b.c / BUCKET
		if _bomb_buckets.has(bk):
			_bomb_buckets[bk].erase(i)
			if _bomb_buckets[bk].is_empty(): _bomb_buckets.erase(bk)
		b.c = c; b.r = r; b.walk_ok.clear()
		for q: WPlayer in players_near(c, r, 1):   # rơi trúng chỗ người đứng: người đó vẫn bước ra được
			if q.state != WPlayer.DEAD and q.cell() == j: b.walk_ok[q.id] = true
		bombs[j] = b
		var nk := (r / BUCKET) * BW + c / BUCKET
		if _bomb_buckets.has(nk): _bomb_buckets[nk].append(j)
		else: _bomb_buckets[nk] = [j]
		events.append({"type": "throw", "p": p, "c": c, "r": r, "fc": i % W, "fr": i / W})
		return true
	return false

# ================================================================ túi đồ / Kim / Khiên / bóng điều khiển
func _use_inputs(p: WPlayer) -> void:
	if p.in_bag >= 0: use_bag(p, p.in_bag); p.in_bag = -1
	if p.in_ctrl:   # Ctrl: có bóng điều khiển trên sân thì kích nổ, không thì dùng món đang chọn
		if not trigger_remote(p): use_bag(p, sel_slot(p))
		p.in_ctrl = false
	if p.in_remote: trigger_remote(p); p.in_remote = false

func bag_count(p: WPlayer, k: String) -> int:
	if k == "": return 0
	var n := int(p.bag.get(k, 0))
	if k == "needle": n += p.needles
	elif k == "shield": n += p.shields
	return n

func sel_slot(p: WPlayer) -> int:
	if p.sel >= 0 and p.sel < p.bar.size() and bag_count(p, p.bar[p.sel]) > 0: return p.sel
	for i in p.bar.size():
		if bag_count(p, p.bar[i]) > 0: return i
	return maxi(p.sel, 0)

func use_needle(p: WPlayer) -> bool:
	if p.state != WPlayer.TRAPPED or p.needles <= 0: return false
	p.needles -= 1; _free(p, 0.8)
	return true

func use_shield(p: WPlayer) -> bool:
	if p.state != WPlayer.ALIVE or p.shields <= 0 or p.shield_t > 0.0: return false
	p.shields -= 1; p.shield_t = SHIELD_TIME; p.invuln = maxf(p.invuln, SHIELD_TIME)
	events.append({"type": "shield", "p": p})
	return true

func _free(p: WPlayer, inv: float) -> void:
	p.state = WPlayer.ALIVE; p.trapped_by = -1; p.trapped_t = 0.0; p.invuln = inv
	events.append({"type": "needle", "p": p})

## ô túi đồ i (giống MatchEngine.use_bag): trả true nếu dùng được (trừ 1 món, phát sự kiện "bag")
func use_bag(p: WPlayer, i: int) -> bool:
	if i < 0 or i >= p.bar.size(): return false
	var k: String = p.bar[i]
	if k == "": return false
	if int(p.bag.get(k, 0)) <= 0:
		var used := (k == "needle" and use_needle(p)) or (k == "shield" and use_shield(p))
		if used: p.sel = i
		return used
	var f := BagItems.fx(k)
	var alive := p.state == WPlayer.ALIVE
	var ok := false
	match f:
		"escape", "escape_safe", "escape_power":
			if p.state == WPlayer.TRAPPED:
				_free(p, {"escape": 0.8, "escape_safe": 2.0, "escape_power": 3.0}[f])
				if f == "escape_power": p.power = p.max_power
				ok = true
		"shield", "shield3":
			if alive and p.shield_t <= 0.0:
				var t := SHIELD_TIME if f == "shield" else 3.0
				p.shield_t = t; p.invuln = maxf(p.invuln, t)
				events.append({"type": "shield", "p": p}); ok = true
		"team_shield":
			if alive:
				for q in players:
					if q.team == p.team and q.state == WPlayer.ALIVE:
						q.shield_t = SHIELD_TIME; q.invuln = maxf(q.invuln, SHIELD_TIME)
				events.append({"type": "shield", "p": p}); ok = true
		"auto_shield":
			if alive: p.auto_shield += 1; ok = true
		"speed":
			if alive: p.potion_t = POTION_TIME; ok = true
		"spring": ok = _spring(p)
		"dart": ok = _dart(p)
		"drill":
			if alive:
				var d: Vector2i = DIRS[p.dir]
				var c := p.col() + d.x
				var r := p.row() + d.y
				if WorldMap.inside(c, r) and map.tiles[r * W + c] == WorldDef.BOX: _break_box(c, r); ok = true
		"trap":
			if alive and not traps.has(p.cell()): traps[p.cell()] = {"owner": p.id, "kind": k}; ok = true
		"cloak":
			if alive: p.cloak = 6.0; ok = true
		"scan":   # Kính soi: thấy món trong hộp 10 giây (hộp vỡ ra đúng món đó — box_loot())
			if alive: p.scan = 10.0; ok = true
		"radar":
			if alive: p.reveal = 10.0; ok = true
		"remote":
			if alive and not p.remote: p.remote = true; ok = true
		"hidden_bomb":
			if alive and place_bomb(p): bombs[p.cell()].hidden = true; ok = true
		"oxygen":
			if p.state == WPlayer.TRAPPED: p.trapped_t += 4.0; ok = true
	if ok:
		p.bag[k] = int(p.bag[k]) - 1
		p.sel = i
		events.append({"type": "bag", "p": p, "key": k})
	return ok

func _spring(p: WPlayer) -> bool:
	if p.state != WPlayer.ALIVE: return false
	var d: Vector2i = DIRS[p.dir]
	for st in [2, 1]:
		var c: int = p.col() + d.x * st
		var r: int = p.row() + d.y * st
		if not WorldMap.inside(c, r): continue
		var j := r * W + c
		if not WorldDef.open(map.tiles[j]) or bombs.has(j): continue
		p.x = c * T + T / 2; p.y = r * T + T / 2; p.px = p.x; p.py = p.y
		return true
	return false

func _dart(p: WPlayer) -> bool:
	if p.state != WPlayer.ALIVE: return false
	var d: Vector2i = DIRS[p.dir]
	for st in range(1, DART_RANGE + 1):
		var c: int = p.col() + d.x * st
		var r: int = p.row() + d.y * st
		if not WorldMap.inside(c, r): break
		var j := r * W + c
		if bombs.has(j): bombs[j].fuse = 0.0; return true
		if not WorldDef.open(map.tiles[j]): break
	return true

func trigger_remote(p: WPlayer) -> bool:
	if p.state != WPlayer.ALIVE or not p.remote: return false
	var any := false
	for i in bombs:
		if bombs[i].owner == p.id and bombs[i].get("remote", false): bombs[i].fuse = 0.0; any = true
	return any

## bẫy túi đồ (vỏ chuối, đinh…): kẻ địch giẫm phải thì choáng
func _step_trap(p: WPlayer, i: int) -> void:
	var t: Dictionary = traps[i]
	var owner := player_by_id_fast(t.owner)
	if p.invuln > 0.0 or (owner != null and not mode.is_enemy(owner, p)) or (owner == null and t.owner == p.id): return
	p.stun = maxf(p.stun, BagItems.TRAP_STUN.get(t.kind, 1.5))
	traps.erase(i)
	events.append({"type": "trapstep", "p": p, "c": i % W, "r": i / W})

## băng chuyền dưới chân (như trận thường / bản web): đẩy 1,5 ô/giây theo mũi tên, đứng yên thì kéo vào giữa làn
func _conveyor(p: WPlayer) -> void:
	if p.state == WPlayer.DEAD or p.mount == "ufo": return
	var v: Vector2i = DIRS[map.conveyors[p.cell()]]
	var c := p.col(); var r := p.row()
	if not p.moving or p.state == WPlayer.TRAPPED:
		if v.x != 0:
			var off := (r * T + T / 2.0) - p.y
			if absf(off) > 0.5:
				var my := p.y + signf(off) * minf(absf(off), MatchEngine.CONV_CENTER * TICK)
				if _can_occupy(p.x, my, p): p.y = my
		else:
			var off2 := (c * T + T / 2.0) - p.x
			if absf(off2) > 0.5:
				var mx := p.x + signf(off2) * minf(absf(off2), MatchEngine.CONV_CENTER * TICK)
				if _can_occupy(mx, p.y, p): p.x = mx
	var nx := p.x + v.x * MatchEngine.CONV_PUSH * TICK
	var ny := p.y + v.y * MatchEngine.CONV_PUSH * TICK
	if _can_occupy(nx, ny, p): p.x = nx; p.y = ny

## người (bán kính ~0,3 ô) đứng được ở (x, y): mọi ô chạm phải đi được
func _can_occupy(x: float, y: float, p: WPlayer) -> bool:
	var rad := T * 0.3
	var here := p.cell()
	for cr in [Vector2(x - rad, y - rad), Vector2(x + rad, y - rad), Vector2(x - rad, y + rad), Vector2(x + rad, y + rad)]:
		var gc := int(floor(cr.x / T)); var gr := int(floor(cr.y / T))
		if gr * W + gc != here and not walkable(gc, gr, p): return false
	return true

## đá bóng (Giày đá bóng / Quỷ Đỏ): đi vào bóng phía trước → bóng trượt tới khi gặp vật cản
func _try_kick(p: WPlayer, dir: String) -> void:
	var v: Vector2i = DIRS[dir]
	var c := p.col() + v.x
	var r := p.row() + v.y
	if not WorldMap.inside(c, r): return
	var j := r * W + c
	var b = bombs.get(j)
	if b == null or b.get("slide", "") != "": return
	var dx := absf(p.x - (p.col() * T + T / 2)) if v.x == 0 else 0.0
	var dy := absf(p.y - (p.row() * T + T / 2)) if v.y == 0 else 0.0
	if dx > 4.0 or dy > 4.0: return
	b.slide = dir; b.slide_t = 0.0

# ================================================================ bóng nước
func place_bomb(p: WPlayer) -> bool:
	if bombs_locked or p.zombie or p.state != WPlayer.ALIVE or p.bombs_out >= p.bombs_max: return false
	var c := p.col()
	var r := p.row()
	var i := r * W + c
	if bombs.has(i) or not WorldDef.open(map.tiles[i]): return false
	var walk_ok := {}
	for q: WPlayer in players_near(c, r, 1):
		if q.state != WPlayer.DEAD and q.cell() == i: walk_ok[q.id] = true
	var b := {"c": c, "r": r, "owner": p.id, "power": p.power, "fuse": 8.0 if p.remote else FUSE, "walk_ok": walk_ok, "remote": p.remote, "slide": ""}
	bombs[i] = b
	var bk := (r / BUCKET) * BW + c / BUCKET
	if _bomb_buckets.has(bk): _bomb_buckets[bk].append(i)
	else: _bomb_buckets[bk] = [i]
	p.bombs_out += 1
	events.append({"type": "place", "c": c, "r": r})
	return true

func _update_bombs() -> void:
	var due: Array = []
	var slides: Array = []
	for i in bombs:
		var b: Dictionary = bombs[i]
		b.fuse -= TICK
		if not b.walk_ok.is_empty():
			for id in b.walk_ok.keys():
				var q := player_by_id_fast(id)
				if q == null or q.cell() != i: b.walk_ok.erase(id)
		if b.fuse <= 0.0: due.append(i)
		elif b.get("slide", "") != "": slides.append(i)
	for i in slides: _slide_bomb(i)
	# nổ dây chuyền: bóng trúng tia có fuse ~0 → nổ trong cùng nhịp
	while not due.is_empty():
		var i: int = due.pop_back()
		if bombs.has(i): _explode(i, due)

func _slide_bomb(i: int) -> void:
	var b: Dictionary = bombs[i]
	b.slide_t += TICK
	if b.slide_t < KICK_STEP: return
	b.slide_t = 0.0
	var v: Vector2i = DIRS[b.slide]
	var c: int = b.c + v.x
	var r: int = b.r + v.y
	var j := r * W + c
	var blocked := not WorldMap.inside(c, r) or not WorldDef.open(map.tiles[j]) or bombs.has(j) or items.has(j)
	if not blocked:
		for q: WPlayer in players_near(c, r, 1):
			if q.state != WPlayer.DEAD and q.cell() == j: blocked = true; break
	if blocked: b.slide = ""; return
	bombs.erase(i)
	var bk: int = (b.r / BUCKET) * BW + b.c / BUCKET
	if _bomb_buckets.has(bk):
		_bomb_buckets[bk].erase(i)
		if _bomb_buckets[bk].is_empty(): _bomb_buckets.erase(bk)
	b.c = c; b.r = r; b.walk_ok.clear()
	bombs[j] = b
	var nk := (r / BUCKET) * BW + c / BUCKET
	if _bomb_buckets.has(nk): _bomb_buckets[nk].append(j)
	else: _bomb_buckets[nk] = [j]

var _id_cache := {}
func player_by_id_fast(id: int) -> WPlayer:
	if _id_cache.size() != players.size():
		_id_cache.clear()
		for p in players: _id_cache[p.id] = p
	return _id_cache.get(id)

func _explode(i: int, due: Array) -> void:
	var b: Dictionary = bombs[i]
	bombs.erase(i)
	var bk: int = (b.r / BUCKET) * BW + b.c / BUCKET
	if _bomb_buckets.has(bk):
		_bomb_buckets[bk].erase(i)
		if _bomb_buckets[bk].is_empty(): _bomb_buckets.erase(bk)
	var owner := player_by_id_fast(b.owner)
	if owner != null: owner.bombs_out = maxi(0, owner.bombs_out - 1)
	_flame(i, "center", false, b.owner)
	for k in 4:
		var d: String = DIR_LIST[k]
		var v: Vector2i = DIRS[d]
		for s in range(1, b.power + 1):
			var c: int = b.c + v.x * s
			var r: int = b.r + v.y * s
			if not WorldMap.inside(c, r): break
			var j := r * W + c
			var t := map.tiles[j]
			if t == WorldDef.SOLID or t == WorldDef.WATER or t == WorldDef.VOID: break
			if t == WorldDef.BOX or t == WorldDef.BREAKING:
				# tia dừng TRƯỚC hộp như trận thường: ô hộp không có nước
				if t == WorldDef.BOX:
					_break_box(c, r)
					mode.on_box(j, b.owner)
				if s > 1 and flames.has(j - STEP[k]): flames[j - STEP[k]].end = true
				break
			if items.has(j): items.erase(j)
			_flame(j, d, s == b.power, b.owner)
			if bombs.has(j):
				var cb: Dictionary = bombs[j]
				if cb.fuse > 0.0:
					cb.fuse = 0.0
					due.append(j)
				break
	events.append({"type": "explode", "c": b.c, "r": b.r})
	mode.on_explode(b.c, b.r, b.owner)

func _flame(i: int, part: String, end: bool, owner: int) -> void:
	var f = flames.get(i)
	if f != null and f.part == "center": part = "center"
	flames[i] = {"t": FLAME_TIME, "part": part, "end": end, "owner": owner}
	mode.on_flame(i, owner)

func _update_flames() -> void:
	var gone: Array = []
	for i in flames:
		flames[i].t -= TICK
		if flames[i].t <= 0.0: gone.append(i)
	for i in gone: flames.erase(i)

func _break_box(c: int, r: int) -> void:
	map.set_tile(c, r, WorldDef.BREAKING)
	breaking[r * W + c] = BOX_BREAK
	events.append({"type": "box", "c": c, "r": r})

func _update_breaking() -> void:
	var done: Array = []
	for i in breaking:
		breaking[i] -= TICK
		if breaking[i] <= 0.0: done.append(i)
	for i in done:
		breaking.erase(i)
		map.set_tile(i % W, i / W, WorldDef.EMPTY)
		var loot := box_loot(i)
		if loot != "": items[i] = loot
		_box_gen[i] = int(_box_gen.get(i, 0)) + 1   # hộp mọc lại ở ô này sẽ có món mới
		if mode.regrow(): _schedule_regrow(i, REGROW_TIME)

## món giấu trong hộp ở ô i ("" = hộp rỗng): định sẵn theo seed + ô + số lần hộp ở ô đó đã vỡ,
## nên Kính soi thấy món gì thì hộp vỡ ra đúng món đó (không đụng rng chung của trận)
func box_loot(i: int) -> String:
	var gen := int(_box_gen.get(i, 0))
	var hit = _loot_cache.get(i)
	if hit != null and hit[0] == gen: return hit[1]
	var lr := RandomNumberGenerator.new()
	lr.seed = hash([rng.seed, i, gen])
	var k := _random_item(lr) if lr.randf() < ITEM_DROP else ""
	_loot_cache[i] = [gen, k]
	return k

func _random_item(r: RandomNumberGenerator = null) -> String:
	if r == null: r = rng
	var total := 0
	for k in ITEM_ODDS: total += ITEM_ODDS[k]
	var x := r.randi_range(1, total)
	for k in ITEM_ODDS:
		x -= ITEM_ODDS[k]
		if x <= 0: return k
	return "bomb"

func _schedule_regrow(i: int, after: float) -> void:
	var sec := int(time + after)
	if _regrow.has(sec): _regrow[sec].append(i)
	else: _regrow[sec] = [i]
	regrow_pending += 1

## hộp mọc lại: chỉ khi ô còn trống, không bóng/tia/vật phẩm và không ai trong vòng REGROW_CLEAR ô; chưa được thì hẹn lại
func _update_regrow() -> void:
	var now := int(time)
	while _regrow_sec <= now:
		var list = _regrow.get(_regrow_sec)
		if list != null:
			_regrow.erase(_regrow_sec)
			for i in list:
				regrow_pending -= 1
				var c: int = i % W
				var r: int = i / W
				var busy: bool = map.tiles[i] != WorldDef.EMPTY or bombs.has(i) or flames.has(i) or items.has(i)
				if not busy:
					for q: WPlayer in players_near(c, r, REGROW_CLEAR):
						if absi(q.col() - c) <= REGROW_CLEAR and absi(q.row() - r) <= REGROW_CLEAR: busy = true; break
				if busy:
					if map.tiles[i] == WorldDef.EMPTY: _schedule_regrow(i, REGROW_RETRY + rng.randf() * 4.0)
					continue
				map.set_tile(c, r, WorldDef.BOX)
				events.append({"type": "regrow", "c": c, "r": r})
		_regrow_sec += 1

# ================================================================ nhốt / cứu / vỡ bóng
func trap(p: WPlayer, by: int) -> void:
	if p.state != WPlayer.ALIVE or p.invuln > 0.0: return
	if mode.on_hit(p, by): return   # chế độ tự xử lý (Xác Sống: xác sống trúng tia nước chỉ bị choáng)
	if p.mount != "":   # thú cưỡi đỡ một lần dính nước
		p.mount = ""; p.invuln = 1.4
		events.append({"type": "mount_break", "p": p})
		return
	if p.auto_shield > 0:
		p.auto_shield -= 1; p.shield_t = SHIELD_TIME; p.invuln = SHIELD_TIME
		events.append({"type": "shield", "p": p})
		return
	p.state = WPlayer.TRAPPED
	p.trapped_t = TRAP_TIME
	p.trapped_by = by
	p.in_dir = ""
	if p.bot and p.ai_brain_on:   # thống kê (đấu thử): máy dùng BotBrain bị nhốt / tự nhốt
		brain_stat.traps = brain_stat.get("traps", 0) + 1
		if by == p.id: brain_stat.selfk = brain_stat.get("selfk", 0) + 1
	elif p.bot:
		brain_stat.old_traps = brain_stat.get("old_traps", 0) + 1
		if by == p.id: brain_stat.old_selfk = brain_stat.get("old_selfk", 0) + 1
	mode.on_trapped(p, by)
	events.append({"type": "trapped", "p": p})

## chết: số bóng, độ dài tia, tốc độ (và Đá bóng / Bom điều khiển nhặt được) về ngay mặc định của nhân vật
func reset_stats(p: WPlayer) -> void:
	if p.base_stats.size() == 3:
		p.bombs_max = p.base_stats[0]; p.power = p.base_stats[1]; p.speed = p.base_stats[2]
	p.can_kick = false; p.remote = false; p.punch = false

func _out(p: WPlayer, killer: WPlayer) -> void:
	p.state = WPlayer.DEAD
	p.dead_t = 0.0
	p.deaths += 1
	p.streak = 0
	p.bombs_out = 0
	reset_stats(p)
	if killer != null and killer != p and mode.is_enemy(killer, p):
		killer.kills += 1
		killer.streak += 1
		total_kills += 1
	mode.on_out(p, killer)
	p.respawn_t = mode.respawn_delay(p)
	events.append({"type": "pop", "p": p, "killer": killer})

## q có bị viewer KHÔNG thấy không: kẻ địch đang trốn trong bụi / tàng hình, xa hơn 1,5 ô, viewer không có Kính soi
func hidden_from(viewer: WPlayer, q: WPlayer) -> bool:
	if viewer == null or viewer == q or not mode.is_enemy(viewer, q) or viewer.reveal > 0.0: return false
	if q.state == WPlayer.DEAD: return false
	if q.ghost > 0.0 and q.state == WPlayer.ALIVE: return true   # Ma: tàng hình hẳn, kể cả khi đứng sát
	if q.cloak <= 0.0 and map.tiles[q.cell()] != WorldDef.BUSH: return false
	return absf(q.x - viewer.x) + absf(q.y - viewer.y) > T * 1.5

## tái tạo cả bản đồ (Đại Chiến: hết vòng): hộp/nền về như lúc sinh, xoá bóng, tia, vật phẩm, bẫy, hộp chờ mọc
func reset_world() -> void:
	map.restore()
	bombs.clear(); flames.clear(); items.clear(); traps.clear(); breaking.clear()
	_bomb_buckets.clear()
	_regrow.clear(); regrow_pending = 0; _regrow_sec = int(time)
	for p in players:
		p.bombs_out = 0
		p.ai_path = PackedInt32Array()
	events.append({"type": "reset"})

## người còn sống chạm người bị nhốt: đồng đội → cứu, kẻ địch → chọc vỡ bóng
func _touches() -> void:
	for p in players:
		if p.state != WPlayer.TRAPPED: continue
		for q: WPlayer in players_near(p.col(), p.row(), 1):
			if q == p or q.state != WPlayer.ALIVE: continue
			if absf(q.x - p.x) > T * 0.6 or absf(q.y - p.y) > T * 0.6: continue
			if mode.is_enemy(q, p):
				_out(p, q)
			else:
				p.state = WPlayer.ALIVE
				p.invuln = 1.0
				q.rescues += 1
				mode.on_rescue(p, q)
				events.append({"type": "rescue", "p": p, "by": q})
			break

# ================================================================ nguy hiểm (cho AI) — chỉ xét bóng quanh vùng
## thời gian (giây) tới khi ô (c, r) có tia nước; 99 = an toàn
func _danger_at(c: int, r: int) -> float:
	var i := r * W + c
	if flames.has(i): return 0.0
	var best := 99.0
	for by in range(maxi(0, (r - 8) / BUCKET), mini(BW - 1, (r + 8) / BUCKET) + 1):
		for bx in range(maxi(0, (c - 8) / BUCKET), mini(BW - 1, (c + 8) / BUCKET) + 1):
			var l = _bomb_buckets.get(by * BW + bx)
			if l == null: continue
			for bi in l:
				var b: Dictionary = bombs[bi]
				if b.fuse >= best: continue
				if _in_ray(b, c, r): best = b.fuse
	return best

func _in_ray(b: Dictionary, c: int, r: int) -> bool:
	if b.c == c and b.r == r: return true
	if b.c != c and b.r != r: return false
	var dist: int = absi(b.c - c) + absi(b.r - r)
	if dist > b.power: return false
	var sx := signi(c - b.c)
	var sy := signi(r - b.r)
	for s in range(1, dist):
		var t := map.tiles[(b.r + sy * s) * W + b.c + sx * s]
		if not WorldDef.open(t): return false
	return true

## bản đồ nguy hiểm cục bộ quanh (c, r): ô -> giây tới khi nổ (đã gồm bóng giả định extra)
func _danger_local(c: int, r: int, rad: int, extra = null) -> Dictionary:
	var d := {}
	var list: Array = []
	for by in range(maxi(0, (r - rad - 8) / BUCKET), mini(BW - 1, (r + rad + 8) / BUCKET) + 1):
		for bx in range(maxi(0, (c - rad - 8) / BUCKET), mini(BW - 1, (c + rad + 8) / BUCKET) + 1):
			var l = _bomb_buckets.get(by * BW + bx)
			if l != null:
				for bi in l: list.append(bombs[bi])
	if extra != null: list.append(extra)
	for b in list:
		_mark_ray(d, b.c, b.r, b.r * W + b.c, b.fuse)
		for k in 4:
			var v: Vector2i = DIRS[DIR_LIST[k]]
			for s in range(1, b.power + 1):
				var cc: int = b.c + v.x * s
				var rr: int = b.r + v.y * s
				if not WorldMap.inside(cc, rr): break
				var j := rr * W + cc
				if not WorldDef.open(map.tiles[j]): break
				_mark_ray(d, cc, rr, j, b.fuse)
	for i in flames:
		var fc: int = i % W
		var fr: int = i / W
		if absi(fc - c) <= rad + 1 and absi(fr - r) <= rad + 1: d[i] = 0.0
	return d

func _mark_ray(d: Dictionary, _c: int, _r: int, j: int, fuse: float) -> void:
	if not d.has(j) or d[j] > fuse: d[j] = fuse

# ================================================================ AI (chia lượt)
func _ai_tick() -> void:
	var n := players.size()
	if n == 0: return
	var per := maxi(1, ceili(n * TICK / AI_PERIOD))
	var ran := 0
	_think_budget = per * 2      # máy hết đường đi được nghĩ thêm, nhưng có trần → không dồn cục đầu trận
	_brain_budget = BRAIN_PER_TICK
	for p in players:
		if not p.bot or p.state == WPlayer.DEAD: continue
		_follow(p)
	# chỉ ~1/10 số máy nghĩ lại trong nhịp này (+ máy đang gặp nguy được ưu tiên trong _follow)
	for k in per:
		_ai_cursor = (_ai_cursor + 1) % n
		var p := players[_ai_cursor]
		if p.bot and p.state == WPlayer.ALIVE:
			_think(p)
			ran += 1
	perf.ai_runs = ran

## đi theo đường đã tính (rẻ: không BFS)
func _follow(p: WPlayer) -> void:
	if p.state == WPlayer.TRAPPED:
		p.in_dir = ""
		p.ai_wait = 0.0
		if p.needles > 0 and p.ai_brain_on: _bot_needle(p)
		return
	p.ai_think -= TICK
	if p.ai_wait > 0.0:   # đứng chờ tia tắt (đường theo thời gian)
		p.ai_wait -= TICK
		p.in_dir = ""
		return
	if p.ai_path.is_empty():
		p.in_dir = ""
		if p.ai_think <= 0.0 and _think_budget > 0:
			_think_budget -= 1
			_think(p)
		return
	var nxt := p.ai_path[0]
	var cur := p.cell()
	var nc := nxt % W
	var nr := nxt / W
	if cur == nxt:
		# đã vào ô: canh giữa ô rồi bước tiếp
		var cx := nc * T + T / 2
		var cy := nr * T + T / 2
		if absf(p.x - cx) < 3.0 and absf(p.y - cy) < 3.0:
			p.ai_path.remove_at(0)
			while not p.ai_path.is_empty() and p.ai_path[0] == cur:   # ô lặp = đứng chờ 1 nhịp đi
				p.ai_path.remove_at(0)
				p.ai_wait += T / p.speed_px()
			if p.ai_wait > 0.0:
				p.in_dir = ""
				return
			if p.ai_path.is_empty():
				p.in_dir = ""
				_arrive(p)
				return
			nxt = p.ai_path[0]
			nc = nxt % W
			nr = nxt / W
		else:
			p.in_dir = _dir_to(p.x, p.y, cx, cy)
			return
	# ô kế tiếp bị chặn (bóng mới, hộp…) hoặc sắp có tia → nghĩ lại ngay
	if p.ai_mode == "kick" and bombs.has(nxt):   # đi thẳng vào bóng = đá
		p.in_dir = _dir_to(p.x, p.y, nc * T + T / 2, nr * T + T / 2)
		p.ai_path = PackedInt32Array()
		p.ai_think = 0.12
		return
	if not walkable(nc, nr, p) or (flames.has(nxt)):
		p.ai_path = PackedInt32Array()
		p.in_dir = ""
		p.ai_think = 0.0
		return
	p.in_dir = _dir_to(p.x, p.y, nc * T + T / 2, nr * T + T / 2)
	# kẹt (đứng yên quá lâu) → bỏ đường
	if cur == p.ai_last:
		p.ai_stuck += TICK
		if p.ai_stuck > 1.2:
			p.ai_path = PackedInt32Array(); p.ai_stuck = 0.0; p.ai_think = 0.0
	else:
		p.ai_stuck = 0.0
		p.ai_last = cur

func _dir_to(x: float, y: float, tx: float, ty: float) -> String:
	var dx := tx - x
	var dy := ty - y
	if absf(dx) > absf(dy): return "right" if dx > 0 else "left"
	return "down" if dy > 0 else "up"

## tới đích: nếu mục tiêu là đặt bóng thì đặt (đã kiểm tra đường thoát lúc tính)
func _arrive(p: WPlayer) -> void:
	if p.ai_mode == "bspot":   # BotBrain: tới ô đặt bóng → nghĩ lại ngay (chấm lại với tình hình mới rồi đặt)
		p.ai_think = 0.0
	elif p.ai_mode == "bomb":
		if _can_escape(p, p.col(), p.row()):
			place_bomb(p)
			p.ai_think = 0.0      # nghĩ ngay → chạy trốn
	p.ai_mode = ""

func _think(p: WPlayer) -> void:
	p.ai_think = AI_PERIOD * (1.6 - p.ai_skill) + rng.randf() * 0.1
	var c := p.col()
	var r := p.row()
	var here := r * W + c
	# máy ở gần người chơi thật: bộ não đầy đủ (BotBrain); ở xa: cách nghĩ nhẹ bên dưới (hàng trăm máy vẫn mượt)
	p.ai_brain_on = _near_human(p, c, r)
	if p.ai_brain_on and _brain_budget > 0:
		_brain_budget -= 1
		p.ai_think = BotBrain.LEVELS[_bot_level(p)].think * (0.8 + rng.randf() * 0.5)
		if _think_brain(p, c, r): return
	var danger := _danger_local(c, r, AI_RADIUS)
	# 1) đang đứng chỗ nguy hiểm → chạy tới ô an toàn gần nhất
	if danger.has(here):
		var path := _bfs(p, here, danger, func(i): return not danger.has(i), AI_RADIUS + 3)
		p.ai_mode = "flee"
		p.ai_path = path
		return
	# 1a) chế độ tự nghĩ cho máy (Xác Sống: xác sống đuổi người, người chạy trốn / tìm thuốc giải)
	if mode.ai_think(p, here, danger): return
	# 1b) chế độ bắt buộc đi về một đích (Sinh Tồn: chạy vào vùng an toàn trước khi nền sụp)
	var forced: Vector2 = mode.ai_force_goal(p)
	if forced != Vector2.INF:
		var fp := _step_toward(p, here, forced, danger)
		if fp.is_empty() and p.bombs_out < p.bombs_max and _box_score(here) > 0 and _can_escape(p, c, r):
			place_bomb(p); p.ai_think = 0.0
			return
		p.ai_mode = "wander"
		p.ai_path = fp
		return
	# 2) kẻ địch/đồng đội bị nhốt gần đó → tới chọc vỡ / cứu
	var enemy: WPlayer = null
	var ed := 1e9
	for q: WPlayer in players_near(c, r, AI_VIEW):
		if q == p or q.state == WPlayer.DEAD: continue
		var d := absf(q.x - p.x) + absf(q.y - p.y)
		if q.state == WPlayer.TRAPPED and d < T * 10:
			var tgt := q.cell()
			var path2 := _bfs(p, here, danger, func(i): return i == tgt, AI_RADIUS + 2)
			if not path2.is_empty():
				p.ai_mode = "rescue" if not mode.is_enemy(p, q) else "pop"
				p.ai_path = path2
				return
		if q.state == WPlayer.ALIVE and mode.is_enemy(p, q) and d < ed and q.invuln <= 0.0 and not hidden_from(p, q):
			ed = d; enemy = q
	# 3) kẻ địch thẳng hàng trong tầm bóng → đặt bóng nếu chạy thoát được
	if enemy != null and p.bombs_out < p.bombs_max:
		var ec := enemy.col()
		var er := enemy.row()
		if (ec == c or er == r) and absi(ec - c) + absi(er - r) <= p.power and _in_ray({"c": c, "r": r, "power": p.power}, ec, er):
			if rng.randf() < p.ai_skill and _can_escape(p, c, r):
				place_bomb(p)
				p.ai_think = 0.0
				return
	# 4) săn: tới ô thẳng hàng với kẻ địch
	if enemy != null and rng.randf() < 0.25 + p.ai_skill * 0.6:
		var ec2 := enemy.col()
		var er2 := enemy.row()
		var pw := p.power
		var path3 := _bfs(p, here, danger, func(i):
			var ic: int = i % W
			var ir: int = i / W
			return (ic == ec2 and absi(ir - er2) <= pw and absi(ir - er2) >= 1) or (ir == er2 and absi(ic - ec2) <= pw and absi(ic - ec2) >= 1), AI_RADIUS + 3)
		if not path3.is_empty():
			p.ai_mode = "bomb" if path3.size() <= 2 else "hunt"
			p.ai_path = path3
			return
	# 5) nhặt vật phẩm gần
	var item_path := _bfs(p, here, danger, func(i): return items.has(i) and items[i] != "green_devil", 5)   # máy né Quỷ Xanh
	if not item_path.is_empty():
		p.ai_mode = "item"; p.ai_path = item_path
		return
	# 6) đi về phía kẻ địch gần nhất trên toàn bản đồ (Đấu Trường: tìm nhau mà đánh), hộp chắn đường thì phá
	var goal: Vector2 = mode.ai_goal(p)
	if goal == Vector2.INF: goal = _nearest_enemy_pos(p)
	if goal == Vector2.INF:
		goal = Vector2(map.center) + Vector2(rng.randf_range(-120, 120), rng.randf_range(-120, 120))
	var step_cell := _step_toward(p, here, goal, danger)
	if step_cell.is_empty() or rng.randf() < 0.15:
		# bị hộp chắn (hoặc thỉnh thoảng) → phá hộp gần nhất
		if p.bombs_out < p.bombs_max:
			if _box_score(here) > 0:
				if _can_escape(p, c, r): place_bomb(p); p.ai_think = 0.0
				return
			var path4 := _bfs(p, here, danger, func(i): return _box_score(i) > 0, 6)
			if not path4.is_empty():
				p.ai_mode = "bomb"
				p.ai_path = path4
				return
	p.ai_mode = "wander"
	p.ai_path = step_cell

# ---------------------------------------------------------------- BotBrain (máy gần người chơi thật)
const BRAIN_R := 9          # khung ô quanh máy (19×19)
const BRAIN_NEAR := 24      # người chơi thật trong ngần này ô → máy dùng bộ não đầy đủ
var brain_stat := {"n": 0, "us": 0, "max": 0}
const BRAIN_PER_TICK := 3   # tối đa 3 lượt nghĩ đầy đủ mỗi nhịp (đám đông máy quanh người chơi vẫn mượt)
var _brain_budget := BRAIN_PER_TICK

func _near_human(p: WPlayer, c: int, r: int) -> bool:
	for q: WPlayer in players_near(c, r, BRAIN_NEAR):
		if not q.bot and q.state != WPlayer.DEAD: return true
	return false

func _bot_level(p: WPlayer) -> String:
	if p.ai_skill < 0.5: return "easy"
	if p.ai_skill < 0.7: return "normal"
	if p.ai_skill < 0.87: return "hard"
	return "nightmare"

func _brain_for(p: WPlayer, c: int, r: int) -> BotBrain:
	var L: Dictionary = BotBrain.LEVELS[_bot_level(p)]
	if p.ai_pers.is_empty(): p.ai_pers = BotBrain.personality()
	var b := BotBrain.new()
	var R := BRAIN_R
	var bw := R * 2 + 1
	b.setup(bw, bw)
	b.lv = L
	b.pers = p.ai_pers
	b.margin = L.margin
	b.flame_time = FLAME_TIME
	b.fuse = FUSE
	b.box_phase = 0.5
	var c0 := c - R
	var r0 := r - R
	var ufo := p.mount == "ufo"
	for lr in bw:
		for lc in bw:
			var gc := c0 + lc
			var gr := r0 + lr
			if not WorldMap.inside(gc, gr): continue
			var gi := gr * W + gc
			var t := map.tiles[gi]
			var li := lr * bw + lc
			var open := WorldDef.open(t)
			b.walk[li] = 1 if open or (ufo and t == WorldDef.BOX) else 0
			b.stop[li] = 0 if open else 1
			b.box[li] = 1 if t == WorldDef.BOX else 0
			if not ufo and map.conveyors.has(gi): b.conv[li] = 1
			var bm = bombs.get(gi)
			if bm != null:
				if not bm.walk_ok.has(p.id): b.block[li] = 1
				var mine: bool = bm.owner == p.id
				var remote: bool = bm.get("remote", false)
				var age: float = (8.0 if remote else FUSE) - bm.fuse
				if mine or age >= L.react:
					var bt: float = bm.fuse
					if remote and not mine: bt = minf(bt, 0.6)
					b.bombs.append({"c": lc, "r": lr, "power": bm.power, "t": bt, "mine": mine, "remote": remote})
			if flames.has(gi): b.flames.append([li, flames[gi].t])
			if items.has(gi):
				var k: String = items[gi]
				# cưỡi Đĩa Bay vẫn nhắm tới xu (nhặt được), bỏ qua vật phẩm khác
				b.items[li] = 0.0 if (ufo and not k.begins_with("coin_")) or k == "mount_slow_turtle" or k == "green_devil" else 1.0
	# bóng ngoài khung nhưng tia với vào khung: bỏ qua (tầm tia ≤ 7, khung 9) — chấp nhận
	b.me = R * bw + R
	b.step = T / maxf(30.0, p.speed_px())
	b.power = p.power
	b.bombs_left = p.bombs_max - p.bombs_out
	b.can_kick = p.can_kick
	b.shields = p.shields if p.shield_t <= 0.0 else 0
	b.has_remote = p.remote
	for q: WPlayer in players_near(c, r, R):
		if q == p or q.state == WPlayer.DEAD: continue
		var lc2 := q.col() - c0
		var lr2 := q.row() - r0
		if lc2 < 0 or lr2 < 0 or lc2 >= bw or lr2 >= bw: continue
		var e := {"i": lr2 * bw + lc2, "step": T / maxf(30.0, q.speed_px()), "power": q.power, "bombs_left": q.bombs_max - q.bombs_out,
			"value": 1.0, "trapped": q.state == WPlayer.TRAPPED}
		if mode.is_enemy(p, q):
			if not hidden_from(p, q): b.foes.append(e)
		else: b.mates.append(e)
	if b.foes.is_empty():
		var g := _nearest_enemy_pos(p)
		if g != Vector2.INF: b.hunt_far = Vector2i(clampi(int(g.x) - c0, 0, bw - 1), clampi(int(g.y) - r0, 0, bw - 1))
	return b

## true = đã quyết (đường / đặt bóng); false = để cách nghĩ cũ lo (mục tiêu của chế độ, đi xa tìm địch)
func _think_brain(p: WPlayer, c: int, r: int) -> bool:
	var t0 := Time.get_ticks_usec()
	var b := _brain_for(p, c, r)
	var objective: bool = mode.ai_goal(p) != Vector2.INF or mode.ai_force_goal(p) != Vector2.INF
	var res := b.decide()
	var us := Time.get_ticks_usec() - t0
	brain_stat.n += 1; brain_stat.us += us; brain_stat.max = maxi(brain_stat.max, us)
	var g: String = res.goal
	var urgent := g == "flee" or g == "cornered" or g == "kill" or g == "kick" or g == "remote"
	if not urgent:
		# chế độ tự nghĩ (xác sống, sơn sàn, cờ…) vẫn được ưu tiên — chỉ sau khi đã an toàn
		if mode.ai_think(p, r * W + c, _danger_local(c, r, AI_RADIUS)): return true
		# người bị nhốt trong khung: tới cứu đồng đội / chọc vỡ địch (đường an toàn theo thời gian)
		var bw := b.w
		var targets := {}
		for q: WPlayer in players_near(c, r, BRAIN_R):
			if q != p and q.state == WPlayer.TRAPPED:
				var lc := q.col() - (c - BRAIN_R)
				var lr := q.row() - (r - BRAIN_R)
				if lc >= 0 and lr >= 0 and lc < bw and lr < bw: targets[lr * bw + lc] = true
		if not targets.is_empty():
			var tp := b.search(b.me, b.step, b.d0, b.d1, func(i, _t): return targets.has(i), 4.5)
			if not tp.is_empty():
				res = {"goal": "touch", "path": tp.path, "bomb": false, "shield": false, "remote": false}
				g = "touch"
		if g == "" or (objective and g != "touch" and g != "item"): return false
	_apply_brain(p, b, res, c, r)
	return true

func _apply_brain(p: WPlayer, b: BotBrain, res: Dictionary, c: int, r: int) -> void:
	var bw := b.w
	var c0 := c - BRAIN_R
	var r0 := r - BRAIN_R
	p.ai_wait = 0.0
	var path := PackedInt32Array()
	var lead := true
	for i in res.path:
		if lead and i == b.me: p.ai_wait += b.step; continue   # ô đầu trùng chỗ đứng = đứng chờ
		lead = false
		path.append((r0 + i / bw) * W + c0 + i % bw)
	p.ai_path = path
	match res.goal:
		"bombspot": p.ai_mode = "bspot"
		"kick": p.ai_mode = "kick"
		"flee", "cornered", "kill", "remote": p.ai_mode = "flee"
		_: p.ai_mode = res.goal
	if res.bomb: place_bomb(p)
	if res.shield: use_shield(p)
	if res.remote: trigger_remote(p)

## máy bị nhốt: địch sắp tới chọc → chích kim ngay; đồng đội gần sắp cứu → chờ; còn lại chích khi sắp vỡ
func _bot_needle(p: WPlayer) -> void:
	var foe := false
	var mate := false
	for q: WPlayer in players_near(p.col(), p.row(), 4):
		if q == p or q.state != WPlayer.ALIVE: continue
		var dd := absi(q.col() - p.col()) + absi(q.row() - p.row())
		if mode.is_enemy(p, q) and dd <= 3: foe = true
		elif not mode.is_enemy(p, q) and dd <= 4: mate = true
	var lvl := _bot_level(p)
	var late: float = {"easy": 1.0, "normal": 2.2, "hard": 3.3, "nightmare": 4.0}[lvl]
	if (foe and lvl != "easy") or (not mate and p.trapped_t < late): use_needle(p)

## vị trí (ô) kẻ địch còn sống gần nhất — quét 100 người, rẻ
func _nearest_enemy_pos(p: WPlayer) -> Vector2:
	var best := Vector2.INF
	var bd := 1e18
	for q in players:
		if q.state != WPlayer.ALIVE or not mode.is_enemy(p, q) or hidden_from(p, q): continue
		var d := Vector2(q.x - p.x, q.y - p.y).length_squared()
		if d < bd: bd = d; best = Vector2(q.x, q.y) / T
	return best

## vài bước thẳng về phía goal (ô đi được, không nguy hiểm); rỗng nếu bị chặn
func _step_toward(p: WPlayer, here: int, goal: Vector2, danger: Dictionary) -> PackedInt32Array:
	var best := -1
	var bd := 1e9
	for k in 4:
		var ni: int = here + STEP[k]
		var nc: int = ni % W
		var nr: int = ni / W
		if not walkable(nc, nr, p) or danger.has(ni) or ni == p.ai_last: continue
		var dd := Vector2(nc, nr).distance_to(goal) + rng.randf() * 3.0
		if dd < bd: bd = dd; best = ni
	if best < 0: return PackedInt32Array()
	var cur_d := Vector2(here % W, here / W).distance_to(goal)
	if bd > cur_d + 2.5 and rng.randf() < 0.6: return PackedInt32Array()   # phải đi lùi → coi như bị chặn
	var path := PackedInt32Array([best])
	var dirv := best - here
	for s in range(1, 2 + rng.randi() % 5):
		var nx := best + dirv * s
		if not walkable(nx % W, nx / W, p) or danger.has(nx): break
		path.append(nx)
	return path

## số hộp quanh ô i mà bóng đặt ở i sẽ phá (0 = vô ích)
func _box_score(i: int) -> int:
	var n := 0
	for k in 4:
		var j: int = i + STEP[k]
		if j >= 0 and j < map.tiles.size() and map.tiles[j] == WorldDef.BOX: n += 1
	return n

func _can_escape(p: WPlayer, c: int, r: int) -> bool:
	var fake := {"c": c, "r": r, "power": p.power, "fuse": FUSE}
	var danger := _danger_local(c, r, 6, fake)
	var start := r * W + c
	var max_steps := int(FUSE * p.speed_px() / T) - 1
	var path := _bfs(p, start, danger, func(i): return not danger.has(i), mini(max_steps, 8), true)
	return not path.is_empty()

## BFS giới hạn bán kính quanh ô start, tránh ô sắp nổ trước khi kịp đi qua.
## Trả về đường (không gồm ô start) tới ô đầu tiên thoả goal; rỗng nếu không có.
func _bfs(p: WPlayer, start: int, danger: Dictionary, goal: Callable, max_steps: int, ignore_start_bomb := false) -> PackedInt32Array:
	var sc := start % W
	var sr := start / W
	var prev := {start: -1}
	var depth := {start: 0}
	var q := PackedInt32Array([start])
	var head := 0
	var step_t := T / p.speed_px()
	while head < q.size():
		var cur := q[head]; head += 1
		var dcur: int = depth[cur]
		if cur != start and goal.call(cur):
			var path := PackedInt32Array()
			var k := cur
			while k != start:
				path.append(k)
				k = prev[k]
			path.reverse()
			return path
		if dcur >= max_steps: continue
		for s in 4:
			var ni: int = cur + STEP[s]
			if prev.has(ni): continue
			var nc: int = ni % W
			var nr: int = ni / W
			if absi(nc - sc) > max_steps or absi(nr - sr) > max_steps or absi(nc - cur % W) > 1: continue
			if not walkable(nc, nr, p): continue
			# ô sắp nổ: chỉ đi qua nếu tới đó trước lúc nổ khá xa
			if danger.has(ni) and danger[ni] < (dcur + 2) * step_t + 0.35: continue
			prev[ni] = cur
			depth[ni] = dcur + 1
			q.append(ni)
	return PackedInt32Array()
