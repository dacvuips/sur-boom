class_name SaveData
## Tài khoản + hồ sơ lưu trong thư mục user:// (bản web dùng localStorage).
## Mật khẩu lưu dạng SHA-256 có muối, không lưu mật khẩu gốc.

const ACCOUNTS := "user://accounts.json"
const RECENT := "user://recent.json"
const SETTINGS := "user://settings.json"
## Tài khoản GM (quản trị): mua mọi món trong Siêu Thị miễn phí, không trừ 💧.
## Thêm tên đăng nhập (không phân biệt hoa thường) vào danh sách để cấp quyền.
const GM_ACCOUNTS := ["dacvuip"]

static var test_gm := false   # chỉ dùng cho chế độ --test

static func is_gm(username: String) -> bool:
	if test_gm: return true
	if online():   # có server: quyền GM do server cấp (GM_ACCOUNTS ở server), không tin danh sách trong game
		return bool(_online_acc.get("gm", false)) and username.to_lower() == str(_online_acc.get("username", ""))
	return GM_ACCOUNTS.has(username.to_lower())

# ---------------------------------------------------------------- tài khoản trên server (Api)
## Có địa chỉ server (Api.enabled) thì tài khoản + hồ sơ nằm ở server; không có = chế độ trong máy như cũ (editor).
static var _online_acc := {}       # tài khoản đang đăng nhập (server trả về)
static var _cloud := {}            # bản hồ sơ mới nhất (đã lưu / đang chờ gửi)
static var _cloud_rev := 0
static var _cloud_live: Dictionary # hồ sơ game đang dùng (lobby.profile) — server cắt bớt thì sửa thẳng vào đây
static var _push_wanted := false
static var _pushing := false

static func online() -> bool: return Api.enabled()

static func _from_server(v: Dictionary) -> Dictionary:
	return {"username": str(v.get("username", "")), "nickname": str(v.get("nickname", "")), "character": str(v.get("character", ""))}

## đăng nhập / đăng ký (server hoặc trong máy); trả {ok, error, account}
static func login_async(username: String, password: String, registering: bool) -> Dictionary:
	if not online():
		return register(username, password) if registering else login(username, password)
	var r: Dictionary
	if registering: r = await Api.register(username, password)
	else: r = await Api.login(username, password)
	if not r.ok: return {"ok": false, "error": r.error}
	_online_acc = r.data.get("account", {})
	return await _load_cloud()

## F5 / mở lại app: dùng phiên đã lưu ("Ghi nhớ đăng nhập") -> không cần gõ lại mật khẩu
static func resume_async() -> Dictionary:
	if not online() or not Api.has_saved_session(): return {"ok": false, "error": ""}
	var r := await Api.restore()
	if not r.ok: return {"ok": false, "error": ""}
	var me := await Api.me()
	if not me.ok:
		if me.code != 0 and me.code < 500: Api.clear_session()
		return {"ok": false, "error": ""}
	_online_acc = me.data
	return await _load_cloud()

static func _load_cloud() -> Dictionary:
	var p := await Api.get_profile()
	if not p.ok:
		Api.clear_session()
		return {"ok": false, "error": p.error}
	_cloud = p.data.get("data", {}) if p.data.get("data") is Dictionary else {}
	_cloud_rev = int(p.data.get("rev", 0))
	_cloud_live = {}
	return {"ok": true, "account": _from_server(_online_acc)}

static func set_identity_async(username: String, nickname: String, character: String) -> Dictionary:
	if not online(): return set_identity(username, nickname, character)
	if nickname.length() < 2 or nickname.length() > 16: return {"ok": false, "error": Lang.t("Character name must be 2–16 characters")}
	if Chars.CHARS.filter(func(c): return c.id == character).is_empty(): return {"ok": false, "error": Lang.t("Choose a starting character")}
	var r := await Api.set_identity(nickname, character)
	if not r.ok: return {"ok": false, "error": r.error}
	_online_acc = r.data
	return {"ok": true, "account": _from_server(_online_acc)}

## đăng xuất: gửi nốt hồ sơ đang chờ rồi huỷ phiên ở server
static func logout_async() -> void:
	if not online(): return
	await flush()
	await Api.logout()
	_online_acc = {}; _cloud = {}; _cloud_rev = 0; _cloud_live = {}

