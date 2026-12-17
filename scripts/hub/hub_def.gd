class_name HubDef
## Sảnh chờ dạng bản đồ (150×150 ô): hằng số + 9 khu, mỗi khu ứng với một chế độ ĐẠI CHIẾN.
## Bố cục theo ảnh mẫu: đảo nổi giữa trời, quảng trường ngôi sao ở giữa, 9 khu xếp vòng quanh,
## đường đá xuyên tâm nối quảng trường với cửa từng khu + một vành đai đường vòng.
## Ảnh là "Tilexx/Tên" trong res://boomviet/data/orig/map (bộ ô gốc Survivor Boom, giống WorldDef).

const W := 150
const H := 150
const T := 40.0
const CHUNK := 16
const CENTER := Vector2(75.0, 75.0)
const ISLAND_R := 71.0        # bán kính đảo (có gợn sóng ở mép)
const PLAZA_R := 12.0         # quảng trường giữa
const RING_ROAD_R := 31.0     # vành đai đường vòng
const ZONE_DIST := 50.0       # tâm khu cách tâm đảo
const ZONE_R := 13.5          # bán kính khu
const GATE_HALF := 0.36       # nửa góc (radian) của cửa khu, hướng về quảng trường

# loại ô
const VOID := 0      # trời (ngoài đảo)
const OPEN := 1      # đi được
const SOLID := 2     # khối 1 ô (có ảnh)
const PROP := 3      # chân của vật trang trí lớn (không ảnh riêng, chặn đường)
const NPC := 4       # chỗ NPC đứng

const SKY := "#7fd3f7"
const CLIFF := "#8a6b4a"
const CLIFF_DARK := "#5c4430"
const FALL := "#d8f3ff"

# nền chung
const GRASS := ["TileLobbySquare/SQ_02_tile01", "TileLobbySquare/SQ_02_tile02"]
const GRASS_ACCENT := ["Tile05/TileFlower00", "Tile05/TileFlower01"]
const PATH := ["Tile23/Tile05", "Tile23/Tile06"]
const PLAZA := ["TileLobbySquare/SQ_05_tile01", "TileLobbySquare/SQ_05_tile02", "TileLobbySquare/SQ_05_tile03", "TileLobbySquare/SQ_05_tile04"]
const PLAZA_RING := ["TileLobbySquare/SQ_05_tile05", "TileLobbySquare/SQ_05_tile06"]
const STAR := "Tile67/Tile01_1"
const STAR_BLUE := ["Tile67/Tile01", "Tile67/Tile02"]
const STAR_RING := ["Tile67/Tile01_2", "Tile67/Tile01_3", "Tile67/Tile01_4"]
const LAMPS := ["TileLobbySquare/SquareStreelamp00", "TileLobbySquare/SquareStreelamp04"]
const TREES := ["TileLobbySquare/Squaretree01", "TileLobbySquare/Squaretree05"]
const BUSHES := ["TileLobbySquare/Squaretree07", "TileLobbySquare/Squaretree08", "TileLobbySquare/Squaretree11",
	"TileLobbySquare/Squaretree12", "TileLobbySquare/Squaretree13", "TileLobbySquare/Squaretree14", "TileLobbySquare/Squaretree18"]

