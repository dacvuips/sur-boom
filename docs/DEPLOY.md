# Máy chủ, đóng gói, phát hành (Web + APK)

Repo máy chủ: `E:\bom-godot-server` (Go + Postgres + Caddy, Docker Swarm). Vận hành VPS: `bom-godot-server/deploy/README.md`.

## Kiến trúc

```
Trình duyệt / APK ──HTTPS──▶ Caddy (80/443, TLS tự động, giới hạn body, header bảo mật)
                               ├─ /v1/*            ▶ account (Go): đăng ký/đăng nhập, hồ sơ, manifest, token tải gói
                               ├─ /client/files/*  ▶ file .pck  (core: công khai; gói khác: forward_auth hỏi account
                               │                                 "token tải gói hợp lệ?" rồi mới phát, hỗ trợ Range)
                               ├─ /download/*      ▶ APK launcher
                               ├─ /internal/*      ▶ 404 (chỉ Caddy gọi nội bộ)
                               └─ còn lại          ▶ web (nginx): trang giới thiệu / , bản Web /play/
account ──mạng nội bộ mã hóa──▶ Postgres (không mở cổng ra ngoài)
```

- **Mật khẩu**: argon2id + pepper (khóa bí mật trên máy chủ). Lộ CSDL vẫn không dò ngược được mật khẩu nếu không có pepper.
- **Token**: JWT Ed25519. `access` 15 phút (gọi API), `refresh` 30 ngày, xoay vòng mỗi lần dùng. Nếu refresh token cũ
  bị dùng lại (dấu hiệu bị đánh cắp), máy chủ thu hồi mọi phiên của tài khoản. Token `pack` 2 giờ chỉ dùng để tải gói.
  Mỗi loại token có `aud` riêng nên không dùng thay nhau được.
- **Giới hạn tần suất**: theo IP, theo tên đăng nhập (chống dò mật khẩu), theo tài khoản (lưu hồ sơ).
- **Hồ sơ lưu trên máy chủ** (`profiles`, có `rev` chống ghi đè). Máy chủ chặn gian lận (`account/guard.go`):
  - xu, EXP, cấp, trận thắng… chỉ được tăng theo tốc độ hợp lý với thời gian đã trôi qua;
  - **cash (tiền nạp) không bao giờ được client tăng**;
  - mọi lần sửa đều ghi vào `profile_violations` để xem lại.
  - Tài khoản GM (`GM_ACCOUNTS`) được bỏ qua các kiểm tra này.

## Gói tải: chỉ tải đủ để hiện màn đăng nhập

| Gói | Nội dung | Ai tải được |
|---|---|---|
| `core` | toàn bộ code (`scripts/`, `scenes/`), màn đăng nhập/sảnh (`assets/ui/login`, `assets/ui/lobby`), font, nhạc đăng nhập, `content_packs.json` | công khai |
| `ui`, `audio`, `art_hd`, `art_slot`, `art_deco`, `art_emote`, `art_sd`, `art_misc` | ảnh giao diện còn lại, âm thanh, ảnh gốc Survivor Boom (~600 MB) | cần token tải gói, tức là **phải đăng nhập** |

Quy tắc chia gói nằm trong `tools/client/common.py`. `export_presets.cfg` do script sinh ra; đừng sửa tay.

Luồng chạy:

- **Web** (`/play/`): `index.pck` chính là core, nên màn đăng nhập hiện ngay.
  - Sau khi đăng nhập, `scripts/net/content.gd` lấy token tải gói rồi tải từng gói bằng `fetch` của trình duyệt (JS).
  - Mỗi gói được kiểm sha256 bằng `crypto.subtle`, ghi vào `/tmp` bằng `engine.copyToFS`, rồi nạp.
  - Không dùng HTTPRequest: bản Web của Godot chỉ đọc một mẩu mạng mỗi khung hình, khoảng 1 MB/s. Cách mới đo được
    khoảng 60 MB/s trên máy.
  - Lần sau trình duyệt dùng lại cache HTTP, vì tên file chứa mã băm nên được cache vĩnh viễn.
  - **Giới hạn**: gói nằm trong RAM của tab, khoảng 730 MB JS heap sau khi tải đủ. Máy yếu hoặc điện thoại có thể
    thiếu bộ nhớ. Hướng xử lý về sau: chỉ nạp gói cần cho màn đang chơi, hoặc giảm ảnh HD cho bản Web.
