class_name Content
extends Node
## Gói nội dung (ảnh gốc Survivor Boom, âm thanh, ảnh giao diện...) tải SAU KHI ĐĂNG NHẬP.
##
## Bản Web / APK chỉ có gói khởi động (core: code + màn đăng nhập, vài MB). Danh sách gói còn lại của đúng bản code
## này nằm trong res://content_packs.json — tools/build_client_update.py sinh ra lúc đóng gói và đóng vào core, nên
## code và dữ liệu luôn khớp nhau (không phụ thuộc manifest trên server lúc đang chạy). Mỗi gói có sha256: tải xong
## phải khớp mới dùng. Chuỗi tin cậy: manifest (ký RSA, launcher kiểm) -> sha256 của core -> sha256 các gói ở đây.
##
## Tải gói cần token tải gói (Api.pack_token, chỉ cấp sau khi đăng nhập): Caddy hỏi server trước khi phát file.
## APK: gói lưu ở user://content/ (giữ qua các lần mở app; bản mới chỉ tải gói đổi — tên file có mã băm).
## Web: gói nạp từ bộ nhớ (/tmp); bản gốc cất trong Cache Storage của trình duyệt -> F5 / lần sau không tải lại.
## Chạy trong editor / không có content_packs.json: mọi thứ đã có sẵn trong res:// -> sẵn sàng ngay.

signal progress(done: int, total: int, text: String)

const LIST_PATH := "res://content_packs.json"
const NATIVE_DIR := "user://content"
const WEB_DIR := "/tmp/bom_content"
const CONNECT_TIMEOUT_MS := 15000
const IDLE_TIMEOUT_MS := 30000
const MAX_TRIES := 5
const FRAME_BUDGET_MS := 12
const FILE_RE := "^[a-z0-9_-]{1,64}\\.pck$"

static var inst: Content
## true = mọi gói nội dung đã nạp (hoặc không cần nạp)
static var is_ready := false

var _busy := false
var _done := 0
var _total := 0
var _speed := 0.0
var _speed_t0 := 0
var _speed_b0 := 0

static func init(host: Node) -> void:
	if inst != null: return
	inst = Content.new()
	inst.name = "Content"
	host.add_child(inst)
	is_ready = packs().is_empty()

## gói nội dung mà bản code này cần (rỗng = không cần tải gì)
static func packs() -> Array:
	# trong editor (chạy project game) không có gói; project launcher (build/launcher_project) thì chạy như APK
	if OS.has_feature("editor") and not ProjectSettings.has_setting("bom/launcher/settings_hash"): return []
	if not FileAccess.file_exists(LIST_PATH): return []
	var d = JSON.parse_string(FileAccess.get_file_as_string(LIST_PATH))
	return d.get("packs", []) if d is Dictionary else []

## Tải (nếu thiếu) + nạp mọi gói. Trả "" khi xong, hoặc câu lỗi hiển thị được. Gọi lại được (Thử lại).
static func ensure() -> String:
	if is_ready: return ""
	while inst._busy: await inst.get_tree().process_frame
	if is_ready: return ""
	inst._busy = true
	var err: String = await inst._ensure()
	inst._busy = false
	return err

func _dir() -> String:
	return WEB_DIR if OS.has_feature("web") else NATIVE_DIR

func _ensure() -> String:
	var list := packs()
	var re := RegEx.create_from_string(FILE_RE)
	for p in list:
		if not p is Dictionary or re.search(str(p.get("file", ""))) == null or int(p.get("size", 0)) <= 0 \
				or str(p.get("sha256", "")).length() != 64:
			return Lang.t("Game data list is damaged. Please reinstall the game.")
	DirAccess.make_dir_recursive_absolute(_dir())
	var missing: Array = list.filter(func(p): return not _present(p))
	_total = 0
	for p in missing: _total += int(p.size)
	_done = 0
	if not missing.is_empty():
		var tk := await Api.pack_token()
		if not tk.ok: return tk.error
		var token := str(tk.data.get("token", ""))
		DisplayServer.screen_set_keep_on(true)
		_speed_t0 = Time.get_ticks_msec(); _speed_b0 = 0; _speed = 0.0
		for p in missing:
			var e := await _fetch(p, token)
			if e != "":
				DisplayServer.screen_set_keep_on(false)
				return e
		DisplayServer.screen_set_keep_on(false)
	progress.emit(_total, _total, Lang.t("Loading game data..."))
	for p in list:
		var path := _dir().path_join(str(p.file))
		if not ProjectSettings.load_resource_pack(path, false):
			DirAccess.remove_absolute(path)
			return Lang.t("Game data is damaged and will be downloaded again.")
	_cleanup(list)
	_after_mount()
	is_ready = true
	return ""

