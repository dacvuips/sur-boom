class_name Maps
## Bản đồ: chủ đề, bộ ảnh ô, danh sách map và bộ sinh lưới (chuyển từ js/maps.js).
## Mã ô: 0 = trống, 1 = khối cứng, 2 = hộp phá được, 3 = nước (chế độ Sinh Tồn).

const COLS := 15
const ROWS := 13
## 8 chỗ xuất phát: 4 góc trước, sau đó 4 giữa cạnh
const SPAWNS := [Vector2i(0, 0), Vector2i(14, 12), Vector2i(14, 0), Vector2i(0, 12), Vector2i(7, 0), Vector2i(7, 12), Vector2i(0, 6), Vector2i(14, 6)]

static var THEMES := [
	{"id":"village","name":"Bubble Village","floor":["#a7e08a","#9bd67e"],"solid":"#8b5e3c","solid_top":"#b07a4f","box":"#f6c453","box_edge":"#c98a1c"},
	{"id":"beach","name":"Sunny Beach","floor":["#fde7a8","#f8dc90"],"solid":"#5aa9c9","solid_top":"#8fd3ec","box":"#f59e8b","box_edge":"#d0644f"},
	{"id":"forest","name":"Mushroom Forest","floor":["#7cc47f","#6db870"],"solid":"#4b3a2a","solid_top":"#6d5640","box":"#e2574c","box_edge":"#a8322a"},
	{"id":"ice","name":"Ice Land","floor":["#e0f2fe","#cfe9fb"],"solid":"#7aa7c7","solid_top":"#b6d8ef","box":"#a5b4fc","box_edge":"#6366f1"},
	{"id":"ship","name":"Ship Deck","floor":["#c8a27a","#bb956d"],"solid":"#5b3b22","solid_top":"#7a5232","box":"#9ca3af","box_edge":"#4b5563"},
	{"id":"candy","name":"Candy Land","floor":["#fce7f3","#fbcfe8"],"solid":"#db2777","solid_top":"#f472b6","box":"#fde68a","box_edge":"#f59e0b"},
	{"id":"factory","name":"Factory","floor":["#94a3b8","#8796ab"],"solid":"#334155","solid_top":"#64748b","box":"#f59e0b","box_edge":"#b45309"},
	{"id":"camp","name":"Barracks","floor":["#b5b84a","#a8ab40"],"solid":"#78716c","solid_top":"#d6d3d1","box":"#a16207","box_edge":"#713f12"},
	{"id":"grave","name":"Graveyard","floor":["#334155","#2b3748"],"solid":"#1e293b","solid_top":"#475569","box":"#6b7280","box_edge":"#374151"},
	{"id":"space","name":"Space","floor":["#1e1b4b","#25215a"],"solid":"#1d4ed8","solid_top":"#60a5fa","box":"#7c3aed","box_edge":"#4c1d95"},
	{"id":"toy","name":"Toy Workshop","floor":["#fbbf24","#f5b014"],"solid":"#dc2626","solid_top":"#f87171","box":"#f97316","box_edge":"#c2410c"},
	{"id":"sea","name":"Seabed","floor":["#0f766e","#0d6b64"],"solid":"#5eead4","solid_top":"#ccfbf1","box":"#6d28d9","box_edge":"#4c1d95"},
	{"id":"temple","name":"Ancient Temple","floor":["#65a30d","#5b940b"],"solid":"#475569","solid_top":"#94a3b8","box":"#b45309","box_edge":"#78350f"},
	{"id":"sewer","name":"Sewer","floor":["#cbd5e1","#bfcad8"],"solid":"#334155","solid_top":"#475569","box":"#92400e","box_edge":"#57290a"},
	{"id":"patrit","name":"Warship","floor":["#c89b62","#ba8e56"],"solid":"#7c2d12","solid_top":"#b45309","box":"#eab308","box_edge":"#a16207"},
]

