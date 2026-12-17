# Kế hoạch: Chợ, Menu người chơi (chat mật) và Giao dịch

## 0. Điều cần biết trước

Game hiện **chưa có mạng**. Tài khoản và hồ sơ lưu trong `user://` trên từng máy, người chơi khác ở đại sảnh là máy giả lập (`HubScreen._spawn_bots`).

| | Giai đoạn A: chạy trên 1 máy | Giai đoạn B: có máy chủ |
|---|---|---|
| Người mua / bán | Bạn, máy giả lập, các tài khoản khác trên cùng máy | Người thật qua mạng |
| Dữ liệu chợ | `user://market.json` | Cơ sở dữ liệu trên máy chủ |
| Chat mật, giao dịch | Với máy giả lập | Với người thật |
| Chống gian lận | Không (file sửa được) | Máy chủ giữ túi đồ và tiền |

Làm A trước. Giao diện chỉ gọi `MarketService`, `TradeService`, `ChatService`, nên sang B chỉ thay phần bên trong. Ở B, túi đồ và tiền **bắt buộc** chuyển lên máy chủ.

## 1. Chợ

### 1.1 Cách vào
- NPC **Chủ Chợ** ở quảng trường trung tâm đại sảnh.
- Nút **🏪 Chợ** trên thanh trên cùng, cạnh Siêu Thị.

### 1.2 Bán được gì
| Loại | Dữ liệu hiện tại | Ghi chú |
|---|---|---|
| Trang phục, bóng nước, thú cưng, biểu cảm, vệt chạy, trang trí ô | `profile.owned` | Mỗi người 1 cái mỗi loại. Đăng bán thì tự tháo ra |
| Vật phẩm dùng được | `profile.stock` | Bán theo số lượng |
| Xu Đồng / Bạc / Vàng | `profile.xu_b/s/g` | Bán theo số lượng |

Không bán được: 8 biểu cảm miễn phí, thẻ Slot mở rộng.

### 1.3 Dùng gì để mua
Người bán chọn **một** loại tiền cho mỗi tin đăng: **💧 Giọt nước** hoặc **Xu Vàng**.

Lưu ý: hiện 1 Vàng đổi cố định được 200 💧. Nếu Vàng chỉ dùng để đổi ra 💧 thì không ai mua Vàng giá cao hơn 200 💧, và không ai bán thấp hơn. Cho định giá bằng Vàng thì Vàng mới có giá trị riêng trên chợ. Xu Vàng khi đem bán chỉ định giá bằng 💧.

### 1.4 Người bán làm gì
1. Mở Chợ → **Gian hàng của tôi**.
2. Nhập **chủ đề gian hàng** (tối đa 40 ký tự, ví dụ "Cánh đẹp giá rẻ"). Người mua thấy và tìm được theo chủ đề này.
3. Bấm **Đăng bán** → chọn món trong túi → số lượng → loại tiền → giá → xác nhận.
4. Món bị **giữ lại** (trừ khỏi túi) cho tới khi bán được, gỡ tin, hoặc hết hạn.
5. Bán được: tiền (đã trừ phí) vào **Hộp thu tiền**, bấm Nhận.
6. Gỡ tin hoặc hết hạn: món trả về túi.

### 1.5 Người mua làm gì
1. Mở Chợ → duyệt danh mục, tìm kiếm, hoặc vào gian hàng theo chủ đề.
2. Bấm món → xem ảnh, mặc thử, người bán, giá, giá Siêu Thị để so sánh.
3. Chọn số lượng → **Mua** → xác nhận.
4. Món vào túi ngay. Không mua được: tin của chính mình, món đã sở hữu, khi thiếu tiền, tin đã bán.

### 1.6 Danh mục và tìm kiếm (bố cục như Siêu Thị)
- Nhóm: **Tất cả | Trang phục | Đồ Avatar | Nhân vật | Trang trí ô | Vật phẩm | Xu | Khác**, lấy từ `Shop.SLOTS` và `SHOP_GROUPS`.
- Tìm theo: tên hoặc mã món, tên người bán, chủ đề gian hàng.
- Lọc: khoảng giá, loại tiền, "vừa nhân vật của tôi".
- Sắp xếp: mới nhất, giá tăng, giá giảm.
- 2 tab xem: **Món hàng** và **Gian hàng**. Chia trang 40 món.

### 1.7 Luật chợ (số đề xuất, chỉnh được)
| Luật | Giá trị |
|---|---|
| Phí khi bán được | 5% (làm tròn lên) |
| Số tin tối đa mỗi người | 12 |
| Thời hạn tin | 48 giờ |
| Giá cho món có bán ở Siêu Thị | 30% – 500% giá Siêu Thị (quy ra 💧) |

