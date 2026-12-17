class_name WorldManager
extends RefCounted
## Quản lý các bản đồ lớn đang chạy. Mỗi chế độ (Đấu Trường, sau này thêm chế độ khác) được tối đa
## WorldDef.MAX_INSTANCES = 3 bản đồ cùng lúc, mỗi bản đồ tối đa WorldDef.MAX_PLAYERS = 100 người.
## Người vào → xếp vào bản đồ còn chỗ; hết chỗ thì mở bản đồ mới (≤ 3); đủ 3 bản đồ đầy thì trả null (xếp hàng).
## Chỗ trống được máy (bot) lấp; người thật vào thì thay chỗ một máy.
## Lớp này không phụ thuộc màn hình → dùng nguyên cho máy chủ sau này (mỗi WorldInstance là một "phòng").

## đăng ký chế độ: id -> lớp WorldMode. Thêm chế độ mới chỉ cần thêm một dòng ở đây.
const MODES := {
	"arena": preload("res://scripts/world/modes/arena_mode.gd"),
	"survival": preload("res://scripts/world/modes/survival_mode.gd"),
	"zombie": preload("res://scripts/world/modes/zombie_mode.gd"),
	"time_bomb": preload("res://scripts/world/modes/time_bomb_mode.gd"),
	"paint": preload("res://scripts/world/modes/paint_mode.gd"),
	"super": preload("res://scripts/world/modes/super_mode.gd"),
	"vip": preload("res://scripts/world/modes/vip_mode.gd"),
	"hero": preload("res://scripts/world/modes/hero_mode.gd"),
	"boss": preload("res://scripts/world/modes/boss_mode.gd"),
}

class WorldInstance:
	extends RefCounted
	var id := 0
	var mode_id := ""
	var sim: WorldSim
	var team_size := 1
	var _next_team := 0

	func humans() -> int:
		var n := 0
		for p in sim.players:
			if not p.bot: n += 1
		return n

	func free_slots() -> int: return WorldDef.MAX_PLAYERS - humans()

	## cả nhóm (1–4 người, gồm cả máy người chơi thêm vào phòng) vào CHUNG một đội
	func add_party(members: Array) -> Array[WPlayer]:
		var out: Array[WPlayer] = []
		var size := clampi(members.size(), 1, 4)
		# giữ tổng ≤ 100: bỏ bớt đội toàn máy nếu cần
		var need: int = sim.players.size() + size - WorldDef.MAX_PLAYERS
		while need > 0:
			var bot := _pick_bot_team()
			if bot.is_empty(): break
			for p in bot:
				sim.remove_player(p)
				need -= 1
		var team := _next_team
		_next_team += 1
		for k in size:
			var info: Dictionary = members[k]
			var is_bot: bool = info.get("bot", false)
			out.append(sim.add_player(info.merged({"bot": is_bot, "local_slot": -1 if is_bot else k}, true), team))
		fill_bots()
		return out

	func bots() -> int:
		var n := 0
		for p in sim.players:
			if p.bot: n += 1
		return n

	## lấy cả một đội toàn máy để nhường chỗ
	func _pick_bot_team() -> Array:
		var teams := {}
		for p in sim.players:
			if not teams.has(p.team): teams[p.team] = []
			teams[p.team].append(p)
		for t in teams:
			var all_bot := true
			for p in teams[t]:
				if not p.bot: all_bot = false
			if all_bot: return teams[t]
		return []

	## luôn giữ ~WorldDef.BOT_TARGET (10) máy trên bản đồ (tính cả máy đồng đội trong nhóm người chơi);
	## máy lập đội theo cỡ đội của bản đồ, được thả ngẫu nhiên cách người đội khác ≥ 25 ô (ArenaMode.random_spawn)
	func fill_bots() -> void:
		var have := bots()
		while have < WorldDef.BOT_TARGET and sim.players.size() < WorldDef.MAX_PLAYERS:
			var team := _next_team
			_next_team += 1
			for k in mini(team_size, WorldDef.BOT_TARGET - have):
				sim.add_player({"name": WorldManager.bot_name(sim.rng), "bot": true}, team)
				have += 1

