# Bản đồ lớn 500×500 — Đấu Trường Thế Giới

Chế độ **ĐẤU TRƯỜNG THẾ GIỚI** (`arena_world` trong `Modes.MODES`): một bản đồ 500×500 ô, 100 người,
đội 1–4 người, vỡ bóng hồi sinh **ngay cạnh đồng đội còn sống gần nhất**.

Cách vào: Đại sảnh → chế độ **🌍 Đấu Trường** → tạo phòng. **Cả phòng là MỘT đội**: phòng có 1–4 người
(người + "Thêm máy") thì đội có 1–4 người; chỗ còn lại đến đủ 100 người do máy lấp.

Điều khiển: WASD/mũi tên đi • Space đặt bóng • lăn chuột hoặc `+`/`-` phóng to/thu nhỏ • Esc thoát.

## Mã nguồn (`scripts/world/`)

| File | Việc |
|---|---|
| `world_def.gd` | Hằng số chung: cỡ bản đồ, chunk, 100 người, 3 bản đồ/chế độ, tỉ lệ khối cứng 10%, mã ô, **9 vùng** và bộ ảnh gốc của từng vùng |
| `world_map.gd` | Dữ liệu bản đồ: `PackedByteArray` phẳng (ô, vùng, loại nền), điểm thả, chunk "bẩn" |
| `world_gen.gd` | Bộ sinh bản đồ theo ảnh mẫu (tất định theo seed) |
| `world_player.gd` | Người chơi (lớp có kiểu, không dùng Dictionary) |
| `world_sim.gd` | Mô phỏng chung mọi chế độ: đi, bóng, nổ dây chuyền, hộp vỡ, vật phẩm, nhốt/cứu, AI |
| `modes/world_mode.gd` | Lớp nền của chế độ (chia đội, điểm thả, hồi sinh, tính điểm, kết thúc) |
| `modes/arena_mode.gd` | Đấu Trường |
| `world_manager.gd` | Quản lý bản đồ đang chạy: ≤ 3 bản đồ / chế độ, ≤ 100 người / bản đồ, xếp nhóm vào chung đội, máy lấp chỗ |
| `world_screen.gd` | Màn chơi: camera theo nhân vật, vẽ theo chunk, HUD, bảng xếp hạng, tin hạ gục |
| `world_minimap.gd` | Bản đồ nhỏ |

## Bản đồ (khớp ảnh mẫu)

Bố cục: tây bắc **Xứ Tuyết** • bắc **Lâu Đài** • đông bắc **Núi Lửa Đầu Lâu** • tây **Rừng Nhà Cây** •
giữa **Thảo Nguyên** + đài phun nước • đông **Sa Mạc Kim Tự Tháp** • tây nam **Thành Phố Công Nghệ** •
nam **Vườn Anh Đào** • đông nam **Cảng Hải Tặc** (vịnh nước nông). Đảo nổi giữa trời, mép đảo có vách đất,
2 sông lớn chảy bắc → nam đổ thành thác ở mép đảo, sông nhánh đổ ra vịnh. Đường cát vàng: đường xuyên tâm
từ đài phun nước tới từng vùng, 2 vành đai, lưới đường mỗi 22 ô (bỏ ngẫu nhiên ~30% đoạn → thành mê cung);
đường cắt sông thì thành cầu gỗ.

Mỗi vùng dùng **bộ ô gốc Survivor Boom** có màu khớp ảnh (nền, đường, hộp, khối cứng): Thảo Nguyên Tile18/Tile01/Tile00/Tile61,
Tuyết Tile02, Núi Lửa Tile73 (dung nham) + Tile09/Tile21, Rừng Tile05, Sa Mạc Tile01/Tile31, Công Nghệ Tile03/Tile36,
Anh Đào Tile61/Tile69/Tile23, Hải Tặc Tile04/Tile07, Lâu Đài Tile10, nước Tile30. Danh sách đầy đủ ở `WorldDef.BIOMES`.

Bản đồ seed 7: 250.000 ô • 88.852 hộp • **9.873 khối cứng = 10,00%** tổng số khối • 400 điểm thả
(trên đường/quảng trường, cách nhau ≥ 18 ô, mỗi điểm dọn sạch 3×3 cho cả đội 4 người) • mọi vùng đất đều tới được
(bước "liên thông" tự bắc cầu). Sinh mất ~0,6 giây.

## Kiến trúc chịu tải 100 người

Đo bằng `tools/world_bench.gd` (100 máy, đội 2 người, 3 phút, 1 nhân CPU, chế độ không màn hình):
**trung bình 2,5 ms/nhịp, tệ nhất 5,4 ms** (ngân sách 33 ms ở 30 nhịp/giây ≈ dùng 7–8% một nhân).
Màn chơi thật: 144 FPS (giới hạn màn hình), 16–24 chunk đang hiện.

