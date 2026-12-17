class_name MatchEngine
extends RefCounted
## Luật chơi + máy (AI) của Bóng Nước Đại Náo — chỉ logic, không vẽ (chuyển từ js/engine.js).
## Chế độ: normal, boss_hunt, zombie, resurrection, paint, vip, hero, survival, time_bomb

const T := 40.0                 # kích thước ô logic (px)
const FUSE := 2.6               # giây trước khi bóng nổ
const FLAME_TIME := 0.5
const TRAP_TIME := 4.2          # giây trong bong bóng trước khi vỡ
const SHIELD_TIME := 2.0
const POTION_TIME := 5.0         # Thuốc (thanh túi đồ): tăng tốc
const DART_RANGE := 7            # Phi tiêu: tầm bay (ô)
const ZOMBIE_STUN := 2.8
const INFECT_TIME := 6.0
const WATER := 3                # ô ngập nước (Sinh Tồn)
const PUSH_BOX := 4             # khối gỗ đẩy được
const BREAKING := 5             # hộp đang vỡ: vẫn chặn đường/tia nước, KHÔNG có nước (như game gốc)
const BOX_BREAK := 0.4          # thời gian hoạt cảnh hộp vỡ gốc (≈11–13 khung × 1 tick ở 30 tick/giây)
const COLS := Maps.COLS
const ROWS := Maps.ROWS
const INF := 1e9

static var ITEMS := {
	"bomb": {"name": "+1 Balloon"}, "fire": {"name": "+1 Range"}, "speed": {"name": "+1 Speed"},
	"maxfire": {"name": "Max Range"}, "needle": {"name": "+1 Needle"}, "shield": {"name": "+1 Shield"},
	"cure": {"name": "Antidote"}, "kick": {"name": "Kick Shoes"}, "remote": {"name": "Remote Bomb"},
	"ultra_potion": {"name": "Ultra Potion"}, "red_devil": {"name": "Red Devil (Max Speed + Kick)"},
	"mount_slow_turtle": {"name": "Slow Turtle"}, "mount_turtle": {"name": "Pirate Turtle"},
	"mount_owl": {"name": "Owl"}, "mount_ufo": {"name": "UFO"},
	"coin_bronze": {"name": "+1 Coin"}, "coin_silver": {"name": "+5 Coins"}, "coin_gold": {"name": "+20 Coins"},
	"coin_pocket": {"name": "+100 Coins"},
	"punch": {"name": "Punch Glove (throw balloons)"}, "ghost": {"name": "Ghost (invisible)"},
	"green_devil": {"name": "Green Devil (reversed controls)"},
	"scanner": {"name": "+1 Scanner"}, "dart": {"name": "+1 Dart"}, "spring": {"name": "+1 Spring"},
}
## xu rớt từ quái: loại → [ví (b/s/g), số lượng]
const COINS := {"coin_bronze": ["b", 1], "coin_silver": ["s", 1], "coin_gold": ["g", 1], "coin_pocket": ["g", 5]}
## quái chết rớt gì: [loại xu, số tối thiểu, số tối đa]
const MONSTER_LOOT := {
	"slime": [["coin_bronze", 1, 2]],
	"bat": [["coin_bronze", 2, 3], ["coin_silver", 0, 1]],
	"crab": [["coin_silver", 1, 2], ["coin_bronze", 1, 2]],
	"boss": [["coin_pocket", 1, 1], ["coin_gold", 3, 3], ["coin_silver", 4, 4]],
}
const BASIC_ITEMS := [
	["bomb", 26], ["fire", 26], ["speed", 20], ["maxfire", 2],
	["kick", 4], ["remote", 3], ["ultra_potion", 3], ["red_devil", 3],
	["mount_slow_turtle", 2], ["mount_turtle", 3], ["mount_owl", 2], ["mount_ufo", 2],
	# bản gốc: loại 6 Găng, 10 Ma, 17 Quỷ Xanh trong bảng vật phẩm sàn của Survivor Boom.exe
	["punch", 3], ["ghost", 2], ["green_devil", 2],
]
## đồ túi rơi sàn (luật "không đồ túi" thì không rơi): Kim/Khiên + Kính soi/Phi tiêu/Lò xo
const SHOP_ITEMS := [["needle", 8], ["shield", 7], ["scanner", 2], ["dart", 2], ["spring", 2]]
const FLOOR_BAG := ["scanner", "dart", "spring"]   # nhặt = +1 món túi đồ (cộng cả vào Túi Đồ qua sự kiện "bag_gain")
const GHOST_TIME := 8.0          # Ma: đi xuyên hộp / bóng nước
const CURSE_TIME := 8.0          # Quỷ Xanh: đảo phím di chuyển
const THROW_MIN := 3             # Găng: bóng bay tối thiểu 3 ô, gặp vật cản bay tiếp tới ô trống
const THROW_MAX := 10
const ITEM_DROP := 0.48
const DIRS := {"up": Vector2i(0, -1), "down": Vector2i(0, 1), "left": Vector2i(-1, 0), "right": Vector2i(1, 0)}
const DIR_LIST := ["up", "down", "left", "right"]
const OPPOSITE := {"up": "down", "down": "up", "left": "right", "right": "left"}
const AI := {
	"easy": {"think": 0.45, "mistake": 0.12, "hunt": 0.25, "needle_at": 1.2, "skill": 0.2},
	"normal": {"think": 0.25, "mistake": 0.03, "hunt": 0.6, "needle_at": 2.6, "skill": 0.5},
	"hard": {"think": 0.14, "mistake": 0.0, "hunt": 0.85, "needle_at": 3.6, "skill": 0.8},
	"nightmare": {"think": 0.08, "mistake": 0.0, "hunt": 1.0, "needle_at": 4.0, "skill": 1.0},
}
const HERO_XP := [0, 4, 9, 15, 22]
static var MONSTERS := {
	"slime": {"hp": 1, "speed": 55.0, "name": "Slime"},
	"bat": {"hp": 1, "speed": 85.0, "name": "Water Bat"},
	"crab": {"hp": 2, "speed": 65.0, "name": "Rock Crab"},
	"boss": {"hp": 16, "speed": 50.0, "name": "Octopus King"},
}

var cfg: Dictionary
var mode: Dictionary
var map: Dictionary
var grid: Array = []
var hidden := {}               # "c,r" -> loại vật phẩm giấu trong hộp
var items: Array = []
var bombs: Array = []
var traps: Array = []           # bẫy đặt từ thanh vật phẩm: {c, r, owner, kind}
var flames: Array = []
var breaking_boxes: Array = []   # {c, r, timer, by}
var players: Array = []
var monsters: Array = []
var events: Array = []
var paint: Array = []
var time := 0.0
var elapsed := 0.0
var phase := "countdown"
var countdown := 3.2
var over = null
var end_delay := 0.0
var team_kills := {}
var stage := 1
var stage_timer := 0.0
var flood := {"level": 0, "next": 30.0, "warn": false}
var supply := 12.0
var cure_timer := 6.0
## băng chuyền (như bản web): Vector2i ô → hướng. Tự đẩy người 1,5 ô/giây theo mũi tên,
## đứng yên thì kéo vào giữa làn; đi cùng chiều thì nhanh hơn (tốc độ × 1,28 + 0,42 ô/giây)
const CONV_PUSH := T * 1.5
const CONV_CENTER := T * 1.875
const CONV_BOOST := 1.28
const CONV_BOOST_ADD := T * 20.0 / 48.0
var conveyors := {}
var time_bomb := {"holder": -1, "timer": 0.0, "next": 3.0}

# ---------------------------------------------------------------- tiện ích
static func tile_of(v: float) -> int: return int(floor(v / T))
static func center(c: int) -> float: return c * T + T / 2.0
static func inside(c: int, r: int) -> bool: return c >= 0 and r >= 0 and c < COLS and r < ROWS
static func pick(a: Array): return a[randi() % a.size()]
static func dist(a: Dictionary, b: Dictionary) -> float: return Vector2(a.x - b.x, a.y - b.y).length()
static func ring(c: int, r: int) -> int: return min(min(c, r), min(COLS - 1 - c, ROWS - 1 - r))

const PX_PER_LEVEL := 100.0 / 3.0   # 1 cấp giày = 1 px mỗi nhịp 0,03 giây của game gốc
static func speed_px(p: Dictionary) -> float:
	if p.state == "TRAPPED": return 26.0
	var sp: int = p.speed
	match p.get("mount", ""):
		"slow_turtle": sp = min(sp, 3)
		"turtle": sp = max(sp, 7)
		"owl": sp = max(sp, 8)
		"ufo": sp = max(sp, 9)
	# Survivor Boom.exe: tốc độ lưu theo px/giây, nhân 0,03 giây (1 nhịp) ra số px mỗi nhịp = cấp giày
	# (0x479fae: tốc độ × 0.03 ≥ 5.99 ↔ cấp ≥ 6) → cấp N = N px / nhịp 30 ms = N × 33,3 px/giây
	var s: float = sp * PX_PER_LEVEL
	if p.zombie: s = 108 + (110 if p.boost_timer > 0 else 0)
	if p.holds_bomb: s += 40
	if p.get("potion_timer", 0.0) > 0: s += 60
	return s