## chờ gửi xong hồ sơ đang chờ (trước khi thoát / đăng xuất)
static func flush() -> void:
	while (_push_wanted or _pushing) and Api.inst != null:
		if not _pushing: _push()
		await Api.inst.get_tree().process_frame

## Gửi hồ sơ lên server. Gom nhiều lần lưu sát nhau thành 1 lần gửi; lỗi mạng thì thử lại sau.
static func _push(gather := true) -> void:
	if _pushing or Api.inst == null: return
	_pushing = true
	if gather: await Api.inst.get_tree().create_timer(0.3).timeout   # gom các lần lưu sát nhau (mua nhiều món...)
	var fails := 0
	while _push_wanted and Api.logged_in():
		_push_wanted = false
		var r := await Api.put_profile(_cloud_rev, _cloud.duplicate(true))
		if r.ok:
			fails = 0
			_cloud_rev = int(r.data.get("rev", _cloud_rev + 1))
			if not _push_wanted: _web_pending_clear()
			if r.data.get("clamped", false):   # server cắt bớt (tăng quá nhanh / tự cộng Coin) -> lấy bản của server
				_adopt(r.data.get("data", {}))
		elif r.code == 409:   # máy khác vừa lưu: lấy bản mới nhất của server
			_cloud_rev = int(r.data.get("rev", _cloud_rev))
			_adopt(r.data.get("data", {}))
		elif r.code == 0 or r.code >= 500 or r.code == 429:
			fails += 1
			_push_wanted = true
			await Api.inst.get_tree().create_timer(minf(30.0, 3.0 * fails)).timeout
		else:
			push_warning("[SaveData] lưu hồ sơ bị từ chối: %s" % r.error)
	_pushing = false

static func _adopt(data) -> void:
	if not data is Dictionary: return
	_cloud = (data as Dictionary).duplicate(true)
	if _cloud_live != null and not _cloud_live.is_empty():
		_cloud_live.merge(_cloud, true)
		for k in ["level", "exp", "coins", "wins", "losses", "kills", "rp", "xu", "cash"]:
			if _cloud_live.has(k): _cloud_live[k] = int(_cloud_live[k])

static var TIERS := [[0, "Bronze", "#b45309", "tier_bronze"], [1100, "Silver", "#94a3b8", "tier_silver"], [1250, "Gold", "#eab308", "tier_gold"],
	[1450, "Platinum", "#22d3ee", "tier_platinum"], [1700, "Diamond", "#a78bfa", "tier_diamond"]]

static func _read(path: String, fallback):
	if not FileAccess.file_exists(path): return fallback
	var f := FileAccess.open(path, FileAccess.READ)
	var data = JSON.parse_string(f.get_as_text())
	return data if data != null else fallback

static func _write(path: String, data) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(data, "\t"))

## cài đặt chung (user://settings.json): đọc/ghi từng khoá, giữ nguyên các khoá khác
static func get_setting(key: String, fallback = null):
	return _read(SETTINGS, {}).get(key, fallback)

static func set_setting(key: String, value) -> void:
	var s: Dictionary = _read(SETTINGS, {})
	s[key] = value
	_write(SETTINGS, s)

static func _hash(pw: String, salt: String) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update((salt + ":" + pw).to_utf8_buffer())
	return ctx.finish().hex_encode()

## kiểm tra dữ liệu nhập; trả về chuỗi lỗi hoặc ""
static func validate(username: String, password: String) -> String:
	var re := RegEx.create_from_string("^[a-zA-Z0-9_]{3,20}$")
	if re.search(username) == null: return Lang.t("Account must be 3–20 characters: letters, numbers, _ only")
	if online():   # server: 8–72 ký tự
		if password.length() < 8 or password.length() > 72: return Lang.t("Password must be 8–72 characters")
	elif password.length() < 6: return Lang.t("Password must be at least 6 characters")
	return ""

## trả về {ok, error, account}
## chỉ tạo ID + mật khẩu; biệt danh / nhân vật để trống, chọn sau khi đăng nhập (set_identity)
static func register(username: String, password: String) -> Dictionary:
	var db: Dictionary = _read(ACCOUNTS, {})
	var key := username.to_lower()
	if db.has(key): return {"ok": false, "error": Lang.t("This account already exists!")}
	var salt := "%d-%d" % [randi(), randi()]
	db[key] = {"username": username, "nickname": "", "character": "", "salt": salt,
		"hash": _hash(password, salt), "created": Time.get_unix_time_from_system()}
	_write(ACCOUNTS, db)
	return {"ok": true, "account": _public(db[key])}