- **Popup tải**: sau khi đăng nhập, nếu còn thiếu gói thì hiện hộp thoại "Đang tải dữ liệu game" gồm thanh tiến độ,
  MB đã tải / tổng, tốc độ và %. Lỗi mạng thì hộp thoại hiện lỗi kèm nút Thử lại / Đóng (`login_screen.gd`
  `_download_popup`). Launcher APK có màn tải core riêng.
- **APK**: chỉ chứa **launcher mỏng** (`launcher/launcher.gd`), không có code game.
  1. Launcher lấy manifest và kiểm chữ ký RSA bằng `keys/manifest_pub.pem` có sẵn trong APK.
  2. Launcher tải core (tải tiếp được khi rớt mạng, kiểm sha256), lưu vào `user://content/`.
  3. Launcher nạp core rồi mở màn đăng nhập.
  4. Sau khi đăng nhập, `Content.ensure()` tải các gói còn lại vào `user://content/`. Gói đã có thì không tải lại.

  **Cập nhật không cần cài lại**: phát bản mới chỉ là phát core và gói mới. Lần mở app sau, launcher tự tải.
  APK chỉ phải cài lại khi `settings_hash` đổi (xem dưới).

Vì sao APK không chứa code game: Godot nạp gói lúc đang chạy **không thay được script đã biên dịch**. Nếu APK có code,
bản cập nhật sẽ chạy lẫn code cũ với code mới.

## Chạy thử trên máy

```powershell
cd E:\bom-godot-server
docker compose up -d --build          # Postgres + account + web + Caddy ở http://127.0.0.1:8088
```

Lần đầu: `cp .env.example .env`, rồi điền khóa bằng `docker run --rm bom-account:dev genkeys` (xem README của server).

Chạy game trong editor sẽ ở **chế độ ngoại tuyến**: tài khoản lưu trên máy, không có gói tải.
Muốn đăng nhập bằng máy chủ thì chạy:

```powershell
& "E:\game\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe" --path E:\bom-godot -- --api-url=http://127.0.0.1:8088
```

Hoặc đặt `bom/network/api_url` trong Project Settings. Bản Web dùng `auto`, tức chính tên miền đang mở.

Thử toàn bộ đường đi (gói, manifest, launcher) trên Windows:

```powershell
$env:GODOT = "E:\game\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe"
python tools/client/gen_manifest_key.py            # 1 lần: khóa ký ~/.bom-keys/ + keys/manifest_pub.pem
python tools/client/build_client_update.py --sign-key $HOME/.bom-keys/manifest_signing.pem
python tools/client/build_launcher_apk.py --api-url http://127.0.0.1:8088 --no-android   # dựng build/launcher_project
& $env:GODOT --path build\launcher_project          # chạy launcher như APK: tải core từ compose -> đăng nhập -> tải gói
```

Thử tự động (đăng ký → tải gói → lưu hồ sơ → máy chủ chặn cash), không cần bấm:
`& $env:GODOT --headless --path build\launcher_project -- --test online <tài_khoản> <mật_khẩu> x.png`.
`--windows` xuất được bản `.exe` nếu đã cài export template Windows.

Compose gắn sẵn `build/client` vào account và Caddy, và gắn `build/web` vào web. Vì vậy build xong là chạy được ngay,
không cần khởi động lại. Bản Web ở http://127.0.0.1:8088/play/. APK thử trên máy ảo Android: `--api-url http://10.0.2.2:8088`.

## Phát hành

**Repo GitHub public không chứa tài nguyên gốc** (`boomviet/data`, `bnb_crazy_assets` nằm trong `.gitignore`).
Vì vậy các gói ảnh phải build trên máy dev có đủ dữ liệu:

