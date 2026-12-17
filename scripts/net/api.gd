class_name Api
extends Node
## Gọi server tài khoản (repo ../bom-godot-server, account/): đăng ký / đăng nhập / hồ sơ / token tải gói.
## Địa chỉ server (theo thứ tự ưu tiên):
##   1. tham số dòng lệnh  --api-url=http://localhost:8088   (sau dấu --)
##   2. ProjectSettings bom/network/api_url  ("auto" = cùng tên miền với trang web — bản Web)
##      APK: tools/build_launcher_apk.py ghi địa chỉ thật vào project.godot của APK.
## Rỗng = chế độ ngoại tuyến cũ (tài khoản trong máy) — chỉ dùng khi phát triển trong editor.
## Access token chỉ giữ trong RAM. Refresh token: bật "Ghi nhớ đăng nhập" (persist) thì ghi vào user://session.cfg
## (APK: thư mục riêng của app; Web: IndexedDB của trang) -> F5 / mở lại app vào thẳng game, không mất phiên.
## Refresh token đổi mỗi lần dùng (server phát hiện dùng lại = bị lộ -> huỷ cả chuỗi), file được ghi lại mỗi lần đổi.
## Tắt ghi nhớ / đăng xuất / phiên hết hạn -> xoá file.

const SETTING_URL := "bom/network/api_url"
const TIMEOUT := 15.0

static var inst: Api
static var base_url := ""
static var _access := ""
static var _access_until := 0.0     # Time.get_unix_time_from_system()
static var _refresh := ""
static var _refreshing := false
## true = ghi refresh token ra đĩa (người chơi bật "Ghi nhớ đăng nhập")
static var persist := false
const SESSION_FILE := "user://session.cfg"

static func init(host: Node) -> void:
	if inst != null: return
	inst = Api.new()
	inst.name = "Api"
	host.add_child(inst)
	base_url = _resolve_url()
	if base_url != "": print("[Api] máy chủ: ", base_url)

static func _resolve_url() -> String:
	var url := str(ProjectSettings.get_setting_with_override(SETTING_URL)) if ProjectSettings.has_setting(SETTING_URL) else ""   # .web = "auto"
	for a in OS.get_cmdline_user_args() + OS.get_cmdline_args():
		if a.begins_with("--api-url="): url = a.substr("--api-url=".length())
	if url == "auto":
		url = ""
		if OS.has_feature("web"):
			var origin = JavaScriptBridge.eval("location.origin", true)
			url = str(origin) if origin != null else ""
	return url.strip_edges().trim_suffix("/")

## true = tài khoản / hồ sơ ở server
static func enabled() -> bool:
	return base_url != ""

static func logged_in() -> bool:
	return _refresh != ""

static func clear_session() -> void:
	_access = ""; _refresh = ""; _access_until = 0.0
	forget_saved()

static func _set_session(d: Dictionary) -> void:
	_access = str(d.get("access_token", ""))
	_refresh = str(d.get("refresh_token", ""))
	_access_until = Time.get_unix_time_from_system() + float(d.get("expires_in", 60)) - 30.0
	_save_session()

# ---------------------------------------------------------------- giữ phiên qua F5 / mở lại app
static func _save_session() -> void:
	if not persist or _refresh == "": return
	var c := ConfigFile.new()
	c.set_value("s", "server", base_url)
	c.set_value("s", "refresh", _refresh)
	c.save(SESSION_FILE)   # bản Web: đóng file là Godot tự đồng bộ user:// vào IndexedDB

static func forget_saved() -> void:
	if FileAccess.file_exists(SESSION_FILE): DirAccess.remove_absolute(SESSION_FILE)

static func has_saved_session() -> bool:
	if base_url == "" or not FileAccess.file_exists(SESSION_FILE): return false
	var c := ConfigFile.new()
	return c.load(SESSION_FILE) == OK and str(c.get_value("s", "server", "")) == base_url and str(c.get_value("s", "refresh", "")) != ""

## Lấy lại phiên đã lưu (đổi refresh token lấy access token mới). Lỗi mạng: giữ file để lần sau thử lại;
## server từ chối (hết hạn / bị huỷ): xoá file.
static func restore() -> Dictionary:
	if not has_saved_session(): return {"ok": false, "code": 401, "data": {}, "error": ""}
	var c := ConfigFile.new()
	c.load(SESSION_FILE)
	_refresh = str(c.get_value("s", "refresh", ""))
	_access = ""; _access_until = 0.0
	persist = true
	var r := await _do_refresh()   # bị từ chối -> _do_refresh đã xoá file
	if not r.ok: _access = ""; _refresh = ""; _access_until = 0.0   # mất mạng: giữ file, lần sau thử lại
	return r

## Gửi 1 yêu cầu. Trả {ok, code, data, error} — error là câu hiển thị được (đã dịch).
## auth = true: kèm access token, hết hạn thì tự refresh 1 lần.
static func call_api(method: int, path: String, body = null, auth := true) -> Dictionary:
	if inst == null or base_url == "":
		return {"ok": false, "code": 0, "data": {}, "error": Lang.t("No server configured")}
	if auth:
		if _refresh == "": return {"ok": false, "code": 401, "data": {}, "error": Lang.t("Please log in again")}
		if Time.get_unix_time_from_system() >= _access_until:
			var r := await _do_refresh()
			if not r.ok: return r
	var res := await inst._send(method, path, body, _access if auth else "")
	if auth and res.code == 401 and _refresh != "":
		var r := await _do_refresh()
		if not r.ok: return r
		res = await inst._send(method, path, body, _access)
	return res