## gói đã có trên máy: file .pck chỉ xuất hiện sau khi kiểm sha256 (đổi tên từ .part), đủ kích thước là dùng được
func _present(p: Dictionary) -> bool:
	var path := _dir().path_join(str(p.file))
	if not FileAccess.file_exists(path): return false
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null: return false
	var n := f.get_length()
	f.close()
	return n == int(p.size)

## xoá gói của bản cũ không còn dùng (APK — tiết kiệm bộ nhớ máy)
func _cleanup(list: Array) -> void:
	if OS.has_feature("web"):   # bộ nhớ trình duyệt: bỏ gói bản cũ khỏi Cache Storage
		var urls := []
		for p in list: urls.append(_url(str(p.file)))
		JavaScriptBridge.eval("window.__bomPrune && window.__bomPrune(%s)" % JSON.stringify(JSON.stringify(urls)), true)
		return
	var keep := {}
	for p in list: keep[str(p.file)] = true
	var inst_file := NATIVE_DIR.path_join("installed.json")
	if FileAccess.file_exists(inst_file):   # gói core của launcher (không thuộc danh sách này)
		var d = JSON.parse_string(FileAccess.get_file_as_string(inst_file))
		if d is Dictionary:
			for p in d.get("packs", []): keep[str(p.get("file", ""))] = true
	var d := DirAccess.open(NATIVE_DIR)
	if d == null: return
	for n in d.get_files():
		if (n.ends_with(".pck") or n.ends_with(".pck.part")) and not keep.has(n.trim_suffix(".part")) and not n.begins_with("core-"):
			d.remove(n)

## Sau khi nạp gói: xoá bộ nhớ đệm đã đọc lúc CHƯA có dữ liệu (danh sách nhân vật gốc, chỉ mục ảnh...) rồi dựng lại.
static func _after_mount() -> void:
	BoomDB._index = {}
	BoomDB._chars = {}
	BoomDB._items_data = {}
	BoomDB._item_tex = {}
	OrigArt._sets = {}; OrigArt._baked = {}; OrigArt._map_index = {}; OrigArt._outlines = {}
	OrigArt._deco_index = {}; OrigArt._deco_tex = {}; OrigArt._slot_index = {}; OrigArt._slot_tex = {}
	OrigArt._emote_index = {}; OrigArt._emote_tex = {}; OrigArt._pet_index = {}; OrigArt._pet_tex = {}
	OrigArt._blur_index = {}; OrigArt._blur_tex = {}
	OrigArt._deco_icons = []
	OrigArt._slot_icons = null
	OrigArt._emote_icons = null
	OrigArt._shield_tex = null
	CoinIcon._tex = {}
	LevelIcon._tex = null
	Shop._tex = {}
	Lang.apply()   # dựng lại Chars.CHARS (nhân vật gốc đọc từ gói) + danh mục Siêu Thị

# ---------------------------------------------------------------- tải 1 gói

func _url(file: String) -> String:
	return Api.base_url + "/client/files/" + file

