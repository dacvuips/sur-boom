extends Control
## Trình tải APK Android = LAUNCHER MỎNG (tools/client/build_launcher_apk.py dựng project riêng chỉ gồm file này,
## màn nền, font, khóa công khai). APK KHÔNG chứa code game: Godot nạp gói lúc đang chạy (load_resource_pack) không
## thay được script đã biên dịch, nên nếu APK có code game thì bản cập nhật sẽ đụng code cũ kẹt trong bộ nhớ.
## File này cố ý KHÔNG có class_name và không dùng script nào của game.
##
## Mỗi lần mở app:
##   1. GET /v1/client/manifest + header X-Manifest-Signature; kiểm chữ ký RSA bằng res://keys/manifest_pub.pem.
##      Sai chữ ký -> không tin (máy chủ / mạng bị can thiệp).
##   2. Kiểm tương thích: min_launcher, phiên bản Godot, settings_hash (project.godot của APK). Lệch -> tải APK mới.
##   3. Gói core (code + màn đăng nhập, vài MB) chưa có -> tải về user://content/ (tải tiếp khi rớt mạng),
##      kiểm sha256 xong mới dùng. Đây là CẬP NHẬT KHÔNG CẦN CÀI LẠI APP: bản mới chỉ là core mới.
##   4. Nạp core rồi mở res://scenes/main.tscn (màn đăng nhập). Gói nội dung còn lại game tự tải sau khi đăng nhập
##      (scripts/net/content.gd).
## Mất mạng nhưng đã có bản cài trước -> vào bằng bản đó.

## Tăng khi sửa launcher theo cách bản game mới phụ thuộc vào (manifest.min_launcher).
const LAUNCHER_VERSION := 1
const SETTING_URL := "bom/network/api_url"
const SETTING_HASH := "bom/launcher/settings_hash"
const PUB_KEY := "res://keys/manifest_pub.pem"
const CONTENT_DIR := "user://content"
const INSTALLED := "user://content/installed.json"
const GAME_SCENE := "res://scenes/main.tscn"
const BG := "res://assets/ui/login/brand_splash.png"   # cùng ảnh khởi động -> liền mạch
const MASCOT := "res://assets/ui/login/brand_icon_fg.png"
const FONT := "res://assets/fonts/Baloo2.ttf"
const FILE_RE := "^core-[a-z0-9_-]{1,58}\\.pck$"
const MAX_TRIES := 6
const CONNECT_TIMEOUT_MS := 15000
const IDLE_TIMEOUT_MS := 30000
const FRAME_BUDGET_MS := 12

var _base := ""
var _status: Label
var _detail: Label
var _pct: Label
var _mascot: TextureRect
var _t := 0.0
var _bar: ProgressBar
var _button: Button
var _action := Callable()
var _total := 0
var _done := 0

func _ready() -> void:
	if not ProjectSettings.has_setting(SETTING_HASH):   # không phải APK launcher (chạy trong project game) -> vào thẳng
		get_tree().change_scene_to_file.call_deferred(GAME_SCENE)
		return
	_base = str(ProjectSettings.get_setting(SETTING_URL, "")).strip_edges().trim_suffix("/")
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--api-url="): _base = a.substr(10).trim_suffix("/")
	DirAccess.make_dir_recursive_absolute(CONTENT_DIR)
	_build_ui()
	for a in OS.get_cmdline_user_args():   # chụp giao diện để kiểm tra: -- --launcher-shot=<ảnh.png>
		if a.begins_with("--launcher-shot="):
			_say("Đang tải dữ liệu khởi động...")
			_total = 7210684; _done = 2884273; _bar.visible = true; _progress()
			await get_tree().create_timer(0.6).timeout
			get_viewport().get_texture().get_image().save_png(a.substr(16))
			get_tree().quit()
			return
	_run()