# ================================================================ Khởi tạo
## cfg: {mode, map_id, rule, bot_level, players: [{name, char, bot, team, slot}]}
func _init(config: Dictionary) -> void:
	cfg = config
	mode = Modes.mode_by_id(cfg.mode)
	map = Maps.map_by_id(cfg.map_id)
	time = mode.time
	for r in ROWS:
		var row := []
		row.resize(COLS)
		row.fill(-1)
		paint.append(row)
	_new_grid(map)

	var list := Modes.normalize_teams(cfg.mode, cfg.players)
	for i in list.size():
		var src: Dictionary = list[i]
		var ch := Chars.by_id(src.get("char", "giot"))
		var slot: int = src.get("slot", i)
		var sp: Vector2i = Maps.SPAWNS[slot % Maps.SPAWNS.size()]
		var team: int = src.get("team", slot)
		var st: Dictionary = ch.stats
		var q := {
			"id": i, "name": src.name, "char": ch.id, "bot": src.get("bot", false), "team": team, "slot": slot,
			"color": Color(Modes.TEAMS[team % Modes.TEAMS.size()].hex),
			"x": center(sp.x), "y": center(sp.y), "dir": "down", "moving": false, "walk": 0.0,
			"bombs_max": st.bombs, "max_bombs": st.max_bombs, "power": st.power, "max_power": st.max_power,
			"speed": st.speed, "max_speed": st.max_speed, "bombs_placed": 0,
			"needles": 0, "shields": 0, "shield_timer": 0.0, "invuln": 0.0, "stun": 0.0,
			"state": "ALIVE", "trapped_timer": 0.0, "trapped_by": -1, "dead_timer": 0.0, "respawn": 0.0,
			"kills": 0, "rescues": 0, "boxes": 0, "deaths": 0, "coin_b": 0, "coin_s": 0, "coin_g": 0,
			"zombie": false, "infect": 0.0, "boost_timer": 0.0, "boost_cd": 0.0, "holds_bomb": false, "pass_cd": 0.0,
			"role": src.get("role", "warrior" if randf() < 0.5 else "mage"), "hero_level": 1, "hero_xp": 0, "skill_cd": 6.0,
			"captain": false, "mount": "", "can_kick": false, "remote_bombs": false, "push_dir": "", "push_t": 0.0, "outfit": src.get("outfit", {}),
			"punch": false, "ghost": 0.0, "curse": 0.0,   # Găng / Ma / Quỷ Xanh
			"input": {"dir": "", "bomb": false, "item": false, "skill": false},
			"bar": [], "bag": {}, "sel": -1, "potion_timer": 0.0, "auto_shield": 0, "cloak": 0.0, "scan": 0.0, "radar": 0.0,
			"ai": null,
		}
		if q.bot:
			var order := DIRS.values().duplicate()
			order.shuffle()   # mỗi máy có thứ tự ưu tiên hướng riêng, cố định: không lệch, không giật
			q.ai = {"level": cfg.get("bot_level", "normal") if AI.has(cfg.get("bot_level", "")) else "normal",
				"think": randf() * 0.3, "path": [], "stuck": 0.0, "last_pos": "", "order": order, "goal": "",
				"brain": src.get("old_ai", false) == false, "pers": BotBrain.personality(), "wait": 0.0}
		# vật phẩm mang từ túi đồ → thanh 6 ô riêng (không lẫn với Kim/Khiên nhặt trong trận)
		q.bar = src.get("bar", []).duplicate()
		q.bar.resize(BagItems.ALL_SLOTS)
		for bi in q.bar.size():
			if q.bar[bi] == null: q.bar[bi] = ""
		q.bag = src.get("bag", {}).duplicate()
		q.ext_blocks = src.get("ext_blocks", []).duplicate()   # khối ô mở rộng đã mở (bảng Alt)
		if cfg.get("rule", "full") == "allno":
			q.bombs_max = max(q.bombs_max, 3); q.power = max(q.power, 3); q.speed = max(q.speed, 6)
		q.base_stats = [q.bombs_max, q.power, q.speed]   # mặc định của nhân vật (theo luật phòng): chết là trả về mức này
		players.append(q)

	var id: String = mode.id
	if id == "survival":
		for p in players: p.shields = 4; p.needles = 2
	if id == "vip":
		var seen := {}
		for p in players: seen[p.team] = true
		for t in seen:
			var mem := players.filter(func(p): return p.team == t)
			mem.sort_custom(func(a, b): return (int(a.bot) < int(b.bot)) if a.bot != b.bot else a.slot < b.slot)
			mem[0].captain = true; mem[0].shields += 1
	if id == "zombie":
		for p in players: p.speed = min(p.max_speed, p.speed + 1)   # người được lợi thế lúc đầu
		var n: int = max(1, players.size() / 4)
		var shuffled := players.duplicate()
		shuffled.shuffle()
		for i in n: _make_zombie(shuffled[i], true)
	if id == "boss_hunt": _spawn_monsters()

var _box0 := 1   # số hộp lúc đầu trận (máy biết đang ở giai đoạn nào)

func _new_grid(m: Dictionary) -> void:
	grid = Maps.build_grid(m, "%s:%f" % [m.id, randf()])
	conveyors = Maps.conveyors_of(m)
	for g in conveyors: grid[g.y][g.x] = 0   # ô băng chuyền luôn là sàn trống
	if mode.id == "boss_hunt":
		for r in ROWS:
			for c in COLS:
				if (grid[r][c] == 2 or grid[r][c] == PUSH_BOX) and randf() < 0.35: grid[r][c] = 0
	_box0 = 0
	for row in grid: _box0 += row.count(2)
	hidden = {}
	if cfg.get("rule", "full") == "allno": return
	for r in ROWS:
		for c in COLS:
			if (grid[r][c] == 2 or grid[r][c] == PUSH_BOX) and randf() < ITEM_DROP: hidden["%d,%d" % [c, r]] = _roll_item()

func _roll_item() -> String:
	var table := BASIC_ITEMS.duplicate()
	if cfg.get("rule", "full") != "noshop": table += SHOP_ITEMS
	var total := 0.0
	for e in table: total += e[1]
	var n := randf() * total
	for e in table:
		n -= e[1]
		if n < 0: return e[0]
	return "bomb"

func emit(type: String, data := {}) -> void:
	var e := data.duplicate()
	e.type = type
	events.append(e)

func notice(text: String, color := "#fde047") -> void: emit("notice", {"text": text, "color": color})

func bomb_at(c: int, r: int):
	for b in bombs:
		if b.c == c and b.r == r: return b
	return null

func walkable(c: int, r: int, p = null) -> bool:
	if not inside(c, r): return false
	var g: int = grid[r][c]
	# Đĩa Bay (như web): bay qua hộp phá được / hộp đẩy; khối cứng, nước và bóng nước vẫn chặn
	if g != 0 and not (p != null and p.get("mount", "") == "ufo" and (g == 2 or g == PUSH_BOX)): return false
	var b = bomb_at(c, r)
	return b == null or (p != null and b.pass.has(p.id))

func is_enemy(a: Dictionary, b: Dictionary) -> bool:
	if is_same(a, b): return false
	return a.zombie != b.zombie if mode.id == "zombie" else a.team != b.team

func friendly_rescue(a: Dictionary, b: Dictionary) -> bool:
	return (not a.zombie and not b.zombie) if mode.id == "zombie" else a.team == b.team

func player_by_id(id: int):
	return players[id] if id >= 0 and id < players.size() else null

# ================================================================ Di chuyển có hỗ trợ góc
func _move(p: Dictionary, dir: String, d: float) -> bool:
	var v: Vector2i = DIRS[dir]
	var col := tile_of(p.x)
	var row := tile_of(p.y)
	var cx := center(col)
	var cy := center(row)
	p.dir = dir
	if v.x != 0:
		var off: float = p.y - cy
		if abs(off) > 0.5:
			if walkable(col + v.x, row, p):
				if abs(off) >= d: p.y -= sign(off) * d; return true
				d -= abs(off)   # canh làn xong còn dư quãng → đi tiếp (băng chuyền đẩy lệch vẫn rời được)
			else:
				var lane := row + int(sign(off))
				if abs(off) > T * 0.2 and walkable(col + v.x, lane, p) and walkable(col, lane, p):
					p.y += sign(off) * min(d, T - abs(off)); return true
				return false
		p.y = cy
		var nx: float = p.x + v.x * d
		if not walkable(col + v.x, row, p) and (nx > cx if v.x > 0 else nx < cx): nx = cx
		var moved: bool = nx != p.x
		p.x = nx
		return moved
	else:
		var off: float = p.x - cx
		if abs(off) > 0.5:
			if walkable(col, row + v.y, p):
				if abs(off) >= d: p.x -= sign(off) * d; return true
				d -= abs(off)
			else:
				var lane := col + int(sign(off))
				if abs(off) > T * 0.2 and walkable(lane, row + v.y, p) and walkable(lane, row, p):
					p.x += sign(off) * min(d, T - abs(off)); return true
				return false
		p.x = cx
		var ny: float = p.y + v.y * d
		if not walkable(col, row + v.y, p) and (ny > cy if v.y > 0 else ny < cy): ny = cy
		var moved: bool = ny != p.y
		p.y = ny
		return moved

## băng chuyền dưới chân: đẩy theo mũi tên (cả khi đang bị nhốt trong bóng); UFO bay qua không bị ảnh hưởng
func _conveyor(p: Dictionary, dt: float) -> void:
	if p.state == "DEAD" or p.get("mount", "") == "ufo": return
	var c := tile_of(p.x); var r := tile_of(p.y)
	var dn: String = conveyors.get(Vector2i(c, r), "")
	if dn == "": return
	var v: Vector2i = DIRS[dn]
	# đứng yên (hoặc bị nhốt): kéo dần vào giữa làn của băng
	if not p.moving or p.state == "TRAPPED": _conveyor_center(p, v, c, r, dt)
	var nx: float = p.x + v.x * CONV_PUSH * dt
	var ny: float = p.y + v.y * CONV_PUSH * dt
	if _can_occupy(nx, ny, p): p.x = nx; p.y = ny

func _conveyor_center(p: Dictionary, v: Vector2i, c: int, r: int, dt: float) -> void:
	if v.x != 0:
		var off: float = center(r) - p.y
		if absf(off) > 0.5:
			var my: float = p.y + signf(off) * minf(absf(off), CONV_CENTER * dt)
			if _can_occupy(p.x, my, p): p.y = my
	else:
		var off2: float = center(c) - p.x
		if absf(off2) > 0.5:
			var mx: float = p.x + signf(off2) * minf(absf(off2), CONV_CENTER * dt)
			if _can_occupy(mx, p.y, p): p.x = mx

## người (bán kính ~0,4 ô) đứng được ở (x, y): mọi ô chạm phải đi được (bóng mình vừa đặt vẫn qua được)
func _can_occupy(x: float, y: float, p: Dictionary) -> bool:
	var rad := T * 0.3
	var here := Vector2i(tile_of(p.x), tile_of(p.y))
	for cr in [Vector2(x - rad, y - rad), Vector2(x + rad, y - rad), Vector2(x - rad, y + rad), Vector2(x + rad, y + rad)]:
		var g := Vector2i(tile_of(cr.x), tile_of(cr.y))
		if g != here and not walkable(g.x, g.y, p): return false
	return true

func _try_push(p: Dictionary, dir: String, dt: float) -> void:
	var v: Vector2i = DIRS[dir]
	var c := tile_of(p.x) + v.x
	var r := tile_of(p.y) + v.y
	if p.get("can_kick", false):
		var b = bomb_at(c, r)
		if b != null and b.get("slide_dir", "") == "":
			var kc := c + v.x
			var kr := r + v.y
			if inside(kc, kr) and grid[kr][kc] == 0 and bomb_at(kc, kr) == null:
				b.slide_dir = dir; b.sx = center(c); b.sy = center(r); b.pass.clear()
				p.push_t = 0.0
				return
	if not inside(c, r) or grid[r][c] != PUSH_BOX:
		p.push_t = 0.0
		return
	if p.push_dir != dir:
		p.push_dir = dir
		p.push_t = 0.0
	p.push_t += dt
	if p.push_t < 0.14: return
	var nc := c + v.x
	var nr := r + v.y
	if not inside(nc, nr) or grid[nr][nc] != 0 or bomb_at(nc, nr) != null: return
	for q in players:
		if q.state != "DEAD" and tile_of(q.x) == nc and tile_of(q.y) == nr: return
	for m in monsters:
		if tile_of(m.x) == nc and tile_of(m.y) == nr: return
	grid[r][c] = 0
	grid[nr][nc] = PUSH_BOX
	var old_k := "%d,%d" % [c, r]
	if hidden.has(old_k):
		hidden["%d,%d" % [nc, nr]] = hidden[old_k]
		hidden.erase(old_k)
	items = items.filter(func(i): return not (i.c == nc and i.r == nr))
	p.push_t = 0.0
	emit("push", {"c": c, "r": r, "nc": nc, "nr": nr})

# ================================================================ Hành động
func _pass_set(c: int, r: int, all_states := false) -> Dictionary:
	var s := {}
	for q in players:
		if (all_states or q.state != "DEAD") and tile_of(q.x) == c and tile_of(q.y) == r: s[q.id] = true
	return s

