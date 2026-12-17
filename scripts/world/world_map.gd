class_name WorldMap
extends RefCounted
## Dữ liệu bản đồ lớn: mảng byte phẳng (PackedByteArray) thay cho Array lồng nhau
## → 500×500 = 250.000 ô chỉ tốn ~750 KB, truy cập O(1), sao chép/gửi mạng rẻ.
## Mọi thay đổi ô (hộp vỡ…) đánh dấu chunk "bẩn" để bộ vẽ chỉ vẽ lại đúng chunk đó.

const W := WorldDef.W
const H := WorldDef.H

var seed := 0
var name := ""
var layout := 0                       # 0 = Bản đồ 1 (WorldGen), 1 = Bản đồ 2 (WorldGen2)
var center := Vector2i(250, 235)      # tâm bản đồ (vùng chính khi nối liền, đích đi dạo của máy)
var tiles := PackedByteArray()        # WorldDef.EMPTY / SOLID / BOX / WATER / VOID / BREAKING
var biome := PackedByteArray()        # chỉ số trong WorldDef.biomes(layout)
var floor_kind := PackedByteArray()   # WorldDef.F_*
var spawns := PackedInt32Array()      # các ô thả nhân vật (chỉ số ô)
var landmarks: Array = []             # [{name, c, r}] để hiện trên bản đồ nhỏ
var conveyors := {}                   # ô -> hướng băng chuyền ("right"/"left"/"up"/"down")
var conveyor_style := {}              # ô -> kiểu vẽ (ConveyorArt: image / xmas / village)
var dirty := {}                       # chunk -> true (bộ vẽ đọc rồi xoá)
var changed_cells := PackedInt32Array()   # ô vừa đổi (bản đồ nhỏ cập nhật điểm ảnh)
var stats := {}
var revision := 0                     # tăng mỗi lần khôi phục cả bản đồ → bản đồ nhỏ dựng lại ảnh
var _snap_tiles := PackedByteArray()  # bản chụp lúc vừa sinh (Đại Chiến: tái tạo bản đồ mỗi vòng)

func _init() -> void:
	tiles.resize(W * H)
	biome.resize(W * H)
	floor_kind.resize(W * H)

static func idx(c: int, r: int) -> int: return r * W + c
static func inside(c: int, r: int) -> bool: return c >= 0 and r >= 0 and c < W and r < H

func tile(c: int, r: int) -> int:
	if c < 0 or r < 0 or c >= W or r >= H: return WorldDef.VOID
	return tiles[r * W + c]

func set_tile(c: int, r: int, v: int) -> void:
	var i := r * W + c
	if tiles[i] == v: return
	tiles[i] = v
	dirty[WorldDef.chunk_of(c, r)] = true
	# hộp nằm sát mép chunk có ảnh cao hơn 1 ô → chunk phía trên cũng phải vẽ lại
	if r % WorldDef.CHUNK == 0 and r > 0: dirty[WorldDef.chunk_of(c, r - 1)] = true
	changed_cells.append(i)

## chụp bản đồ lúc vừa sinh (gọi 1 lần) — khôi phục chỉ là chép mảng byte, vài ms
func take_snapshot() -> void:
	_snap_tiles = tiles.duplicate()

## tái tạo bản đồ về đúng lúc mới sinh: hộp, nền đã sụp, sông… Mọi chunk vẽ lại, bản đồ nhỏ dựng lại ảnh
func restore() -> void:
	if _snap_tiles.is_empty(): return
	tiles = _snap_tiles.duplicate()
	for k in WorldDef.CW * WorldDef.CH: dirty[k] = true
	changed_cells = PackedInt32Array()
	revision += 1

## ô đi được (chưa xét bóng/người)
func open(c: int, r: int) -> bool:
	if c < 0 or r < 0 or c >= W or r >= H: return false
	return WorldDef.open(tiles[r * W + c])

func count_tiles() -> Dictionary:
	var n := {}
	for v in tiles: n[v] = n.get(v, 0) + 1
	var s: int = n.get(WorldDef.SOLID, 0)
	var b: int = n.get(WorldDef.BOX, 0)
	return {"solid": s, "box": b, "empty": n.get(WorldDef.EMPTY, 0), "water": n.get(WorldDef.WATER, 0),
		"void": n.get(WorldDef.VOID, 0), "solid_ratio": float(s) / maxf(1.0, s + b)}
