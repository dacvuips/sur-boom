class_name BagItems
## Vật phẩm dùng được của game gốc: đúng 39 món, thứ tự, tên và icon lấy từ bảng trong Survivor Boom.exe
## (tên @0x9b7d60, icon V/Item/* @0x9140c0, mã @0x914160). Mua ở Siêu Thị → VẬT PHẨM,
## kéo lên 8 ô chữ thập (phím 1–8) + ô mở rộng trong Túi Đồ, dùng trong trận.
##
## fx = tác dụng trong trận (engine.use_bag). Game gốc không ghi tác dụng trong file dữ liệu,
## nên tác dụng ở đây là tự đặt theo tên món; fx "" = chưa dùng được trong trận.

## như màn "Thông tin > Vật phẩm > Vật dụng" của game gốc: 8 ô hình chữ thập (phím 1–8)
## + 4 khối góc × 4 ô mở bằng thẻ "Slot mở rộng" (ô 9–24, dùng bằng Ctrl / Alt trong trận)
const BAR_SIZE := 8
const EXT_BLOCKS := 4
const EXT_PER_BLOCK := 4
const ALL_SLOTS := BAR_SIZE + EXT_BLOCKS * EXT_PER_BLOCK
const EXT_PRICE := 2000          # 💧 mỗi thẻ Slot mở rộng (mở 1 khối)
const DEFAULT_BAR := ["needle", "shield", "potion", "", "spring", "dart", "", ""]

## [mã, tên gốc, giá 💧, fx, mô tả]
static var LIST := [
	["dart", "Dart", 160, "dart", "Flies straight ahead (7 tiles) and instantly pops the first water balloon it hits"],
	["needle", "Needle", 150, "escape", "Pop your bubble to escape when trapped"],
	["shield", "Shield", 200, "shield", "Blocks all water streams for 2 seconds"],
	["spring", "Spring", 220, "spring", "Jump 2 tiles forward, over balloons or blocks"],
	["potion", "Potion", 180, "speed", "Run fast for 5 seconds, cures poison"],
	["revive", "Revive", 900, "revive", "Use after your bubble pops: come back at a safe start point"],
	["ginseng", "Ginseng", 300, "escape_safe", "Escape the bubble when trapped + 2s invincibility"],
	["sginseng", "Super Ginseng", 600, "escape_power", "Escape the bubble + 3s invincibility + max blast range"],
	["scanner", "Scanner", 250, "scan", "See items hidden in boxes for 10 seconds"],
	["can", "Canned Fish", 120, "", "Not usable in matches yet"],
	["spanner", "Spanner", 150, "", "Not usable in matches yet"],
	["banana", "Banana Peel", 140, "trap", "Drop a banana peel: opponents who step on it slip for 1.2 seconds"],
	["pin", "Spike Trap", 160, "trap", "Scatter spikes: opponents who step on them are stunned for 1.5 seconds"],
	["trap", "Mousetrap", 200, "trap", "Set a trap: opponents who step on it are caught for 2.5 seconds"],
	["autoshield", "Auto Shield", 350, "auto_shield", "Auto shield: turns on by itself when you are about to be trapped (once)"],
	["cloak", "Cloak", 400, "cloak", "Invisible for 6 seconds, opponents can barely see you"],
	["tshield", "Team Shield", 450, "team_shield", "Shield the whole team for 2 seconds"],
	["glue", "Glue", 180, "trap", "Spread glue: opponents who step on it are stuck for 2 seconds"],
	["drill", "Khoan", 260, "drill", "Drill the box right in front of you"],
	["radar", "Radar", 300, "radar", "See invisible opponents and hidden balloons for 10 seconds"],
	["remote", "Remote Bomb", 380, "remote", "Remote balloons: balloons you place only pop when you press Ctrl"],
	["hbomb", "Hidden Bomb", 320, "hidden_bomb", "Place an invisible balloon opponents cannot see"],
	["oxygen", "Oxygen Tank", 200, "oxygen", "When trapped: 4 more seconds in the bubble waiting for a teammate"],
	["fakehedge", "Fake Hedgehog", 280, "", "Not usable in matches yet"],
	["superhedge", "Super Hedgehog", 500, "", "Not usable in matches yet"],
	["rescuecoin", "Rescue Coin", 280, "escape_safe", "Escape the bubble when trapped + 2s invincibility"],
	["cautoshield", "Double Shield", 400, "auto_shield", "Auto shield turns on when you are about to be trapped (once)"],
	["cneedle", "Double Needle", 200, "escape", "Pop your bubble to escape when trapped"],
	["needleplus", "Needle Plus", 220, "escape_safe", "Escape the bubble when trapped + 2s invincibility"],
	["shieldplus", "Shield Plus", 280, "shield3", "Blocks all water streams for 3 seconds"],
	["needle_e", "Needle +EXP", 180, "escape", "Same as Needle (original +EXP version)"],
	["needle_l", "Needle +Gold", 180, "escape", "Same as Needle (original +Gold version)"],
	["shield_e", "Shield +EXP", 230, "shield", "Same as Shield (original +EXP version)"],
	["shield_l", "Shield +Gold", 230, "shield", "Same as Shield (original +Gold version)"],
	["ginseng_e", "Ginseng +EXP", 330, "escape_safe", "Same as Ginseng (original +EXP version)"],
	["ginseng_l", "Ginseng +Gold", 330, "escape_safe", "Same as Ginseng (original +Gold version)"],
	["rescue_e", "Rescue Coin +EXP", 300, "escape_safe", "Same as Rescue Coin (original +EXP version)"],
	["rescue_l", "Rescue Coin +Gold", 300, "escape_safe", "Same as Rescue Coin (original +Gold version)"],
	["revive_aib", "Arena Revive", 900, "revive", "Same as Revive (original Arena version)"],
]