func place_bomb(p: Dictionary) -> bool:
	if p.state != "ALIVE" or p.zombie or p.stun > 0 or p.bombs_placed >= p.bombs_max: return false
	var c := tile_of(p.x)
	var r := tile_of(p.y)
	if bomb_at(c, r) != null or grid[r][c] != 0: return false
	var is_rem: bool = p.get("remote_bombs", false)
	bombs.append({"c": c, "r": r, "sx": center(c), "sy": center(r), "slide_dir": "", "timer": 8.0 if is_rem else FUSE, "power": p.power, "owner": p.id, "pass": _pass_set(c, r), "safe_team": null, "skill": false, "remote": is_rem})
	p.bombs_placed += 1
	emit("place", {"c": c, "r": r})
	return true

func use_item(p: Dictionary) -> bool:
	return use_needle(p) or trigger_remote(p) or use_shield(p)

## từng ô vật phẩm riêng (nút cảm ứng)
func use_needle(p: Dictionary) -> bool:
	if p.state != "TRAPPED" or p.needles <= 0: return false
	p.needles -= 1; p.state = "ALIVE"; p.invuln = 0.8; p.trapped_by = -1
	emit("needle", {"p": p}); return true

func use_shield(p: Dictionary) -> bool:
	if p.state != "ALIVE" or p.shields <= 0 or p.shield_timer > 0: return false
	p.shields -= 1; p.shield_timer = SHIELD_TIME; p.invuln = max(p.invuln, SHIELD_TIME)
	emit("shield", {"p": p}); return true

## thanh vật phẩm túi đồ: ô thứ i (0..5) → món p.bar[i] (BagItems), tác dụng theo nhóm fx
func use_bag(p: Dictionary, i: int) -> bool:
	if i < 0 or i >= p.bar.size(): return false
	var k: String = p.bar[i]
	if k == "": return false
	if int(p.bag.get(k, 0)) <= 0:
		# Kim / Khiên nhặt trong trận cộng chung vào ô Kim / Khiên
		var used := (k == "needle" and use_needle(p)) or (k == "shield" and use_shield(p))
		if used: p.sel = i
		return used
	var f := BagItems.fx(k)
	if f == "": return false
	if p.state == "DEAD" and f != "revive": return false
	var ok := false
	var text := BagItems.item_name(k).to_upper() + "!"
	var alive: bool = p.state == "ALIVE"
	match f:
		"escape", "escape_safe", "escape_power":
			if p.state == "TRAPPED":
				p.state = "ALIVE"; p.trapped_by = -1; p.trapped_timer = 0.0
				p.invuln = {"escape": 0.8, "escape_safe": 2.0, "escape_power": 3.0}[f]
				if f == "escape_power": p.power = p.max_power
				emit("needle", {"p": p}); ok = true
		"shield", "shield3":
			if alive and p.shield_timer <= 0:
				var t := SHIELD_TIME if f == "shield" else 3.0
				p.shield_timer = t; p.invuln = max(p.invuln, t)
				emit("shield", {"p": p}); ok = true
		"team_shield":
			if alive:
				for q in players:
					if q.team == p.team and q.state == "ALIVE":
						q.shield_timer = SHIELD_TIME; q.invuln = max(q.invuln, SHIELD_TIME)
				emit("shield", {"p": p}); ok = true
		"auto_shield":
			if alive: p.auto_shield = int(p.get("auto_shield", 0)) + 1; ok = true
		"speed":
			if alive: p.potion_timer = POTION_TIME; p.infect = 0.0; ok = true
		"revive":
			if p.state == "DEAD" and p.respawn <= 0 and phase == "play":
				_respawn_at(p); ok = true
		"spring": ok = _spring_jump(p)
		"dart": ok = _fire_dart(p)
		"drill": ok = _drill(p)
		"trap":
			if alive and not p.zombie:
				var c := tile_of(p.x); var r := tile_of(p.y)
				if not traps.any(func(t): return t.c == c and t.r == r):
					traps.append({"c": c, "r": r, "owner": p.id, "kind": k}); ok = true
		"cloak":
			if alive: p.cloak = 6.0; ok = true
		"scan":
			if alive: p.scan = 10.0; ok = true
		"radar":
			if alive: p.radar = 10.0; ok = true
		"remote":
			if alive and not p.remote_bombs: p.remote_bombs = true; ok = true
		"hidden_bomb":
			if alive and place_bomb(p): bombs[bombs.size() - 1].hidden = true; ok = true
		"oxygen":
			if p.state == "TRAPPED": p.trapped_timer += 4.0; ok = true
	if ok:
		p.bag[k] = int(p.bag[k]) - 1
		p.sel = i
		emit("bag", {"p": p, "key": k, "text": text})
	return ok

## số món của ô (túi đồ + Kim/Khiên nhặt trong trận)
func bag_count(p: Dictionary, k: String) -> int:
	if k == "": return 0
	var n := int(p.bag.get(k, 0))
	if k == "needle": n += int(p.needles)
	elif k == "shield": n += int(p.shields)
	return n

## ô Ctrl của game gốc: "vật phẩm đang chọn" — ô đã chọn nếu còn món, không thì ô đầu tiên còn món
func sel_slot(p: Dictionary) -> int:
	var s: int = p.get("sel", -1)
	if s >= 0 and s < p.bar.size() and bag_count(p, p.bar[s]) > 0: return s
	for i in p.bar.size():
		if bag_count(p, p.bar[i]) > 0: return i
	return maxi(s, 0)

## Alt: chọn món kế tiếp (còn món) làm món Ctrl
func cycle_sel(p: Dictionary) -> void:
	var cur := sel_slot(p)
	for d in range(1, p.bar.size() + 1):
		var j: int = (cur + d) % p.bar.size()
		if bag_count(p, p.bar[j]) > 0: p.sel = j; return

## Khoan: phá hộp ngay phía trước
func _drill(p: Dictionary) -> bool:
	if p.state != "ALIVE": return false
	var d: Vector2i = DIRS[p.dir]
	var c := tile_of(p.x) + d.x; var r := tile_of(p.y) + d.y
	if not inside(c, r) or not (grid[r][c] == 2 or grid[r][c] == PUSH_BOX): return false
	_break_box(c, r, p)
	return true

## bẫy (vỏ chuối, đinh, bẫy chuột, keo): đối thủ giẫm phải thì choáng, bẫy mất
func _check_traps() -> void:
	for t in traps.duplicate():
		var owner = player_by_id(t.owner)
		for q in players:
			if q.state != "ALIVE" or q.invuln > 0 or tile_of(q.x) != t.c or tile_of(q.y) != t.r: continue
			if owner != null and not is_enemy(owner, q): continue
			q.stun = max(q.stun, BagItems.TRAP_STUN.get(t.kind, 1.5))
			traps.erase(t)
			emit("trapstep", {"p": q, "kind": t.kind})
			break

## Lò xo: nhảy 2 ô theo hướng đang nhìn, vượt qua bóng/khối ở giữa
func _spring_jump(p: Dictionary) -> bool:
	if p.state != "ALIVE" or p.zombie: return false
	var d: Vector2i = DIRS[p.dir]
	var c := int(p.x / T); var r := int(p.y / T)
	for step in [2, 1]:
		var tc: int = c + d.x * step; var tr: int = r + d.y * step
		if tc < 0 or tr < 0 or tc >= COLS or tr >= ROWS: continue
		if grid[tr][tc] != 0 or bomb_at(tc, tr) != null: continue
		p.x = center(tc); p.y = center(tr)
		emit("spring", {"p": p}); return true
	return false

## Phi tiêu: bay thẳng theo hướng nhìn, gặp bóng nước đầu tiên thì làm nổ ngay
func _fire_dart(p: Dictionary) -> bool:
	if p.state != "ALIVE" or p.zombie: return false
	var d: Vector2i = DIRS[p.dir]
	var c := int(p.x / T); var r := int(p.y / T)
	for step in range(1, DART_RANGE + 1):
		var tc: int = c + d.x * step; var tr: int = r + d.y * step
		if tc < 0 or tr < 0 or tc >= COLS or tr >= ROWS: break
		var b = bomb_at(tc, tr)
		if b != null: b.timer = 0.0; return true
		if grid[tr][tc] != 0: break
	return true

func trigger_remote(p: Dictionary) -> bool:
	if p.state != "ALIVE" or not p.get("remote_bombs", false): return false
	var triggered := false
	for b in bombs:
		if b.owner == p.id and not b.skill:
			b.timer = 0.0
			triggered = true
	return triggered

func use_skill(p: Dictionary) -> bool:
	if p.state != "ALIVE" or p.stun > 0: return false
	if p.zombie:
		if p.boost_cd > 0: return false
		p.boost_timer = 1.2; p.boost_cd = 5.0; emit("boost", {"p": p}); return true
	if mode.id != "hero" or p.skill_cd > 0: return false
	var c := tile_of(p.x)
	var r := tile_of(p.y)
	p.skill_cd = max(6, 11 - p.hero_level)
	if p.role == "warrior":
		for y in range(r - 1, r + 2):
			for x in range(c - 1, c + 2):
				if inside(x, y) and (grid[y][x] == 2 or grid[y][x] == PUSH_BOX): _break_box(x, y, p)
		for e in players:
			if is_enemy(p, e) and e.state == "ALIVE" and dist(e, p) <= T * 2.2 and e.invuln <= 0:
				e.stun = 1.4; emit("stunned", {"p": e})
		emit("skill", {"p": p, "text": Lang.t("SEISMIC SHOCK Lv.%d") % p.hero_level})
	else:
		if bomb_at(c, r) != null: p.skill_cd = 0.0; return false
		bombs.append({"c": c, "r": r, "timer": 0.7, "power": p.power + 1, "owner": p.id, "pass": _pass_set(c, r, true), "safe_team": p.team, "skill": true})
		emit("skill", {"p": p, "text": Lang.t("CROSS WATER STORM Lv.%d") % p.hero_level})
	return true

## các ô bị tia nước phủ: [c, r, phần ("center"/hướng), là đầu tia]
func blast_tiles(g_grid: Array, with_bombs, c: int, r: int, power: int) -> Array:
	var out := [[c, r, "center", false]]
	for d in DIR_LIST:
		var v: Vector2i = DIRS[d]
		for i in range(1, power + 1):
			var x := c + v.x * i
			var y := r + v.y * i
			if not inside(x, y) or g_grid[y][x] == 1 or g_grid[y][x] == WATER: break
			if g_grid[y][x] == 2 or g_grid[y][x] == PUSH_BOX or g_grid[y][x] == BREAKING:
				# tia dừng TRƯỚC hộp: ô hộp không có nước, ô liền trước thành đầu tia
				if i > 1: out[out.size() - 1][3] = true
				out.append([x, y, "box", false])
				break
			out.append([x, y, d, i == power])
			if with_bombs != null:
				var hit := false
				for b in with_bombs:
					if b.c == x and b.r == y: hit = true; break
				if hit: break
	return out

func _break_box(c: int, r: int, by) -> void:
	# hộp chạy hoạt cảnh vỡ, vẫn chặn đường; xong mới trống ô và hiện vật phẩm
	var v: int = grid[r][c]
	grid[r][c] = BREAKING
	breaking_boxes.append({"c": c, "r": r, "timer": BOX_BREAK})
	if by != null: by.boxes += 1; _hero_xp(by, 1)
	emit("box", {"c": c, "r": r, "v": v})