const TILESETS := {
	"village": {"floor":"map/town/floor.webp","solid":["map/town/stone.webp","map/town/house_red.webp","map/town/stone.webp","map/town/house_blue.webp"],"box":["map/town/brick.webp","map/town/wood_crate.webp","map/town/gift_box.webp"]},
	"beach": {"floor":"map/desert/floor.webp","solid":["map/desert/stone.webp","map/desert/stone_alt.webp"],"box":["map/desert/brick.webp","map/desert/gift_box.webp"]},
	"forest": {"floor":"map/spider_jungle/floor.webp","solid":["map/spider_jungle/stone.webp","map/spider_jungle/stump.webp"],"box":["map/spider_jungle/brick.webp","map/spider_jungle/bamboo_box.webp"]},
	"ice": {"floor":"map/ice/floor.webp","solid":["map/ice/stone.webp","map/ice/stone_alt.webp"],"box":["map/ice/box.webp","map/ice/brick.webp","map/ice/brick_alt.webp"]},
	"ship": {"floor":"map/pirate/floor.webp","solid":["map/pirate/stone.webp"],"box":["map/pirate/box.webp","map/pirate/brick.webp"]},
	"candy": {"floor":"map/xmas/floor.webp","solid":["map/xmas/stone.webp","map/xmas/igloo_stone.webp"],"box":["map/xmas/gift_box.webp","map/xmas/soft_brick.webp","map/xmas/brick.webp"]},
	"factory": {"floor":"map/factory/floor.webp","solid":["map/factory/stone.webp","map/factory/bush.webp"],"box":["map/factory/box.webp","map/factory/brick.webp"]},
	"camp": {"floor":"map/camp/floor.webp","solid":["map/camp/stone.webp","map/camp/box_reinforced.webp"],"box":["map/camp/box.webp","map/camp/brick.webp","map/camp/bush.webp"]},
	"grave": {"floor":"map/grave/floor.webp","solid":["map/grave/stone.webp","map/grave/stone_alt.webp"],"box":["map/grave/box.webp","map/grave/brick.webp","map/grave/brick_alt.webp"]},
	"space": {"floor":"map/space/floor.webp","solid":["map/space/stone.webp","map/space/bush.webp"],"box":["map/space/brick.webp","map/space/gift_box.webp"]},
	"toy": {"floor":"map/bomb_rain/floor.webp","solid":["map/bomb_rain/stone.webp","map/bomb_rain/bush.webp"],"box":["map/bomb_rain/brick.webp","map/bomb_rain/gift_box.webp"]},
	"sea": {"floor":"map/underwater/floor.webp","solid":["map/underwater/stone.webp"],"box":["map/underwater/brick.webp","map/underwater/gift_box.webp"]},
	"temple": {"floor":"map/golem/stage1_floor.webp","solid":["map/golem/stage1_stone.webp","map/golem/stage2_stone.webp"],"box":["map/golem/stage1_brick.webp","map/golem/stage2_brick.webp"]},
	"sewer": {"floor":"map/sewer_citadel/floor.webp","solid":["map/sewer_citadel/sewer_wall.webp","map/sewer_citadel/brass_valve.webp"],"box":["map/sewer_citadel/iron_crate.webp","map/sewer_citadel/slime_barrel.webp","map/sewer_citadel/push_block.webp"]},
	"patrit": {"floor":"tpoison/floor.webp","solid":["tpoison/cannon.webp","tpoison/mast.webp"],"box":["tpoison/box.webp"],"push":"tpoison/crate.webp"},
}