## 9 khu theo chiều kim đồng hồ từ hướng bắc (góc tính bằng độ, 0 = đông, -90 = bắc).
## floor: nền ô cờ (2 màu xen kẽ) • accent: ô điểm xuyết • wall: khối viền quanh khu (chừa cửa)
## box: vài hộp trong khu • solid: vài khối cứng • props: vật trang trí lớn • npc: nhân vật đứng giữa khu
## color: màu bảng tên / bản đồ nhỏ • mini: màu nền khu trên bản đồ nhỏ
static var ZONES := [
	{"mode": "arena_world", "angle": -90.0, "color": "#22c55e", "mini": "#6fcf3a",
		"floor": ["TileLobbySquare/PetTile03", "TileLobbySquare/PetTile04"], "accent": [],
		"wall": ["Tile10/BasicBlockHard00", "Tile10/BasicBlockHard01"],
		"box": ["Tile61/Block00", "Tile61/Block01", "Tile18/basicbox00", "Tile18/basicbox01", "Tile00/BoxGray"],
		"solid": ["Tile05/Rock00", "Tile05/Rock01", "Tile00/Tree00"],
		"props": ["TileLobbySquare/Squaretree05", "TileLobbySquare/Squaretree01"],
		"npc": "bv_n18", "npc_name": "Arena Master",
		"guide": ["Welcome to the World Arena! 100 players in one big map.", "Your room is one team (1–4 players). Pop your enemies, rescue your teammates.",
			"Popped? You respawn right next to your nearest living teammate. No time limit!"]},
	{"mode": "w_super", "angle": -50.0, "color": "#f59e0b", "mini": "#f2d28a",
		"floor": ["Tile47/Tile01", "Tile47/Tile02"], "accent": ["Tile47/Tile03", "Tile47/Tile04"],
		"wall": ["Tile47/Block07", "Tile47/Block08"],
		"box": ["Tile13/Box01", "Tile13/Box02", "Tile13/Box03", "Tile47/Block01", "Tile47/Block02"],
		"solid": ["Tile13/Coin1", "Tile13/Coin2", "Tile13/BoxJewel01"],
		"props": ["Tile47/Static23", "Tile47/Static24", "Tile47/Static36", "Tile13/Jewel"],
		"npc": "bv_n05", "npc_name": "Champion King",
		"guide": ["Super War: 50 vs 50, Red against Blue.", "Capture and hold the 3 flags on the front line, best of 3 rounds.",
			"Winning earns RP, losing costs RP — climb the ranks!"]},
	{"mode": "w_zombie", "angle": -10.0, "color": "#65a30d", "mini": "#8c8f96",
		"floor": ["Tile09/Stone00", "Tile09/Stone01"], "accent": ["Tile09/Stone02", "Tile09/Stone03"],
		"wall": ["Tile10/StoneFenceHori00", "Tile10/StoneFenceHori01"],
		"box": ["Tile09/Bag00", "Tile09/Bag01", "Tile09/WoodBox00", "Tile09/WoodBox01", "Tile09/Bucket00"],
		"solid": ["Tile09/GraveStone00", "Tile09/GraveStone01", "Tile09/GraveStone02", "Tile09/GraveStone03", "Tile09/Skull00"],
		"props": ["Tile10/OldTree00", "Tile09/Coffin00", "Tile10/Tomb00"],
		"npc": "zombie", "npc_name": "Zombie Uncle",
		"guide": ["Zombie Outbreak: 10% of players start as zombies.", "Zombies infect humans by touch — grab an Antidote to cure the poison.",
			"Humans win by surviving 5 minutes. Zombies win if nobody is left!"]},
	{"mode": "w_vip", "angle": 30.0, "color": "#dc2626", "mini": "#7a3fb0",
		"floor": ["Tile48/Tile01", "Tile48/Tile02"], "accent": ["Tile48/Tile07"], "carpet": ["Tile67/Tile03", "Tile67/Tile03_2"],
		"wall": ["Tile54/Block02", "Tile54/Block13"],
		"box": ["Tile54/Block04", "Tile54/Block11", "Tile54/Block14", "Tile48/Block07"],
		"solid": ["Tile54/static31", "Tile54/static33", "Tile54/static28"],
		"props": ["Tile13/Jewel", "Tile13/GoldCoin"],
		"npc": "bv_n16", "npc_name": "Royal Captain",
		"guide": ["Protect the Captain: 4 forts, each side has one VIP captain.", "Guards respawn after 3.5 seconds, but the captain does not.",
			"Lose your captain and your side is out. The last captain standing wins!"]},
	{"mode": "w_survival", "angle": 70.0, "color": "#0284c7", "mini": "#e9c27a",
		"floor": ["Tile01/Sand00", "Tile01/Sand01"], "accent": ["Tile01/Sand02"],
		"wall": ["Tile31/RockBox01", "Tile31/RockBox02"],
		"box": ["Tile31/Box01", "Tile31/Box02", "Tile31/Box03", "Tile31/WoodBox02", "Tile01/Brick00"],
		"solid": ["Tile01/Cactus00", "Tile01/Cactus01", "Tile01/Cactus02", "Tile09/Skull01"],
		"props": ["Tile01/Oasis00", "Tile31/Statue01", "Tile31/Bone01"],
		"npc": "bv_n22", "npc_name": "Desert Ranger",
		"guide": ["Island Collapse: no respawns!", "The floor crumbles from the edge inward — anyone standing on it falls out.",
			"You start with 4 shields and 2 needles. The last team alive wins."]},
	{"mode": "w_time_bomb", "angle": 110.0, "color": "#ea580c", "mini": "#d98a3a",
		"floor": ["Tile60/Tile00", "Tile60/Tile01"], "accent": ["Tile60/Tile03"],
		"wall": ["Tile12/Brick00", "Tile12/Brick01"],
		"box": ["Tile60/Block00", "Tile60/Block01", "Tile60/Block02", "Tile60/Box00"],
		"solid": ["Tile60/Static08", "Tile60/Static09", "Tile60/Static04"],
		"props": ["Tile60/Static01"],
		"bombs": true,
		"npc": "bv_n15", "npc_name": "Bomb Bandit",
		"guide": ["Time Bomb: 10% of players are handed a ticking bomb.", "Touch another player to pass the bomb to them before it explodes!",
			"Watch the countdown at the top of the screen. Score is counted every 5 minutes."]},
	{"mode": "w_hero", "angle": 150.0, "color": "#7c3aed", "mini": "#d8c7a0",
		"floor": ["Tile23/Tile03", "Tile23/Tile05"], "accent": [],
		"wall": ["Tile10/BasicBlockHard02", "Tile10/BasicBlockHard03"],
		"box": ["Tile10/BasicBlock01", "Tile10/BasicBlock02", "Tile23/SUPERBlock04", "Tile23/SUPERBlock05"],
		"solid": ["Tile10/StonePillar00", "Tile10/Cross00", "Tile23/SF_Lamp"],
		"props": ["Tile23/SF_Weaponbox", "Tile23/SF_TorchLight", "Tile23/SF_TorchLight01"],
		"npc": "bv_n24", "npc_name": "Monkey Hero",
		"guide": ["Hero Battle: break boxes and pop enemies to gain EXP.", "Level up to 10 to unlock skills E, R and T. Pick Warrior or Mage in the room.",
			"Each season lasts 15 minutes. The highest level at the end is the champion!"]},
	{"mode": "w_paint", "angle": 190.0, "color": "#ec4899", "mini": "#f59ac6",
		"floor": ["TileLobbySquare/PetTile01", "TileLobbySquare/PetTile05", "TileLobbySquare/PetTile04", "TileLobbySquare/CafeTile04"], "pattern": "quad", "accent": [],
		"wall": ["Tile19/Block00", "Tile19/Block01", "Tile19/Block02"],
		"box": ["Tile18/colorblock_orange", "Tile18/colorblock_purple", "Tile18/colorblock_red", "Tile17/Box00", "Tile17/Box02"],
		"solid": ["Tile19/Block05", "Tile19/Block06"],
		"props": ["Tile19/Doughnut01", "Tile19/Doughnut02"],
		"npc": "bv_n12", "npc_name": "Rainbow Painter",
		"guide": ["Paint War: 4 color teams.", "Every water stream paints the floor in your team's color.",
			"10-minute rounds — the color covering the most floor wins!"]},
	{"mode": "w_boss", "angle": 230.0, "color": "#8b5cf6", "mini": "#7b6fc0",
		"floor": ["Tile65/Tile01", "Tile65/Tile02"], "accent": ["Tile65/Tile25"],
		"wall": ["Tile65/Block03", "Tile65/Block06"],
		"box": ["Tile65/Block00", "Tile65/Block01", "Tile65/Block02", "Tile65/Block07"],
		"solid": ["Tile65/Static03", "Tile65/Static05", "Tile65/Static06"],
		"props": ["Tile65/Static08", "Tile17/Robot_L00Off", "Tile65/Static04_1"],
		"npc": "bv_n07", "npc_name": "Dark Knight",
		"guide": ["Boss Campaign: everyone fights together.", "Defeat 100 monsters to be able to hurt the Elites.",
			"Then take down the Big Boss in the arena. Monsters drop coins!"]},
]

## tâm khu k (đơn vị ô)
static func zone_center(k: int) -> Vector2:
	var a := deg_to_rad(float(ZONES[k].angle))
	return CENTER + Vector2(cos(a), sin(a)) * ZONE_DIST

static func zone_of_mode(mode_id: String) -> int:
	for k in ZONES.size():
		if ZONES[k].mode == mode_id: return k
	return -1

## Chủ Chợ đứng ở quảng trường (không thuộc khu nào: zone = -1, mode = "market")
const MARKET_CELL := Vector2i(80, 74)
const MARKET_NPC := "bv_n09"
const MARKET_COLOR := "#0d9488"

static func npc_color(n: Dictionary) -> Color:
	return Color(MARKET_COLOR if n.zone < 0 else ZONES[n.zone].color)

## chọn mẫu theo vị trí ô (ổn định)
static func pick(list: Array, c: int, r: int):
	return list[posmod(c * 7 + r * 13 + (c >> 1) * 5 + (r >> 2) * 3, list.size())]
