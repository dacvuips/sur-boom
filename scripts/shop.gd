class_name Shop
## Cửa hàng + túi đồ (chuyển từ js/shop.js): danh mục từ assets/shop, mua bằng 💧, đồ đang mặc lưu trong hồ sơ.
## Phụ kiện (mũ, kính/mặt nạ, cánh, trang phục) là dải 4 hàng × 5–8 cột; hàng 0 = nhìn thẳng.

static var NAMES := {
	"amber": "Amber", "angel": "Angel", "crimson": "Crimson", "cyber": "Tech", "emerald": "Emerald", "forest": "Green Forest",
	"galaxy": "Galaxy", "gold": "Golden", "lava": "Dung Nham", "night": "Shadow", "ocean": "Ocean", "panda": "Panda",
	"phoenix": "Phoenix", "pirate": "Pirate", "sakura": "Cherry Blossom", "samurai": "Samurai", "snow": "Frost", "violet": "Dream Purple",
	"amethyst": "Amethyst", "candy": "Candy", "carnival": "Festival", "sunset": "Sunset", "train": "Train", "volcano": "Volcano",
	"crown": "Crown", "dragon": "Baby Dragon", "duck": "Golden Duck", "heart": "Heart", "kitsune": "Fox", "magma": "Magma",
	"snowman": "Snowman", "star": "Star", "watermelon": "Watermelon",
	"eyepatch_pirate": "Pirate Eyepatch", "glasses_round": "Round Glasses", "goggles_aviator": "Aviator Glasses", "mask_bear": "Bear Mask",
	"mask_cat": "Cat Mask", "mask_kitsune": "Fox Mask", "mask_ninja": "Ninja Scarf", "mask_oni": "Demon Mask", "mask_opera": "Opera Mask",
	"mask_phantom": "Ghost Mask", "monocle_noble": "Noble Glasses", "shades_heart": "Heart Glasses", "shades_pixel": "Pixel Glasses",
	"shades_star": "Star Glasses", "visor_cyber": "Cyber Glasses",
}
const PNG := ["face_glasses_round", "face_mask_bear", "face_shades_heart", "face_shades_star"]
const PREMIUM := ["gold", "galaxy", "phoenix", "angel", "crown", "dragon", "mask_kitsune", "visor_cyber"]
static var SLOTS := [
	## bóng nước: chỉ dùng skin BombDeco của game gốc (bóng tự làm trước đây đã bỏ)
	{"id": "obomb", "name": "Water Balloon", "icon": "shop/tab_balloon.webp", "min": 200, "max": 9800, "step": 50, "group": "costume"},
	# đồ trang trí nhân vật gốc (deco, 1.515 món) — nhóm "Trang Phục" của cửa hàng gốc; mặc được cho mọi nhân vật
	{"id": "dhead", "name": "Hats & Hair", "icon": "shop/tab_hat.webp", "deco": true, "min": 600, "max": 9800, "step": 100, "group": "costume"},
	{"id": "dtop", "name": "On Head", "icon": "shop/tab_hat.webp", "deco": true, "min": 800, "max": 8800, "step": 100, "group": "costume"},
	{"id": "dbody", "name": "Shirts", "icon": "shop/tab_skin.webp", "deco": true, "min": 800, "max": 9800, "step": 100, "group": "costume"},
	{"id": "dback", "name": "Wings & Wearables", "icon": "shop/tab_wing.webp", "deco": true, "min": 1200, "max": 12800, "step": 100, "group": "costume"},
	{"id": "dfx", "name": "Effects", "icon": "shop/tab_item.webp", "deco": true, "min": 1000, "max": 12000, "step": 100, "group": "costume"},
	{"id": "wing", "name": "Custom Wings", "group": "other", "icon": "shop/tab_wing.webp", "min": 1200, "max": 12800, "step": 100,
		"ids": "amber crimson cyber emerald gold lava night ocean phoenix sakura snow violet"},
	{"id": "bg", "name": "Backgrounds", "group": "other", "icon": "shop/tab_bg.webp", "min": 500, "max": 8500, "step": 100,
		"ids": "amethyst angel candy carnival crimson cyber emerald galaxy gold night ocean panda phoenix pirate sakura samurai snow sunset train volcano"},
	# đồ gốc Survivor Boom (1.958 món): mỗi món vừa đúng một nhân vật, ghép vào thân theo luật lớp của game gốc
	{"id": "ohair", "group": "avatar", "name": "Hair & Hats", "icon": "shop/tab_hat.webp", "types": ["40", "41"], "min": 300, "max": 4800, "step": 50},
	{"id": "otop", "group": "avatar", "name": "Shirts", "icon": "shop/tab_skin.webp", "types": ["20", "21"], "min": 300, "max": 4800, "step": 50},
	{"id": "oset", "group": "avatar", "name": "Outfits", "icon": "shop/tab_skin.webp", "types": ["22"], "min": 3000, "max": 9800, "step": 100},
	{"id": "oface", "group": "avatar", "name": "Faces", "icon": "shop/tab_face.webp", "types": ["10"], "min": 200, "max": 3800, "step": 50},
	{"id": "oglass", "group": "avatar", "name": "Glasses", "icon": "shop/tab_face.webp", "types": ["50"], "min": 500, "max": 3500, "step": 50},
	{"id": "odeco", "group": "avatar", "name": "Decor", "icon": "shop/tab_hat.webp", "types": ["60"], "min": 800, "max": 4500, "step": 50},
	{"id": "oback", "group": "avatar", "name": "Back", "icon": "shop/tab_wing.webp", "types": ["30"], "min": 2000, "max": 8800, "step": 100},
	# thú cưng gốc (Pet001…Pet094): đi theo chủ trong trận, cộng thêm % EXP / 💧 sau trận
	{"id": "pet", "name": "Pets", "group": "character", "icon": "shop/tab_item.webp", "min": 3000, "max": 30000, "step": 500},
	# biểu cảm gốc (Emotion/*): 8 biểu cảm cơ bản miễn phí (Emotes.LIST), còn lại bán ở đây; món đang dùng = phím 9
	{"id": "emote", "name": "Emotes", "group": "character", "icon": "shop/tab_item.webp", "min": 1000, "max": 15000, "step": 500},
	# vệt chạy gốc (Blur/*): hạt rơi lại sau lưng khi chạy
	{"id": "blur", "name": "Run Trails", "group": "character", "icon": "shop/tab_item.webp", "min": 1500, "max": 20000, "step": 500},
	# trang trí ô người chơi trong phòng chờ (Slot/*), nhóm "slot" của Siêu Thị gốc
	{"id": "sbg", "name": "Slot Backgrounds", "group": "slot", "icon": "shop/tab_bg.webp", "min": 800, "max": 12000, "step": 100},
	{"id": "sprop", "name": "Slot Decor", "group": "slot", "icon": "shop/tab_item.webp", "min": 600, "max": 9000, "step": 100},
	{"id": "sfx", "name": "Slot Effects", "group": "slot", "icon": "shop/tab_item.webp", "min": 1000, "max": 14000, "step": 100},
	{"id": "slvl", "name": "Level Badges", "group": "slot", "icon": "shop/tab_item.webp", "min": 600, "max": 9000, "step": 100},
	{"id": "sname", "name": "Name Frames", "group": "slot", "icon": "shop/tab_item.webp", "min": 500, "max": 8000, "step": 100},
	{"id": "slad", "name": "Rank Frames", "group": "slot", "icon": "shop/tab_item.webp", "min": 1500, "max": 15000, "step": 500},
	{"id": "sfan", "name": "Fireworks", "group": "slot", "icon": "shop/tab_item.webp", "min": 2000, "max": 20000, "step": 500},
	{"id": "item", "name": "Usable Items", "group": "item", "icon": "shop/tab_item.webp"},
]
## vật phẩm dùng được: 39 món gốc (BagItems), mua theo số lượng → profile.stock[mã]
static func _consumables() -> Array:
	var out := []
	for r in BagItems.LIST:
		out.append({"id": "item_" + r[0], "slot": "item", "key": r[0], "name": r[1], "desc": r[4], "src": BagItems.icon_path(r[0]), "price": r[2]})
	return out