func _fetch(p: Dictionary, token: String) -> String:
	var final_path := _dir().path_join(str(p.file))
	var part := final_path + ".part"
	var base := _done
	var err := ""
	for attempt in MAX_TRIES:
		if OS.has_feature("web"):
			err = await _download_web(_url(str(p.file)), part, int(p.size), base, token, str(p.sha256).to_lower())
		else: err = await _download_native(_url(str(p.file)), part, int(p.size), base, token)
		if err == "": break
		if attempt == MAX_TRIES - 1: return err
		progress.emit(_done, _total, "%s — %s" % [err, Lang.t("retrying...")])
		await get_tree().create_timer(2.0 * (attempt + 1)).timeout
	progress.emit(_done, _total, Lang.t("Checking data..."))
	var sha := str(p.sha256).to_lower() if (OS.has_feature("web") and _web_verified) else await _sha256(part)
	if sha != str(p.sha256).to_lower():
		DirAccess.remove_absolute(part)
		_done = base
		return Lang.t("Downloaded data is damaged.")
	if FileAccess.file_exists(final_path): DirAccess.remove_absolute(final_path)
	if DirAccess.rename_absolute(part, final_path) != OK:
		return Lang.t("Can't save game data (storage full?)")
	_done = base + int(p.size)
	return ""

## Web: fetch của trình duyệt (JS) -> kiểm sha256 bằng crypto.subtle -> engine.copyToFS vào /tmp.
## Không dùng HTTPRequest: bản Web của Godot chỉ đọc 1 mẩu mạng (~64 KB) mỗi khung hình -> chỉ vài MB/s.
## Gói tải xong được cất vào Cache Storage của trình duyệt ("bom-packs"): F5 / mở lại trình duyệt lấy ngay từ máy,
## không tải lại (vẫn kiểm sha256). Gói bản cũ bị xoá khỏi đó sau mỗi lần nạp (__bomPrune).
const _JS_FETCH := """
window.__bomDl = window.__bomDl || {};
window.__bomCache = function () {
	if (!('caches' in window) || !window.isSecureContext) return Promise.resolve(null);
	if (navigator.storage && navigator.storage.persist) navigator.storage.persist().catch(() => {});
	return caches.open('bom-packs').catch(() => null);
};
window.__bomHex = async function (buf) {
	if (!(window.crypto && crypto.subtle)) return '';
	const h = new Uint8Array(await crypto.subtle.digest('SHA-256', buf));
	return Array.from(h, b => b.toString(16).padStart(2, '0')).join('');
};
window.__bomFetch = window.__bomFetch || async function (id, url, token, path, sha) {
	const st = window.__bomDl[id] = {loaded: 0, done: false, err: '', code: 0, verified: false, cached: false};
	try {
		const cache = await window.__bomCache();
		if (cache) {   // đã có trên máy (lần trước tải về)
			try {
				const hit = await cache.match(url);
				if (hit) {
					const buf = new Uint8Array(await hit.arrayBuffer());
					if (await window.__bomHex(buf) === sha) {
						st.loaded = buf.length; st.verified = true; st.cached = true; st.code = 200;
						engine.copyToFS(path, buf);
						st.done = true;
						return;
					}
					await cache.delete(url);   // hỏng -> tải lại
				}
			} catch (e) { console.warn('bom cache read', e); }
		}
		const r = await fetch(url, {headers: {Authorization: 'Bearer ' + token}, cache: 'no-store'});
		st.code = r.status;
		if (!r.ok) { st.err = 'http'; st.done = true; return; }
		const reader = r.body.getReader(); const parts = [];
		for (;;) { const c = await reader.read(); if (c.done) break; parts.push(c.value); st.loaded += c.value.length; }
		const buf = new Uint8Array(st.loaded); let o = 0;
		for (const p of parts) { buf.set(p, o); o += p.length; }
		parts.length = 0;
		const hex = await window.__bomHex(buf);
		if (hex) {
			if (hex !== sha) { st.err = 'sha'; st.done = true; return; }
			st.verified = true;
		}
		engine.copyToFS(path, buf);
		if (cache) {   // cất lại cho lần sau (xong rồi mới báo done: F5 ngay sau đó vẫn còn)
			try { await cache.put(url, new Response(buf, {headers: {'Content-Type': 'application/octet-stream'}})); }
			catch (e) { console.warn('bom cache put (hết chỗ?)', e); }
		}
		st.done = true;
	} catch (e) { st.err = String(e); st.done = true; }
};
window.__bomPrune = async function (keepJson) {
	const cache = await window.__bomCache(); if (!cache) return;
	const keep = new Set(JSON.parse(keepJson));
	for (const req of await cache.keys()) if (!keep.has(req.url)) await cache.delete(req);
};
"""
var _web_verified := false
var _web_id := 0