static var MAPS := [
	{"id":"village_1","theme":"village","name":"Town Square","layout":"pillars","boxes":0.55,"players":8,"stars":1},
	{"id":"village_2","theme":"village","name":"Market Crossroads","layout":"cross","boxes":0.6,"players":8,"stars":2},
	{"id":"beach_1","theme":"beach","name":"Sand Dunes","layout":"scatter","boxes":0.5,"players":8,"stars":2},
	{"id":"beach_2","theme":"beach","name":"Ring Island","layout":"rings","boxes":0.55,"players":8,"stars":3},
	{"id":"beach_3","theme":"beach","name":"Conveyor Oasis","layout":"scatter","boxes":0.5,"players":8,"stars":3},
	{"id":"forest_1","theme":"forest","name":"Trail","layout":"pillars","boxes":0.7,"players":8,"stars":3},
	{"id":"forest_2","theme":"forest","name":"Giant Mushroom","layout":"rings","boxes":0.65,"players":8,"stars":4},
	{"id":"ice_1","theme":"ice","name":"Frozen Lake","layout":"scatter","boxes":0.45,"players":8,"stars":2},
	{"id":"ice_2","theme":"ice","name":"Snow Fort","layout":"cross","boxes":0.6,"players":8,"stars":4},
	{"id":"ship_1","theme":"ship","name":"Main Deck","layout":"lanes","boxes":0.55,"players":8,"stars":3},
	{"id":"ship_2","theme":"ship","name":"Cargo Hold","layout":"pillars","boxes":0.8,"players":8,"stars":5},
	{"id":"candy_1","theme":"candy","name":"Candy Garden","layout":"open","boxes":0.5,"players":8,"stars":1},
	{"id":"candy_2","theme":"candy","name":"Chocolate Maze","layout":"lanes","boxes":0.7,"players":8,"stars":4},
	{"id":"factory_1","theme":"factory","name":"Assembly Line","boxes":0.6,"players":8,"stars":2,"quad":["..?????.",".##.##?#","?.???.??","?##.##.#","??.???.?",".##?##?#","??.?..??"]},
	{"id":"factory_3","theme":"factory","name":"Conveyor Hall","boxes":0.5,"players":8,"stars":5,"quad":["..?????.",".#?.#?.#","?.???.??","?#?.#?.#","??.???.?",".#?#?.?#","??.??.??"]},
	{"id":"factory_2","theme":"factory","name":"Reactor","boxes":0.65,"players":8,"stars":4,"quad":["..??.???",".#?#?#?.","???.??.?",".#?.####","??.?#??.",".#?.#?.?","??.?..?b"]},
	{"id":"camp_1","theme":"camp","name":"Front Trenches","boxes":0.55,"players":8,"stars":3,"quad":["..?.????",".?####?.","??.??.??","#?.#?##?","??.??.??",".####?.#","??.??.??"]},
	{"id":"camp_2","theme":"camp","name":"Training Ground","boxes":0.5,"players":8,"stars":2,"quad":["..??.?.?",".#.?#.?#","??.??.??","?#?.?#.?","#.??.?#?","?.#??.??","?.??#.?."]},
	{"id":"grave_1","theme":"grave","name":"Tombstone Row","boxes":0.6,"players":8,"stars":2,"quad":["..???.??",".#.#.#.#","??????.?","?#.#.#.#","?.??????",".#.#.#.#","??.??.??"]},
	{"id":"grave_2","theme":"grave","name":"Crypt","boxes":0.6,"players":8,"stars":5,"quad":["..?#????",".?.#.##.","??????#?","##.#.?.?","??.#??#?","?.???.#?","?#?#.?.?"]},
	{"id":"space_1","theme":"space","name":"Asteroid Belt","boxes":0.5,"players":8,"stars":3,"quad":["..?????.",".?#??#?.","?#.??.#?","??.##.??","??.#?.??","?#.??.#?","?.?.??.?"]},
	{"id":"space_2","theme":"space","name":"Space Station","boxes":0.55,"players":8,"stars":4,"quad":["..??.???",".#?#?#.?","?.???.??","?#?.#?##","??.?#??.",".#.??.#?","??.??##?"]},
	{"id":"toy_1","theme":"toy","name":"Toy Workshop","boxes":0.6,"players":8,"stars":1,"quad":["..??????",".#.#?#.#","??.?.???","?#?#.#?#","??.??.??",".#?#?#.#","??.??.??"]},
	{"id":"toy_2","theme":"toy","name":"Block Fortress","boxes":0.6,"players":8,"stars":3,"quad":["..??.???",".##?.##?","?##?.##?","????.???","..??????","?##.?##.","?.?.?..?"]},
	{"id":"sea_1","theme":"sea","name":"Coral Reef","boxes":0.55,"players":8,"stars":2,"quad":["..?.???.",".#??#?#?","??#??.??",".?.?#?#?","?#??.??.","??#?#.#?","?.??.?.?"]},
	{"id":"sea_2","theme":"sea","name":"Pearl Cave","boxes":0.5,"players":8,"stars":3,"quad":["..??.??.",".?#.?.?#","?.??#??.","?#.?.?#?","?.#??.??","??.?#?.?",".?.?.?.?"]},
	{"id":"temple_1","theme":"temple","name":"Mossy Temple","boxes":0.6,"players":8,"stars":3,"quad":["..???.??",".#.#.##.","??.??.#?","?#.#?.??","?.??##.#",".#?.#?.?","??.??.??"]},
	{"id":"temple_2","theme":"temple","name":"Ancient Altar","boxes":0.65,"players":8,"stars":4,"quad":["..??????",".#?#?#?#","??.?.?.?","?#.?.###","?.?.#?..",".#.?#?.?","??.?.?.?"]},
	{"id":"sewer_1","theme":"sewer","name":"Sewer Canal","boxes":0.6,"players":8,"stars":3,"quad":["..??#???",".#?.#?#.","??.??.??","##?#?#.?","??.??.??",".#.#?#?#","??.?.?.?"]},
	{"id":"sewer_2","theme":"sewer","name":"Pipe Maze","boxes":0.55,"players":8,"stars":5,"quad":["..?.#.??",".##.#.#?","?.?.?.#?","?#.##.??","?#?.?.#.","?.?##.#?","??.?.?.?"]},
	{"id":"patrit_14","theme":"patrit","name":"Warship 14","boxes":0.65,"players":8,"stars":4,"quad":["..?.????",".#?.#?.#","??.p?.??","?#?.?#?#","??.??.p?",".#?#?.#?","??.?.?.?"]},
]


