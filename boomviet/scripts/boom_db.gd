class_name BoomDB
## Nạp và giữ sẵn dữ liệu nhân vật / đồ avatar do tools/build_godot_data.py sinh ra.
## Mỗi thứ chỉ nạp một lần, dùng chung cho mọi nhân vật trên màn hình.

const ROOT := "res://boomviet/data"

static var _chars := {}        # "kind/res/id" -> {data, textures}
static var _items_data := {}   # items.json đã đọc
static var _item_tex := {}     # "res/code" -> Texture2D
static var _index := {}
static var _material: ShaderMaterial

## Material dùng chung cho mọi BoomCharacter (một material = gộp lô vẽ được).
static func material() -> ShaderMaterial:
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = load("res://boomviet/shaders/boom_team.gdshader")
	return _material

static func _read_json(path: String, required := true) -> Variant:
	if not required and not FileAccess.file_exists(path):
		return null
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("BoomDB: không mở được %s" % path)
		return null
	return JSON.parse_string(f.get_as_text())

static func index() -> Dictionary:
	if _index.is_empty():
		var d = _read_json(ROOT + "/index.json", false)   # bản Web / APK trước khi nạp gói nội dung: chưa có file
		_index = d if d is Dictionary else {"chars": [], "avatar": [], "items": []}
	return _index

## kind: "chars" (nhân vật thường) hoặc "avatar" (thân mặc được đồ). res: "sd" / "hd".
## Trả {} nếu không có.
static func character(kind: String, id: String, res: String) -> Dictionary:
	var key := "%s/%s/%s" % [kind, res, id]
	if _chars.has(key):
		return _chars[key]
	var dir := "%s/%s/%s" % [ROOT, res, kind]
	var data = _read_json("%s/%s.json" % [dir, id], false)
	if not (data is Dictionary):
		_chars[key] = {}
		return {}
	var textures: Array[Texture2D] = []
	for p in data.pages:
		textures.append(load("%s/%s" % [dir, p]))
	var entry := {"data": data, "textures": textures}
	_chars[key] = entry
	return entry

static func items() -> Dictionary:
	if _items_data.is_empty():
		var d = _read_json(ROOT + "/items.json")
		_items_data = d if d is Dictionary else {"lay": {}, "items": {}}
	return _items_data

static func item(code: String) -> Dictionary:
	return items().items.get(code, {})

static func item_texture(code: String, res: String) -> Texture2D:
	var key := res + "/" + code
	if not _item_tex.has(key):
		var p := "%s/%s/items/%s.png" % [ROOT, res, code]
		_item_tex[key] = load(p) if ResourceLoader.exists(p) else null
	return _item_tex[key]

## Đồ mặc được cho một nhân vật avatar: mã đồ "A02_..." ứng với nhân vật "C02".
static func items_for(char_id: String) -> PackedStringArray:
	var prefix := "A" + char_id.substr(1, 2) + "_"
	var out := PackedStringArray()
	for code in index().get("items", []):
		if String(code).begins_with(prefix):
			out.append(code)
	return out

## Giải phóng bộ nhớ đệm (vd. khi đổi màn).
static func clear() -> void:
	_chars.clear()
	_item_tex.clear()