## 2. Menu người chơi và chat mật

Bấm vào nhân vật khác trên bản đồ đại sảnh → menu nổi:

```
┌─ Tên  Lv.12 ──────┐
│ 💬 Tán gẫu mật    │
│ 🤝 Giao dịch      │
│ 🏪 Xem gian hàng  │
│ 👤 Xem thông tin  │
│ 🚫 Chặn           │
└───────────────────┘
```

- Bấm trúng người thì mở menu, không đi tới đó. Nhiều người chồng nhau thì chọn người đứng trước.
- Chat mật: khung chat chuyển sang chế độ "Đến <tên>:", chữ màu tím, không hiện bong bóng trên đầu. Gõ `/w tên nội dung` cũng được. Bấm vào tên trong khung chat để trả lời.
- Người bị chặn không chat mật và không mời giao dịch được.

## 3. Giao dịch trực tiếp

1. A chọn **Giao dịch** → B nhận lời mời (Đồng ý / Từ chối, hết hạn sau 15 giây).
2. Cửa sổ 2 bên: mỗi bên **8 ô đồ** và ô nhập 💧, xu Đồng / Bạc / Vàng.
3. Mỗi người bỏ đồ vào, bên kia thấy ngay.
4. Bấm **Khoá**. Ai đổi nội dung thì **cả hai tự mở khoá**, ô vừa đổi được tô sáng.
5. Cả hai đã khoá → chờ 3 giây → bấm **Xác nhận**.
6. Kiểm tra lại đồ và tiền của cả hai rồi đổi **một lần**. Lỗi bất kỳ thì không bên nào mất gì.

Tự huỷ khi: một bên bấm Huỷ, rời sảnh, hoặc vào trận. Không được giao dịch: món đang treo chợ, món bên kia đã sở hữu.

Giai đoạn A: máy giả lập nhận lời, đưa đồ ngẫu nhiên, chỉ khoá khi thấy đủ giá trị.

## 4. Cấu trúc mã

| File | Việc |
|---|---|
| `scripts/inventory.gd` (mới) | Thêm, bớt, giữ, chuyển đồ và tiền. Chợ và giao dịch dùng chung |
| `scripts/market/market_service.gd` (mới) | Đăng, gỡ, mua, hết hạn, tìm kiếm |
| `scripts/market/market_screen.gd` (mới) | Giao diện chợ |
| `scripts/social/player_menu.gd`, `chat_service.gd` (mới) | Menu người chơi, chat mật, chặn |
| `scripts/trade/trade_service.gd`, `trade_window.gd` (mới) | Trạng thái và giao diện giao dịch |
| `scripts/hub/hub_screen.gd` | Bấm trúng người chơi trong `_click`, chế độ chat mật, NPC chợ |
| `scripts/lobby_screen.gd` | Nút Chợ, mở các cửa sổ |
| `scripts/save_data.gd` | Trường mới trong hồ sơ: chủ đề gian hàng, danh sách chặn, đồ GM |
| `scripts/lang.gd` | Chữ mới |

`lobby_screen.gd` đã rất dài, nên giao diện mới để ở file riêng.

Đồ GM: tài khoản GM được bán và giao dịch (đã chốt khi làm giai đoạn A), dù GM mua miễn phí. Chặn lại bằng `Inventory.BLOCK_GM`. Cần xem lại trước giai đoạn B.

## 5. Thứ tự làm

| Bước | Nội dung | Xong khi |
|---|---|---|
| 1 | `inventory.gd` + kiểm thử chạy không màn hình | Không nhân đôi, không mất đồ khi mua, huỷ, hết hạn |
| 2 | Menu người chơi + chat mật | Bấm vào người, nhắn riêng được |
| 3 | Giao dịch | Đổi đồ với máy giả lập đúng cả hai bên |
| 4 | Chợ: dữ liệu + đăng / mua / gỡ | Hai tài khoản cùng máy mua bán được với nhau |
| 5 | Chợ: danh mục, tìm kiếm, gian hàng theo chủ đề, NPC | Đủ mục 1.6 |
| 6 | (Giai đoạn B) Máy chủ Godot không màn hình, WebSocket | 2 máy khác nhau chat, giao dịch, mua bán được |

Bước 6 là việc lớn riêng: đăng nhập, đồng bộ đại sảnh, lưu dữ liệu, chống gian lận. Nên lập kế hoạch riêng.