const DIR_ROW := {"down": 0, "left": 1, "right": 2, "up": 3}

static var _catalog: Array = []
static var _by_id := {}
static var _tex := {}

static func catalog() -> Array:
	if _catalog.is_empty():
		for s in SLOTS:
			if not s.has("ids"): continue
			# thứ tự trong mục = thứ tự giá: bóng đánh số → món thường → món cao cấp
			var named: Array = Array(String(s.ids).split(" "))
			var keys: Array = []
			keys.append_array(named.filter(func(k): return not PREMIUM.has(k)))
			keys.append_array(named.filter(func(k): return PREMIUM.has(k)))
			var n := keys.size()
			var last := 0
			for i in n:
				var k: String = keys[i]
				var file := "%s_%s" % [s.id, k]
				var nm: String = NAMES.get(k, ("#" + k) if k.is_valid_int() else k)
				# giá tăng dần theo đường cong nhẹ (món sau đắt hơn món trước ít nhất một bậc)
				var t: float = float(i) / maxi(1, n - 1)
				var step: int = s.step
				var price: int = int(round((s.min + (s.max - s.min) * pow(t, 1.3)) / step)) * step
				price = max(price, last + step) if i > 0 else price
				last = price
				_catalog.append({"id": file, "slot": s.id, "key": k, "name": (nm if s.id == "face" else s.name + " " + nm),
					"src": "shop/%s.%s" % [file, "png" if PNG.has(file) else "webp"], "price": price})
		_add_orig_bombs()
		_add_deco()
		_add_pets()
		_add_blurs()
		_add_emotes()
		_add_slot_decos()
		_add_orig_wear()
		_catalog.append_array(_consumables())
		for it in _catalog: _by_id[it.id] = it
	return _catalog

