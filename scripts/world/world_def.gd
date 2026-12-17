class_name WorldDef
## Bản đồ lớn (Thế Giới 500×500): hằng số dùng chung cho bộ sinh map, mô phỏng và hiển thị.
## Mọi chế độ trên bản đồ lớn (Đấu Trường trước, các chế độ khác sau) dùng chung các định nghĩa ở đây.

const W := 500                    # số ô ngang
const H := 500                    # số ô dọc
const T := 40.0                   # cỡ ô logic (px) — giống trận thường (MatchEngine.T)
const CHUNK := 16                 # ô / khối vẽ (chunk) → 32×32 chunk
const CW := (W + CHUNK - 1) / CHUNK
const CH := (H + CHUNK - 1) / CHUNK

const MAX_PLAYERS := 100          # người / bản đồ
const MAX_INSTANCES := 2          # mỗi chế độ LUÔN có 2 bản đồ chạy song song
const TEAM_SIZES := [1, 2, 3, 4]  # số người mỗi đội
const BOT_TARGET := 10            # mỗi bản đồ luôn có ~10 máy (bot)
const SPAWN_GAP := 25.0           # ô: điểm thả cách người chơi đội khác ít nhất ngần này
const BOX_CUT := 0.20             # bớt 20% số hộp phá được của toàn bản đồ (thoáng hơn)
const SOLID_RATIO := 0.20         # khối KHÔNG phá được = 20% tổng số khối (cứng + hộp; bụi ẩn thân không tính)

# ---------------------------------------------------------------- mã ô (tiles)
const EMPTY := 0
const SOLID := 1      # khối cứng: bóng không phá được
const BOX := 2        # hộp: bóng phá được
const WATER := 3      # sông / biển: không đi được, tia nước không qua
const VOID := 4       # ngoài đảo (trời mây): không đi được
const BREAKING := 5   # hộp đang chạy hoạt cảnh vỡ (vẫn chặn như hộp)
const BUSH := 6       # bụi ẩn thân: đi xuyên qua, đứng trong thì kẻ địch không thấy; tia nước xuyên qua, không phá được

## vùng trung tâm (thảo nguyên giữa 2 sông): 50% số hộp ở đây là bụi ẩn thân
const BUSH_ZONE_R := 105
const BUSH_SHARE := 0.5
const BUSHES := ["Tile00/Herb00", "Tile16/Herb01", "Tile16/Herb02", "Tile05/Plant02", "Tile05/Plant03", "Tile00/Herb00"]

## ô đi được (trống hoặc bụi)
static func open(t: int) -> bool: return t == EMPTY or t == BUSH

# ---------------------------------------------------------------- loại nền
const F_BASE := 0     # nền vùng
const F_PATH := 1     # đường đất / đường cát (vàng như ảnh mẫu)
const F_BRIDGE := 2   # cầu gỗ bắc qua sông
const F_PLAZA := 3    # quảng trường (đá) quanh công trình
const F_ACCENT := 4   # ô điểm xuyết (dung nham, hoa…)