Mô phỏng (`WorldSim`):
1. **Nhịp cố định 30 Hz** tách khỏi tốc độ vẽ; khi vẽ nội suy `px,py → x,y` nên vẫn mượt ở 60/144 Hz.
2. **Lưới phẳng** `PackedByteArray` 250 KB/lớp thay cho mảng lồng nhau: truy cập O(1), gửi mạng/sao chép rẻ.
3. Bóng, tia nước, vật phẩm, hộp đang vỡ là **Dictionary theo chỉ số ô** → "ô này có tia nước không?" là O(1),
   không quét cả bản đồ.
4. **Lưới không gian (bucket 8×8 ô)** cho người và bóng: tìm người gần (cứu/chọc bóng/AI), tìm bóng nguy hiểm quanh
   máy chỉ duyệt vài bucket chứ không duyệt 100×100 cặp.
5. **AI chia lượt**: mỗi nhịp chỉ ~1/10 số máy "nghĩ" (BFS giới hạn bán kính 9–12 ô, bản đồ nguy hiểm tính
   cục bộ từ bóng gần), các máy khác chỉ đi theo đường đã tính. Có trần số lần nghĩ mỗi nhịp → không dồn cục
   (đầu trận trước đây 16 ms → nay 5 ms).
6. Máy không thấy địch thì đi về phía kẻ địch gần nhất (quét 100 người, rẻ), hộp chắn thì phá → các đội gặp nhau.

Vẽ (`WorldScreen`):
1. Thế giới trong **SubViewport** riêng: Camera2D đi theo nhân vật (mượt, giới hạn trong bản đồ) mà không kéo theo HUD.
2. Bản đồ chia **chunk 16×16 ô**: chỉ chunk trong khung camera + 1 vòng đệm có Node; ra khỏi tầm thì vào kho dùng lại.
3. Mỗi chunk vẽ nền/khối **một lần** (Godot giữ sẵn lệnh vẽ); chỉ chunk có ô vừa đổi (hộp vỡ) mới vẽ lại.
   Nền và khối là 2 lớp riêng; lớp khối sắp theo y → khối cao ở hàng dưới đè đúng lên hàng trên.
4. Người, bóng, tia, vật phẩm: chỉ vẽ cái **trong khung camera** (quét vài trăm ô nhìn thấy, không duyệt cả từ điển).
5. Bản đồ nhỏ: ảnh 500×500 dựng một lần, chỉ sửa điểm ảnh ô vừa đổi, đẩy lên GPU ≤ 2 lần/giây.
6. 100 đội không đủ màu áo riêng → **màu theo quan hệ** (mình/đồng đội xanh, địch đỏ) + tên mang màu riêng từng đội
   (tỉ lệ vàng trên vòng màu) + chấm xanh cạnh tên đồng đội.

Hướng đi khi lên mạng (chưa làm, kiến trúc đã sẵn):
- `WorldSim` không đụng tới Node → chạy nguyên trên máy chủ không màn hình; `WorldManager.tick_all()` chạy mọi phòng.
- Chỉ cần gửi **seed** để mọi máy sinh cùng bản đồ; sau đó gửi thay đổi ô (`WorldMap.changed_cells`).
- Gửi trạng thái theo **vùng quan tâm** (chunk quanh mỗi người) thay vì cả 100 người cho mọi người.
- Nếu cần nhiều phòng trên một máy chủ: mỗi `WorldInstance` chạy trên một luồng (`WorkerThreadPool`), vì các phòng không dùng chung dữ liệu.

## Thêm chế độ mới trên cùng bản đồ

1. Tạo `scripts/world/modes/<ten>_mode.gd` kế thừa `WorldMode`, ghi đè: `id/title`, `respawn_delay` (< 0 = bị loại),
   `spawn_cell`, `respawn_cell`, `on_out/on_rescue/on_tick`, `check_end`, `scoreboard`.
2. Đăng ký: `WorldManager.MODES["<id>"] = preload(...)`.
3. Thêm một dòng vào `Modes.MODES` với `"world": "<id>"` (giống `arena_world`) → sảnh, phòng chờ, `main._start` tự dùng màn bản đồ lớn.

Mỗi chế độ được tối đa **3 bản đồ chạy cùng lúc** (`WorldDef.MAX_INSTANCES`), mỗi bản đồ một seed khác nhau.
Người vào sẽ được xếp vào bản đồ còn chỗ có cùng cỡ đội; hết chỗ thì mở bản đồ mới; cả 3 đầy thì `join()` trả `null`.

## Kiểm thử

