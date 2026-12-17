class_name Modes
## Chế độ chơi, luật vật phẩm, độ khó máy, màu đội (chuyển từ js/modes.js).

static var MODES := [
	{"id": "normal", "icon": "💦", "badge": "CLASSIC", "emblem": "", "title": "BASIC BATTLE", "short": "Classic", "teams": "free", "time": 180, "color": "#0ea5e9",
		"sub": "Last player/team standing wins"},
	{"id": "super_cup", "icon": "🏆", "badge": "RANKED", "emblem": "modes/emblem_super_cup.webp", "title": "SUPER RANKED", "short": "Super", "teams": "two", "time": 150, "color": "#f59e0b",
		"sub": "Team battle, best of 3 rounds • Gain/lose RP"},
	{"id": "boss_hunt", "icon": "👾", "badge": "3 STAGES", "emblem": "", "title": "3-STAGE BOSS HUNT", "short": "Boss Hunt", "teams": "coop", "time": 300, "color": "#8b5cf6",
		"sub": "Stages 1–2 clear all monsters → Stage 3 Big Boss • Touching a monster traps you"},
	{"id": "zombie", "icon": "🧟", "badge": "SURVIVE 90S", "emblem": "modes/emblem_zombie.webp", "title": "ZOMBIE OUTBREAK", "short": "Zombies", "teams": "auto", "time": 90, "color": "#65a30d",
		"sub": "Zombies sprint with Space/E • Poison lasts 6s, take an Antidote to cure"},
	{"id": "resurrection", "icon": "♻️", "badge": "DEATHMATCH", "emblem": "", "title": "RESPAWN DEATHMATCH", "short": "Respawn", "teams": "free", "time": 180, "color": "#ef4444",
		"sub": "Respawn 3s after popping • First team to 10 kills wins"},
	{"id": "paint", "icon": "🎨", "badge": "PAINT THE FLOOR", "emblem": "modes/emblem_territory_paint.webp", "title": "TERRITORY PAINT", "short": "Paint the Floor", "teams": "free", "time": 120, "color": "#ec4899",
		"sub": "Water streams paint the floor • Team with the most tiles wins"},
	{"id": "vip", "icon": "🚩", "badge": "VIP ASSASSIN", "emblem": "", "title": "PROTECT THE CAPTAIN", "short": "Protect VIP", "teams": "two", "time": 180, "color": "#dc2626",
		"sub": "Guards respawn after 3.5s • Take down the enemy captain to win"},
	{"id": "hero", "icon": "⚔️", "badge": "E-KEY SKILL", "emblem": "modes/emblem_hero_rpg.webp", "title": "HERO BATTLE", "short": "Heroes", "teams": "free", "time": 180, "color": "#7c3aed",
		"sub": "Break boxes to level up • E key unleashes your skill"},
	{"id": "survival", "icon": "🌊", "badge": "SURVIVAL", "emblem": "", "title": "RISING WATER SURVIVAL", "short": "Survival", "teams": "free", "time": 240, "color": "#0284c7",
		"sub": "Rising water shrinks the safe zone • 4 shields + 2 needles • Supply crates"},
	{"id": "time_bomb", "icon": "⏰", "badge": "PASS THE BOMB", "emblem": "", "title": "TIME BOMB", "short": "Time Bomb", "teams": "free", "time": 240, "color": "#ea580c",
		"sub": "Touch others to pass the time bomb!"},
	# bản đồ lớn 500×500, 100 người: "world" = id chế độ trong WorldManager.MODES
	{"id": "arena_world", "icon": "🌍", "badge": "100 PLAYERS", "emblem": "", "title": "WORLD ARENA", "short": "Arena", "teams": "coop", "time": 600, "color": "#16a34a",
		"world": "arena", "sub": "Big map • No time limit • Room = 1 team (1–4 players) • Respawn next to teammates"},
	# ĐẠI CHIẾN: phòng chờ luôn là MỘT đội ("teams": "coop"); "sides" = cách chia phe trên bản đồ lớn. Các chế độ bản đồ lớn đang làm theo docs/WORLD_MODES_PLAN.md ("soon" = chưa mở)
	{"id": "w_super", "icon": "🏆", "badge": "RED vs BLUE", "emblem": "modes/emblem_super_cup.webp", "title": "SUPER WAR", "short": "Super", "teams": "coop", "sides": "two", "time": 0, "color": "#f59e0b",
		"world": "super", "sub": "50 vs 50 • 3 flags • Best of 3 rounds • Gain/lose RP"},
	{"id": "w_boss", "icon": "👾", "badge": "CAMPAIGN", "emblem": "", "title": "BOSS CAMPAIGN", "short": "Boss Hunt", "teams": "coop", "sides": "coop", "time": 0, "color": "#8b5cf6",
		"world": "boss", "sub": "Defeat 100 monsters to hurt elites • Big Boss at the arena"},
	{"id": "w_zombie", "icon": "🧟", "badge": "OUTBREAK", "emblem": "modes/emblem_zombie.webp", "title": "ZOMBIE OUTBREAK", "short": "Zombies", "teams": "coop", "sides": "auto", "time": 0, "color": "#65a30d",
		"world": "zombie", "sub": "10% start as zombies • Survive 5 minutes"},
	{"id": "w_paint", "icon": "🎨", "badge": "4 COLORS", "emblem": "modes/emblem_territory_paint.webp", "title": "PAINT WAR", "short": "Paint the Floor", "teams": "coop", "sides": "four", "time": 0, "color": "#ec4899",
		"world": "paint", "sub": "4 colors • 10-minute rounds • Most floor wins"},
	{"id": "w_vip", "icon": "🚩", "badge": "4 CAPTAINS", "emblem": "", "title": "PROTECT THE CAPTAIN", "short": "Protect VIP", "teams": "coop", "sides": "four", "time": 0, "color": "#dc2626",
		"world": "vip", "sub": "4 forts • Lose your captain = team out"},
	{"id": "w_hero", "icon": "⚔️", "badge": "LEVEL 1–10", "emblem": "modes/emblem_hero_rpg.webp", "title": "HERO BATTLE", "short": "Heroes", "teams": "coop", "sides": "free", "time": 0, "color": "#7c3aed",
		"world": "hero", "sub": "Level up to 10 • Skills E/R/T • 15-minute seasons"},
	{"id": "w_survival", "icon": "🌊", "badge": "COLLAPSE", "emblem": "", "title": "ISLAND COLLAPSE", "short": "Survival", "teams": "coop", "sides": "free", "time": 0, "color": "#0284c7",
		"world": "survival", "sub": "No respawn • The floor collapses • Last team wins"},
	{"id": "w_time_bomb", "icon": "⏰", "badge": "PASS THE BOMB", "emblem": "", "title": "TIME BOMB", "short": "Time Bomb", "teams": "coop", "sides": "free", "time": 0, "color": "#ea580c",
		"world": "time_bomb", "sub": "10% hold time bombs • Touch others to pass!"},
]