func _run() -> void:
	_set_button("", Callable())
	_bar.visible = false
	_pct.text = ""
	_detail.text = ""
	_say("Đang kiểm tra phiên bản...")
	var installed := _read_json(INSTALLED)
	var m := await _fetch_manifest()
	if m.is_empty():
		if _core_ok(installed):
			_say("Không kết nối được máy chủ — vào bằng bản đã tải.")
			await get_tree().create_timer(1.0).timeout
			_boot(installed)
		else:
			_fail("Dữ liệu máy chủ không hợp lệ (sai chữ ký).\nHãy tải bản cài mới từ trang chủ." if _bad_sig
				else "Không kết nối được máy chủ.\nKiểm tra mạng rồi thử lại.")
		return
	var bad := _check(m)
	if bad == "outdated":
		_say("Cần cài bản mới của game.")
		var url := str(m.get("apk_url", ""))
		if url.begins_with("https://"): _set_button("Tải bản cài mới", func(): OS.shell_open(url))
		return
	if bad != "":
		_fail("Dữ liệu cập nhật trên máy chủ bị lỗi (%s).\nVui lòng thử lại sau." % bad)
		return
	var core := _core_of(m.packs)
	if not _present(core):
		_total = int(core.size)
		_done = 0
		_bar.visible = true
		DisplayServer.screen_set_keep_on(true)
		_say("Đang tải bản cập nhật..." if _core_ok(installed) else "Đang tải dữ liệu khởi động...")
		var err := await _fetch(core)
		DisplayServer.screen_set_keep_on(false)
		if err != "":
			_fail(err)
			return
	var inst := {"version": int(m.get("version", 0)), "settings_hash": str(m.get("settings_hash", "")), "packs": [core]}
	if not _write_json(INSTALLED, inst):
		_fail("Không ghi được dữ liệu vào máy (bộ nhớ đầy?).")
		return
	_cleanup(str(core.file))
	_boot(inst)

# ---------------------------------------------------------------- manifest

var _bad_sig := false   # kết nối được nhưng chữ ký manifest không khớp (khác lỗi mạng)

func _fetch_manifest() -> Dictionary:
	_bad_sig = false
	if _base == "": return {}
	var req := HTTPRequest.new()
	req.timeout = 10.0
	add_child(req)
	if req.request(_base + "/v1/client/manifest", PackedStringArray(["Cache-Control: no-cache",
			"User-Agent: BomLauncher/%d" % LAUNCHER_VERSION])) != OK:
		req.queue_free()
		return {}
	var r: Array = await req.request_completed
	req.queue_free()
	if int(r[0]) != HTTPRequest.RESULT_SUCCESS or int(r[1]) != 200: return {}
	var body: PackedByteArray = r[3]
	var sig := ""
	for h: String in r[2]:
		if h.to_lower().begins_with("x-manifest-signature:"): sig = h.substr(h.find(":") + 1).strip_edges()
	if not _verify(body, sig):
		push_error("Launcher: chữ ký manifest SAI — bỏ qua dữ liệu máy chủ")
		_bad_sig = true
		return {}
	var d: Variant = JSON.parse_string(body.get_string_from_utf8())
	return d if d is Dictionary else {}

## RSA-SHA256 (PKCS#1 v1.5) bằng khóa công khai đóng trong APK.
func _verify(body: PackedByteArray, sig_b64: String) -> bool:
	if sig_b64 == "" or not FileAccess.file_exists(PUB_KEY): return false
	var key := CryptoKey.new()
	if key.load_from_string(FileAccess.get_file_as_string(PUB_KEY), true) != OK: return false
	var sig := Marshalls.base64_to_raw(sig_b64)
	if sig.is_empty(): return false
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(body)
	return Crypto.new().verify(HashingContext.HASH_SHA256, ctx.finish(), sig, key)

## "" = dùng được; "outdated" = cần APK mới; còn lại = mô tả lỗi
func _check(m: Dictionary) -> String:
	if int(m.get("min_launcher", 1)) > LAUNCHER_VERSION: return "outdated"
	var want := str(m.get("settings_hash", ""))
	if want != "" and want != str(ProjectSettings.get_setting(SETTING_HASH, "")): return "outdated"
	var e := str(m.get("engine", "")).split(".")
	var v := Engine.get_version_info()
	if e.size() < 2 or int(e[0]) != int(v.major) or int(e[1]) != int(v.minor): return "outdated"
	if not m.get("packs") is Array: return "không có gói"
	var core := _core_of(m.packs)
	if core.is_empty(): return "thiếu gói core"
	if RegEx.create_from_string(FILE_RE).search(str(core.get("file", ""))) == null or int(core.get("size", 0)) <= 0 \
			or str(core.get("sha256", "")).length() != 64:
		return "gói core sai định dạng"
	return ""