## băng chuyền theo sơ đồ của bản web (bnb-crazy), gắn vào bản đồ cùng chủ đề: [cột, hàng, hướng]
const CONVEYORS := {
	"beach_2": [[6, 2, "right"], [7, 2, "right"], [8, 2, "right"], [8, 10, "left"], [7, 10, "left"], [6, 10, "left"]],   # web: desert_08
	"beach_3": [[4, 4, "right"], [5, 4, "right"], [6, 4, "right"], [10, 4, "left"], [9, 4, "left"], [8, 4, "left"], [4, 8, "right"], [5, 8, "right"], [6, 8, "right"], [10, 8, "left"], [9, 8, "left"], [8, 8, "left"]],   # web: desert_03
	"candy_1": [[4, 2, "down"], [4, 3, "down"], [10, 2, "down"], [10, 3, "down"], [4, 10, "up"], [4, 9, "up"], [10, 10, "up"], [10, 9, "up"]],   # web: xmas_05
	"factory_3": [[3, 2, "right"], [4, 2, "right"], [5, 2, "right"], [6, 2, "right"], [8, 2, "right"], [9, 2, "right"], [10, 2, "right"], [11, 2, "right"], [11, 10, "left"], [10, 10, "left"], [9, 10, "left"], [8, 10, "left"], [6, 10, "left"], [5, 10, "left"], [4, 10, "left"], [3, 10, "left"], [2, 3, "down"], [2, 4, "down"], [2, 5, "down"], [2, 7, "down"], [2, 8, "down"], [2, 9, "down"], [12, 9, "up"], [12, 8, "up"], [12, 7, "up"], [12, 5, "up"], [12, 4, "up"], [12, 3, "up"], [9, 4, "left"], [8, 4, "left"], [7, 4, "left"], [6, 4, "left"], [5, 4, "left"], [5, 8, "right"], [6, 8, "right"], [7, 8, "right"], [8, 8, "right"], [9, 8, "right"]],   # web: factory_07
	"beach_1": [[6, 3, "right"], [7, 3, "right"], [8, 3, "right"], [8, 9, "left"], [7, 9, "left"], [6, 9, "left"]],   # web: desert
	"ship_1": [[4, 4, "right"], [5, 4, "right"], [6, 4, "right"], [8, 4, "right"], [9, 4, "right"], [10, 4, "right"], [10, 8, "left"], [9, 8, "left"], [8, 8, "left"], [6, 8, "left"], [5, 8, "left"], [4, 8, "left"]],   # web: pirate_09
	"candy_2": [[4, 2, "right"], [5, 2, "right"], [6, 2, "right"], [10, 2, "left"], [9, 2, "left"], [8, 2, "left"], [4, 10, "right"], [5, 10, "right"], [6, 10, "right"], [10, 10, "left"], [9, 10, "left"], [8, 10, "left"]],   # web: xmas_09
	"factory_1": [[3, 3, "right"], [4, 3, "right"], [5, 3, "right"], [9, 3, "left"], [10, 3, "left"], [11, 3, "left"], [3, 9, "right"], [4, 9, "right"], [5, 9, "right"], [9, 9, "left"], [10, 9, "left"], [11, 9, "left"]],   # web: factory_01
	"factory_2": [[5, 4, "right"], [6, 4, "right"], [7, 4, "right"], [8, 4, "right"], [9, 4, "down"], [9, 8, "left"], [8, 8, "left"], [7, 8, "left"], [6, 8, "left"], [5, 8, "up"]],   # web: factory_12
	"space_2": [[5, 4, "right"], [6, 4, "right"], [7, 4, "right"], [8, 4, "right"], [9, 4, "down"], [9, 5, "down"], [9, 6, "down"], [9, 7, "down"], [9, 8, "left"], [8, 8, "left"], [7, 8, "left"], [6, 8, "left"], [5, 8, "up"], [5, 7, "up"], [5, 6, "up"], [5, 5, "up"]],   # web: space_12
	"toy_1": [[4, 2, "right"], [5, 2, "right"], [6, 2, "right"], [8, 2, "left"], [9, 2, "left"], [10, 2, "left"], [4, 10, "right"], [5, 10, "right"], [6, 10, "right"], [8, 10, "left"], [9, 10, "left"], [10, 10, "left"]],   # web: bomb_rain_05
}