func _download_web(url: String, part: String, size: int, base: int, token: String, sha: String) -> String:
	_web_verified = false
	var ok = JavaScriptBridge.eval("typeof engine === 'object' && typeof engine.copyToFS === 'function'", true)
	if not ok: return await _download_web_http(url, part, size, base, token)
	JavaScriptBridge.eval(_JS_FETCH, true)
	_web_id += 1
	var id := str(_web_id)
	JavaScriptBridge.eval("window.__bomFetch(%s, %s, %s, %s, %s)" % [JSON.stringify(id), JSON.stringify(url),
			JSON.stringify(token), JSON.stringify(ProjectSettings.globalize_path(part)), JSON.stringify(sha)], true)
	while true:
		var st = JavaScriptBridge.eval("JSON.stringify(window.__bomDl[%s] || null)" % JSON.stringify(id), true)
		var d = JSON.parse_string(str(st)) if st != null else null
		if d is Dictionary:
			_done = base + int(d.get("loaded", 0))
			_report()
			if d.get("done", false):
				JavaScriptBridge.eval("delete window.__bomDl[%s]" % JSON.stringify(id), true)
				var code := int(d.get("code", 0))
				if code == 401: return Lang.t("Please log in again")
				if str(d.get("err", "")) == "sha": return Lang.t("Downloaded data is damaged.")
				if code != 200 and code != 0: return Lang.t("Server error %d") % code
				if str(d.get("err", "")) != "": return Lang.t("Connection lost while downloading")
				_web_verified = bool(d.get("verified", false))
				return ""
		await get_tree().process_frame
	return ""

## dự phòng khi trang không có engine.copyToFS (khung HTML lạ): HTTPRequest, chậm hơn
func _download_web_http(url: String, part: String, size: int, base: int, token: String) -> String:
	var req := HTTPRequest.new()
	req.download_file = part
	req.download_chunk_size = 1 << 20
	req.timeout = 0
	add_child(req)
	if req.request(url, PackedStringArray(["Authorization: Bearer " + token])) != OK:
		req.queue_free()
		return Lang.t("Can't connect to the server")
	var res := [-1, 0]   # [result, mã HTTP]; -1 = chưa xong
	req.request_completed.connect(func(r, c, _h, _b): res[0] = r; res[1] = c, CONNECT_ONE_SHOT)
	while res[0] == -1:
		_done = base + maxi(0, req.get_downloaded_bytes())
		_report()
		await get_tree().process_frame
	req.queue_free()
	if res[0] != HTTPRequest.RESULT_SUCCESS: return Lang.t("Connection lost while downloading")
	if res[1] == 401: return Lang.t("Please log in again")
	if res[1] != 200: return Lang.t("Server error %d") % res[1]
	return ""