func _core_of(packs) -> Dictionary:
	if packs is Array:
		for p in packs:
			if p is Dictionary and p.get("name") == "core": return p
	return {}

func _present(p: Dictionary) -> bool:
	var path := CONTENT_DIR.path_join(str(p.file))
	return FileAccess.file_exists(path) and _size(path) == int(p.size)

func _core_ok(inst: Dictionary) -> bool:
	if str(inst.get("settings_hash", "")) not in ["", str(ProjectSettings.get_setting(SETTING_HASH, ""))]: return false
	var core := _core_of(inst.get("packs", []))
	return not core.is_empty() and _present(core)

# ---------------------------------------------------------------- tải core

func _fetch(p: Dictionary) -> String:
	var final_path := CONTENT_DIR.path_join(str(p.file))
	var part := final_path + ".part"
	var err := ""
	for attempt in MAX_TRIES:
		err = await _download(_base + "/client/files/" + str(p.file), part, int(p.size))
		if err == "": break
		if attempt == MAX_TRIES - 1: return err + "\nBấm Thử lại — phần đã tải được giữ nguyên."
		_detail.text = "%s — thử lại lần %d..." % [err, attempt + 1]
		await get_tree().create_timer(2.0 * (attempt + 1)).timeout
	_say("Đang kiểm tra dữ liệu...")
	if await _sha256(part) != str(p.sha256).to_lower():
		DirAccess.remove_absolute(part)
		return "Dữ liệu tải về bị lỗi.\nBấm Thử lại để tải lại."
	if FileAccess.file_exists(final_path): DirAccess.remove_absolute(final_path)
	if DirAccess.rename_absolute(part, final_path) != OK: return "Không ghi được dữ liệu vào máy (bộ nhớ đầy?)."
	return ""

func _download(url: String, part: String, size: int) -> String:
	var tls := url.begins_with("https://")
	var rest := url.substr(8 if tls else 7)
	var slash := rest.find("/")
	var host := rest.substr(0, slash)
	var path := rest.substr(slash)
	var port := 443 if tls else 80
	if host.rfind(":") > 0:
		port = int(host.substr(host.rfind(":") + 1))
		host = host.substr(0, host.rfind(":"))
	var have := _size(part) if FileAccess.file_exists(part) else 0
	if have > size:
		DirAccess.remove_absolute(part)
		have = 0
	_done = have
	if have == size: return ""
	var http := HTTPClient.new()
	http.read_chunk_size = 1 << 18
	if http.connect_to_host(host, port, TLSOptions.client() if tls else null) != OK: return "Không kết nối được máy chủ tải"
	var t0 := Time.get_ticks_msec()
	while http.get_status() in [HTTPClient.STATUS_RESOLVING, HTTPClient.STATUS_CONNECTING]:
		http.poll()
		if Time.get_ticks_msec() - t0 > CONNECT_TIMEOUT_MS: return "Hết thời gian kết nối"
		await get_tree().process_frame
	if http.get_status() != HTTPClient.STATUS_CONNECTED: return "Không kết nối được máy chủ tải"
	var headers := PackedStringArray(["User-Agent: BomLauncher/%d" % LAUNCHER_VERSION])
	if have > 0: headers.append("Range: bytes=%d-" % have)
	if http.request(HTTPClient.METHOD_GET, path, headers) != OK: return "Không gửi được yêu cầu tải"
	t0 = Time.get_ticks_msec()
	while http.get_status() == HTTPClient.STATUS_REQUESTING:
		http.poll()
		if Time.get_ticks_msec() - t0 > CONNECT_TIMEOUT_MS: return "Máy chủ không phản hồi"
		await get_tree().process_frame
	if not http.has_response(): return "Máy chủ không phản hồi"
	var code := http.get_response_code()
	var f: FileAccess
	if code == 206 and have > 0:
		f = FileAccess.open(part, FileAccess.READ_WRITE)
		if f: f.seek_end()
	elif code == 200:
		have = 0
		f = FileAccess.open(part, FileAccess.WRITE)
	elif code == 416:
		DirAccess.remove_absolute(part)
		return "Dữ liệu tải dở không khớp, tải lại"
	else:
		return "Máy chủ báo lỗi %d" % code
	if f == null: return "Không ghi được dữ liệu vào máy (bộ nhớ đầy?)"
	_done = have
	var last := Time.get_ticks_msec()
	var frame_t := last
	while http.get_status() == HTTPClient.STATUS_BODY:
		http.poll()
		if http.get_status() != HTTPClient.STATUS_BODY: break
		var chunk := http.read_response_body_chunk()
		var now := Time.get_ticks_msec()
		if chunk.is_empty():
			if now - last > IDLE_TIMEOUT_MS: break
			_progress()
			await get_tree().process_frame
			frame_t = Time.get_ticks_msec()
			continue
		if have + chunk.size() > size:
			f.close()
			DirAccess.remove_absolute(part)
			return "Dữ liệu tải về sai kích thước"
		f.store_buffer(chunk)
		have += chunk.size()
		_done = have
		last = now
		if now - frame_t > FRAME_BUDGET_MS:
			_progress()
			await get_tree().process_frame
			frame_t = Time.get_ticks_msec()
	f.close()
	http.close()
	_progress()
	return "" if have == size else "Mất kết nối khi đang tải"