# ---------------------------------------------------------------- vùng (biome), khớp ảnh mẫu
# cx, cy: tâm vùng (0..1 theo chiều rộng/cao bản đồ), weight: vùng càng to càng lớn.
# Ảnh là "Tilexx/Tên" trong res://boomviet/data/orig/map (bộ ô gốc Survivor Boom).
# minimap: màu điểm ảnh trên bản đồ nhỏ (nền, hộp, khối cứng).
static var BIOMES := [
	{"id": "plains", "name": "Central Plains", "cx": 0.50, "cy": 0.47, "weight": 1.85,
		"floor": ["Tile18/farm00", "Tile18/farm01"], "path": ["Tile01/Road00", "Tile01/Road01"], "plaza": ["Tile23/Tile03", "Tile23/Tile04"],
		"accent": ["Tile05/TileFlower00", "Tile05/TileFlower01"],
		"solid": ["Tile00/Tree00", "Tile05/Rock00", "Tile05/Rock01", "Tile00/HouseRed", "Tile00/HouseBlue", "Tile00/HouseYellow"],
		"box": ["Tile00/BoxGray", "Tile61/Block00", "Tile61/Block01", "Tile05/Block00", "Tile05/Plant01", "Tile00/BoxGray"],
		"mini": ["#7ccf2d", "#9a9f8a", "#2f6b1f"]},
	{"id": "castle", "name": "Royal Castle", "cx": 0.50, "cy": 0.09, "weight": 0.85,
		"floor": ["Tile18/farm00", "Tile18/farm01"], "path": ["Tile10/Altar05"], "plaza": ["Tile10/Altar05", "Tile10/Altar00"],
		"accent": ["Tile10/TileA00"],
		"solid": ["Tile10/BasicBlockHard00", "Tile10/BasicBlockHard01", "Tile10/StonePillar00", "Tile10/BasicBlockHard02"],
		"box": ["Tile10/BasicBlock01", "Tile10/BasicBlock02", "Tile00/BoxGray", "Tile10/BasicBlock04"],
		"mini": ["#86cc3c", "#c9b98a", "#7b8597"]},
	{"id": "snow", "name": "Snowland", "cx": 0.12, "cy": 0.12, "weight": 1.0,
		"floor": ["Tile02/Ice00", "Tile02/Ice01"], "path": ["Tile57/Tile01", "Tile57/Tile02"], "plaza": ["Tile63/Tile03"],
		"accent": ["Tile02/Ice01"],
		"solid": ["Tile02/Snowman00", "Tile02/Tree00", "Tile02/Snowman01", "Tile02/Bucket00", "Tile26/S_Tree02"],
		"box": ["Tile02/IceBlock00", "Tile02/IceBlock01", "Tile02/IceBlock02", "Tile02/IceBlock03", "Tile26/S_IceBlock00"],
		"mini": ["#dff3fb", "#8fd2f0", "#3f7fb0"]},
	{"id": "volcano", "name": "Skull Volcano", "cx": 0.88, "cy": 0.12, "weight": 1.0,
		"floor": ["Tile73/Tile01", "Tile73/Tile02"], "path": ["Tile73/Tile02"], "plaza": ["Tile73/Tile01"],
		"accent": ["Tile73/Tile03_5", "Tile73/Tile04_5", "Tile73/Tile03_1"],
		"solid": ["Tile09/Skull00", "Tile21/Z_Rock00", "Tile09/Skull01", "Tile08/Rock00", "Tile21/Z_Candlelight"],
		"box": ["Tile73/Block04", "Tile73/Block05", "Tile73/Block06", "Tile73/Block07", "Tile73/Block01_2", "Tile73/Block02_2"],
		"mini": ["#3a2f33", "#e2582a", "#16121a"]},
	{"id": "forest", "name": "Treehouse Forest", "cx": 0.09, "cy": 0.43, "weight": 0.9,
		"floor": ["Tile05/TileA00", "Tile05/TileA01", "Tile05/TileA02", "Tile05/TileB00", "Tile05/TileB01"], "path": ["Tile05/Road00"], "plaza": ["Tile05/Road00"],
		"accent": ["Tile05/TileFlower00", "Tile05/TileFlower01"],
		"solid": ["Tile05/Tree00", "Tile05/Rock00", "Tile05/Rock02", "Tile61/Static07", "Tile05/Rock03"],
		"box": ["Tile05/Mushroom00", "Tile05/Mushroom01", "Tile05/Apple00", "Tile05/Plant00", "Tile05/Plant01", "Tile05/Flower00", "Tile05/Block00"],
		"mini": ["#4fae3a", "#cf6b3a", "#1f5a1a"]},
	{"id": "desert", "name": "Pyramid Desert", "cx": 0.88, "cy": 0.42, "weight": 1.0,
		"floor": ["Tile01/Sand00", "Tile01/Sand01"], "path": ["Tile01/Road02", "Tile01/Road03"], "plaza": ["Tile23/Tile03"],
		"accent": ["Tile01/Sand02"],
		"solid": ["Tile01/Cactus00", "Tile01/Cactus01", "Tile01/Rock00", "Tile31/RockBox01", "Tile01/Cactus02"],
		"box": ["Tile01/Brick00", "Tile01/Brick01", "Tile31/Box01", "Tile31/Box02", "Tile31/Box05"],
		"mini": ["#ecca82", "#c98a3c", "#7d6a3a"]},
	{"id": "tech", "name": "Tech City", "cx": 0.12, "cy": 0.85, "weight": 1.0,
		"floor": ["Tile03/Tile00", "Tile03/Tile01", "Tile03/Tile02", "Tile03/Tile03"], "path": ["Tile63/Tile03", "Tile63/Tile04"], "plaza": ["Tile03/Tile06"],
		"accent": ["Tile03/Tile04"],
		"solid": ["Tile03/Block00", "Tile03/Block01", "Tile03/Glass00", "Tile36/BlockStaticspace01", "Tile03/Block02"],
		"box": ["Tile03/BoxBlue", "Tile03/BoxSky", "Tile36/Blockspace01", "Tile36/Blockspace03", "Tile36/Blockspace07", "Tile03/BoxBlue"],
		"mini": ["#9aa6c8", "#4f7de0", "#3a3f6a"]},
	{"id": "sakura", "name": "Cherry Blossom Garden", "cx": 0.50, "cy": 0.86, "weight": 1.0,
		"floor": ["Tile61/Tile00", "Tile61/Tile01", "Tile61/Tile03"], "path": ["Tile69/tile01_1", "Tile69/tile01_2"], "plaza": ["Tile23/Tile03", "Tile23/Tile04"],
		"accent": ["Tile61/Tile02", "Tile61/Tile04"],
		"solid": ["Tile69/object09", "Tile23/SF_Lamp", "Tile69/object11", "Tile23/SF_Temple30", "Tile69/object09"],
		"box": ["Tile69/block01", "Tile69/block02", "Tile69/block06_1", "Tile69/block07_1", "Tile05/Flower00"],
		"mini": ["#58b04a", "#f2a7c9", "#b03a4a"]},
	{"id": "pirate", "name": "Pirate Harbor", "cx": 0.86, "cy": 0.85, "weight": 1.0,
		"floor": ["Tile01/Sand02", "Tile01/Sand03"], "path": ["Tile04/TileA00", "Tile04/TileA01"], "plaza": ["Tile04/TileC00"],
		"accent": ["Tile07/TileA00"],
		"solid": ["Tile07/Rock00", "Tile07/Tree", "Tile04/Chest01", "Tile04/WaterTank_00", "Tile04/MetalPillar00"],
		"box": ["Tile04/Box00", "Tile04/Box01", "Tile04/Box02", "Tile07/Clam00", "Tile07/WoodBox00", "Tile07/GreenBox00"],
		"mini": ["#d9a95c", "#9a6a2a", "#5a3a1a"], "shallow": true},
]