static func login(username: String, password: String) -> Dictionary:
	var db: Dictionary = _read(ACCOUNTS, {})
	var a = db.get(username.to_lower())
	if a == null or a.hash != _hash(password, a.salt): return {"ok": false, "error": Lang.t("Wrong account or password!")}
	return {"ok": true, "account": _public(a)}

static func _public(a: Dictionary) -> Dictionary:
	return {"username": a.username, "nickname": a.get("nickname", ""), "character": a.get("character", "")}

## tài khoản chưa chọn biệt danh / nhân vật thì chưa được vào game
static func needs_setup(acc: Dictionary) -> bool:
	return String(acc.get("nickname", "")) == "" or String(acc.get("character", "")) == ""

## lưu biệt danh + nhân vật khởi đầu; trả về {ok, error, account}
static func set_identity(username: String, nickname: String, character: String) -> Dictionary:
	if nickname.length() < 2 or nickname.length() > 16: return {"ok": false, "error": Lang.t("Character name must be 2–16 characters")}
	if Chars.CHARS.filter(func(c): return c.id == character).is_empty(): return {"ok": false, "error": Lang.t("Choose a starting character")}
	var db: Dictionary = _read(ACCOUNTS, {})
	var key := username.to_lower()
	if not db.has(key): return {"ok": false, "error": Lang.t("Wrong account or password!")}
	for k in db:
		if k != key and String(db[k].get("nickname", "")).to_lower() == nickname.to_lower(): return {"ok": false, "error": Lang.t("This character name is taken!")}
	db[key].nickname = nickname
	db[key].character = character
	_write(ACCOUNTS, db)
	return {"ok": true, "account": _public(db[key])}

static func recents() -> Array: return _read(RECENT, [])

static func remember(acc: Dictionary) -> void:
	var list := recents().filter(func(r): return r.username != acc.username)
	list.push_front(acc)
	_write(RECENT, list.slice(0, 4))

static func forget(username: String) -> void:
	_write(RECENT, recents().filter(func(r): return r.username != username))

# ---------------------------------------------------------------- hồ sơ
static func _profile_path(username: String) -> String: return "user://profile_%s.json" % username.to_lower()

static func load_profile(acc: Dictionary) -> Dictionary:
	var p := {"level": 1, "exp": 0, "coins": 500, "wins": 0, "losses": 0, "kills": 0, "rp": 1000, "character": acc.character,
		"xu": 0,   # ví Xu (nhặt khi đánh quái, đổi từ 💧 hoặc Coin)
		"cash": 0,   # Coin: chỉ có khi nạp
		"owned": [], "equip": {}, "stock": {}, "room": {}}
	var saved = _cloud.duplicate(true) if online() else _read(_profile_path(acc.username), {})
	p.merge(saved, true)
	for k in ["level", "exp", "coins", "wins", "losses", "kills", "rp", "xu", "cash"]: p[k] = int(p[k])   # JSON đọc số thành float
	if p.has("xu_b") or p.has("xu_s") or p.has("xu_g"):   # hồ sơ cũ 3 loại xu → gộp theo giá trị
		p.xu += CoinIcon.xu_of(int(p.get("xu_b", 0)), int(p.get("xu_s", 0)), int(p.get("xu_g", 0)))
		for k in ["xu_b", "xu_s", "xu_g"]: p.erase(k)
	BagItems.migrate(p)
	return p

static func save_profile(acc: Dictionary, p: Dictionary) -> void:
	if online():
		_cloud = p.duplicate(true)
		_cloud_live = p
		_push_wanted = true
		_web_pending()
		_push()
		return
	_write(_profile_path(acc.username), p)

