# Bóng Nước Đại Náo — bản Godot

Chuyển từ bản web `E:\bom` (giữ nguyên bản web để so sánh). Dùng Godot 4.7.2.

## Chạy
- Mở Godot → Import → chọn `E:\bom-godot\project.godot` → F5.
- Hoặc chạy thẳng:
  `E:\game\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64.exe --path E:\bom-godot`

## Máy chủ, Web, APK
- Tài khoản và hồ sơ lưu trên máy chủ Go (repo `E:\bom-godot-server`) khi có `bom/network/api_url` hoặc `--api-url=`.
  Không có thì game chạy ngoại tuyến như cũ (lưu trên máy).
- Bản Web và APK chỉ tải gói **core** (code và màn đăng nhập, khoảng 7 MB). Các gói ảnh và âm thanh còn lại (khoảng 710 MB)
  chỉ tải được **sau khi đăng nhập** (`scripts/net/content.gd`).
- APK là launcher mỏng (`launcher/`): tự tải core mới, nên cập nhật không phải cài lại.
- Đóng gói: `tools/client/` (`build_client_update.py`, `build_launcher_apk.py`). CI: `.github/workflows/client.yml`.
- Hướng dẫn đầy đủ, kể cả chống hack và dịch ngược: [docs/DEPLOY.md](docs/DEPLOY.md).

## Điều khiển
Mũi tên / WASD: đi • Space: đặt bóng • Shift/Q: Kim/Khiên • E: tuyệt kỹ (Anh Hùng) • 1–8: biểu cảm • Enter: chat • Esc: tạm dừng

## Đã chuyển
| File | Nội dung | Từ bản web |
|---|---|---|
| `scripts/engine.gd` | Luật chơi, 10 chế độ (kể cả Siêu Cấp 3 hiệp ± RP), quái Săn Boss, máy (AI) | `js/engine.js` |
| `scripts/maps.gd` | 14 chủ đề, 28 map, bộ sinh lưới | `js/maps.js` |
| `scripts/modes.gd` | Chế độ, độ khó, màu đội | `js/modes.js` |
| `scripts/chars.gd`, `char_art.gd` | 6 nhân vật tinh linh nước (vẽ bằng hình khối) + vẽ đồ đang mặc | mới |
| `scripts/match_view.gd` | Vẽ trận, phím, cột thông tin, màn kết quả + bảng thưởng | `js/game.js` |
| `scripts/save_data.gd` | Tài khoản (SHA-256 có muối), hồ sơ, hạng, thưởng sau trận | `index.html`, `js/game.js` |
| `scripts/login_screen.gd` | Đăng nhập / đăng ký / đăng nhập gần đây | `index.html` |
| `scripts/lobby_screen.gd` | Đại sảnh, danh sách phòng, phòng chờ, chọn map, chọn nhân vật, Siêu Thị/Túi Đồ | `js/lobby.js` |
| `scripts/shop.gd` | Danh mục 163 món, mua/mặc, đồ cho máy, vẽ phụ kiện/bóng/phông nền | `js/shop.js` |
| `scripts/scene_fx.gd` | Chuyển cảnh bong bóng nước | `js/transition.js` |
| `scripts/sfx.gd` | Hiệu ứng âm thanh tự tổng hợp bằng code; nhạc nền là nhạc gốc Survivor Boom; nút bật/tắt ở sảnh | `js/audio.js` |
| `scripts/emotes.gd` | 8 biểu cảm vẽ bằng hình khối (phím 1–8), bong bóng thoại; chat trong trận ở `match_view.gd` | `js/game.js` |
| `scripts/ui.gd` | Bộ dựng giao diện theo CSS bản web (khung chuyển màu, nút nổi, chips, hộp thoại, phông Baloo 2 + Nunito) | css/lobby.css, index.html |
| `scripts/main.gd` | Luồng: đăng nhập → sảnh → phòng → trận → kết quả | — |