```powershell
python tools/client/build_client_update.py --sign-key $HOME/.bom-keys/manifest_signing.pem --apk-url https://DOMAIN/download/bom.apk
docker build -f docker/web/Dockerfile -t HUB/bom-web:TAG . ; docker push HUB/bom-web:TAG
# repo server: bash deploy/deploy.sh apk (nếu có APK mới) -> client -> redeploy web=TAG
```

GitHub Actions (`.github/workflows/client.yml`) chỉ chạy khi bấm tay, và dừng nếu thiếu `boomviet/data`. Workflow
này dùng được khi có runner self-hosted giữ sẵn dữ liệu, hoặc khi repo chuyển sang private chứa đủ dữ liệu. Các bước:

1. Nhập tài nguyên.
2. Lấy manifest đang chạy để biết gói nào đổi.
3. Xuất gói đổi, core và Web; ký manifest.
4. Build APK nếu cần.
5. Build image `bom-web`.
6. Đưa lên VPS theo đúng thứ tự: gói mới → APK → web → manifest.

Làm tay từ máy dev (repo server, `deploy/deploy.env`): `bash deploy/deploy.sh client`, `bash deploy/deploy.sh apk`.

### Khi nào phải phát APK mới

`settings_hash` là mã băm `project.godot` (trừ `main_scene`, địa chỉ máy chủ). Engine **chỉ đọc file này từ APK** lúc mở app.

Phải phát APK mới khi:

- đổi `project.godot` (màn hình, render, input, autoload…);
- sửa `launcher/launcher.gd` theo cách core mới cần đến: tăng `LAUNCHER_VERSION`, rồi phát core với `--min-launcher N`;
- đổi khóa ký manifest;
- nâng phiên bản Godot;
- đổi tên miền máy chủ.

Lúc đó `build_client_update.py` in `CHÚ Ý: settings_hash đổi`, và CI tự build APK.

**Thứ tự: APK lên trước, core sau.** CI đã làm đúng thứ tự này. Nếu làm ngược, APK cũ sẽ báo "Cần cài bản mới" kèm nút tải.

### Ký APK

- `--release` dùng keystore phát hành. Đọc qua các biến `GODOT_ANDROID_KEYSTORE_RELEASE_PATH/_USER/_PASSWORD`;
  trên CI là secret `ANDROID_KEYSTORE_*`.
- **Giữ keystore mãi mãi.** Đổi keystore thì Android không cho cài đè: người chơi phải gỡ app.
- Tạo keystore một lần:

  ```
  keytool -genkeypair -v -keystore bom-release.keystore -alias bom -keyalg RSA -keysize 4096 -validity 36500
  ```

  Sau đó đưa base64 của file vào secret `ANDROID_KEYSTORE_BASE64`.

## GitHub Actions (repo game)

| Loại | Tên | Giá trị |
|---|---|---|
| variable | `DOMAIN` | tên miền game, vd `bom.example.com` |
| variable | `DOCKER_HUB_USERNAME` | tài khoản Docker Hub (repo `bom-web` nên để private) |
| variable | `VPS_HOST`, `VPS_USER`, `VPS_PORT`, `REMOTE_DIR` | giống repo server |
| variable | `VPS_PLATFORM` | `linux/arm64` nếu VPS là ARM |
| secret | `DOCKER_HUB_PASSWORD` | Access Token Docker Hub |
| secret | `MANIFEST_SIGNING_KEY` | nội dung `~/.bom-keys/manifest_signing.pem` |
| secret | `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_ALIAS`, `ANDROID_KEYSTORE_PASSWORD` | keystore phát hành |
| secret | `VPS_SSH_KEY`, `VPS_KNOWN_HOSTS` | khóa SSH riêng cho CI; known_hosts từ `ssh-keyscan -p PORT HOST` |

Ngoài ra, tạo environment `production` (Settings → Environments) và bật "Required reviewers" nếu muốn duyệt tay trước
khi lên VPS.

## Chống hack và dịch ngược (app + web)