## Bản Web: F5 / đóng tab ngay sau khi lưu -> trình duyệt vẫn gửi nốt hồ sơ (fetch keepalive lúc "pagehide").
## Hồ sơ đã gửi xong thì xoá bản chờ. keepalive giới hạn ~64 KB thân yêu cầu.
const _JS_UNLOAD := """
if (!window.__bomUnload) {
	window.__bomUnload = true;
	const send = function () {
		const p = window.__bomPending; if (!p) return;
		window.__bomPending = null;
		try { fetch(p.url, {method: 'PUT', keepalive: true, headers: {'Content-Type': 'application/json',
			'Authorization': 'Bearer ' + p.token}, body: p.body}); } catch (e) {}
	};
	window.addEventListener('pagehide', send);
	document.addEventListener('visibilitychange', function () { if (document.visibilityState === 'hidden') send(); });
}"""

static func _web_pending() -> void:
	if not OS.has_feature("web") or not Api.logged_in(): return
	var body := JSON.stringify({"rev": _cloud_rev, "data": _cloud})
	if body.length() > 60000: return
	JavaScriptBridge.eval(_JS_UNLOAD, true)
	JavaScriptBridge.eval("window.__bomPending = %s" % JSON.stringify(
		{"url": Api.base_url + "/v1/profile", "token": Api._access, "body": body}), true)

static func _web_pending_clear() -> void:
	if OS.has_feature("web"): JavaScriptBridge.eval("window.__bomPending = null", true)

## APK bị đưa xuống nền / web mất focus: gửi ngay, không chờ gom
static func push_now() -> void:
	if online() and _push_wanted and not _pushing: _push(false)

static func tier_of(rp: int) -> Array:
	var t: Array = TIERS[0]
	for x in TIERS:
		if rp >= x[0]: t = x
	return t

## thưởng sau trận (giống bản web): trả về {exp, coins}
static func reward_of(mode_id: String, res: Dictionary, q: Dictionary) -> Dictionary:
	var base: int = {"boss_hunt": 120, "super_cup": 90}.get(mode_id, 60)
	var draw: bool = res.get("draw", false)
	var w: bool = not draw and res.get("winners", []).has(q.team)
	var exp: int = (base if w else (35 if draw else 20)) + q.kills * 8 + q.rescues * 10 + min(20, q.boxes)
	var coins: int = (base * 2 if w else (60 if draw else 30)) + q.kills * 12 + q.rescues * 12
	var pet := Shop.pet_of(q.get("outfit", {}))   # thú cưng dắt theo: cộng thêm % EXP / 💧
	if pet != "":
		var b := Shop.pet_bonus(pet)
		exp += exp * int(b[0]) / 100; coins += coins * int(b[1]) / 100
	return {"exp": exp, "coins": coins}

## đổi 💧 lấy n Xu (một chiều, hệ số CoinIcon.XU_DROPS): không đủ 💧 thì đổi tối đa được. Trả về số Xu nhận được
static func buy_xu(p: Dictionary, n: int) -> int:
	n = clampi(n, 0, int(p.coins) / CoinIcon.XU_DROPS)
	p.coins = int(p.coins) - n * CoinIcon.XU_DROPS
	p.xu = int(p.get("xu", 0)) + n
	return n

## đổi n Coin lấy Xu (một chiều, hệ số CoinIcon.XU_PER_CASH). Trả về số Xu nhận được
static func cash_to_xu(p: Dictionary, n: int) -> int:
	n = clampi(n, 0, int(p.get("cash", 0)))
	p.cash = int(p.get("cash", 0)) - n
	p.xu = int(p.get("xu", 0)) + n * CoinIcon.XU_PER_CASH
	return n * CoinIcon.XU_PER_CASH

## cộng Coin sau khi nạp thành công (chỉ máy chủ thanh toán / GM thử mới được gọi)
static func add_cash(p: Dictionary, n: int) -> void: p.cash = int(p.get("cash", 0)) + maxi(0, n)

## cộng thưởng vào hồ sơ, trả về true nếu lên cấp
static func apply_rewards(p: Dictionary, exp: int, coins: int, won: bool, draw: bool, kills: int) -> bool:
	p.exp += exp; p.coins += coins; p.kills += kills
	if won: p.wins += 1
	elif not draw: p.losses += 1
	var leveled := false
	while p.level < LevelIcon.MAX_LEVEL and p.exp >= p.level * 100:   # tối đa 720 như game gốc
		p.exp -= p.level * 100; p.level += 1; leveled = true
	return leveled