# ---------------------------------------------------------------- BẢN ĐỒ 2 (bố cục vòng tròn, WorldGen2)
# Đảo tròn: thị trấn đồ chơi ở giữa (có hào nước) + 8 vùng hình quạt xếp theo chiều kim đồng hồ từ hướng bắc.
# Mọi hộp / khối / bụi lấy từ các bộ ô gốc mà Bản đồ 1 KHÔNG dùng.
static var BIOMES2 := [
	{"id": "toy", "name": "Toy Town",
		"floor": ["Tile64/Tile00", "Tile64/Tile04"], "path": ["Tile64/Tile08", "Tile64/Tile09"], "plaza": ["Tile17/Tile01", "Tile17/Tile02"],
		"accent": ["Tile64/Tile01", "Tile64/Tile02", "Tile64/Tile05", "Tile64/Tile06"],
		"solid": ["Tile17/Block05", "Tile17/Block06", "Tile17/Block07", "Tile17/Block08", "Tile17/Block10", "Tile17/Block02", "Tile17/Block03"],
		"box": ["Tile64/Block00", "Tile64/Block01", "Tile64/Block02", "Tile64/Block03", "Tile64/Block04", "Tile64/Block05", "Tile64/Block06",
			"Tile64/Block07", "Tile64/Block08", "Tile64/Block09", "Tile63/Block00", "Tile63/Block01", "Tile63/Block02", "Tile63/Block03",
			"Tile17/Box00", "Tile17/Box01", "Tile17/Box02", "Tile17/Box03"],
		"mini": ["#a77bff", "#5aa0ff", "#4a3a8a"]},
	{"id": "festive", "name": "Winter Festival",
		"floor": ["Tile57/Tile01", "Tile57/Tile02", "Tile57/Tile03", "Tile57/Tile04"], "path": ["Tile57/Tile05", "Tile57/Tile06"], "plaza": ["Tile57/Tile13", "Tile57/Tile14"],
		"accent": ["Tile06/Wood00", "Tile06/Wood01"],
		"solid": ["Tile06/Block00", "Tile06/Block01", "Tile06/Block03", "Tile06/Block05", "Tile06/Bell00", "Tile06/Lamp00", "Tile06/Snowman00", "Tile06/Snowman01", "Tile06/Snowman02"],
		"box": ["Tile06/Box00", "Tile06/Box02", "Tile06/Box03", "Tile06/Box04", "Tile06/Box05", "Tile06/Box08", "Tile06/Gift00", "Tile06/Gift01",
			"Tile57/Block01", "Tile57/Block02", "Tile57/Block03", "Tile57/Block06", "Tile57/Block07", "Tile57/Block09", "Tile57/Block10"],
		"mini": ["#eaf4ff", "#e04a4a", "#8a2a2a"]},
	{"id": "haunted", "name": "Haunted Crypt",
		"floor": ["Tile09/Stone00", "Tile09/Stone01", "Tile09/Stone02", "Tile09/Stone03"], "path": ["Tile09/Stone04", "Tile09/Stone05"], "plaza": ["Tile09/Stone08", "Tile09/Stone09"],
		"accent": ["Tile09/Stone06", "Tile09/Stone07"],
		"solid": ["Tile09/GraveStone00", "Tile09/GraveStone01", "Tile09/GraveStone02", "Tile09/GraveStone03", "Tile09/MarblePillar00", "Tile09/MarblePillar01", "Tile09/Skull02", "Tile09/Skull03"],
		"box": ["Tile09/Bag00", "Tile09/Bag01", "Tile09/Bag02", "Tile09/Bag03", "Tile09/Bucket00", "Tile09/Bucket01", "Tile09/WoodBox00", "Tile09/WoodBox01",
			"Tile09/WoodBox02", "Tile09/WoodBox03", "Tile09/Moss00", "Tile09/Moss01"],
		"mini": ["#6e6e74", "#9a8a5a", "#2e2e34"]},
	{"id": "mine", "name": "Crystal Mine",
		"floor": ["Tile08/Tile00", "Tile08/Tile01", "Tile08/Tile02", "Tile08/Tile03"], "path": ["Tile08/Rail00", "Tile08/Rail01"], "plaza": ["Tile08/Tile02"],
		"accent": ["Tile08/Tile03"],
		"solid": ["Tile08/Rock01", "Tile08/Rock02", "Tile08/HardBox00", "Tile08/HardBox01", "Tile08/BoxJewel00", "Tile08/BoxJewel01"],
		"box": ["Tile08/Box00", "Tile08/Box01", "Tile08/Mineral00", "Tile08/Mineral01", "Tile08/Mineral02", "Tile08/Mineral03"],
		"mini": ["#3e4f8a", "#d9a85a", "#1c2244"]},
	{"id": "coral", "name": "Coral Lagoon",
		"floor": ["Tile12/Sand00", "Tile12/Sand01"], "path": ["Tile07/WoodRoad02", "Tile07/WoodRoad03"], "plaza": ["Tile07/WoodRoad06", "Tile07/WoodRoad07"],
		"accent": ["Tile12/Sand01"],
		"solid": ["Tile30/Coral00", "Tile30/Coral01", "Tile30/Pearl00", "Tile30/Pearl01", "Tile07/Rock01", "Tile07/Rock03", "Tile07/RockA00"],
		"box": ["Tile30/AquaBlock01", "Tile30/AquaBlock02", "Tile30/AquaBlock03", "Tile30/Urchins00", "Tile07/GreenBox01", "Tile07/GreenBox02",
			"Tile07/GreenBox04", "Tile07/GreenBox06", "Tile07/WaterBox00", "Tile07/WaterBox01", "Tile07/Clam01"],
		"mini": ["#f0d890", "#3fc0e0", "#c05a7a"], "shallow": true},
	{"id": "farm", "name": "Sunny Farm",
		"floor": ["Tile18/farm02", "Tile18/farm03", "Tile18/farm04", "Tile18/farm05"], "path": ["Tile18/field00", "Tile18/field01"], "plaza": ["Tile18/field05", "Tile18/field06"],
		"accent": ["Tile18/field07", "Tile18/field08"],
		"solid": ["Tile18/Rock00", "Tile18/Rock01", "Tile18/Rock02", "Tile18/Rock03", "Tile21/Z_Static00", "Tile21/Z_Static01"],
		"box": ["Tile18/basicbox00", "Tile18/basicbox01", "Tile18/colorblock_orange", "Tile18/colorblock_purple", "Tile18/colorblock_red",
			"Tile18/mudbox00", "Tile18/mudbox01", "Tile18/mudbox02", "Tile18/woodbox00", "Tile18/woodbox01", "Tile18/woodbox02", "Tile18/woodbox03"],
		"mini": ["#7cc43a", "#e0a040", "#7a6a4a"]},
	{"id": "army", "name": "Army Base",
		"floor": ["Tile16/ArmyTile01", "Tile16/ArmyTile02"], "path": ["Tile16/ArmyTile03", "Tile16/ArmyTile04", "Tile16/ArmyTile05", "Tile16/ArmyTile06"],
		"plaza": ["Tile62/Tile12", "Tile62/Tile13"], "accent": ["Tile16/ArmyTile07"],
		"solid": ["Tile16/ArmyRock01", "Tile16/ArmyRock02", "Tile16/Armytire", "Tile16/Policeline03", "Tile16/Policeline04", "Tile62/Static00"],
		"box": ["Tile16/ArmyBlock01", "Tile16/ArmyBlock02", "Tile16/Armybox01", "Tile16/Armybox02", "Tile62/Block00", "Tile62/Block01", "Tile62/Box00", "Tile62/Box01"],
		"mini": ["#a2a83a", "#8a6a2a", "#4a4a2a"]},
	{"id": "city", "name": "Neon City",
		"floor": ["Tile45/CityTile01", "Tile45/CityTile02"], "path": ["Tile59/Tile00", "Tile59/Tile01"], "plaza": ["Tile59/Tile04"],
		"accent": ["Tile45/CityTile19", "Tile45/CityTile20"],
		"solid": ["Tile12/Tire00", "Tile12/Tire02", "Tile12/Signal00", "Tile12/TrafficSign00", "Tile12/TrafficSign01", "Tile59/Glass00", "Tile59/Block01", "Tile12/ColorBox00"],
		"box": ["Tile59/BoxBlue", "Tile59/BoxOrange", "Tile59/BoxRed", "Tile59/BoxSky", "Tile59/PaperBox00", "Tile12/Brick00", "Tile12/Brick01",
			"Tile12/WoodBox00", "Tile12/WoodBox01", "Tile12/WoodBox02", "Tile12/Safety00"],
		"mini": ["#8fa07a", "#4f7de0", "#3a3f6a"]},
	{"id": "candy", "name": "Candy Kingdom",
		"floor": ["Tile19/CookieTile01", "Tile19/CookieTile02"], "path": ["Tile19/CookieTile03", "Tile19/CookieTile04"], "plaza": ["Tile19/CookieTile03"],
		"accent": ["Tile19/Puddle"],
		"solid": ["Tile19/Block00", "Tile19/Block01", "Tile19/Block02", "Tile19/Block05", "Tile19/Block06", "Tile19/Block07", "Tile19/Block09", "Tile19/Block10", "Tile19/Block12"],
		"box": ["Tile19/Box00", "Tile19/Box01", "Tile19/Box02", "Tile19/Box03", "Tile19/Box04", "Tile19/Box05", "Tile19/Box06", "Tile19/Box07"],
		"mini": ["#f7a8c8", "#e05a8a", "#8a3a2a"]},
]
const BUSHES2 := ["Tile62/Plant00", "Tile62/Plant01", "Tile62/Plant02", "Tile62/Plant03", "Tile58/Plant00", "Tile58/Plant01"]