func _update_breaking(dt: float) -> void:
	for b in breaking_boxes.duplicate():
		b.timer -= dt
		if b.timer > 0: continue
		breaking_boxes.erase(b)
		if grid[b.r][b.c] == BREAKING: grid[b.r][b.c] = 0
		var key := "%d,%d" % [b.c, b.r]
		if hidden.has(key):
			items.append({"c": b.c, "r": b.r, "type": hidden[key], "protect": 0.05, "t": 0.0, "drop": 0.0})
			hidden.erase(key)

func _explode(b: Dictionary) -> void:
	bombs.erase(b)
	var owner = player_by_id(b.owner)
	if owner != null and not b.skill: owner.bombs_placed = max(0, owner.bombs_placed - 1)
	for t in blast_tiles(grid, bombs, b.c, b.r, b.power):
		var c: int = t[0]
		var r: int = t[1]
		if t[2] == "box":
			if grid[r][c] == 2 or grid[r][c] == PUSH_BOX: _break_box(c, r, owner)
			continue
		else:
			for i in items.size():
				if items[i].c == c and items[i].r == r and items[i].protect <= 0 and not COINS.has(items[i].type): items.remove_at(i); break   # xu không bị tia nước phá
		var chained = bomb_at(c, r)
		if chained != null: chained.timer = min(chained.timer, 0.05)
		flames.append({"c": c, "r": r, "d": abs(c - b.c) + abs(r - b.r), "part": t[2], "end": t[3], "timer": FLAME_TIME, "owner": b.owner, "safe_team": b.safe_team, "hit": []})
		if mode.id == "paint" and owner != null: paint[r][c] = owner.team
	emit("explode", {"c": b.c, "r": b.r})

func trap(p: Dictionary, by: int) -> void:
	if p.state != "ALIVE" or p.invuln > 0: return
	if p.zombie: p.stun = ZOMBIE_STUN; emit("stunned", {"p": p}); return
	if p.get("mount", "") != "":
		p.mount = ""
		p.invuln = 1.4
		emit("mount_break", {"p": p})
		return
	if int(p.get("auto_shield", 0)) > 0:   # Khiên TĐ / Khiên đôi tự bật
		p.auto_shield -= 1; p.shield_timer = SHIELD_TIME; p.invuln = SHIELD_TIME
		emit("shield", {"p": p}); return
	p.state = "TRAPPED"; p.trapped_timer = TRAP_TIME; p.trapped_by = by
	emit("trapped", {"p": p})

func _kill(p: Dictionary, killer) -> void:
	if mode.id == "zombie" and not p.zombie:
		_make_zombie(p)
		if killer != null and not is_same(killer, p): killer.kills += 1
		return
	p.state = "DEAD"; p.dead_timer = 0.0; p.deaths += 1; p.holds_bomb = false
	# chết: số bóng, độ dài tia, tốc độ (và Đá bóng / Bom điều khiển nhặt được) về ngay mặc định của nhân vật
	p.bombs_max = p.base_stats[0]; p.power = p.base_stats[1]; p.speed = p.base_stats[2]
	p.can_kick = false; p.remote_bombs = false; p.punch = false; p.ghost = 0.0; p.curse = 0.0
	if killer != null and not is_same(killer, p) and is_enemy(killer, p):
		killer.kills += 1
		team_kills[killer.team] = team_kills.get(killer.team, 0) + 1
		_hero_xp(killer, 3)
	emit("pop", {"p": p, "killer": killer})
	var id: String = mode.id
	if id == "resurrection" or id == "paint": p.respawn = 3.0
	if id == "vip" and not p.captain: p.respawn = 3.5
	if id == "vip" and p.captain: notice(Lang.t("CAPTAIN %s IS DOWN!") % String(p.name).to_upper(), "#f87171")

func _make_zombie(p: Dictionary, initial := false) -> void:
	p.zombie = true; p.team = 1; p.color = Color("#65a30d"); p.infect = 0.0; p.state = "ALIVE"
	p.invuln = 0.0 if initial else 1.2
	p.trapped_timer = 0.0; p.holds_bomb = false; p.stun = 0.0 if initial else 2.0   # xác sống mới cần một nhịp
	if not initial: emit("zombified", {"p": p})

func _hero_xp(p: Dictionary, n: int) -> void:
	if mode.id != "hero" or p.hero_level >= 5: return
	p.hero_xp += n
	while p.hero_level < 5 and p.hero_xp >= HERO_XP[p.hero_level]:
		p.hero_level += 1
		p.bombs_max = min(p.max_bombs, p.bombs_max + 1); p.power = min(p.max_power, p.power + 1); p.speed = min(p.max_speed, p.speed + 1)
		if p.hero_level >= 3: p.shields = min(3, p.shields + 1)
		emit("levelup", {"p": p})

func _apply_item(p: Dictionary, type: String) -> void:
	if COINS.has(type):
		var cv: Array = COINS[type]
		p["coin_" + cv[0]] += int(cv[1])
		return
	match type:
		"bomb": p.bombs_max = min(p.max_bombs, p.bombs_max + 1)
		"fire": p.power = min(p.max_power, p.power + 1)
		"maxfire", "ultra_potion": p.power = p.max_power
		"speed": p.speed = min(p.max_speed, p.speed + 1)
		"kick": p.can_kick = true
		"remote": p.remote_bombs = true
		"red_devil": p.speed = p.max_speed; p.can_kick = true
		"needle": p.needles = min(3, p.needles + 1)
		"shield": p.shields = min(4, p.shields + 1)
		"cure": p.infect = 0.0; emit("cured", {"p": p})
		"mount_slow_turtle": p.mount = "slow_turtle"
		"mount_turtle": p.mount = "turtle"
		"mount_owl": p.mount = "owl"
		"mount_ufo": p.mount = "ufo"
		# exe gốc ghi: "Space: đặt bóng nước (có găng: ném bom qua tường)"
		"punch": p.punch = true
		# Ma / Quỷ Xanh: bản gốc tính tác dụng trên máy chủ (exe chỉ nhận cờ gh/dev) → tác dụng tự đặt theo tên
		"ghost": p.ghost = GHOST_TIME
		"green_devil": p.curse = CURSE_TIME
		"scanner", "dart", "spring": _gain_bag(p, type)

## +1 món túi đồ nhặt dưới sàn: dùng ngay trong trận (tự lên ô trống của thanh 8 ô nếu chưa gắn),
## và cộng vào Túi Đồ của người chơi (MatchView đọc sự kiện "bag_gain" → main cộng vào kho)
func _gain_bag(p: Dictionary, k: String) -> void:
	p.bag[k] = int(p.bag.get(k, 0)) + 1
	if not p.bar.has(k):
		if p.bar.size() < BagItems.BAR_SIZE: p.bar.resize(BagItems.BAR_SIZE)
		for s in BagItems.BAR_SIZE:
			if p.bar[s] == null or p.bar[s] == "": p.bar[s] = k; break
	emit("bag_gain", {"p": p, "key": k})

## Găng: đứng trên bóng nước → ném bóng đó theo hướng đang nhìn, bay qua tường/hộp tới ô trống đầu tiên cách ≥ 3 ô
func _throw_bomb(p: Dictionary) -> bool:
	if p.state != "ALIVE": return false
	var c := tile_of(p.x)
	var r := tile_of(p.y)
	var b = bomb_at(c, r)
	if b == null or b.get("slide_dir", "") != "": return false
	var d: Vector2i = DIRS[p.dir]
	for st in range(THROW_MIN, THROW_MAX + 1):
		var tc: int = c + d.x * st
		var tr: int = r + d.y * st
		if not inside(tc, tr): return false
		if grid[tr][tc] != 0 or bomb_at(tc, tr) != null: continue
		b.c = tc; b.r = tr; b.sx = center(tc); b.sy = center(tr)
		b.pass = _pass_set(tc, tr)
		emit("throw", {"p": p, "c": tc, "r": tr, "fc": c, "fr": r})
		return true
	return false

func _respawn_at(p: Dictionary) -> void:
	var pts := Maps.SPAWNS.filter(func(s): return grid[s.y][s.x] != 1 and grid[s.y][s.x] != WATER and bomb_at(s.x, s.y) == null)
	if pts.is_empty(): pts = Maps.SPAWNS.duplicate()
	var best: Vector2i = pts[0]
	var best_score := -1.0
	for s in pts:
		var sc := 9999.0
		for e in players:
			if not is_same(e, p) and e.state != "DEAD" and is_enemy(p, e):
				sc = min(sc, Vector2(e.x - center(s.x), e.y - center(s.y)).length())
		if sc > best_score: best_score = sc; best = s
	if grid[best.y][best.x] == 2 or grid[best.y][best.x] == PUSH_BOX: grid[best.y][best.x] = 0
	p.state = "ALIVE"; p.x = center(best.x); p.y = center(best.y); p.invuln = 2.0; p.trapped_timer = 0.0
	emit("respawn", {"p": p})