const ORIG_SLOT_IDS := ["ohair", "otop", "oset", "oface", "oglass", "odeco", "oback"]

## đồ gốc Survivor Boom: mã "A08_21_0005" (A + số nhân vật _ loại _ số) → mục theo loại, giá tăng theo số thứ tự trong mục
static func _add_orig_wear() -> void:
	var codes: Array = BoomDB.items().items.keys()
	codes.sort()
	for s in SLOTS:
		if not s.has("types"): continue
		var list := codes.filter(func(c): return s.types.has(String(BoomDB.item(c).type)))
		var n := list.size()
		for i in n:
			var code: String = list[i]
			var cid := OrigArt.item_char(code)
			var t: float = float(i) / maxi(1, n - 1)
			var price: int = int(round((s.min + (s.max - s.min) * pow(t, 1.2)) / s.step)) * s.step
			_catalog.append({"id": code, "slot": s.id, "key": code, "char": cid,
				"name": "%s #%s · %s" % [s.name, code.substr(7), char_name(cid)], "src": "", "price": price})

## đồ trang trí gốc (deco): mã A/B/D/E/G + số → mục dhead/dtop/dbody/dback/dfx; giá tăng theo số thứ tự trong mục
static func _add_deco() -> void:
	var codes: Array = OrigArt.deco_index().keys()
	codes.sort()
	for s in SLOTS:
		if not s.get("deco", false): continue
		var list := codes.filter(func(c): return OrigArt.deco(c).cat == s.id)
		var n := list.size()
		for i in n:
			var code: String = list[i]
			var t: float = float(i) / maxi(1, n - 1)
			var price: int = int(round((s.min + (s.max - s.min) * pow(t, 1.3)) / s.step)) * s.step
			_catalog.append({"id": "deco_" + code, "slot": s.id, "key": code, "name": "%s #%s" % [s.name, code], "src": "", "price": price})