static func conveyors_of(m: Dictionary) -> Dictionary:
	var out := {}
	for e in CONVEYORS.get(m.get("id", ""), []): out[Vector2i(e[0], e[1])] = e[2]
	return out

static func map_by_id(id: String) -> Dictionary:
	for m in MAPS:
		if m.id == id: return m
	return MAPS[0]

static func theme_by_id(id: String) -> Dictionary:
	for t in THEMES:
		if t.id == id: return t
	return THEMES[0]

static func tileset(theme_id: String) -> Dictionary:
	return TILESETS.get(theme_id, TILESETS["village"])

## Ảnh gốc Survivor Boom cho từng chủ đề: bộ ô (res://boomviet/data/orig/map/<set>) và tên vật dùng cho
## nền / khối cứng / hộp phá được / khối đẩy (push_rate: tỉ lệ hộp ngẫu nhiên thành khối đẩy). Danh sách đầy đủ tên vật xem map/index.json.
## Chủ đề không có ở đây hoặc thiếu dữ liệu thì vẽ bằng ảnh cũ (TILESETS).
const ORIG := {
	"village": {"set": "Tile00", "floor": ["Grass00", "Grass01"], "solid": ["HouseRed", "Tree00", "HouseBlue", "Tree00", "HouseYellow"], "box": ["BoxRed", "BoxOrange"], "push": "BoxGray", "push_rate": 0.33},
	"beach": {"set": "Tile01", "floor": ["Sand00", "Sand01", "Sand02", "Sand03"], "solid": ["Cactus00", "Rock00", "Cactus01", "VendingMachine00", "Cactus02", "Cactus03"], "box": ["Brick00", "Brick01"]},
	"forest": {"set": "Tile05", "floor": ["TileA00", "TileA01", "TileA02", "TileA03"], "solid": ["Rock00", "Tree00", "Rock01", "Rock02", "Rock03"], "box": ["Mushroom00", "Mushroom01", "Apple00", "Apple01", "Flower00", "Flower01"], "push": "Block00"},
	"ice": {"set": "Tile02", "floor": ["Ice00", "Ice01"], "solid": ["Snowman00", "Tree00", "Snowman01", "Bucket00", "Snowman02", "Snowman03"], "box": ["IceBlock00", "IceBlock01", "IceBlock02", "IceBlock03"]},
	"ship": {"set": "Tile04", "floor": ["TileA00", "TileA01"], "solid": ["MetalBox00", "WaterTank_00", "MetalPillar00", "Stone", "WaterTank_01"], "box": ["Box00", "Box01", "Box02"], "push": "Box03", "push_rate": 0.25},
	"candy": {"set": "Tile19", "floor": ["CookieTile01", "CookieTile02", "CookieTile03", "CookieTile04"], "solid": ["Block00", "Block01", "Block02", "Block03", "Block04", "Block05", "Block06"], "box": ["Box00", "Box01", "Box02", "Box03", "Box04", "Box05"], "push": "Box_Movable00", "push_rate": 0.25},
	"factory": {"set": "Tile03", "floor": ["Tile00", "Tile01"], "solid": ["Block00", "SafetySign00", "Block01", "SafetySign02", "Block02", "SafetySign04"], "box": ["BoxBlue", "BoxSky", "PaperBox00"], "push": "Safety00"},
	"camp": {"set": "Tile16", "floor": ["ArmyTile01", "ArmyTile02"], "solid": ["ArmyRock01", "Armytire", "ArmyRock02"], "box": ["Armybox01", "Armybox02", "ArmyBlock01", "ArmyBlock02"], "push": "movable_box01", "push_rate": 0.25},
	"grave": {"set": "Tile09", "floor": ["Stone00", "Stone01", "Stone02", "Stone03"], "solid": ["GraveStone00", "Skull00", "GraveStone01", "StonePillar00", "GraveStone02", "Skull01"], "box": ["Bag00", "Bag01", "Moss00", "Bucket00"], "push": "WoodBox00", "push_rate": 0.33},
	"space": {"set": "Tile36", "floor": ["spacetile00", "spacetile01", "spacetile02", "spacetile03"], "solid": ["BlockStaticspace01", "BlockStaticspace02", "BlockStaticspace03", "BlockStaticspace04"], "box": ["Blockspace01", "Blockspace02", "Blockspace03", "Blockspace04", "Blockspace05", "Blockspace06"]},
	"toy": {"set": "Tile38", "floor": ["Paper01", "paper02", "paper03", "paper04"], "solid": ["BlockHard01", "Pencil01", "BlockHard02", "Pencil02", "Pencil03"], "box": ["Block01", "Block02", "NumBlock_01"]},
	"sea": {"set": "Tile30", "floor": ["oceanTile00", "oceanTile01"], "solid": ["Coral00", "Pearl00", "Coral01", "Rock03", "Pearl01", "Rock04"], "box": ["AquaBlock01", "AquaBlock02", "AquaBlock03", "Urchins00"]},
	"temple": {"set": "Tile10", "floor": ["TileA00", "TileA01", "TileA02", "TileA03"], "solid": ["BasicBlockHard00", "StonePillar00", "BasicBlockHard01", "BasicBlockHard02", "BasicBlockHard03"], "box": ["BasicBlock01", "BasicBlock02", "BasicBlock04", "BasicBlock05"], "push": "BasicBlock_Movable00", "push_rate": 0.25},
	"sewer": {"set": "Tile08", "floor": ["Tile00", "Tile01", "Tile02", "Tile03"], "solid": ["Rock00", "HardBox00", "Rock01", "BoxJewel00", "Rock02", "HardBox01"], "box": ["Box00", "Box01", "Box02", "Mineral00", "Mineral01"]},
	"patrit": {"set": "Tile07", "floor": ["Tile00", "Tile01"], "solid": ["Rock00", "RockA00", "Rock01", "Tree", "Rock03"], "box": ["GreenBox00", "Clam00", "GreenBox01", "WaterBox00"], "push": "WoodBox00", "push_rate": 0.33},
}
## ô ngập nước (Sinh Tồn) dùng nền biển gốc
const ORIG_WATER := {"set": "Tile30", "name": "oceanTile00"}

