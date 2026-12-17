class_name Chars
## 12 nhân vật chính (vẽ bằng ảnh gốc Survivor Boom qua "orig", ảnh cũ trong assets/characters/ làm dự phòng).
## Cả 12 dùng thân gốc có đồ avatar (C02, C06, C08–C11, C13, C19–C22, C26) để mặc được Đồ gốc ở Siêu Thị.
## + toàn bộ nhân vật gốc còn lại của Survivor Boom (thêm tự động từ dữ liệu res://boomviet/data).

const LEGACY_ALIAS := {
	"giot": "bazzi",
	"may": "marid",
	"dom": "draco",
	"la": "uni",
	"sao": "kephi",
	"keo": "digini",
}

static var BASE := [
	{"id": "bazzi", "orig": "C02", "name": "Snoozy", "kr": "Bazzi", "sprite": "characters/boz.webp", "color": "#ef4444", "deco": "drop", "desc": "King of Corner Dodges",
		"stats": {"bombs": 1, "max_bombs": 6, "power": 1, "max_power": 7, "speed": 5, "max_speed": 9}},
	{"id": "dao", "orig": "C11", "name": "Speedy", "kr": "Dao", "sprite": "characters/dao.webp", "color": "#2563eb", "deco": "drop", "desc": "10-Bomb Carpet King",
		"stats": {"bombs": 1, "max_bombs": 10, "power": 1, "max_power": 7, "speed": 5, "max_speed": 7}},
	{"id": "digini", "orig": "C19", "name": "Honey", "kr": "Dizni", "sprite": "characters/digini.webp", "color": "#eab308", "deco": "bow", "desc": "Queen of the Streams",
		"stats": {"bombs": 2, "max_bombs": 7, "power": 1, "max_power": 9, "speed": 4, "max_speed": 8}},
	{"id": "kephi", "orig": "C09", "name": "Chubby", "kr": "Kephi", "sprite": "characters/ike.webp", "color": "#16a34a", "deco": "star", "desc": "Dynamite Tycoon",
		"stats": {"bombs": 1, "max_bombs": 9, "power": 2, "max_power": 9, "speed": 4, "max_speed": 8}},
	{"id": "uni", "orig": "C21", "name": "Tiny", "kr": "Uni", "sprite": "characters/plunk.webp", "color": "#ec4899", "deco": "leaf", "desc": "Arena Lightning",
		"stats": {"bombs": 1, "max_bombs": 6, "power": 2, "max_power": 7, "speed": 5, "max_speed": 8}},
	{"id": "marid", "orig": "C08", "name": "Blue Eyes", "kr": "Marid", "sprite": "characters/evie.webp", "color": "#38bdf8", "deco": "cloud", "desc": "Water Balloon Princess",
		"stats": {"bombs": 2, "max_bombs": 9, "power": 1, "max_power": 6, "speed": 4, "max_speed": 8}},
	{"id": "mos", "orig": "C13", "name": "Spike", "kr": "Mos", "sprite": "characters/mos.webp", "color": "#f97316", "deco": "flame", "desc": "Blitz Fighter",
		"stats": {"bombs": 1, "max_bombs": 8, "power": 1, "max_power": 5, "speed": 5, "max_speed": 8}},
	{"id": "dracula", "orig": "C26", "name": "Count", "kr": "Dracula", "sprite": "characters/dracula.webp", "color": "#b91c1c", "deco": "flame", "desc": "Lord of the Night",
		"stats": {"bombs": 1, "max_bombs": 8, "power": 2, "max_power": 8, "speed": 5, "max_speed": 9}},
	{"id": "lodumani", "orig": "C20", "name": "Pirate", "kr": "Lodumani", "sprite": "characters/lodumani.webp", "color": "#7c3aed", "deco": "star", "desc": "Pirate Captain",
		"stats": {"bombs": 3, "max_bombs": 9, "power": 3, "max_power": 8, "speed": 7, "max_speed": 10}},
	{"id": "capy", "orig": "C10", "name": "Calm", "kr": "Capy", "sprite": "characters/capy.webp", "color": "#f59e0b", "deco": "leaf", "desc": "Capybara Spirit",
		"stats": {"bombs": 2, "max_bombs": 8, "power": 2, "max_power": 8, "speed": 5, "max_speed": 8}},
	{"id": "kitsune", "orig": "C22", "name": "Little Fox", "kr": "Kitsune", "sprite": "characters/kitsune.webp", "color": "#f43f5e", "deco": "star", "desc": "Nine-Tailed Fox Spirit",
		"stats": {"bombs": 2, "max_bombs": 7, "power": 1, "max_power": 8, "speed": 6, "max_speed": 9}},
	{"id": "draco", "orig": "C06", "name": "Little Dragon", "kr": "Draco", "sprite": "characters/draco.webp", "color": "#0ea5e9", "deco": "flame", "desc": "Water Dragon King",
		"stats": {"bombs": 1, "max_bombs": 9, "power": 2, "max_power": 9, "speed": 5, "max_speed": 8}},
]