## thú cưng gốc: giá tăng theo số thứ tự, mỗi con một mức thưởng thêm
static func _add_pets() -> void:
	var s: Dictionary = SLOTS.filter(func(x): return x.id == "pet")[0]
	var ids: Array = OrigArt.pet_index().keys()
	ids.sort()
	var n := ids.size()
	for i in n:
		var pid: String = ids[i]
		var t: float = float(i) / maxi(1, n - 1)
		var price: int = int(round((s.min + (s.max - s.min) * pow(t, 1.2)) / s.step)) * s.step
		var b := pet_bonus(pid)
		_catalog.append({"id": "pet_" + pid, "slot": "pet", "key": pid, "name": Lang.t("Pet #") + pid.trim_prefix("Pet"), "src": "", "price": price,
			"desc": Lang.t("Follows you in matches · after-match bonus +%d%% EXP, +%d%% 💧") % [b[0], b[1]]})

## vệt chạy gốc: tên theo bộ hạt, giá tăng dần theo thứ tự
static func _add_blurs() -> void:
	var s: Dictionary = SLOTS.filter(func(x): return x.id == "blur")[0]
	var ids: Array = OrigArt.blur_index().keys()
	ids.sort()
	var n := ids.size()
	for i in n:
		var bid: String = ids[i]
		var t: float = float(i) / maxi(1, n - 1)
		var price: int = int(round((s.min + (s.max - s.min) * t) / s.step)) * s.step
		_catalog.append({"id": "blur_" + bid, "slot": "blur", "key": bid, "name": Lang.t("Trail ") + bid.trim_prefix("Blur_").replace("_", " "), "src": "", "price": price,
			"desc": Lang.t("Particle trail left behind while running")})

## biểu cảm gốc (trừ 8 món cơ bản miễn phí): giá tăng theo mã
static func _add_emotes() -> void:
	var s: Dictionary = SLOTS.filter(func(x): return x.id == "emote")[0]
	var base := Emotes.LIST.map(func(e): return e.id)
	var codes: Array = OrigArt.emote_index().get("icons", {}).keys().filter(func(c): return not base.has(c))
	codes.sort()
	var n := codes.size()
	for i in n:
		var code: String = codes[i]
		var t: float = float(i) / maxi(1, n - 1)
		var price: int = int(round((s.min + (s.max - s.min) * t) / s.step)) * s.step
		_catalog.append({"id": "emote_" + code, "slot": "emote", "key": code, "name": Lang.t("Emote ") + code, "src": "", "price": price,
			"desc": Lang.t("Press key 9 or the ★ button in a match to perform") + (Lang.t(" · with sound") if OrigArt.emote_has_sound(code) else "")})

const SLOT_DECO := ["sbg", "sprop", "sfx", "slvl", "sname", "slad", "sfan"]

## trang trí ô gốc: mỗi món một ảnh Slot/*, giá tăng theo thứ tự trong nhóm
static func _add_slot_decos() -> void:
	var by := {}
	for n in OrigArt.slot_index().get("items", {}):
		var c: String = OrigArt.slot_item(n).cat
		if not by.has(c): by[c] = []
		by[c].append(n)
	for s in SLOTS:
		if not by.has(s.id): continue
		var l: Array = by[s.id]
		l.sort()
		for i in l.size():
			var t: float = float(i) / maxi(1, l.size() - 1)
			var price: int = int(round((s.min + (s.max - s.min) * t) / s.step)) * s.step
			var nm: String = l[i]
			_catalog.append({"id": "slot_" + nm, "slot": s.id, "key": nm, "name": "%s #%s" % [s.name, nm.get_slice("_", nm.get_slice_count("_") - 1).trim_prefix("C").trim_prefix("A").trim_prefix("Fanfare")],
				"src": "", "price": price, "desc": Lang.t("Decorate your slot in the room")})

## {mục: tên ảnh Slot/*} của các món trang trí ô đang dùng
static func slot_decos(eq) -> Dictionary:
	var out := {}
	if not (eq is Dictionary): return out
	for c in SLOT_DECO:
		var it := item(eq.get(c))
		if not it.is_empty(): out[c] = String(it.key)
	return out