## APK / máy tính: HTTPClient, tải tiếp từ phần đã có (Range) khi rớt mạng
func _download_native(url: String, part: String, size: int, base: int, token: String) -> String:
	var u := _parse_url(url)
	if u.is_empty(): return Lang.t("Invalid download address")
	var have := _size_of(part)
	if have > size:
		DirAccess.remove_absolute(part)
		have = 0
	_done = base + have
	if have == size: return ""
	var http := HTTPClient.new()
	http.read_chunk_size = 1 << 18
	if http.connect_to_host(u.host, u.port, TLSOptions.client() if u.tls else null) != OK:
		return Lang.t("Can't connect to the server")
	var t0 := Time.get_ticks_msec()
	while http.get_status() in [HTTPClient.STATUS_RESOLVING, HTTPClient.STATUS_CONNECTING]:
		http.poll()
		if Time.get_ticks_msec() - t0 > CONNECT_TIMEOUT_MS: return Lang.t("Connection timed out")
		await get_tree().process_frame
	if http.get_status() != HTTPClient.STATUS_CONNECTED: return Lang.t("Can't connect to the server")
	var headers := PackedStringArray(["Authorization: Bearer " + token, "User-Agent: BomGame"])
	if have > 0: headers.append("Range: bytes=%d-" % have)
	if http.request(HTTPClient.METHOD_GET, u.path, headers) != OK: return Lang.t("Can't connect to the server")
	t0 = Time.get_ticks_msec()
	while http.get_status() == HTTPClient.STATUS_REQUESTING:
		http.poll()
		if Time.get_ticks_msec() - t0 > CONNECT_TIMEOUT_MS: return Lang.t("Server not responding")
		await get_tree().process_frame
	if not http.has_response(): return Lang.t("Server not responding")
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
		return Lang.t("Partial data mismatch, downloading again")
	elif code == 401 or code == 403:
		return Lang.t("Please log in again")
	else:
		return Lang.t("Server error %d") % code
	if f == null: return Lang.t("Can't save game data (storage full?)")
	_done = base + have
	var last := Time.get_ticks_msec()
	var frame_t := last
	while http.get_status() == HTTPClient.STATUS_BODY:
		http.poll()
		if http.get_status() != HTTPClient.STATUS_BODY: break
		var chunk := http.read_response_body_chunk()
		var now := Time.get_ticks_msec()
		if chunk.is_empty():
			if now - last > IDLE_TIMEOUT_MS: break
			_report()
			await get_tree().process_frame
			frame_t = Time.get_ticks_msec()
			continue
		if have + chunk.size() > size:   # máy chủ gửi thừa: không ghi quá kích thước khai báo
			f.close()
			DirAccess.remove_absolute(part)
			return Lang.t("Downloaded data has the wrong size")
		f.store_buffer(chunk)
		if f.get_error() != OK:
			f.close()
			return Lang.t("Can't save game data (storage full?)")
		have += chunk.size()
		_done += chunk.size()
		last = now
		if now - frame_t > FRAME_BUDGET_MS:
			_report()
			await get_tree().process_frame
			frame_t = Time.get_ticks_msec()
	f.close()
	http.close()
	_report()
	if have < size: return Lang.t("Connection lost while downloading")
	return ""

func _sha256(path: String) -> String:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null: return ""
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	var length := f.get_length()
	var t := Time.get_ticks_msec()
	while f.get_position() < length:
		ctx.update(f.get_buffer(1 << 20))
		if Time.get_ticks_msec() - t > FRAME_BUDGET_MS:
			progress.emit(_done, _total, Lang.t("Checking data...") + " %d%%" % int(100.0 * f.get_position() / maxi(1, length)))
			await get_tree().process_frame
			t = Time.get_ticks_msec()
	f.close()
	return ctx.finish().hex_encode()

func _report() -> void:
	var now := Time.get_ticks_msec()
	if now - _speed_t0 >= 1000:
		var bps := (_done - _speed_b0) * 1000.0 / (now - _speed_t0)
		_speed = bps if _speed <= 0.0 else lerpf(_speed, bps, 0.4)
		_speed_t0 = now
		_speed_b0 = _done
	var text := Lang.t("Downloading game data") + "  %s / %s" % [_mb(_done), _mb(_total)]
	if _speed > 0.0:
		text += "  ·  %s/s" % _mb(int(_speed))
	progress.emit(_done, _total, text)

static func _mb(b: int) -> String:
	return "%.1f MB" % (b / 1048576.0)

static func _size_of(path: String) -> int:
	if not FileAccess.file_exists(path): return 0
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null: return 0
	var n := f.get_length()
	f.close()
	return n

static func _parse_url(url: String) -> Dictionary:
	var tls := url.begins_with("https://")
	if not tls and not url.begins_with("http://"): return {}
	var rest := url.substr(8 if tls else 7)
	var slash := rest.find("/")
	var host := rest if slash < 0 else rest.substr(0, slash)
	var path := "/" if slash < 0 else rest.substr(slash)
	var port := 443 if tls else 80
	var colon := host.rfind(":")
	if colon > 0:
		port = int(host.substr(colon + 1))
		host = host.substr(0, colon)
	if host.is_empty() or port <= 0: return {}
	return {"tls": tls, "host": host, "port": port, "path": path}