## thời gian choáng của các loại bẫy
const TRAP_STUN := {"banana": 1.2, "pin": 1.5, "trap": 2.5, "glue": 2.0}

static var _by := {}

static func get_item(key: String) -> Array:
	if _by.is_empty():
		for r in LIST: _by[r[0]] = r
	return _by.get(key, [])

static func fx(key: String) -> String:
	var r := get_item(key)
	return r[3] if not r.is_empty() else ""

static func item_name(key: String) -> String:
	var r := get_item(key)
	return r[1] if not r.is_empty() else key

static func icon_path(key: String) -> String: return "ui/bagitems/%s.png" % key

## mọi ô của hồ sơ (8 ô chính + 16 ô mở rộng); ô thuộc khối chưa mở luôn trống
static func bar_of(profile: Dictionary) -> Array:
	var b: Array = profile.get("bar", DEFAULT_BAR).duplicate()
	b.resize(ALL_SLOTS)
	var open: Array = profile.get("ext_blocks", [])
	for i in ALL_SLOTS:
		if b[i] == null or (b[i] != "" and get_item(String(b[i])).is_empty()): b[i] = ""
		if i >= BAR_SIZE and not open.has(float(block_of(i))) and not open.has(block_of(i)): b[i] = ""
	return b

## ô mở rộng i (>= 8) thuộc khối nào (0 trên-trái, 1 trên-phải, 2 dưới-trái, 3 dưới-phải)
static func block_of(i: int) -> int: return (i - BAR_SIZE) / EXT_PER_BLOCK

static func block_open(profile: Dictionary, b: int) -> bool:
	var open: Array = profile.get("ext_blocks", [])
	return open.has(b) or open.has(float(b))

static func migrate(profile: Dictionary) -> void:
	var st: Dictionary = profile.get("stock", {})
	if st.has("firedart"):
		st["dart"] = int(st.get("dart", 0)) + int(st.firedart); st.erase("firedart")