## mã biểu cảm đang dùng (phím 9), "" nếu không có
static func emote_of(eq) -> String:
	if not (eq is Dictionary): return ""
	var it := item(eq.get("emote"))
	return String(it.key) if not it.is_empty() else ""

## mã vệt chạy đang dùng trong bộ đồ, "" nếu không có
static func blur_of(eq) -> String:
	if not (eq is Dictionary): return ""
	var it := item(eq.get("blur"))
	return String(it.key) if not it.is_empty() else ""

## [% EXP, % 💧] thưởng thêm của thú cưng (game gốc do máy chủ quy định; ở đây 5–20% cố định theo số)
static func pet_bonus(pid: String) -> Array:
	var n := int(pid.trim_prefix("Pet"))
	return [5 + (n * 7) % 16, 5 + (n * 11) % 16]

## mã thú cưng đang dắt theo trong bộ đồ, "" nếu không có
static func pet_of(eq) -> String:
	if not (eq is Dictionary): return ""
	var it := item(eq.get("pet"))
	return String(it.key) if not it.is_empty() else ""

## mã deco đang mặc (mỗi mục một món) để vẽ lên nhân vật
static func deco_items(eq) -> Array:
	var out := []
	if not (eq is Dictionary): return out
	for sid in OrigArt.DECO_SLOTS:
		var it := item(eq.get(sid))
		if not it.is_empty(): out.append(it.key)
	return out

## tên nhân vật trong game ứng với mã gốc (C08 → Marid…)
static func char_name(cid: String) -> String:
	for c in Chars.CHARS:
		if c.get("orig", "") == cid: return c.name
	return cid

## khoá lưu trong equip: đồ gốc lưu riêng theo nhân vật ("otop@C08") để mỗi nhân vật có bộ đồ riêng
static func equip_key(it: Dictionary) -> String:
	return "%s@%s" % [it.slot, it.char] if it.has("char") else String(it.slot)

static func is_equipped(eq: Dictionary, it: Dictionary) -> bool:
	return not it.is_empty() and eq.get(equip_key(it)) == it.id

## mã đồ gốc đang mặc cho nhân vật gốc oid
static func orig_items(eq, oid: String) -> Array:
	var out := []
	if not (eq is Dictionary) or oid == "": return out
	for sid in ORIG_SLOT_IDS:
		var c = eq.get("%s@%s" % [sid, oid])
		if c != null and not BoomDB.item(c).is_empty(): out.append(c)
	return out

## 1.017 skin bóng của game gốc (BombDeco) → mục "Water Balloon"; giá tăng dần theo số thứ tự
static func _add_orig_bombs() -> void:
	var s: Dictionary = SLOTS.filter(func(x): return x.id == "obomb")[0]
	var keys: Array = OrigArt.bomb_skins()
	keys.sort()
	var n := keys.size()
	for i in n:
		var k: String = keys[i]
		var t: float = float(i) / maxi(1, n - 1)
		var price: int = int(round((s.min + (s.max - s.min) * pow(t, 1.3)) / s.step)) * s.step
		_catalog.append({"id": "obomb_" + k, "slot": "obomb", "key": k, "name": Lang.t("Water Balloon #") + k.trim_prefix("Bomb"), "src": "", "price": price})

## skin BombDeco đang dùng của bộ đồ (outfit), "" nếu không có
static func orig_bomb_key(outfit) -> String:
	if not (outfit is Dictionary): return ""
	var it := item(outfit.get("obomb"))
	return String(it.get("key", "")) if not it.is_empty() else ""

static func item(id) -> Dictionary:
	catalog()
	return _by_id.get(id, {}) if id != null else {}

static func tex(path: String) -> Texture2D:
	if not _tex.has(path):
		var p := "res://assets/" + path
		_tex[path] = load(p) if ResourceLoader.exists(p) else null
	return _tex[path]