static func _do_refresh() -> Dictionary:
	# 2 yêu cầu cùng lúc thấy token hết hạn: chỉ 1 cái refresh (refresh token dùng 1 lần — gửi 2 lần bị coi là đánh cắp)
	while _refreshing: await inst.get_tree().process_frame
	if Time.get_unix_time_from_system() < _access_until and _access != "":
		return {"ok": true, "code": 200, "data": {}, "error": ""}
	_refreshing = true
	var res := await inst._send(HTTPClient.METHOD_POST, "/v1/auth/refresh", {"refresh_token": _refresh}, "")
	_refreshing = false
	if res.ok: _set_session(res.data)
	elif not _transient(res.code): clear_session()   # server từ chối (hết hạn / bị huỷ): đăng nhập lại
	return res

## lỗi mạng / server tạm lỗi: giữ phiên để thử lại, không bắt đăng nhập lại
static func _transient(code: int) -> bool:
	return code == 0 or code >= 500 or code == 429

func _send(method: int, path: String, body, bearer: String) -> Dictionary:
	var req := HTTPRequest.new()
	req.timeout = TIMEOUT
	add_child(req)
	var headers := PackedStringArray(["Accept: application/json", "User-Agent: BomGame/%s" % ProjectSettings.get_setting("application/config/version", "1")])
	if bearer != "": headers.append("Authorization: Bearer " + bearer)
	var data := ""
	if body != null:
		headers.append("Content-Type: application/json")
		data = JSON.stringify(body)
	if req.request(base_url + path, headers, method, data) != OK:
		req.queue_free()
		return {"ok": false, "code": 0, "data": {}, "error": Lang.t("Can't connect to the server")}
	var r: Array = await req.request_completed
	req.queue_free()
	var code := int(r[1])
	var parsed = JSON.parse_string((r[3] as PackedByteArray).get_string_from_utf8()) if (r[3] as PackedByteArray).size() > 0 else {}
	var d: Dictionary = parsed if parsed is Dictionary else {}
	if int(r[0]) != HTTPRequest.RESULT_SUCCESS:
		return {"ok": false, "code": 0, "data": {}, "error": Lang.t("Can't connect to the server")}
	if code >= 200 and code < 300:
		return {"ok": true, "code": code, "data": d, "error": ""}
	return {"ok": false, "code": code, "data": d, "error": _message(code, str(d.get("code", "")))}

## mã lỗi của server -> câu hiển thị
static func _message(code: int, err: String) -> String:
	match err:
		"bad_credentials": return Lang.t("Wrong account or password!")
		"username_taken": return Lang.t("This account already exists!")
		"nickname_taken": return Lang.t("This character name is taken!")
		"bad_username": return Lang.t("Account must be 3–20 characters: letters, numbers, _ only")
		"bad_password": return Lang.t("Password must be 8–72 characters")
		"bad_nickname": return Lang.t("Character name must be 2–16 characters")
		"banned": return Lang.t("This account has been locked")
		"rate_limited": return Lang.t("Too many attempts, please wait a few minutes")
		"unauthorized": return Lang.t("Please log in again")
	if code >= 500: return Lang.t("Server error, please try again later")
	return Lang.t("Request failed (%d)") % code

# ---------------------------------------------------------------- API cụ thể

static func register(username: String, password: String) -> Dictionary:
	var r := await call_api(HTTPClient.METHOD_POST, "/v1/auth/register", {"username": username, "password": password}, false)
	if r.ok: _set_session(r.data)
	return r

static func login(username: String, password: String) -> Dictionary:
	var r := await call_api(HTTPClient.METHOD_POST, "/v1/auth/login", {"username": username, "password": password}, false)
	if r.ok: _set_session(r.data)
	return r

static func logout() -> void:
	if _refresh == "": return
	var tok := _refresh
	clear_session()
	await inst._send(HTTPClient.METHOD_POST, "/v1/auth/logout", {"refresh_token": tok}, "")

static func set_identity(nickname: String, character: String) -> Dictionary:
	return await call_api(HTTPClient.METHOD_POST, "/v1/account/identity", {"nickname": nickname, "character": character})

static func me() -> Dictionary:
	return await call_api(HTTPClient.METHOD_GET, "/v1/account/me")

static func get_profile() -> Dictionary:
	return await call_api(HTTPClient.METHOD_GET, "/v1/profile")

static func put_profile(rev: int, data: Dictionary) -> Dictionary:
	return await call_api(HTTPClient.METHOD_PUT, "/v1/profile", {"rev": rev, "data": data})

## token ngắn hạn để tải gói nội dung (Caddy hỏi server trước khi phát gói)
static func pack_token() -> Dictionary:
	return await call_api(HTTPClient.METHOD_POST, "/v1/client/pack-token")