## bảng vùng / bụi theo bố cục bản đồ (0 = Bản đồ 1, 1 = Bản đồ 2)
static func biomes(layout: int) -> Array: return BIOMES2 if layout == 1 else BIOMES
static func bushes(layout: int) -> Array: return BUSHES2 if layout == 1 else BUSHES

## nước: sông (biển sâu) và nước nông ven cảng hải tặc
const WATER_DEEP := ["Tile30/oceanTile00", "Tile30/oceanTile01"]
const WATER_SHALLOW := ["Tile07/Tile00", "Tile07/Tile01"]
const BRIDGE_V := ["Tile07/WoodRoad00", "Tile07/WoodRoad01"]   # cầu dọc (sông chảy ngang)
const BRIDGE_H := ["Tile04/TileB00", "Tile04/TileB01"]         # cầu ngang (sông chảy dọc)
const SKY := "#66c4f0"
const CLIFF := "#7b6a55"
const CLIFF_DARK := "#4f4436"
const MINI_WATER := "#2e8fe0"
const MINI_VOID := "#9fd9f6"

static func biome_index(id: String) -> int:
	for i in BIOMES.size():
		if BIOMES[i].id == id: return i
	return 0

## chọn mẫu theo vị trí ô (ổn định, không phụ thuộc thứ tự vẽ)
static func pick(list: Array, c: int, r: int):
	return list[posmod(c * 7 + r * 13 + (c >> 1) * 5 + (r >> 2) * 3, list.size())]

static func chunk_of(c: int, r: int) -> int:
	return (r / CHUNK) * CW + (c / CHUNK)