**Nguyên tắc: client nào cũng bị đọc và sửa được.** APK hay Web đều có thể bị giải nén, đọc code, sửa bộ nhớ.
Không có cách nào làm client "không thể hack". Cái làm được là: (1) **máy chủ quyết định** mọi thứ có giá trị,
(2) bản cập nhật không thể bị giả mạo, (3) làm việc dịch ngược tốn công hơn.

### 1. Máy chủ quyết định (quan trọng nhất)

Đã làm:

- đăng nhập và mật khẩu chỉ trên máy chủ;
- hồ sơ lưu trên máy chủ, có `guard.go` kẹp mức tăng xu/EXP/cấp theo thời gian;
- client không tự tăng được cash;
- `rev` chống ghi đè;
- vi phạm được ghi `profile_violations`;
- giới hạn tần suất, token ngắn hạn, refresh xoay vòng có phát hiện dùng lại.

Nên làm tiếp:

- **mua đồ ở cửa hàng và thưởng sau trận phải tính trên máy chủ.** Client chỉ gửi "mua món X" hoặc "kết quả trận";
  máy chủ trừ tiền và cộng đồ. Hiện guard chỉ kẹp tốc độ, chưa kiểm từng giao dịch.
- Chợ / giao dịch giữa người chơi phải nằm hẳn trên máy chủ.
- Khi có chơi mạng: máy chủ chạy luật trận (hoặc ít nhất kiểm kết quả), không tin client báo thắng.

### 2. Không giả mạo được bản cập nhật

- Manifest được **ký RSA-3072**. Launcher APK kiểm chữ ký bằng khóa công khai đóng trong APK; mỗi gói có **sha256**
  trong manifest đã ký. Ai chiếm được đường truyền (DNS, Wi-Fi giả, CDN) cũng không chèn được core giả.
- Khóa ký **chỉ ở máy dev (`~/.bom-keys/`) và GitHub secret**, không bao giờ nằm trong repo hay trên VPS. Lộ VPS
  cũng không phát được bản giả cho APK.
- Gói nội dung chỉ tải được khi có token đăng nhập. Không ai tải hàng loạt tài nguyên mà không có tài khoản, và
  khóa được tài khoản lạm dụng (`status='banned'`).
- HTTPS bắt buộc (HSTS). Caddy chặn đường dẫn lạ; `/internal/*` không ra ngoài được.

### 3. Làm dịch ngược tốn công hơn

- **Script xuất dạng mã nhị phân** (`script_export_mode=2`): trong gói không có mã nguồn GDScript dạng chữ. Vẫn
  dịch ngược được bằng công cụ, nhưng mất tên biến cục bộ và chú thích.
- **Mã hóa PCK (AES-256)**: Godot hỗ trợ, nhưng **phải tự build export template** với khóa mã hóa
  (`SCRIPT_AES256_ENCRYPTION_KEY`). Template chính thức không giải mã được.
  - Cái giá: CI phải build template Android + Web (lâu, khoảng 30–60 phút, nên cache lại).
  - Khóa vẫn nằm trong file `.so`/`.wasm`, nên người có kinh nghiệm vẫn lấy ra được. Mã hóa chỉ chặn được người
    dùng công cụ giải nén có sẵn.
  - Nên làm khi game có doanh thu. Đây là quyết định của chủ dự án.
- **APK**:
  - ký bằng keystore phát hành;
  - nếu phát hành qua Google Play, dùng **Play Integrity API**: client gửi token Integrity lúc đăng nhập, máy chủ kiểm
    với Google để chặn APK bị sửa hoặc máy đã root;
  - có thể bật minify/obfuscate phần Java (gradle build) nhưng tác dụng nhỏ, vì code game nằm trong gói.
- **Web**: không giấu được gì trong trình duyệt. Chỉ trông vào máy chủ:
  - CSP chặt (`docker/web/nginx.conf`);
  - token trong RAM, không nằm trong localStorage;
  - giới hạn tần suất.

### 4. Vận hành

- Theo dõi `profile_violations` và `login_history`. Khóa tài khoản: `UPDATE accounts SET status='banned'`. Mọi phiên
  bị từ chối từ lần gọi API kế tiếp.