## tên ô nền gốc ở (c, r): 2 mẫu → xen kẽ ô cờ như bản đồ gốc, nhiều mẫu → trộn theo vị trí
static func orig_floor(o: Dictionary, c: int, r: int) -> String:
	var l: Array = o.floor
	return l[(c + r) % 2] if l.size() == 2 else tile_variant(l, c, r)

## tên vật gốc của khối ở (c, r): v = 1 cứng, 2 hộp, 4 khối đẩy
static func orig_block(o: Dictionary, c: int, r: int, v: int) -> String:
	if v == 1: return tile_variant(o.solid, c, r)
	if v == 4: return o.get("push", o.box[0])
	return tile_variant(o.box, c, r)

## cấu hình ảnh gốc của chủ đề, {} nếu không có
static func orig_tiles(theme_id: String) -> Dictionary:
	var o: Dictionary = ORIG.get(theme_id, {})
	if o.is_empty() or not OrigArt.has_map(o.set): return {}
	return o

## chọn mẫu ảnh theo vị trí ô (trộn cả cột/hàng chia đôi để bố cục cột không luôn ra cùng một mẫu)
static func tile_variant(list: Array, c: int, r: int):
	return list[(c * 7 + r * 13 + (c >> 1) * 5 + (r >> 1) * 3) % list.size()]