func _sha256(path: String) -> String:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null: return ""
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	var n := f.get_length()
	var t := Time.get_ticks_msec()
	while f.get_position() < n:
		ctx.update(f.get_buffer(1 << 20))
		if Time.get_ticks_msec() - t > FRAME_BUDGET_MS:
			await get_tree().process_frame
			t = Time.get_ticks_msec()
	f.close()
	return ctx.finish().hex_encode()

# ---------------------------------------------------------------- vào game

func _boot(inst: Dictionary) -> void:
	_say("Đang vào game...")
	var core := _core_of(inst.get("packs", []))
	var path := CONTENT_DIR.path_join(str(core.get("file", "")))
	if not ProjectSettings.load_resource_pack(path, true):
		DirAccess.remove_absolute(path)
		_fail("Dữ liệu khởi động bị lỗi — bấm Thử lại để tải lại.")
		return
	await get_tree().process_frame
	get_tree().change_scene_to_file.call_deferred(GAME_SCENE)

## xoá core cũ (gói nội dung do game tự dọn)
func _cleanup(keep: String) -> void:
	var d := DirAccess.open(CONTENT_DIR)
	if d == null: return
	for n in d.get_files():
		if n.begins_with("core-") and n.trim_suffix(".part") != keep: d.remove(n)

func _size(path: String) -> int:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null: return 0
	var n := f.get_length()
	f.close()
	return n

func _read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path): return {}
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return d if d is Dictionary else {}

func _write_json(path: String, data: Dictionary) -> bool:
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null: return false
	f.store_string(JSON.stringify(data, "\t"))
	f.close()
	if FileAccess.file_exists(path): DirAccess.remove_absolute(path)
	return DirAccess.rename_absolute(tmp, path) == OK

# ---------------------------------------------------------------- giao diện