# ================================================================ Vòng cập nhật chính
func update(dt: float) -> void:
	events.clear()
	if phase == "countdown":
		var before := ceili(countdown)
		countdown -= dt
		if ceili(countdown) != before and countdown > 0: emit("tick", {"n": ceili(countdown)})
		if countdown <= 0: phase = "play"; emit("go")
		return
	if phase == "over":
		for p in players:
			if p.state == "DEAD": p.dead_timer += dt
		return
	if stage_timer > 0:
		stage_timer -= dt
		if stage_timer <= 0: _next_stage()
		return

	time -= dt
	elapsed += dt
	_update_breaking(dt)
	for p in players:
		if p.bot: _think(p, dt)

	for p in players:
		p.invuln = max(0.0, p.invuln - dt); p.shield_timer = max(0.0, p.shield_timer - dt)
		p.stun = max(0.0, p.stun - dt); p.skill_cd = max(0.0, p.skill_cd - dt); p.potion_timer = max(0.0, p.potion_timer - dt)
		p.cloak = max(0.0, p.cloak - dt); p.scan = max(0.0, p.scan - dt); p.radar = max(0.0, p.radar - dt)
		p.boost_timer = max(0.0, p.boost_timer - dt); p.boost_cd = max(0.0, p.boost_cd - dt); p.pass_cd = max(0.0, p.pass_cd - dt)
		p.curse = max(0.0, p.curse - dt)
		p.ghost = max(0.0, p.ghost - dt)
		if p.state == "DEAD":   # Hồi sinh dùng được khi đã vỡ bóng (phím số hoặc Ctrl)
			if int(p.input.get("bag", -1)) >= 0: use_bag(p, int(p.input.bag)); p.input.bag = -1
			if p.input.get("ctrl", false): use_bag(p, sel_slot(p)); p.input.ctrl = false
		if p.state == "DEAD":
			p.dead_timer += dt
			if p.respawn > 0:
				p.respawn -= dt
				if p.respawn <= 0: _respawn_at(p)
			continue
		var inp: Dictionary = p.input
		if inp.skill: use_skill(p); inp.skill = false
		if inp.item:
			if not (p.zombie and use_skill(p)): use_item(p)
			inp.item = false
		# nút cảm ứng: từng ô vật phẩm riêng
		if inp.get("needle", false): use_needle(p); inp.needle = false
		if inp.get("shield", false): use_shield(p); inp.shield = false
		if inp.get("remote", false): trigger_remote(p); inp.remote = false
		if int(inp.get("bag", -1)) >= 0: use_bag(p, int(inp.bag)); inp.bag = -1
		if inp.get("ctrl", false):   # Ctrl: có bóng điều khiển trên sân thì kích nổ, không thì dùng món đang chọn
			if not trigger_remote(p): use_bag(p, sel_slot(p))
			inp.ctrl = false
		if inp.get("alt", false): cycle_sel(p); inp.alt = false              # Alt: đổi món đang chọn
		if inp.bomb:
			if p.zombie: use_skill(p)
			elif not (p.punch and _throw_bomb(p)): place_bomb(p)   # có Găng + đứng trên bóng: ném
			inp.bomb = false
		p.moving = false
		if inp.dir != "" and p.stun <= 0:
			var dir: String = OPPOSITE[inp.dir] if p.curse > 0 else inp.dir   # Quỷ Xanh: đảo phím
			var spd := speed_px(p)
			if p.state == "ALIVE" and p.get("mount", "") != "ufo" and conveyors.get(Vector2i(tile_of(p.x), tile_of(p.y)), "") == dir:
				spd = spd * CONV_BOOST + CONV_BOOST_ADD   # đi cùng chiều băng chuyền
			p.moving = _move(p, dir, spd * dt)
			if p.moving:
				p.walk += dt
				p.push_t = 0.0
			elif p.state == "ALIVE" and not p.zombie:
				_try_push(p, dir, dt)
			else:
				p.push_t = 0.0
		else:
			p.push_t = 0.0
		if not conveyors.is_empty(): _conveyor(p, dt)
		if p.state == "TRAPPED":
			p.trapped_timer -= dt
			if p.trapped_timer <= 0: _kill(p, player_by_id(p.trapped_by))
		if p.infect > 0:
			p.infect -= dt
			if p.infect <= 0: _make_zombie(p)
		if p.state == "ALIVE":
			var c := tile_of(p.x)
			var r := tile_of(p.y)
			if not p.zombie:   # cưỡi Đĩa Bay chỉ nhặt được xu, không nhặt vật phẩm khác (như web)
				for i in items.size():
					var it: Dictionary = items[i]
					if it.c == c and it.r == r and not (it.drop > 0) and (p.get("mount", "") != "ufo" or COINS.has(it.type)):
						items.remove_at(i)
						_apply_item(p, it.type)
						emit("pickup", {"p": p, "item": it.type})
						break
			if grid[r][c] == WATER: trap(p, -1); p.trapped_timer = min(p.trapped_timer, 1.5)

	for b in bombs:
		for id in b.pass.keys():
			var q = player_by_id(id)
			if q == null or tile_of(q.x) != b.c or tile_of(q.y) != b.r: b.pass.erase(id)
		var sd: String = b.get("slide_dir", "")
		if sd != "":
			var sv: Vector2i = DIRS[sd]
			var nx: float = b.sx + sv.x * 260.0 * dt
			var ny: float = b.sy + sv.y * 260.0 * dt
			var nc := tile_of(nx)
			var nr := tile_of(ny)
			var stop := false
			if nc != b.c or nr != b.r:
				if not inside(nc, nr) or grid[nr][nc] != 0: stop = true
				else:
					for ob in bombs:
						if not is_same(ob, b) and ob.c == nc and ob.r == nr: stop = true; break
					if not stop:
						for q in players:
							if q.state != "DEAD" and tile_of(q.x) == nc and tile_of(q.y) == nr: stop = true; break
			if stop:
				b.sx = center(b.c); b.sy = center(b.r); b.slide_dir = ""
			else:
				b.sx = nx; b.sy = ny; b.c = nc; b.r = nr
	for b in bombs: b.timer -= dt
	var guard := 0
	while guard < 60:
		guard += 1
		var due = null
		for b in bombs:
			if b.timer <= 0: due = b; break
		if due == null: break
		_explode(due)

	for f in flames: f.timer -= dt
	flames = flames.filter(func(f): return f.timer > 0)
	for it in items:
		it.protect -= dt; it.t += dt
		if it.drop > 0: it.drop -= dt
	for f in flames:
		for p in players:
			if p.state == "ALIVE" and tile_of(p.x) == f.c and tile_of(p.y) == f.r and f.safe_team != p.team: trap(p, f.owner)
		for m in monsters.duplicate():
			if tile_of(m.x) == f.c and tile_of(m.y) == f.r and not f.hit.has(m):
				f.hit.append(m)
				_hurt_monster(m, player_by_id(f.owner))

	_touches()
	_check_traps()
	_mode_update(dt)
	_check_end(dt)

func _touches() -> void:
	for t in players:
		if t.state != "TRAPPED": continue
		for p in players:
			if is_same(p, t) or p.state != "ALIVE" or dist(p, t) > T * 0.6: continue
			var in_water: bool = grid[tile_of(t.y)][tile_of(t.x)] == WATER
			if friendly_rescue(p, t):
				if in_water: continue
				t.state = "ALIVE"; t.invuln = 1.2; t.trapped_by = -1; p.rescues += 1
				emit("rescue", {"p": p, "t": t})
			else: _kill(t, p)
			break
	if mode.id == "zombie":
		for z in players:
			if not z.zombie or z.state != "ALIVE" or z.stun > 0: continue
			for h in players:
				if not h.zombie and h.state == "ALIVE" and h.infect <= 0 and h.invuln <= 0 and dist(z, h) < T * 0.6:
					h.infect = INFECT_TIME; z.kills += 1; emit("infected", {"p": h})
	if mode.id == "time_bomb":
		var h = null
		for p in players:
			if p.holds_bomb: h = p; break
		if h != null and h.state == "ALIVE" and h.pass_cd <= 0:
			for o in players:
				if is_same(o, h) or o.state != "ALIVE" or dist(o, h) > T * 0.7: continue
				h.holds_bomb = false; o.holds_bomb = true; o.pass_cd = 0.7; time_bomb.holder = o.id
				emit("passbomb", {"from": h, "to": o})
				break
	if mode.id != "zombie":
		var teams := {}
		for p in players: teams[p.team] = true
		for team in teams:
			var mem := players.filter(func(p): return p.team == team and p.state != "DEAD")
			var respawning := players.any(func(p): return p.team == team and p.state == "DEAD" and p.respawn > 0)
			if not mem.is_empty() and not respawning and mem.all(func(p): return p.state == "TRAPPED"):
				for p in mem: p.trapped_timer = min(p.trapped_timer, 0.7)

# ---------------------------------------------------------------- hệ thống riêng của từng chế độ
func _mode_update(dt: float) -> void:
	var id: String = mode.id
	if id == "boss_hunt": _update_monsters(dt)
	if id == "zombie":
		cure_timer -= dt
		if cure_timer <= 0:
			cure_timer = 6.0
			if items.filter(func(i): return i.type == "cure").size() < 4: _drop_item("cure")
	if id == "survival":
		supply -= dt
		if supply <= 0:
			supply = 14.0
			_drop_item(pick(["shield", "needle", "bomb", "fire", "speed"]), true)
			notice(Lang.t("SUPPLY CRATE INCOMING!"), "#7dd3fc")
		flood.warn = flood.level < 5 and elapsed >= flood.next - 4
		if flood.level < 5 and elapsed >= flood.next:
			flood.level += 1; flood.next += 22; flood.warn = false
			for r in ROWS:
				for c in COLS:
					if ring(c, r) < flood.level and grid[r][c] != WATER:
						grid[r][c] = WATER
						hidden.erase("%d,%d" % [c, r])
						items = items.filter(func(i): return not (i.c == c and i.r == r))
						bombs = bombs.filter(func(b): return not (b.c == c and b.r == r))
			for p in players: p.bombs_placed = bombs.filter(func(b): return b.owner == p.id).size()
			notice(Lang.t("Water level has risen to level %d/5!") % flood.level, "#38bdf8")
	if id == "time_bomb":
		var h = null
		for p in players:
			if p.holds_bomb: h = p; break
		if h == null:
			time_bomb.next -= dt
			if time_bomb.next <= 0:
				var alive := players.filter(func(p): return p.state == "ALIVE")
				if alive.size() > 1:
					var p: Dictionary = pick(alive)
					p.holds_bomb = true; p.pass_cd = 1.0; time_bomb.holder = p.id; time_bomb.timer = 12 + randf() * 6
					notice(Lang.t("TIME BOMB ATTACHED TO %s!") % String(p.name).to_upper(), "#fb923c")
				else: time_bomb.next = 1.0
		else:
			time_bomb.timer -= dt
			if time_bomb.timer <= 0:
				h.holds_bomb = false; time_bomb.next = 2.5
				emit("bigboom", {"x": h.x, "y": h.y})
				h.state = "ALIVE"; h.invuln = 0.0; _kill(h, null)

func _drop_item(type: String, parachute := false) -> void:
	var cells := []
	var min_ring: int = flood.level + 1
	for r in ROWS:
		for c in COLS:
			if grid[r][c] == 0 and bomb_at(c, r) == null and not items.any(func(i): return i.c == c and i.r == r) \
					and (mode.id != "survival" or ring(c, r) >= min_ring):
				cells.append(Vector2i(c, r))
	if cells.is_empty(): return
	var cell: Vector2i = pick(cells)
	items.append({"c": cell.x, "r": cell.y, "type": type, "protect": 1.5, "t": 0.0, "drop": 1.2 if parachute else 0.0})

# ---------------------------------------------------------------- quái (Săn Boss)
func _spawn_monsters() -> void:
	monsters = []
	var plan: Array
	match stage:
		1: plan = [["slime", 6], ["bat", 2]]
		2: plan = [["slime", 3], ["bat", 4], ["crab", 3]]
		_: plan = [["boss", 1], ["bat", 2]]
	if plan[0][0] == "boss":
		for y in range(5, 8):
			for x in range(6, 9): grid[y][x] = 0
	var cells := []
	for r in ROWS:
		for c in COLS:
			if grid[r][c] == 0 and Maps.SPAWNS.all(func(s): return abs(s.x - c) + abs(s.y - r) > 4): cells.append(Vector2i(c, r))
	for e in plan:
		for i in e[1]:
			if cells.is_empty(): break
			var cell: Vector2i
			if e[0] == "boss": cell = Vector2i(7, 6)
			else: cell = cells.pop_at(randi() % cells.size())
			var spec: Dictionary = MONSTERS[e[0]]
			monsters.append({"type": e[0], "x": center(cell.x), "y": center(cell.y), "hp": spec.hp, "max_hp": spec.hp,
				"dir": pick(DIR_LIST), "stun": 0.0, "hurt": 0.0, "attack": 4.0, "phase": randf() * 4, "tx": -1, "ty": -1})