static func _solid_layout(layout: String, x: int, y: int, rng: RandomNumberGenerator) -> bool:
	match layout:
		"pillars": return x % 2 == 1 and y % 2 == 1
		"cross": return (x == 7 and y % 3 != 0 and y > 1 and y < 11) or (y == 6 and x % 3 != 0 and x > 1 and x < 13)
		"rings":
			var d: int = max(abs(x - 7), abs(y - 6))
			return (d == 2 or d == 5) and (x + y) % 3 != 0
		"scatter": return rng.randf() < 0.12
		"lanes": return y % 4 == 2 and x % 4 != 3
		"open": return x % 4 == 2 and y % 4 == 2
	return false

## ô (x,y) của map vẽ tay: quy về góc trên-trái nhờ đối xứng
static func _quad_at(map: Dictionary, x: int, y: int) -> String:
	return String(map.quad[min(y, ROWS - 1 - y)])[min(x, COLS - 1 - x)]

static func _near_spawn(x: int, y: int) -> bool:
	for s in SPAWNS:
		if abs(s.x - x) + abs(s.y - y) <= 2: return true
	return false

static func build_grid(map: Dictionary, seed_text: String) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(seed_text)
	var g := []
	for y in ROWS:
		var row := []
		row.resize(COLS)
		row.fill(0)
		g.append(row)
	var has_quad := map.has("quad")
	# tỉ lệ hộp ngẫu nhiên thành khối đẩy (thùng gỗ / vật "Movable" của game gốc)
	var push_rate: float = ORIG.get(map.get("theme", ""), {}).get("push_rate", 0.0)
	for y in ROWS:
		for x in COLS:
			if _near_spawn(x, y): continue
			if has_quad:
				var k := _quad_at(map, x, y)
				if k == "#": g[y][x] = 1
				elif k == "p": g[y][x] = 4
				elif k == "b": g[y][x] = 2
				elif k == "?" and rng.randf() < map.boxes: g[y][x] = 4 if rng.randf() < push_rate else 2
			elif _solid_layout(map.layout, x, y, rng): g[y][x] = 1
			elif rng.randf() < map.boxes: g[y][x] = 4 if rng.randf() < push_rate else 2
	# lật trái→phải và trên→dưới để mọi chỗ xuất phát đều công bằng
	for y in ROWS:
		for x in COLS / 2:
			g[y][COLS - 1 - x] = g[y][x]
	for y in ROWS / 2:
		g[ROWS - 1 - y] = g[y].duplicate()
	return g