func _build_ui() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := TextureRect.new()
	if ResourceLoader.exists(BG): bg.texture = load(BG)
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var shade := TextureRect.new()   # tối dần ở đáy cho chữ dễ đọc
	var g := Gradient.new()
	g.set_color(0, Color(0.016, 0.078, 0.2, 0.0))
	g.set_color(1, Color(0.016, 0.078, 0.2, 0.75))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill_from = Vector2(0, 0); gt.fill_to = Vector2(0, 1)
	shade.texture = gt
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	shade.anchor_top = 0.78; shade.anchor_right = 1; shade.anchor_bottom = 1
	add_child(shade)

	var row := HBoxContainer.new()   # [nhân vật] [chữ + thanh tiến độ]
	row.anchor_left = 0.5; row.anchor_right = 0.5; row.anchor_top = 1; row.anchor_bottom = 1
	row.offset_left = -250; row.offset_right = 410; row.offset_top = -128; row.offset_bottom = -22
	row.add_theme_constant_override("separation", 16)
	row.grow_vertical = Control.GROW_DIRECTION_BEGIN   # hiện nút / chữ 2 dòng: hàng nới lên trên, không tràn khỏi đáy
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(row)
	_mascot = TextureRect.new()
	if ResourceLoader.exists(MASCOT): _mascot.texture = load(MASCOT)
	_mascot.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_mascot.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	# neo đáy giữa, bên trái hàng chữ (không để trong container: _process đổi vị trí để nhân vật nhún)
	_mascot.anchor_left = 0.5; _mascot.anchor_right = 0.5; _mascot.anchor_top = 1; _mascot.anchor_bottom = 1
	_mascot.offset_left = -400; _mascot.offset_right = -256; _mascot.offset_top = -150; _mascot.offset_bottom = -6
	_mascot.pivot_offset = Vector2(72, 72)
	add_child(_mascot)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 6)
	row.add_child(box)
	var head := HBoxContainer.new()
	box.add_child(head)
	_status = _label(20)
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_status)
	_pct = _label(22)
	_pct.autowrap_mode = TextServer.AUTOWRAP_OFF
	_pct.custom_minimum_size = Vector2(64, 0)
	_pct.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_pct.add_theme_color_override("font_color", Color("#ffe066"))
	_pct.add_theme_color_override("font_outline_color", Color("#8a4b00"))
	head.add_child(_pct)
	_bar = ProgressBar.new()
	_bar.custom_minimum_size = Vector2(0, 20)
	_bar.show_percentage = false
	_bar.max_value = 1.0
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color("#38bdf8"); fill.set_corner_radius_all(10)
	fill.border_width_top = 3; fill.border_color = Color("#a5f3fc")
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0.012, 0.086, 0.22, 0.7); back.set_corner_radius_all(10)
	back.set_border_width_all(2); back.border_color = Color(1, 1, 1, 0.85)
	back.shadow_color = Color(0, 0, 0, 0.35); back.shadow_size = 6
	_bar.add_theme_stylebox_override("fill", fill)
	_bar.add_theme_stylebox_override("background", back)
	box.add_child(_bar)
	_detail = _label(15)
	_detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	box.add_child(_detail)
	_button = Button.new()
	_button.custom_minimum_size = Vector2(220, 52)
	_button.add_theme_font_size_override("font_size", 22)
	if ResourceLoader.exists(FONT): _button.add_theme_font_override("font", load(FONT))
	var bs := StyleBoxFlat.new()
	bs.bg_color = Color("#ffe066"); bs.set_corner_radius_all(26); bs.shadow_color = Color("#b7791f"); bs.shadow_offset = Vector2(0, 4); bs.shadow_size = 1
	var bh := bs.duplicate(); bh.bg_color = Color("#fff0a0")
	_button.add_theme_stylebox_override("normal", bs)
	_button.add_theme_stylebox_override("hover", bh)
	_button.add_theme_stylebox_override("pressed", bh)
	_button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	_button.add_theme_color_override("font_color", Color("#08346e"))
	_button.add_theme_color_override("font_hover_color", Color("#08346e"))
	_button.add_theme_color_override("font_pressed_color", Color("#08346e"))
	_button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_button.visible = false
	_button.pressed.connect(func(): if _action.is_valid(): _action.call())
	box.add_child(_button)   # hiện thay thanh tiến độ khi lỗi / cần APK mới
	var ver := _label(13)
	ver.text = "Launcher v%d" % LAUNCHER_VERSION
	ver.modulate.a = 0.6
	ver.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	ver.offset_left = -200; ver.offset_top = -26; ver.offset_right = -10; ver.offset_bottom = -6
	ver.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(ver)

func _process(delta: float) -> void:   # nhân vật bóng nước nhún nhảy
	if _mascot == null: return
	_t += delta
	_mascot.offset_top = -150.0 - sin(_t * 4.5) * 7.0
	_mascot.offset_bottom = _mascot.offset_top + 144.0
	_mascot.rotation = sin(_t * 4.5 + 1.2) * 0.1

func _label(size: int) -> Label:
	var l := Label.new()
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_outline_color", Color("#08346e"))
	l.add_theme_constant_override("outline_size", 6)
	if ResourceLoader.exists(FONT): l.add_theme_font_override("font", load(FONT))
	return l

func _say(t: String) -> void:
	_status.text = t
	print("Launcher: ", t.replace("\n", " "))

func _fail(t: String) -> void:
	_say(t)
	_bar.visible = false
	_set_button("Thử lại", _run)

func _set_button(t: String, a: Callable) -> void:
	_button.text = t
	_button.visible = t != ""
	_action = a

func _progress() -> void:
	if _total <= 0: return
	_bar.value = float(_done) / _total
	_pct.text = "%d%%" % int(100.0 * _done / _total)
	_detail.text = "%.1f / %.1f MB" % [_done / 1048576.0, _total / 1048576.0]