func _hurt_monster(m: Dictionary, by) -> void:
	if m.hurt > 0 or not monsters.any(func(x): return is_same(x, m)): return
	m.hp -= 1
	m.hurt = 0.4 if m.type == "boss" else 0.1
	if m.hp <= 0:
		monsters.erase(m)
		if by != null:
			by.kills += 1
			team_kills[by.team] = team_kills.get(by.team, 0) + 1
		emit("monsterdie", {"m": m, "boss": m.type == "boss"})
		_drop_coins(m)
		if monsters.is_empty() and stage < 3: stage_timer = 2.5; emit("stageclear", {"stage": stage})
	else: emit("monsterhit", {"m": m})

## rải xu quanh chỗ quái chết (ô trống gần nhất, lan dần ra)
func _drop_coins(m: Dictionary) -> void:
	var drops: Array = []
	for l in MONSTER_LOOT.get(m.type, []):
		for i in randi_range(int(l[1]), int(l[2])): drops.append(l[0])
	if drops.is_empty(): return
	var c0 := tile_of(m.x)
	var r0 := tile_of(m.y)
	var cells: Array = []
	for d in 4:
		var ring_cells: Array = []
		for r in range(r0 - d, r0 + d + 1):
			for c in range(c0 - d, c0 + d + 1):
				if abs(c - c0) + abs(r - r0) != d or not inside(c, r) or grid[r][c] != 0: continue
				if items.any(func(i): return i.c == c and i.r == r): continue
				ring_cells.append(Vector2i(c, r))
		ring_cells.shuffle()
		cells.append_array(ring_cells)
		if cells.size() >= drops.size(): break
	for i in mini(drops.size(), cells.size()):
		var cell: Vector2i = cells[i]
		items.append({"c": cell.x, "r": cell.y, "type": drops[i], "protect": 0.0, "t": 0.0, "drop": 0.0, "coin": true,
			"fx": float(m.x), "fy": float(m.y)})   # fx/fy: điểm bật ra (để vẽ xu văng từ xác quái)
	emit("coindrop", {"m": m, "n": drops.size()})

## gom hết xu còn trên sàn cho người còn sống gần nhất (khi qua màn / hết trận, để không mất xu)
func collect_coins() -> void:
	var alive := players.filter(func(p): return p.state != "DEAD" and not p.zombie)
	if alive.is_empty(): alive = players
	if alive.is_empty(): return
	for it in items.filter(func(i): return COINS.has(i.type)):
		var best = null
		var bd := INF
		for p in alive:
			var dd: float = Vector2(p.x, p.y).distance_squared_to(Vector2(center(it.c), center(it.r)))
			if dd < bd: bd = dd; best = p
		_apply_item(best, it.type)
		emit("pickup", {"p": best, "item": it.type})
	items = items.filter(func(i): return not COINS.has(i.type))

func _next_stage() -> void:
	collect_coins()
	stage += 1
	var others := Maps.MAPS.filter(func(m): return m.id != map.id)
	map = pick(others)
	_new_grid(map)
	bombs = []; flames = []; items = []; breaking_boxes = []
	for p in players:
		var sp: Vector2i = Maps.SPAWNS[p.slot % Maps.SPAWNS.size()]
		p.x = center(sp.x); p.y = center(sp.y); p.state = "ALIVE"; p.trapped_timer = 0.0; p.bombs_placed = 0
		p.invuln = 2.0; p.respawn = 0.0
		if p.ai != null: p.ai.path = []
	_spawn_monsters()
	emit("stage", {"stage": stage})

func _monster_walk(c: int, r: int) -> bool: return inside(c, r) and grid[r][c] == 0 and bomb_at(c, r) == null

func _update_monsters(dt: float) -> void:
	for m in monsters:
		m.hurt = max(0.0, m.hurt - dt); m.stun = max(0.0, m.stun - dt)
		if m.stun > 0: continue
		var budget: float = MONSTERS[m.type].speed * (1 + (stage - 1) * 0.1) * dt
		# đi từ ô sang ô: luôn tiến về tâm ô đích
		while budget > 0:
			if m.tx < 0 or (m.x == center(m.tx) and m.y == center(m.ty)):
				var c := tile_of(m.x)
				var r := tile_of(m.y)
				var all_dirs := DIR_LIST.filter(func(d): return _monster_walk(c + DIRS[d].x, r + DIRS[d].y))
				if all_dirs.is_empty(): m.tx = c; m.ty = r; break
				# không quay đầu trừ khi vào ngõ cụt: tránh đi tới-lui giữa 2 ô
				var fwd := all_dirs.filter(func(d): return d != OPPOSITE[m.dir])
				var open := fwd if not fwd.is_empty() else all_dirs
				var target = null
				for p in players:
					if p.state == "ALIVE" and (target == null or dist(p, m) < dist(target, m)): target = p
				if (m.type == "boss" or m.type == "bat") and target != null and randf() < 0.55:
					var tgt: Dictionary = target
					open.sort_custom(func(a, b):
						return Vector2(center(c + DIRS[a].x) - tgt.x, center(r + DIRS[a].y) - tgt.y).length() \
							< Vector2(center(c + DIRS[b].x) - tgt.x, center(r + DIRS[b].y) - tgt.y).length())
					m.dir = open[0]
				elif not open.has(m.dir) or randf() < 0.25: m.dir = pick(open)
				m.tx = c + DIRS[m.dir].x; m.ty = r + DIRS[m.dir].y
			var tx := center(m.tx)
			var ty := center(m.ty)
			var d := Vector2(tx - m.x, ty - m.y).length()
			if d <= budget:
				m.x = tx; m.y = ty; budget -= d
				if budget < 0.01: break
			else:
				m.x += (tx - m.x) / d * budget; m.y += (ty - m.y) / d * budget; budget = 0
		var mc := tile_of(m.x)
		var mr := tile_of(m.y)
		if m.type == "boss":
			m.attack -= dt
			if m.attack <= 0:
				m.attack = 4.5 - (1.0 - float(m.hp) / m.max_hp) * 2
				for o in [Vector2i(0, 0), Vector2i(0, -2), Vector2i(0, 2), Vector2i(-2, 0), Vector2i(2, 0)]:
					var x = mc + o.x
					var y = mr + o.y
					if inside(x, y) and grid[y][x] == 0 and bomb_at(x, y) == null:
						bombs.append({"c": x, "r": y, "timer": FUSE * 0.8, "power": 2, "owner": -1, "pass": {}, "safe_team": null, "skill": false})
				emit("bossattack", {"m": m})
		for p in players:
			if p.state == "ALIVE" and p.invuln <= 0 and dist(p, m) < (T * 0.85 if m.type == "boss" else T * 0.55): trap(p, -1)

# ---------------------------------------------------------------- điều kiện kết thúc
func _end(o: Dictionary, delay := 1.2):
	over = o; end_delay = delay

func _team_name(t: int) -> String: return Lang.t("TEAM %s") % String(Modes.TEAMS[t % Modes.TEAMS.size()].label).to_upper()

func _name_of(t: int) -> String:
	var m := players.filter(func(p): return p.team == t)
	return String(m[0].name).to_upper() if m.size() == 1 else _team_name(t)

func _team_list() -> Array:
	var s := {}
	for p in players: s[p.team] = true
	return s.keys()

func _most_kills() -> Dictionary:
	var teams := _team_list()
	var best := 0
	for t in teams: best = max(best, team_kills.get(t, 0))
	var top := teams.filter(func(t): return team_kills.get(t, 0) == best)
	if top.size() > 1: return {"draw": true, "reason": Lang.t("TIME UP — KILLS TIED (%d)") % best}
	return {"winners": top, "reason": Lang.t("TIME UP — %s WINS ON KILLS (%d)") % [_name_of(top[0]), best]}

func paint_count() -> Dictionary:
	var cnt := {}
	for row in paint:
		for t in row:
			if t >= 0: cnt[t] = cnt.get(t, 0) + 1
	return cnt

func _check_end(dt: float):
	if over != null:
		end_delay -= dt
		if end_delay <= 0:
			collect_coins()   # xu còn sót trên sàn → người còn sống gần nhất
			phase = "over"; emit("over", {"result": over})
		return
	if stage_timer > 0: return
	var id: String = mode.id
	if id == "boss_hunt":
		if stage == 3 and monsters.is_empty(): return _end({"winners": [0], "reason": Lang.t("BIG BOSS DEFEATED — ALL 3 STAGES CLEARED")}, 3.0)
		if players.all(func(p): return p.state == "DEAD"): return _end({"winners": [], "reason": Lang.t("FAILED AT STAGE %d") % stage})
		if time <= 0: return _end({"winners": [], "reason": Lang.t("TIME UP — MONSTERS HOLD THE MAP")}, 0.3)
		return
	if id == "zombie":
		var humans := players.filter(func(p): return not p.zombie)
		if humans.is_empty(): return _end({"winners": [1], "reason": Lang.t("ZOMBIES INFECTED EVERYONE")})
		if time <= 0: return _end({"winners": [0], "reason": Lang.t("SURVIVED 90 SECONDS — %d ESCAPED") % humans.size()}, 0.3)
		return
	if id == "resurrection":
		for t in team_kills:
			if team_kills[t] >= 10: return _end({"winners": [t], "reason": Lang.t("%s REACHED 10 KILLS FIRST") % _name_of(t)})
		if time <= 0: return _end(_most_kills(), 0.3)
		return
	if id == "paint":
		if time > 0: return
		var cnt := paint_count()
		var teams := _team_list()
		var best := 0
		for t in teams: best = max(best, cnt.get(t, 0))
		var top := teams.filter(func(t): return cnt.get(t, 0) == best)
		if top.size() > 1: return _end({"draw": true, "reason": Lang.t("DRAW — BOTH HOLD %d TILES") % best}, 0.3)
		return _end({"winners": top, "reason": Lang.t("%s WINS THE TERRITORY (%d PAINTED TILES)") % [_name_of(top[0]), best]}, 0.3)
	if id == "vip":
		for p in players:
			if p.captain and p.state == "DEAD":
				var w := _team_list().filter(func(t): return t != p.team)
				return _end({"winners": w, "reason": Lang.t("%s TOOK DOWN THE ENEMY CAPTAIN") % _team_name(w[0])})
		if time <= 0: return _end(_most_kills(), 0.3)
		return
	var teams_in := {}
	for p in players:
		if p.state != "DEAD": teams_in[p.team] = true
	if teams_in.size() <= 1:
		if teams_in.is_empty(): return _end({"draw": true, "reason": Lang.t("DRAW — NOBODY SURVIVED")})
		var w: int = teams_in.keys()[0]
		if not players.any(func(p): return p.team == w and p.state == "ALIVE"): return
		var many := players.filter(func(p): return p.team == w).size() > 1
		return _end({"winners": [w], "reason": "%s %s" % [_name_of(w), Lang.t("VICTORY") if many else Lang.t("LAST ONE STANDING")]})
	if time <= 0: _end({"draw": true, "reason": Lang.t("TIME UP — DRAW")}, 0.3)

# ================================================================ Máy (AI)
func _empty_map(v: float) -> Array:
	var d := []
	for r in ROWS:
		var row := []
		row.resize(COLS)
		row.fill(v)
		d.append(row)
	return d