- Sao lưu CSDL hằng ngày (`deploy/backup_db.sh`, đã đặt lịch). Sao lưu thư mục `secrets/` trên VPS: mất
  `password_pepper` là mất mọi mật khẩu.
- Cập nhật image định kỳ. CI chạy `govulncheck`; image account là distroless, không có shell, chạy không root.

## Logo, ảnh khởi động, icon (không dùng hình của Godot)

- `python tools/client/make_brand.py` tạo từ `web/assets/ui/logo.png` + `web/assets/ui/mascot.webp` các file `assets/ui/login/brand_*.png`: ảnh khởi động (`application/boot_splash/image`), icon (`application/config/icon`), icon Android adaptive/đơn sắc.
- Web: khung HTML riêng `docker/web/shell.html` (preset Web, `html/custom_html_shell`) — nền là ảnh khởi động, nhân vật bóng nước, thanh tải %, MB, tốc độ; lỗi hiện bằng tiếng Việt kèm nút "Thử lại".
- APK: icon/splash lấy từ các file trên (`build_launcher_apk.py`), màn launcher dùng cùng ảnh nền + thanh tải. Xem nhanh giao diện: `godot --path build/launcher_project -- --launcher-shot=ui.png`.
- Đổi ảnh khởi động/icon = đổi project.godot -> settings_hash đổi: phát APK mới TRƯỚC rồi mới phát core.

## F5 / mở lại app không mất dữ liệu

- **Phiên đăng nhập**: bật "Ghi nhớ đăng nhập" (mặc định bật) thì refresh token được ghi vào `user://session.cfg` (APK: thư mục riêng của app; Web: IndexedDB của trang). F5 hoặc mở lại app sẽ vào thẳng game. Token đổi mỗi lần dùng và file được ghi lại theo. Tắt ghi nhớ, đăng xuất, hoặc phiên hết hạn (30 ngày, `REFRESH_TTL`) thì file bị xoá. Mất mạng thì giữ phiên để thử lại, không bắt đăng nhập lại.
- **Gói dữ liệu bản Web**: tải xong (đã kiểm sha256) thì cất vào Cache Storage `bom-packs` của trình duyệt. F5 hoặc lần sau lấy từ máy, không tải lại qua mạng. Gói của bản cũ bị xoá sau mỗi lần nạp. Gói bị trình duyệt dọn mất thì tự tải lại. APK vẫn giữ gói trong `user://content/` như trước.
- **Hồ sơ**: gom 0.3 giây rồi gửi. Gửi ngay khi APK xuống nền hoặc trang mất focus. Bản Web còn gửi nốt bằng `fetch keepalive` lúc F5 hoặc đóng tab (`pagehide`).
- Địa chỉ `/play` (thiếu dấu `/`) chuyển hướng sang `/play/`.

## Tràn màn hình (điện thoại 19.5:9, 20:9...)

- `project.godot`: `window/stretch/aspect="expand"`. Chiều cao luôn 720, màn rộng hơn 16:9 thì rộng hơn 1280, không có viền đen.
- `UI.sw()` là bề rộng màn hình, `UI.cx()` là lề trái để căn giữa khối giao diện 1280. Nền, cần gạt, nút bom và HUD của bản đồ lớn bám mép. Sảnh, thanh trên cùng, phòng chờ, bảng và hộp thoại nằm giữa màn. Bàn chơi trận thường căn giữa, lớn nhất vừa màn hình.
- Đổi cỡ màn (xoay máy, đổi cỡ cửa sổ trình duyệt) thì tự căn lại (`NOTIFICATION_RESIZED`, `_fit_stage`).
- Thêm giao diện mới: đặt theo khung 1280×720 rồi cộng `UI.cx()` nếu muốn nằm giữa; thứ bám mép phải thì dùng `UI.sw() - ...`, đừng ghi 1280.
- APK phải có `keys/manifest_pub.pem` (include_filter của preset). `build_launcher_apk.py` dừng lại nếu APK thiếu khoá. Thiếu khoá thì launcher báo "Không kết nối được máy chủ" (lỗi của bản 1.1).