## nhân vật gốc không dùng làm nhân vật chọn được (C00 là mẫu thử, Z01 là xác sống của chế độ Xác Sống)
const ORIG_SKIP := ["C00", "Z01"]
const EXTRA_STATS := {"bombs": 1, "max_bombs": 7, "power": 1, "max_power": 7, "speed": 5, "max_speed": 8}
## Chỉ số riêng của nhân vật phụ: [bóng, bóng tối đa, tia, tia tối đa, tốc độ, tốc độ tối đa, mô tả].
## TỰ SOẠN, không phải số gốc: exe Survivor Boom nhận chỉ số từ máy chủ, bản web chỉ có bảng cho 12 nhân vật chính.
## Cân bằng theo 12 nhân vật chính: tổng khởi đầu 7–9, tổng tối đa 21–25 (khởi đầu cao thì trần thấp).
static var EXTRA_TABLE := {
	"C01": [1, 7, 1, 7, 5, 8, "Balanced"],
	"C03": [2, 9, 1, 6, 4, 7, "Many balloons"],
	"C04": [1, 6, 2, 9, 4, 7, "Long blast"],
	"C05": [1, 6, 1, 6, 6, 9, "Fast runner"],
	"C07": [1, 8, 1, 6, 5, 9, "Balloons & speed"],
	"C12": [1, 6, 1, 8, 5, 9, "Blast & speed"],
	"C14": [1, 8, 2, 8, 4, 7, "Balloons & blast"],
	"C15": [2, 7, 2, 7, 5, 7, "Strong start"],
	"C16": [1, 9, 1, 8, 5, 8, "High potential"],
	"C17": [1, 10, 1, 6, 5, 7, "Balloon stash"],
	"C18": [1, 6, 1, 9, 5, 8, "Gunner"],
	"C23": [1, 7, 1, 6, 6, 10, "Lightning"],
	"C24": [2, 8, 1, 7, 5, 8, "Two starting balloons"],
	"C25": [1, 7, 2, 8, 5, 8, "Starting blast"],
	"C27": [1, 6, 1, 7, 6, 9, "Quick dodger"],
	"C28": [2, 8, 2, 8, 4, 7, "Slow but steady"],
	"C29": [1, 9, 1, 7, 5, 8, "Trapper"],
	"C31": [1, 8, 1, 9, 5, 7, "Wide blast"],
	"C32": [1, 7, 1, 7, 6, 9, "Nimble"],
	"N01": [1, 8, 1, 7, 5, 8, "Balloon focus"],
	"N02": [1, 7, 1, 8, 5, 8, "Blast focus"],
	"N03": [1, 6, 1, 6, 5, 10, "Super speed"],
	"N04": [2, 9, 1, 7, 4, 7, "Balloon rain"],
	"N05": [1, 7, 2, 9, 4, 7, "Big blast"],
	"N06": [1, 8, 1, 6, 6, 9, "Guerrilla"],
	"N07": [2, 7, 1, 7, 5, 8, "Flexible"],
	"N08": [1, 9, 2, 7, 4, 7, "Attack & defense"],
	"N09": [1, 6, 2, 8, 5, 8, "Sharpshooter"],
	"N10": [1, 10, 1, 7, 5, 7, "Big balloon stash"],
	"N11": [1, 7, 1, 9, 5, 8, "Long stream"],
	"N12": [1, 7, 1, 6, 6, 9, "Evasive"],
	"N13": [2, 8, 1, 8, 4, 7, "Close combat"],
	"N14": [1, 8, 1, 8, 5, 8, "All-rounder"],
	"N15": [1, 6, 1, 7, 7, 9, "Fast start"],
	"N16": [2, 9, 2, 7, 4, 6, "Fortress"],
	"N17": [1, 7, 2, 7, 5, 9, "Hunter"],
	"N18": [1, 9, 1, 6, 5, 9, "Harasser"],
	"N19": [1, 6, 3, 8, 4, 7, "Long starting blast"],
	"N20": [3, 8, 1, 6, 4, 7, "Three starting balloons"],
	"N21": [1, 8, 1, 9, 5, 7, "Patient"],
	"N22": [1, 7, 1, 7, 6, 8, "Early runner"],
	"N23": [2, 8, 1, 6, 5, 9, "Fast attack"],
	"N24": [1, 7, 2, 9, 4, 7, "Explosive"],
	"N25": [1, 9, 1, 8, 5, 7, "Versatile"],
	"N26": [2, 7, 2, 8, 4, 7, "Powerful"],
	"N27": [1, 8, 1, 7, 6, 8, "Nhanh tay"],
	"N28": [1, 6, 2, 7, 5, 9, "Sprinter"],
}

static var CHARS: Array = _all()

static func _all() -> Array:
	var out: Array = BASE.duplicate(true)
	var used := {}
	for c in BASE: used[c.orig] = true
	for id in OrigArt.playable_ids():
		if used.has(id) or ORIG_SKIP.has(id): continue
		out.append({"id": "bv_" + id.to_lower(), "orig": id, "name": "Survivor Boom " + id, "kr": id, "sprite": "", "color": "#ef4444", "deco": "drop",
			"desc": _extra_desc(id), "stats": _extra_stats(id)})
	return out

static func _extra_stats(id: String) -> Dictionary:
	var t: Array = EXTRA_TABLE.get(id, [])
	if t.is_empty(): return EXTRA_STATS
	return {"bombs": t[0], "max_bombs": t[1], "power": t[2], "max_power": t[3], "speed": t[4], "max_speed": t[5]}

static func _extra_desc(id: String) -> String:
	var t: Array = EXTRA_TABLE.get(id, [])
	return t[6] if t.size() > 6 else Lang.t("Original Survivor Boom character")

static func by_id(id: String) -> Dictionary:
	var norm: String = LEGACY_ALIAS.get(id, id)
	for c in CHARS:
		if c.id == norm: return c
	return CHARS[0]