## mỗi ô: còn bao nhiêu giây trước khi bị nước phủ (INF = an toàn)
func danger_map(extra = null, who = null) -> Array:
	var d := _empty_map(INF)
	var list := []
	for b in bombs:
		if who != null and b.safe_team != null and b.safe_team == who.team: continue
		list.append(b.duplicate())
	if extra != null: list.append(extra)
	for k in 4:
		for b in list:
			for t in blast_tiles(grid, null, b.c, b.r, b.power):
				for o in list:
					if o.c == t[0] and o.r == t[1] and o.timer > b.timer: o.timer = b.timer
	for b in list:
		for t in blast_tiles(grid, null, b.c, b.r, b.power):
			d[t[1]][t[0]] = min(d[t[1]][t[0]], max(0.0, b.timer))
	for f in flames:
		if who == null or f.safe_team != who.team: d[f.r][f.c] = 0.0
	if who != null: _add_threats(d, who)
	return d

## những thứ không phải bóng nhưng vẫn gây hại: quái, xác sống, người cầm bom hẹn giờ, nước dâng
func _add_threats(d: Array, p: Dictionary) -> void:
	var mark := func(c: int, r: int, t: float):
		if inside(c, r): d[r][c] = min(d[r][c], t)
	var around := func(x: float, y: float, rad: int):
		var c := tile_of(x)
		var r := tile_of(y)
		for yy in range(r - rad, r + rad + 1):
			for xx in range(c - rad, c + rad + 1):
				if abs(xx - c) + abs(yy - r) <= rad: mark.call(xx, yy, 0.3)
	var id: String = mode.id
	if id == "boss_hunt":
		for m in monsters: around.call(m.x, m.y, 2 if m.type == "boss" else 1)
	if id == "zombie" and not p.zombie:
		for z in players:
			if z.zombie and z.state == "ALIVE" and z.stun <= 0.5: around.call(z.x, z.y, 2)
	if id == "time_bomb" and not p.holds_bomb:
		for h in players:
			if h.holds_bomb: around.call(h.x, h.y, 2)
	if id == "survival":
		for r in ROWS:
			for c in COLS:
				if ring(c, r) < flood.level: mark.call(c, r, 0.0)
				elif flood.warn and ring(c, r) == flood.level: mark.call(c, r, max(0.3, flood.next - elapsed))

## tìm đường theo lớp (BFS); goal(c, r, n) -> bool; trả về danh sách ô (Vector2i) hoặc null
func _bfs(p: Dictionary, start: Vector2i, danger: Array, goal: Callable, max_steps := 60, extra_block = null):
	var step := T / speed_px(p) * 1.35
	var seen := {start: null}
	var q := [[start, 0]]
	var order: Array = p.ai.order if p.ai != null else DIRS.values()
	while not q.is_empty():
		var nq := []
		for e in q:
			var cell: Vector2i = e[0]
			var n: int = e[1]
			if goal.call(cell.x, cell.y, n):
				var path := []
				var k = cell
				while k != null and k != start:
					path.push_front(k)
					k = seen[k]
				return path
			if n >= max_steps: continue
			for o in order:
				var nxt: Vector2i = cell + o
				if seen.has(nxt) or not walkable(nxt.x, nxt.y, p): continue
				if extra_block != null and extra_block.call(nxt.x, nxt.y): continue
				var dz: float = danger[nxt.y][nxt.x]
				if dz < INF and not ((n + 1) * step + step < dz - 0.4): continue
				seen[nxt] = cell
				nq.append([nxt, n + 1])
		q = nq
	return null

func _bomb_worth(p: Dictionary, c: int, r: int) -> float:
	var w := 0.0
	for t in blast_tiles(grid, bombs, c, r, p.power):
		var x: int = t[0]
		var y: int = t[1]
		if grid[y][x] == 2 or grid[y][x] == PUSH_BOX: w += 1
		if mode.id == "paint" and paint[y][x] != p.team: w += 0.35
		for e in players:
			if is_enemy(p, e) and e.state == "ALIVE":
				var dx: int = abs(tile_of(e.x) - x)
				var dy: int = abs(tile_of(e.y) - y)
				if dx == 0 and dy == 0: w += 8.0 if e.captain else 4.0
				elif dx + dy == 1: w += 1.5          # cách tia một bước: dễ bị chặn đường
		for m in monsters:
			if tile_of(m.x) == x and tile_of(m.y) == y: w += 8.0 if m.type == "boss" else 4.0
	return w

func _can_escape(p: Dictionary, c: int, r: int) -> bool:
	var danger := danger_map({"c": c, "r": r, "timer": FUSE, "power": p.power}, p)
	return _bfs(p, Vector2i(c, r), danger, func(x, y, _n): return danger[y][x] >= INF, 12,
		func(x, y): return x == c and y == r) != null

func _think(p: Dictionary, dt: float) -> void:
	var a: Dictionary = p.ai
	var lv: Dictionary = AI[a.level]
	p.input.dir = ""
	if p.state == "DEAD": return
	if p.state == "TRAPPED":
		a.path = []
		a.wait = 0.0
		if p.needles <= 0: return
		# kẻ địch sắp tới chọc vỡ → chích ngay; đồng đội gần sắp cứu → chờ; còn lại theo độ khó
		var foe_near := false
		var mate_near := false
		for o in players:
			if is_same(o, p) or o.state != "ALIVE": continue
			var dd := absi(tile_of(o.x) - tile_of(p.x)) + absi(tile_of(o.y) - tile_of(p.y))
			if is_enemy(p, o) and dd <= 3: foe_near = true
			elif not is_enemy(p, o) and dd <= 4: mate_near = true
		if (foe_near and a.level != "easy") or (not mate_near and p.trapped_timer < lv.needle_at): p.input.item = true
		return
	var c := tile_of(p.x)
	var r := tile_of(p.y)
	a.think -= dt
	if a.think <= 0:
		a.think = lv.think * (0.7 + randf() * 0.6)
		a.think = BotBrain.LEVELS[a.level].think * (0.7 + randf() * 0.6) if a.brain else a.think
		if p.zombie: _decide_zombie(p, c, r, lv)
		elif p.holds_bomb: _decide_chase(p, c, r)
		elif a.brain and mode.id != "paint": _decide_brain(p, c, r)
		else: _decide(p, c, r, lv)
		_hero_skill(p, lv)
	if not a.brain and not p.zombie and p.shields > 0 and p.shield_timer <= 0 and danger_map()[r][c] < 0.25 \
			and randf() < {"nightmare": 1.0, "hard": 0.85, "normal": 0.4, "easy": 0.1}[a.level]:
		p.input.item = true
	_follow(p, dt)

func _hero_skill(p: Dictionary, lv: Dictionary) -> void:
	if mode.id != "hero" or p.skill_cd > 0 or randf() > lv.skill: return
	var foes := players.filter(func(e): return is_enemy(p, e) and e.state == "ALIVE")
	var c := tile_of(p.x)
	var r := tile_of(p.y)
	var boxes := 0
	for y in range(r - 1, r + 2):
		for x in range(c - 1, c + 2):
			if inside(x, y) and (grid[y][x] == 2 or grid[y][x] == PUSH_BOX): boxes += 1
	var use := false
	if p.role == "warrior": use = foes.any(func(e): return dist(e, p) <= T * 2.1) or boxes >= 3
	else:
		var tiles := blast_tiles(grid, bombs, c, r, p.power + 1)
		use = foes.any(func(e): return tiles.any(func(t): return tile_of(e.x) == t[0] and tile_of(e.y) == t[1]))
	if use: p.input.skill = true

func _decide_zombie(p: Dictionary, c: int, r: int, lv: Dictionary) -> void:
	var a: Dictionary = p.ai
	var danger := danger_map()
	if danger[r][c] < INF:
		var f = _bfs(p, Vector2i(c, r), danger, func(x, y, _n): return danger[y][x] >= INF, 20)
		a.path = f if f != null else []
		return
	var humans := players.filter(func(h): return not h.zombie and h.state != "DEAD" and h.infect <= 0)
	var path = _bfs(p, Vector2i(c, r), danger, func(x, y, _n): return humans.any(func(h): return tile_of(h.x) == x and tile_of(h.y) == y), 40,
		func(x, y): return danger[y][x] < INF)
	if path != null:
		a.path = path.slice(0, 6)
		if path.size() < 6 and randf() < lv.hunt: p.input.skill = true
	else: _wander(p, c, r, danger)

func _decide_chase(p: Dictionary, c: int, r: int) -> void:
	var a: Dictionary = p.ai
	var danger := danger_map(null, p)
	if danger[r][c] < INF:
		var f = _bfs(p, Vector2i(c, r), danger, func(x, y, _n): return danger[y][x] >= INF, 20)
		if f != null: a.path = f; return
	var others := players.filter(func(o): return not is_same(o, p) and o.state == "ALIVE")
	var path = _bfs(p, Vector2i(c, r), danger, func(x, y, _n): return others.any(func(o): return tile_of(o.x) == x and tile_of(o.y) == y), 40,
		func(x, y): return danger[y][x] < INF)
	a.path = path.slice(0, 5) if path != null else []

func _wander(p: Dictionary, c: int, r: int, danger: Array) -> void:
	var opts := []
	for d in DIR_LIST:
		var n = Vector2i(c, r) + DIRS[d]
		if walkable(n.x, n.y, p) and danger[n.y][n.x] >= INF: opts.append(n)
	p.ai.path = [pick(opts)] if not opts.is_empty() else []
	p.ai.goal = "wander"