## 2 hệ thống chơi: "battle" = ĐẠI CHIẾN (bản đồ lớn 100 người), "classic" = TRUYỀN THỐNG (bản đồ 15×15, giữ nguyên như cũ)
const SYSTEMS := ["battle", "classic"]
static func of(system: String) -> Array:
	return MODES.filter(func(m): return m.has("world") == (system == "battle"))

static var LEVELS := [
	{"id": "easy", "label": "Rookie"}, {"id": "normal", "label": "Expert"},
	{"id": "hard", "label": "Master"}, {"id": "nightmare", "label": "Nightmare"},
]

static var TEAMS := [
	{"label": "Red", "hex": "#e53935"}, {"label": "Blue", "hex": "#1e88e5"}, {"label": "Gold", "hex": "#fdd835"}, {"label": "Leaf", "hex": "#43a047"},
	{"label": "Orange", "hex": "#fb8c00"}, {"label": "Jade", "hex": "#00acc1"}, {"label": "Purple", "hex": "#8e24aa"}, {"label": "Pink", "hex": "#ec407a"},
]

static func mode_by_id(id: String) -> Dictionary:
	for m in MODES:
		if m.id == id: return m
	return MODES[0]

## chuẩn hoá đội theo kiểu của chế độ
static func normalize_teams(mode_id: String, players: Array) -> Array:
	var m := mode_by_id(mode_id)
	var out := []
	for i in players.size():
		var p: Dictionary = players[i].duplicate()
		match m.teams:
			"coop", "auto": p.team = 0
			"two": if p.get("team", -1) != 0 and p.get("team", -1) != 1: p.team = i % 2
		out.append(p)
	return out