Dữ liệu lưu ở `%APPDATA%\Godot\app_userdata\Bóng Nước Đại Náo\` (accounts.json, profile_<tài khoản>.json, recent.json).
Ảnh quái trong `assets/monsters` đã xoá sẵn nền xanh (bản web xoá lúc chạy).

## Chưa chuyển
Đã chuyển đủ các phần của bản web. Ảnh biểu cảm `asset/ui/emotes` là ảnh nhân vật nên không dùng (tự vẽ thay).

## Ảnh gốc Survivor Boom (thư mục `boomviet/`)
Toàn bộ ảnh trong trận lấy từ game gốc Survivor Boom (giải từ các gói `.dat`), ảnh cũ trong `assets/` chỉ còn làm dự phòng khi thiếu dữ liệu.
- **Nhân vật**: 12 nhân vật chính vẽ bằng nhân vật gốc (trường `orig` trong `scripts/chars.gd`; cả 12 dùng thân gốc có đồ avatar: Khò Khò C02, Nhanh Nhẩu C11, Mật Ngọt C19, Thịt Mỡ C09, Bé Bỏng C21, Mắt Xanh C08, Đầu Đinh C13, Bá Tước C26, Hải Tặc C20, Điềm Tĩnh C10, Tiểu Hồ Ly C22, Tiểu Long C06), cộng thêm mọi nhân vật gốc còn lại có đủ 4 hướng đi (tự thêm vào `Chars.CHARS`, tên `Survivor Boom Cxx`). Xác sống dùng Z01. Động tác: đi 4 hướng, chớp mắt khi đứng, `Faint` khi bị nhốt, `Die` khi vỡ bóng, `Ride*` khi cưỡi thú, `Hurrah` ở ảnh chân dung.
- **Màu đội**: đúng thuật toán của Survivor Boom.exe (HSL, bảng ở 0xdbd200). Game gốc tô trên CPU và giữ một ảnh cho mỗi màu; ở đây tô một lần trên GPU (`OrigArt._bake`, shader `boomviet/shaders/boom_team.gdshader`) rồi lưu ảnh, nên mọi chỗ vẽ chỉ là vẽ ảnh thường.
- **Bản đồ**: 15 chủ đề ánh xạ sang bộ ô gốc trong `Maps.ORIG` (`scripts/maps.gd`): nền, khối cứng, hộp (có hoạt cảnh vỡ `Broken` của game gốc), khối đẩy, nền nước Sinh Tồn. Tất cả 68 bộ ô gốc đã có sẵn trong `boomviet/data/orig/map/` (danh sách vật theo loại: `index.json`) để làm thêm chủ đề.
- **Bóng nước + tia nước**: `Bomb/Bomb00`, tia `Bomb/Fire00` (100 khung: ô giữa, đầu tia, thân tia, tan thành giọt), bong bóng nhốt người `Bomb/Bubble00`.
- **Skin bóng**: 1.017 skin `BombDeco` của game gốc thành mục **Bóng Gốc** trong Siêu Thị (chia trang 40 món). Mặc Bóng Gốc thì tự tháo Bóng Nước và ngược lại.
- **Vật phẩm, thú cưỡi, chữ trong trận**: `Item/*`, `ItemUse/*`, `Ship/Ship00-02` (đĩa bay, cú, rùa), chữ `START!! WIN!! LOSE!! DRAW!!`, mũi tên chỉ nhân vật của mình.
- **Cảnh**: tranh màn đăng nhập gốc. Các cảnh gốc khác (sảnh, phòng chờ, cửa hàng, khung trận) có trong `boomviet/data/orig/bg/` nhưng đã vẽ sẵn khung giao diện 800×600 của game cũ nên chưa dùng.
- **Bóng nước**: chỉ dùng ảnh gốc (Bomb00 + 1.017 skin BombDeco ở mục "Bóng Nước" của Siêu Thị); bóng tự làm trước đây đã bỏ. Không rung màn hình khi nổ.
- **Tia nước & hộp**: tia dừng trước hộp (ô hộp không có nước); hộp chạy hoạt cảnh vỡ ~0,4 giây, vẫn chặn đường, xong mới trống ô và hiện vật phẩm.
- **Đầu trận**: trong lúc đếm ngược nhân vật diễn động tác Start gốc (xoay một vòng rồi chớp chớp).
- **Nút cảm ứng** (`scripts/touch_pad.gd`, ảnh ở `assets/ui/touch/`): joystick 4 hướng ở lề trái màn hình; lề phải là nút đặt bóng và 3 ô vật phẩm (Kim, Khiên, Kích nổ/Tuyệt kỹ) — nằm ngoài ô chơi (màn quá hẹp, lề < 150 thì mới đặt đè lên góc bản đồ). Dùng được bằng chuột hoặc chạm.
- **Đồ gốc** (Siêu Thị: Tóc & Mũ, Áo, Bộ Đồ, Khuôn Mặt, Kính, Trang Trí, Sau Lưng — 1.958 món): mỗi món chỉ vừa một nhân vật (mã `A08_…` → C08); ghép vào thân avatar theo luật lớp gốc trong `OrigArt._draw_avatar`; lưu riêng từng nhân vật trong `equip` (`otop@C08`). Nút "Hợp …/Mọi nhân vật" lọc danh sách.
- **Bóng đổ**: ảnh gốc `Shadow/Shadow` (bán trong suốt) dưới nhân vật, quái, vật phẩm, quả bóng.
- **Bảng thông tin**: ẩn mặc định, mở bằng nút ☰ góc trên-phải hoặc phím Tab (Enter để chat cũng tự mở).
- **Nhịp hoạt cảnh**: 30 tick/giây như Survivor Boom.exe (hàm chọn khung ở 0x4c6160 lấy giây × 30.0; `delay` thiếu = 5 tick, ≤ 0 hoặc -1 = 1 tick). Riêng bước đi/cưỡi thú dữ liệu gốc không ghi nhịp (game tự điều khiển) nên tạm để 0,1 giây/khung (`CharArt.WALK_FRAME`).
- **Trang phục gốc (deco)** (`boomviet/data/deco`, 1.515 món): Mũ & Tóc 455, Trên Đầu 46, Áo 154, Cánh & Đeo 274, Hiệu Ứng 586 — mặc được cho mọi nhân vật, có hoạt cảnh, 4 hướng, màu đội; món z < 0 vẽ sau lưng. Siêu Thị chia nhóm như game gốc: TRANG PHỤC / ĐỒ AVATAR / KHÁC. Bấm ô hàng để mặc thử. Tên/giá món của game gốc do máy chủ gửi (`/api/shop`) nên ở đây đặt tên theo mã và giá tăng dần.
- **Thú cưng gốc** (`boomviet/data/pet`, 94 con, mục NHÂN VẬT → Thú Cưng): đi theo sau chủ trên đường chủ đã đi (`MatchView._update_pets`); động tác gốc: WalkingXxx khi đi, Blink khi đứng, Start lúc đếm ngược, Fluster khi chủ bị nhốt, Out khi chủ vỡ bóng, Win khi thắng. Mỗi con cộng thêm 5–20% EXP và 💧 sau trận (`Shop.pet_bonus`; chỉ số thật của game gốc do máy chủ quy định nên không có).
- **Vệt chạy gốc** (`boomviet/data/blur`, 161 loại, mục NHÂN VẬT → Vệt Chạy), theo Survivor Boom.exe (0x479ef0 / 0x447b50): vẽ MỘT hình vệt lặp vòng (mỗi khung ~4 nhịp) gắn sau lưng nhân vật, lệch theo hướng chạy (`OrigArt.BLUR_SHIFT`); chỉ hiện khi còn sống, đang chạy, không cưỡi thú và **tốc độ ≥ 6**. Riêng FloorEffect1xx là dấu sàn (exe 0x6065a0, không xét tốc độ): mỗi lần sang ô mới thả MỘT dấu đứng yên ở chỗ đó, hình theo hướng chạy, mỗi dấu một khung cố định (khung kế tiếp), mờ dần alpha 255 − 15 × nhịp 30 ms, xoá sau 510 ms, tối đa 10 dấu / người (`MatchView._update_trails`).
- **Biểu cảm gốc** (`boomviet/data/emote`, 739 hoạt cảnh / 102 mã, tiếng ở `boomviet/audio/emote`): cả nhân vật diễn bằng ngoại hình mặc định (đồ đang mặc ẩn), lớp Adjust tô màu đội. Ảnh chọn như Survivor Boom.exe: của chính nhân vật → C9999 → C00…C07 (`OrigArt.emote_key`). Phím 1–8 = 8 biểu cảm cơ bản miễn phí (`Emotes.LIST`: Vui, Tức, Yêu, Khóc, Chào, Ngại, Nhảy, Đặc Biệt); 94 mã còn lại bán ở NHÂN VẬT → Biểu Cảm, món đang dùng là phím 9 / nút viền vàng. Chạy, bị nhốt hay vỡ bóng thì thôi diễn.
- **Trang trí ô gốc** (`boomviet/data/slot`, 2.342 món, Siêu Thị → TRANG TRÍ Ô): Nền Ô (Slot01), Đồ Trang Trí Ô (Slot06), Hiệu Ứng Ô (Slot07), Bảng Cấp (Slot04), Viền Tên (IDDeco_C), Viền Đẳng (LadderDeco_A), Pháo Mừng (Fanfare). Vẽ trên thẻ người chơi trong phòng chờ (`LobbyScreen._draw_slot_deco`); pháo mừng chạy cạnh tên người thắng ở bảng kết quả. Nhịp lấy từ bảng trong Survivor Boom.exe (`tools/boomviet/slot_seq.json`). Cờ ô, Huy hiệu, Cấp giả không có bộ ảnh riêng trong dữ liệu nên chưa có.
- **Level**: huy hiệu Level gốc (`V/Etc/LevelIcons`, bản HD) cạnh mọi chữ "Lv.x"; ghép 3 lớp thanh màu + vạch + huy chương đúng công thức của Survivor Boom.exe (`scripts/level_icon.gd`), tối đa 720 level. Bảng EXP của game gốc nằm ở máy chủ (exe chỉ nhận `exp`, `exp_lo`, `exp_hi`) nên vẫn giữ công thức cũ: lên cấp cần level × 100 EXP.
- **Nhạc nền** (`boomviet/audio/bgm`): đăng nhập `stagelogin`, sảnh `stagesquare`, phòng chờ `prepare`, trong trận theo chủ đề (`Sfx.THEME_BGM`), màn 3 Săn Boss `boss`, kết quả `ntc_win/ntc_lose/ntc_draw`.
- Phụ kiện cửa hàng (mũ, mặt nạ, trang phục) vẽ cho thân tròn cũ nên không vẽ lên nhân vật gốc; cánh vẫn hiện.

Tạo lại dữ liệu (cần thư mục đã giải mã `E:/bomviet_export/raw`):
```
python tools/boomviet/build_godot_data.py  E:/bomviet_export/raw boomviet/data
python tools/boomviet/build_orig_assets.py E:/bomviet_export/raw boomviet/data/orig
python tools/boomviet/build_deco.py E:/bomviet_export/raw boomviet/data/deco
python tools/boomviet/build_slot.py E:/bomviet_export/raw boomviet/data/slot
python tools/boomviet/build_emote.py E:/bomviet_export/raw E:/bomviet_export/audio boomviet/data/emote boomviet/audio/emote
python tools/boomviet/build_blur.py E:/bomviet_export/raw boomviet/data/blur
python tools/boomviet/build_pet.py E:/bomviet_export/raw boomviet/data/pet
python tools/boomviet/build_level_music.py E:/bomviet_export/raw E:/bomviet_export/audio boomviet
```
Khi xuất bản game nhớ thêm `*.json` vào bộ lọc tài nguyên không phải ảnh (Export → Resources → Filters to export non-resource files), vì dữ liệu khung hình nằm trong các file json.

## Sảnh bản đồ (ĐẠI CHIẾN)
Đăng nhập → vào thẳng sảnh dạng bản đồ 150×150 (`scripts/hub/`): đảo nổi, quảng trường ngôi sao ở giữa, 9 khu xếp vòng = 9 chế độ Đại Chiến.
Mỗi khu có nền/hộp/khối riêng (bộ ô gốc trong `HubDef.ZONES`) và một NPC: bấm NPC (hoặc đứng gần nhấn E) → lời hướng dẫn + danh sách phòng của chế độ đó (Tập Luyện / Tạo Phòng như cũ).
Đi bằng WASD/mũi tên hoặc bấm chuột (đường đi AStarGrid2D), bản đồ nhỏ góc phải giống Đại Chiến (chỉ vùng ~62 ô quanh mình; bấm hoặc phím M → bản đồ to: lăn/chụm phóng, kéo di chuyển), Enter để chat (bong bóng trên đầu).
Người chơi khác hiện là máy giả lập (`HubScreen._spawn_bots`). Hệ Truyền Thống vẫn dùng giao diện danh sách cũ (nút góc trái thanh trên).
Thử: `--test hub [c r] [npc <chế độ>] [talk <chế độ>] [map] <ảnh>`.

## Chợ, chat mật, giao dịch (giai đoạn A — chạy trên một máy)
- **Chợ**: nút 🏪 trên thanh đại sảnh hoặc NPC **Chủ Chợ** ở quảng trường. Món hàng / Gian hàng (tìm theo chủ đề) / Gian hàng của tôi / Hộp thu. Dữ liệu ở `user://market.json`, dùng chung mọi tài khoản trên máy; máy giả lập vừa bán vừa thỉnh thoảng mua tin giá ≤ 120% giá trị (xét mỗi lần mở chợ).
- **Menu người chơi**: bấm vào người khác trên bản đồ sảnh → tán gẫu mật (`/w tên nội dung`), giao dịch, xem gian hàng, xem thông tin, chặn.
- **Giao dịch**: 8 ô + Xu mỗi bên (💧 không giao dịch), Khoá → chờ 3 giây → Xác nhận; đối phương hiện là máy.
- Tài khoản GM bán / giao dịch được như người thường (đặt `Inventory.BLOCK_GM = true` để chặn).
- Mã: `scripts/social/`, `scripts/trade/`, `scripts/market/`. Kế hoạch (gồm giai đoạn B có máy chủ): `docs/MARKET_TRADE_PLAN.md`.
- Thử: `--test social <menu|whisper|trade|market|detail|mine|sell|stalls|mail|npc> <ảnh>`; kiểm thử dữ liệu: `--headless -s tools/test_market_trade.gd`.

## Chạy thử tự động (chụp màn hình)
`Godot_..._console.exe --path E:\bom-godot -- --test <màn> ... <ảnh.png>`
- `login`, `lobby`, `shop`, `fx`: `--test lobby C:/x/lobby.png`
- `room <chế độ>`: `--test room hero C:/x/room.png`
- `match <chế độ> <map> <giây> [end]`: `--test match normal village_1 5 end C:/x/kq.png` (`end` = kết thúc 1 hiệp/trận; `end2` = 2 hiệp để Siêu Cấp ra chung cuộc; `chat` = thử biểu cảm + chat; `boom` = đặt 4 bóng tầm 4 rồi đứng hình lúc tia nổ to nhất; `trap` = nhốt 2 người vào bóng, 2 người cưỡi cú/đĩa bay)
- `timing`: in ra thời lượng (giây) của các hoạt cảnh gốc để đối chiếu nhịp: `--test timing C:/x/t.png`
- `shop [mục]`: `--test shop obomb C:/x/shop.png` (mở Siêu Thị ở mục Bóng Gốc)

## Bản đồ lớn 500×500 — Đấu Trường Thế Giới
Chế độ **🌍 Đấu Trường** (`arena_world`): bản đồ 500×500 theo ảnh mẫu (9 vùng: Tuyết, Lâu Đài, Núi Lửa, Rừng, Thảo Nguyên, Sa Mạc,
Công Nghệ, Anh Đào, Cảng Hải Tặc) dựng bằng bộ ô gốc Survivor Boom; 100 người; phòng chờ = một đội 1–4 người; khối không phá được đúng 10%;
camera đi theo nhân vật; vỡ bóng hồi sinh cạnh đồng đội gần nhất; mỗi chế độ tối đa 3 bản đồ chạy cùng lúc.
Mã ở `scripts/world/`, kiến trúc + số đo tải + cách thêm chế độ: `docs/WORLD_ARENA.md`.
Thử: `--test world <cỡ đội> <giây> [zoom] [c r] [end|trap] <ảnh>`; đo tải không màn hình: `-s tools/world_bench.gd -- sim 180 2`.

## Phông chữ
`assets/fonts/Baloo2.ttf` và `assets/fonts/Nunito.ttf` (Google Fonts, giấy phép SIL OFL — xem `OFL-Baloo2.txt`, `OFL-Nunito.txt`), giống bản web.

Tia nổ: `assets/bomb/explosion_{red,blue,green,purple}.png` (cùng bố cục khung với `explosion_water.png`). Màu tia theo màu đội người đặt bóng; xác sống = xanh lá, tuyệt kỹ Pháp Sư = tím, quái/boss = nước (`explosion_water.png`).

Giá Siêu Thị: trong mỗi mục giá tăng dần (món thường trước, món cao cấp cuối). Khoảng giá (bước nhảy x2): Bóng Nước 160–6.860, Kính & Mặt Nạ 300–5.700, Mũ 400–6.800, Phông Nền 500–8.500, Trang Phục 800–10.200, Cánh 1.200–12.800; Kim 150, Khiên 200. Sửa ở `SLOTS` (min/max/step) trong `scripts/shop.gd`.

## Xu (đánh quái rớt tiền)
Game chỉ có một loại tiền giao dịch / mua bán là **Xu** (`profile.xu`). Xu rớt 3 cỡ: 1, 5, 20 Xu (túi 100).
- Chế độ **Săn Boss**: quái chết rớt xu (ảnh gốc `V/Item/CoinBronze|CoinSilver|CoinGold|CoinPocketGold`, 8 khung xoay) văng ra các ô trống quanh xác:
  Thạch Nhầy 1–2 Đồng • Dơi 2–3 Đồng (+0–1 Bạc) • Cua 1–2 Bạc + 1–2 Đồng • Đại Boss 1 túi Vàng (=5) + 3 Vàng + 4 Bạc.
  Bảng rớt: `MONSTER_LOOT` trong `scripts/engine.gd`.
- Đi qua để nhặt; tia nước không phá xu. Qua màn / hết trận, xu còn trên sàn tự về người còn sống gần nhất.
- Trong trận: bộ đếm xu ở góc trên trái. Sau trận: Xu cộng vào ví hồ sơ. Ví 3 loại cũ tự gộp theo giá trị.
- Đại sảnh: ô ví xu cạnh 💧 → bấm mở **Ví Xu**, đổi 💧 lấy Xu (một chiều, 10 💧 = 1 Xu — `CoinIcon.XU_DROPS`). Chợ không mua bán Xu.
- **Coin** (`profile.cash`): tiền nạp, chỉ có khi nạp, không nhặt được và không giao dịch; đổi một chiều Coin → Xu (1 Coin = 100 Xu — `CoinIcon.XU_PER_CASH`). Bản offline chưa có cổng thanh toán nên nút **Nạp Coin** chỉ dùng thử được với tài khoản GM.
- Thử: `--test wallet <ảnh>`, `--test match boss_hunt village_1 25 x x <ảnh>`.