```
# sinh bản đồ + ảnh xem trước (1 điểm ảnh/ô) + thống kê
Godot_console.exe --headless --path E:\bom-godot -s tools/world_bench.gd -- gen 7 C:/x/map.png
# đo tải: 100 máy, <giây>, <cỡ đội>
Godot_console.exe --headless --path E:\bom-godot -s tools/world_bench.gd -- sim 180 2
# chụp màn chơi: --test world <cỡ đội> <giây> [zoom] [c r] [end|trap] <ảnh>
Godot_console.exe --path E:\bom-godot -- --test world 2 8 1.0 250 255 C:/x/center.png
```

## Cập nhật luật (bản hiện tại — thay cho các mục cũ ở trên nếu khác)
- Mỗi chế độ LUÔN có **2 bản đồ** chạy song song (`WorldDef.MAX_INSTANCES = 2`), do `WorldHost` (node nền trong main) chạy 30 nhịp/giây kể cả khi người chơi ở sảnh. Vào chế độ → xếp vào bản đồ ít người thật hơn. Rời → `WorldManager.leave(inst, team)` chỉ xoá đội mình, bản đồ chạy tiếp.
- **Không có thời gian**: Đấu Trường mặc định không hết giờ, không mốc hạ gục, không màn kết thúc (truyền `time`/`kill_goal` > 0 nếu chế độ khác cần).
- Mỗi bản đồ luôn có **10 bot**; điểm thả (người và bot) cách người đội khác ≥ 25 ô; hồi sinh cạnh đồng đội gần nhất nếu còn.
- **Hộp mọc lại** ở chỗ cũ sau **3 phút** (`WorldSim.REGROW_TIME`), chỉ khi ô trống và không ai trong vòng 4 ô (chưa được thì thử lại sau ~8–12 giây). Hộp vỡ rơi đồ 30%, loại ngẫu nhiên theo `ITEM_ODDS`.
- Kiểm tra: `-s tools/world_bench.gd -- regrow 8` (2 bản đồ, 8 phút: hộp mọc lại, đồ rơi, rời map).

## Cập nhật lần 2
- Khối không phá được = **20%** (cứng + hộp). Vùng trung tâm (thảo nguyên, bán kính 105 ô quanh đài phun nước): **50% hộp thành bụi ẩn thân** (`WorldDef.BUSH`): đi xuyên qua, tia nước xuyên qua, không phá được; kẻ địch đứng trong bụi (hoặc tàng hình) thì người khác/máy không thấy trừ khi đứng sát (≤1,5 ô) hoặc dùng Kính soi/Ra đa.
- Hộp rơi **mọi vật phẩm** của trận thường (`WorldSim.ITEM_ODDS`): bóng, sức nổ, giày, tối đa, đá bóng, bóng điều khiển (phím R), thuốc nổ cực đại, quỷ đỏ, 4 thú cưỡi (đỡ 1 lần dính nước), kim, khiên + **xu**: đồng = 1 xu, bạc = 3 xu, vàng = 10 xu, túi xu = 5 vàng. Rời bản đồ → xu nhặt được cộng vào ví.
- Thanh vật phẩm túi đồ (phím 1–6, Ctrl) + joystick/nút bóng cảm ứng dùng chung `TouchPad` của trận thường (qua bộ chuyển `_PadView`).
- HUD: bản đồ nhỏ góc phải trên (hiện mọi người chơi; bấm để phóng to giữa màn, phím M), nút **🏆 Xếp hạng** (Tab) mở bảng từng người xếp theo hạ gục: Hạ / Cứu / Chết / Tiền, nút **⚙** chỉnh thu phóng (cho điện thoại).

## Bản đồ 2 (bố cục riêng)
- Mỗi chế độ vẫn chạy 2 bản đồ song song: **Bản đồ 1** = `WorldGen` (bố cục theo ảnh mẫu), **Bản đồ 2** = `WorldGen2` (`scripts/world/world_gen2.gd`).
- Bản đồ 2: đảo tròn; giữa là Thị Trấn Đồ Chơi (Tháp Đồng Hồ) có hào nước tròn; 8 vùng hình quạt theo chiều kim đồng hồ từ bắc:
  Lễ Hội Tuyết, Hầm Mộ Ma Ám, Mỏ Pha Lê, Đầm San Hô, Nông Trại Nắng, Căn Cứ Quân Sự, Phố Neon, Vương Quốc Kẹo — mỗi vùng một công trình.
  Sông vòng bán kính ~150 + 4 kênh nan hoa; đường: 8 đại lộ nan hoa, 5 đường vòng, hẻm theo toạ độ cực; khối cứng xếp lưới kim cương.
- Bộ ô ở `WorldDef.BIOMES2` / `BUSHES2`: hộp, khối cứng, bụi **không trùng** Bản đồ 1. `WorldMap.layout` / `WorldMap.center` cho biết bản đồ thuộc bố cục nào.
- Thử: `world_bench.gd -- gen <seed> <png> 1`; vào thẳng Bản đồ 2: `--test world 2 3 1.0 250 262 map2 <png>`.