var instances := {}     # mode_id -> Array[WorldInstance] (luôn đủ WorldDef.MAX_INSTANCES bản đồ, không bao giờ đóng)
var _ids := 0

## mở đủ MAX_INSTANCES (2) bản đồ cho chế độ — gọi lần đầu ai đó vào chế độ; sau đó các bản đồ chạy mãi.
## opts: team_size (cỡ đội của máy, mặc định 2), seed (bản đồ thứ k dùng seed + k), kill_goal, time
func ensure(mode_id: String, opts := {}) -> Array:
	var list: Array = instances.get(mode_id, [])
	while list.size() < WorldDef.MAX_INSTANCES:
		var inst := WorldInstance.new()
		_ids += 1
		inst.id = list.size() + 1
		inst.mode_id = mode_id
		inst.team_size = clampi(int(opts.get("team_size", 2)), 1, 4)
		var seed: int = int(opts.get("seed", 0))
		seed = seed + list.size() if seed != 0 else hash("%s:%d:%d" % [mode_id, list.size(), Time.get_unix_time_from_system()])
		# bản đồ 1 và bản đồ 2 của mỗi chế độ có cấu trúc + bộ ô khác nhau (WorldGen / WorldGen2)
		var map := WorldGen.generate(seed, "%s #%d" % [mode_id, list.size() + 1], list.size() % 2)
		var mode: WorldMode = MODES[mode_id].new(opts.merged({"team_size": inst.team_size}, true))
		inst.sim = WorldSim.new(map, mode, seed)
		if opts.get("fill_bots", true): inst.fill_bots()
		list.append(inst)
	instances[mode_id] = list
	return list

## vào chế độ: party = 1 người (Dictionary) hoặc nhóm [Dictionary, ...] (tối đa 4, chung đội).
## Xếp vào bản đồ ít người thật nhất còn chỗ; trả null nếu cả 2 bản đồ đầy.
func join(mode_id: String, party, opts := {}) -> WorldInstance:
	var members: Array = party if party is Array else [party]
	var best: WorldInstance = null
	var want: int = int(opts.get("map", 0))   # 1 / 2: ưu tiên đúng bản đồ đó (bài thử); 0 = tự chọn
	for inst in ensure(mode_id, opts):
		if inst.free_slots() < members.size(): continue
		if want > 0 and inst.id == want: best = inst; break
		if best == null or inst.humans() < best.humans(): best = inst
	if best == null: return null
	if not members.is_empty() and not (members.size() == 1 and members[0].get("bot", false)):
		best.add_party(members)
	return best

## rời bản đồ: chỉ xoá đội của mình (người + máy đồng đội mang theo), bản đồ vẫn chạy, máy lấp lại cho đủ 10
func leave(inst: WorldInstance, team: int) -> void:
	for p in inst.sim.players.duplicate():
		if p.team == team: inst.sim.remove_player(p)
	inst.fill_bots()

func dispose_all() -> void:
	for list in instances.values():
		for inst in list: inst.sim.dispose()
	instances.clear()

## chạy MỌI bản đồ một nhịp (WorldHost gọi 30 lần/giây; máy chủ sau này dùng y nguyên)
func tick_all() -> void:
	for list in instances.values():
		for inst in list: inst.sim.step()

static var BOT_FIRST := ["Lil", "Bro", "Miss", "Ms", "Uncle", "Sis", "Tee", "Teo", "Sue", "Ben", "Jack", "Nana", "Avo", "Rice", "Cream"]
static var BOT_LAST := ["Splash", "Bubble", "Water", "Rain", "Wave", "Cloud", "Wind", "Sea", "Brook", "Falls", "Drop", "Foam", "Lake", "River"]
static func bot_name(rng: RandomNumberGenerator) -> String:
	return "%s %s" % [BOT_FIRST[rng.randi() % BOT_FIRST.size()], BOT_LAST[rng.randi() % BOT_LAST.size()]]