## mua: trả về chuỗi lỗi hoặc ""
## gm = true: tài khoản GM mua miễn phí (không kiểm tra, không trừ 💧)
static func buy(p: Dictionary, id: String, gm := false) -> String:
	var it := item(id)
	if it.is_empty(): return Lang.t("Item not found")
	if it.slot != "item" and p.owned.has(id): return Lang.t("You already own this item")
	if not gm:
		if p.coins < it.price: return Lang.t("Not enough 💧 (need %s)") % fmt_num(it.price)
		p.coins -= it.price
	if it.slot == "item": p.stock[it.key] = int(p.stock.get(it.key, 0)) + 1
	else:
		p.owned.append(id)
		p.equip[equip_key(it)] = id   # mua xong mặc luôn
	return ""

static func toggle_equip(p: Dictionary, id: String) -> void:
	var it := item(id)
	if it.is_empty() or it.slot == "item" or not p.owned.has(id): return
	var k := equip_key(it)
	p.equip[k] = null if p.equip.get(k) == id else id

## máy mặc ngẫu nhiên cho trận đấu thêm màu sắc (char_id: mặc thêm đồ gốc hợp nhân vật đó)
static func random_outfit(char_id := "") -> Dictionary:
	var out := {}
	var oid: String = Chars.by_id(char_id).get("orig", "") if char_id != "" else ""
	for e in [["obomb", 60], ["pet", 30], ["blur", 30], ["emote", 40], ["sbg", 45], ["sprop", 25], ["sfx", 20], ["slvl", 30], ["sname", 35], ["slad", 15], ["sfan", 20], ["dback", 30], ["dhead", 15], ["dfx", 10], ["ohair", 70], ["otop", 70], ["oface", 30], ["oglass", 25], ["odeco", 25], ["oback", 30]]:
		if randi() % 100 < e[1]:
			var l := catalog().filter(func(i): return i.slot == e[0] and (not i.has("char") or i.char == oid))
			if l.is_empty(): continue
			var it: Dictionary = l[randi() % l.size()]
			out[equip_key(it)] = it.id
	return out

static func fmt_num(n: int) -> String:
	var s := str(abs(n))
	var out := ""
	while s.length() > 3:
		out = "." + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + s + out

## vẽ một lớp phụ kiện quanh nhân vật (toạ độ cục bộ CharArt: mắt ở y = 0)
static func draw_accessory(ci: CanvasItem, xf: Transform2D, id, now: float, dir := "down", alpha := 1.0, dh := 44.0) -> void:
	if id == null: return
	var it := item(id)
	if it.is_empty() or it.slot == "item": return
	var sheet := tex(it.src)
	if sheet == null: return
	var cols: int = max(1, roundi(sheet.get_width() / 117.0))
	var cw := sheet.get_width() / float(cols)
	var ch := sheet.get_height() / 4.0
	var row: int = DIR_ROW.get(dir, 0)
	var sx := (int(now / 140) % cols) * cw
	var k := dh / maxf(1.0, ch)
	var top_y := -dh + 27.0 if dh >= 55.0 else -dh * 0.52
	var mul := 1.5 if it.slot == "wing" else (1.12 if it.slot == "skin" else 1.0)
	var w_acc := cw * k * mul
	var h_acc := dh * mul
	var y_acc := top_y - dh * (mul - 1.0) * 0.5
	ci.draw_set_transform_matrix(xf)
	ci.draw_texture_rect_region(sheet, Rect2(-w_acc * 0.5, y_acc, w_acc, h_acc), Rect2(sx, row * ch, cw, ch), Color(1, 1, 1, alpha))

## bóng nước trang trí: dải 4 khung 64×64
static func balloon_tex(id) -> Texture2D:
	var it := item(id)
	return tex(it.src) if not it.is_empty() else null

## phông nền: dải 16 khung 400×500 → [ảnh, vùng khung]
static func bg_frame(id, now: float):
	var it := item(id)
	if it.is_empty(): return null
	var s := tex(it.src)
	if s == null: return null
	var n: int = max(1, roundi(s.get_width() / 400.0))
	var w = s.get_width() / float(n)
	return [s, Rect2((int(now / 120) % n) * w, 0, w, s.get_height())]