func _decide(p: Dictionary, c: int, r: int, lv: Dictionary) -> void:
	var a: Dictionary = p.ai
	var here := Vector2i(c, r)
	var danger := danger_map(null, p)
	if danger[r][c] < INF:
		var path = _bfs(p, here, danger, func(x, y, _n): return danger[y][x] >= INF, 30)
		if path != null: a.path = path; a.goal = "flee"; return
		if p.shields > 0 and p.shield_timer <= 0 and danger[r][c] < 0.6: p.input.item = true
		var best = null
		for d in DIR_LIST:
			var n = here + DIRS[d]
			if walkable(n.x, n.y, p) and (best == null or danger[n.y][n.x] > danger[best.y][best.x]): best = n
		a.path = [best] if best != null and danger[best.y][best.x] > danger[r][c] else []
		a.goal = "cornered"
		return
	var safe_goal := func(fn: Callable): return func(x, y, n): return danger[y][x] >= INF and fn.call(x, y, n)
	var avoid := func(x, y): return danger[y][x] < INF
	if p.infect > 0:
		var path = _bfs(p, here, danger, safe_goal.call(func(x, y, _n): return items.any(func(i): return i.type == "cure" and i.c == x and i.r == y)), 30, avoid)
		if path != null: a.path = path; a.goal = "cure"; return
	var trapped := players.filter(func(t): return t.state == "TRAPPED" and not is_same(t, p))
	if not trapped.is_empty():
		var path = _bfs(p, here, danger, safe_goal.call(func(x, y, _n): return trapped.any(func(t): return tile_of(t.x) == x and tile_of(t.y) == y)), 14, avoid)
		if path != null: a.path = path; a.goal = "touch"; return
	if p.bombs_placed < p.bombs_max and bomb_at(c, r) == null:
		var w := _bomb_worth(p, c, r)
		if w > 0 and (randf() < lv.mistake or _can_escape(p, c, r)):
			p.input.bomb = true
			var d2 := danger_map({"c": c, "r": r, "timer": FUSE, "power": p.power}, p)
			var esc = _bfs(p, here, d2, func(x, y, _n): return d2[y][x] >= INF, 12, func(x, y): return x == c and y == r)
			a.path = esc if esc != null else []
			a.goal = "flee"
			return
	if not items.is_empty() and randf() < 0.85:
		var path = _bfs(p, here, danger, safe_goal.call(func(x, y, _n): return items.any(func(i): return i.c == x and i.r == y and not (i.drop > 0) and i.type != "green_devil" and (i.type != "cure" or p.infect > 0))), 10, avoid)
		if path != null and not path.is_empty(): a.path = path; a.goal = "item"; return
	var no_boxes := not grid.any(func(row): return row.has(2))
	var hunting = no_boxes or randf() < lv.hunt
	if p.bombs_placed < p.bombs_max:
		var need := 1.5 if no_boxes else 3.0
		var goal: Callable
		if hunting: goal = func(x, y, _n): return _bomb_worth(p, x, y) >= need and _can_escape(p, x, y)
		else: goal = func(x, y, _n): return _bomb_worth(p, x, y) > 0 and _can_escape(p, x, y)
		var path = _bfs(p, here, danger, safe_goal.call(goal), 25, avoid)
		if path != null and not path.is_empty(): a.path = path; a.goal = "bombspot"; return
		if hunting:
			var p2 = _bfs(p, here, danger, safe_goal.call(func(x, y, _n): return _bomb_worth(p, x, y) > 0 and _can_escape(p, x, y)), 25, avoid)
			if p2 != null and not p2.is_empty(): a.path = p2; a.goal = "bombspot"; return
	# không có gì để đặt bóng gần đây: áp sát kẻ địch gần nhất
	if hunting:
		var foes := players.filter(func(e): return is_enemy(p, e) and e.state == "ALIVE" and e.get("ghost", 0.0) <= 0)
		if not foes.is_empty():
			var path = _bfs(p, here, danger, safe_goal.call(func(x, y, _n): return foes.any(func(e): return abs(tile_of(e.x) - x) + abs(tile_of(e.y) - y) <= 2)), 30, avoid)
			if path != null and not path.is_empty(): a.path = path.slice(0, 4); a.goal = "approach"; return
	if mode.id == "survival" and ring(c, r) <= flood.level + 1:
		var path = _bfs(p, here, danger, safe_goal.call(func(x, y, _n): return ring(x, y) > flood.level + 1), 20, avoid)
		if path != null and not path.is_empty(): a.path = path; a.goal = "center"; return
	if a.path.is_empty(): _wander(p, c, r, danger)

# ---------------------------------------------------------------- bộ não mới (BotBrain)
## chụp cả sân vào khung của BotBrain theo góc nhìn máy p (bóng người khác chỉ "thấy" sau thời gian phản xạ)
func _brain_for(p: Dictionary) -> BotBrain:
	var a: Dictionary = p.ai
	var L: Dictionary = BotBrain.LEVELS[a.level]
	var b := BotBrain.new()
	b.setup(COLS, ROWS)
	b.lv = L
	b.pers = a.pers
	b.margin = L.margin
	b.flame_time = FLAME_TIME
	b.fuse = FUSE
	var ufo: bool = p.get("mount", "") == "ufo"
	var nbox := 0
	for r in ROWS:
		for c in COLS:
			var g: int = grid[r][c]
			var i := r * COLS + c
			b.walk[i] = 1 if g == 0 or (ufo and (g == 2 or g == PUSH_BOX)) else 0
			b.stop[i] = 0 if g == 0 else 1
			b.box[i] = 1 if g == 2 or g == PUSH_BOX else 0
			if g == 2: nbox += 1
	b.box_phase = clampf(float(nbox) / maxf(1.0, _box0), 0.0, 1.0)
	if p.get("mount", "") != "ufo":
		for g in conveyors: b.conv[g.y * COLS + g.x] = 1
	for bm in bombs:
		var i: int = bm.r * COLS + bm.c
		if not bm.pass.has(p.id): b.block[i] = 1
		if bm.safe_team != null and bm.safe_team == p.team: continue
		var remote: bool = bm.get("remote", false)
		var age: float = (8.0 if remote else FUSE) - bm.timer
		var mine: bool = bm.owner == p.id
		if not mine and age < L.react: continue   # chưa kịp thấy (phản xạ như người)
		var t: float = bm.timer
		if remote and not mine: t = minf(t, 0.6)   # bóng điều khiển của địch: có thể nổ bất cứ lúc nào
		b.bombs.append({"c": bm.c, "r": bm.r, "power": bm.power, "t": t, "mine": mine, "remote": remote})
	for f in flames:
		if f.safe_team == null or f.safe_team != p.team: b.flames.append([f.r * COLS + f.c, f.timer])
	var hz := _empty_map(INF)
	_add_threats(hz, p)
	for r in ROWS:
		for c in COLS:
			if hz[r][c] < INF: b.hazards.append([r * COLS + c, hz[r][c], hz[r][c] + 3.0])
	for it in items:
		if it.drop > 0: continue
		var v := 1.0
		if it.type == "mount_slow_turtle" or it.type == "devil" or it.type == "green_devil": v = 0.0
		if it.type == "cure": v = 3.0 if p.infect > 0 else 0.0
		if p.get("mount", "") == "ufo" and not COINS.has(it.type): v = 0.0   # cưỡi Đĩa Bay chỉ nhặt được xu
		b.items[it.r * COLS + it.c] = v
	b.me = tile_of(p.y) * COLS + tile_of(p.x)
	b.step = T / speed_px(p)
	b.power = p.power
	b.bombs_left = p.bombs_max - p.bombs_placed
	b.can_kick = p.get("can_kick", false)
	b.shields = p.shields if p.shield_timer <= 0 else 0
	b.has_remote = p.get("remote_bombs", false)
	for o in players:
		if is_same(o, p) or o.state == "DEAD": continue
		var oi := tile_of(o.y) * COLS + tile_of(o.x)
		var e := {"i": oi, "step": T / maxf(30.0, speed_px(o)), "power": o.power, "bombs_left": o.bombs_max - o.bombs_placed,
			"value": 1.6 if o.captain else 1.0, "trapped": o.state == "TRAPPED"}
		if is_enemy(p, o):
			if o.get("ghost", 0.0) > 0 and o.state == "ALIVE" and p.radar <= 0: continue   # Ma: máy không thấy
			b.foes.append(e)
		else: b.mates.append(e)
	for m in monsters:
		b.foes.append({"i": tile_of(m.y) * COLS + tile_of(m.x), "step": T / maxf(30.0, MONSTERS[m.type].speed), "power": 0,
			"bombs_left": 0, "value": 2.0 if m.type == "boss" else 1.0, "trapped": false})
	return b

var brain_stat := {"n": 0, "us": 0, "max": 0}   # thống kê thời gian nghĩ (đấu thử)

func _decide_brain(p: Dictionary, c: int, r: int) -> void:
	var a: Dictionary = p.ai
	var t0 := Time.get_ticks_usec()
	var b := _brain_for(p)
	var res := b.decide()
	var us := Time.get_ticks_usec() - t0
	brain_stat.n += 1; brain_stat.us += us; brain_stat.max = maxi(brain_stat.max, us)
	var g: String = res.goal
	if g != "flee" and g != "cornered" and g != "kill":
		# ưu tiên: thuốc giải khi nhiễm độc, chạm người bị nhốt (cứu đồng đội / chọc vỡ địch) — đường an toàn theo thời gian
		var targets := {}
		for t in players:
			if t.state == "TRAPPED" and not is_same(t, p): targets[tile_of(t.y) * COLS + tile_of(t.x)] = true
		if not targets.is_empty():
			var tp := b.search(b.me, b.step, b.d0, b.d1, func(i, _t): return targets.has(i), 4.5)
			if not tp.is_empty() and tp.path.size() <= 14:
				res = {"goal": "touch", "path": tp.path, "bomb": false, "shield": false, "remote": res.remote}
				g = "touch"
	if g == "" and mode.id == "survival" and ring(c, r) <= flood.level + 1:
		var cp := b.search(b.me, b.step, b.d0, b.d1, func(i, _t): return ring(i % COLS, i / COLS) > flood.level + 1, 6.0)
		if not cp.is_empty(): res.path = cp.path; g = "center"
	a.goal = g
	a.path = []
	a.wait = 0.0
	var lead := true
	for i in res.path:
		if lead and i == b.me: a.wait += b.step; continue   # ô đầu trùng chỗ đứng = đứng chờ (tia chưa tắt)
		lead = false
		a.path.append(Vector2i(i % COLS, i / COLS))
	if res.bomb: p.input.bomb = true
	if res.shield or res.remote: p.input.item = true
	if g == "" and a.path.is_empty(): _wander_brain(p, b)

## không có việc: đi lang thang trong vùng an toàn, ưu tiên chỗ thoáng (đỡ bị dồn góc)
func _wander_brain(p: Dictionary, b: BotBrain) -> void:
	var opts := []
	var c := b.me % COLS
	var r := b.me / COLS
	for k in 4:
		var nc: int = c + BotBrain.DX[k]
		var nr: int = r + BotBrain.DY[k]
		if not inside(nc, nr): continue
		var j := nr * COLS + nc
		if b.walk[j] and not b.block[j] and b.d0[j] >= INF: opts.append([b.openness(j) + randf() * 3.0, Vector2i(nc, nr)])
	opts.sort_custom(func(x, y): return x[0] > y[0])
	p.ai.path = [opts[0][1]] if not opts.is_empty() else []
	p.ai.goal = "wander"

func _follow(p: Dictionary, dt: float) -> void:
	var a: Dictionary = p.ai
	if a.get("wait", 0.0) > 0.0:   # đứng chờ tia nước tắt (đường theo thời gian)
		a.wait -= dt
		return
	if a.path.is_empty(): return
	var n: Vector2i = a.path[0]
	var tx := center(n.x)
	var ty := center(n.y)
	var dx: float = tx - p.x
	var dy: float = ty - p.y
	# đi mượt như người: chặng sau rẽ sang trục khác thì nhả sớm, để phần canh làn tự lượn góc
	var near := 2.0
	if a.path.size() > 1 and a.path[1] != n:
		var nv: Vector2i = a.path[1] - n
		if (nv.x != 0) != (abs(dx) > abs(dy)) and Vector2i(tile_of(p.x), tile_of(p.y)) == n: near = 7.0
	if abs(dx) < near and abs(dy) < near:
		if near <= 2.0: p.x = tx; p.y = ty
		a.path.pop_front(); a.stuck = 0.0
		while not a.path.is_empty() and a.path[0] == n:   # ô lặp lại = đứng chờ 1 nhịp đi
			a.path.pop_front()
			a.wait = a.get("wait", 0.0) + T / speed_px(p)
		return
	if abs(dx) > abs(dy): p.input.dir = "right" if dx > 0 else "left"
	else: p.input.dir = "down" if dy > 0 else "up"
	var pos := "%d,%d" % [roundi(p.x), roundi(p.y)]
	if pos == a.last_pos and p.stun <= 0:
		a.stuck += dt
		if a.stuck > 0.5: a.path = []; a.think = 0.0; a.stuck = 0.0
	else: a.stuck = 0.0
	a.last_pos = pos
