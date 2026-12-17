# PLAN — Đưa 8 chế độ chơi lên bản đồ lớn (Bản đồ 1 + Bản đồ 2)

**Tiến độ:** ✅ Hệ thống Đại Chiến / Truyền Thống (nút thay "Đổi kênh", mặc định Đại Chiến) • ✅ Khung vòng lặp (`modes/round_mode.gd`) • ✅ Sinh Tồn (`modes/survival_mode.gd`) • ✅ Xác Sống (`modes/zombie_mode.gd`) • ✅ Bom Hẹn Giờ (`modes/time_bomb_mode.gd`) • ✅ Tô Màu Sàn (`modes/paint_mode.gd`) • ✅ Siêu Cấp (`modes/super_mode.gd`) • ✅ Bảo Vệ VIP (`modes/vip_mode.gd`) • ✅ Anh Hùng (`modes/hero_mode.gd`) • ✅ Săn Boss (`modes/boss_mode.gd`) — đủ 8 chế độ Đại Chiến (đang hiện "Sắp ra mắt" ở đại sảnh).

> Bản để duyệt trước khi làm. Đấu Thường (= Đấu Trường 500×500) đã xong → giữ nguyên. **Hồi Sinh không làm bản bản đồ lớn.**
> 8 chế độ cần làm: **Siêu Cấp, Săn Boss, Xác Sống, Tô Màu Sàn, Bảo Vệ VIP, Anh Hùng, Sinh Tồn, Bom Hẹn Giờ**.

---

## 0. Khung chung cho mọi chế độ

### 0.1 Không bao giờ kết thúc trận — chơi theo VÒNG LẶP
Mỗi chế độ chạy mãi trên bản đồ, chia thành các **vòng** nối tiếp nhau:

```
┌──────────────┐   ┌──────────────┐   ┌──────────────┐   ┌──────────────────┐
│ CHUẨN BỊ 10s │ → │  ĐANG ĐẤU    │ → │ TỔNG KẾT 10s │ → │ TÁI TẠO BẢN ĐỒ   │ ─┐
│ thả theo đội │   │ (luật riêng) │   │ thắng/xếp hạng│  │ hộp/nền/lớp phủ  │  │
└──────────────┘   └──────────────┘   └──────────────┘   └──────────────────┘  │
        ▲                                                                       │
        └───────────────────────────────────────────────────────────────────────┘
```

- **Chuẩn bị:** mọi người bất tử, không đặt được bóng, đếm ngược 3-2-1 trên màn hình.
- **Tổng kết:** hiện bảng kết quả vòng (đội thắng, MVP, phần thưởng xu/EXP/RP), mọi người bất tử.
- **Tái tạo bản đồ:** khôi phục bản đồ về đúng lúc mới sinh. Mình chụp lại bản đồ một lần khi tạo, nên khôi phục chỉ mất vài ms, không phải sinh lại 0,6 giây. Sau đó xoá bóng, tia nước, vật phẩm và lớp riêng của chế độ (sơn, nền sụp…).
- **Người vào giữa vòng:** tuỳ chế độ, được vào ngay hoặc **xem** (camera theo đồng đội) tới vòng sau. Mỗi chế độ ghi rõ bên dưới.
- **Bảng xếp hạng:** 2 tab: **Vòng này** và **Tổng** (cộng dồn từ lúc vào bản đồ).
- **Phần thưởng:** trả theo từng vòng, không đợi tới lúc thoát.
- **Chỉ số khi vỡ bóng:** vẫn reset về mặc định (đúng luật bạn đã yêu cầu).

### 0.2 Đội và phe
- **Đội** = một phòng (1–4 người, gồm máy bạn thêm). Đây là cách hiện tại.
- **Phe** = nhóm nhiều đội, dùng cho chế độ đánh theo phe: Siêu Cấp có 2 phe, Tô Màu Sàn và Bảo Vệ VIP có 4 phe.
  - Cả đội luôn vào chung một phe.
  - Hệ thống cân bằng số người giữa các phe, máy lấp chỗ thiếu.
  - Hết mỗi vòng, đổi phe/đổi căn cứ để công bằng.

### 0.3 Mốc địa hình dùng chung (2 bản đồ)
Bộ sinh bản đồ sẽ xuất thêm danh sách **mốc** (tâm, công trình từng vùng, vùng nước, cầu) để các chế độ dùng.

| | Bản đồ 1 (đảo cổ điển) | Bản đồ 2 (đảo tròn) |
|---|---|---|
| Tâm | Đài phun nước – Thảo Nguyên | Tháp Đồng Hồ – Thị Trấn Đồ Chơi (có hào nước, 8 cầu) |
| 2 phe (Tây/Đông) | Tây: Tuyết, Rừng, Công Nghệ • Đông: Núi Lửa, Sa Mạc, Hải Tặc • Giữa 2 sông: Lâu Đài, Thảo Nguyên, Anh Đào = **chiến tuyến** | Tây: Quân Sự, Phố Neon, Kẹo • Đông: Ma Ám, Mỏ, San Hô • Bắc (Tuyết Lễ Hội) + Nam (Nông Trại) + Thị Trấn = **chiến tuyến** |
| 4 phe (4 góc) | TB Xứ Tuyết • ĐB Núi Lửa • TN Công Nghệ • ĐN Cảng Hải Tặc | B Cây Thông Lớn • Đ Hang Pha Lê • N Kho Thóc • T Tòa Thị Chính |

### 0.4 Phòng chờ
- **Giữ cả hai**: mỗi chế độ trong danh sách (như ảnh) có thêm lựa chọn **Trận nhỏ (8 người, bản đồ cũ, giữ nguyên)** / **Bản đồ lớn (100 người)**. Hồi Sinh chỉ có ở Trận nhỏ.
- Chế độ nào cũng có khung chọn **Bản đồ 1 / Bản đồ 2 / Tự động** (đã làm).
- Mỗi chế độ có **2 bản đồ chạy song song**: một Bản đồ 1, một Bản đồ 2.

---

## 1. 🏆 SIÊU CẤP — Chiến Tuyến Hai Phe (có RP)

**Ý tưởng:** 50 Đỏ đấu 50 Xanh, đánh 3 hiệp, thắng 2 hiệp thì thắng trận, được cộng hoặc trừ RP như Siêu Cấp gốc.

**Bố trí bản đồ**
- **Căn cứ mỗi phe:**
  - Bản đồ 1: Đỏ ở Rừng (Tây), Xanh ở Sa Mạc (Đông).
  - Bản đồ 2: Đỏ ở Phố Neon, Xanh ở Hang Pha Lê.
  - Căn cứ là vùng tròn bán kính 12 ô:
    - phe địch vào là bị đẩy ra;
    - phe nhà đứng trong được bất tử 2 giây sau khi hồi sinh.
- **3 cờ chiếm giữ ở chiến tuyến:**
  - Bản đồ 1: Lâu Đài (B), Đài phun nước (giữa), Vườn Anh Đào (N).
  - Bản đồ 2: Cây Thông (B), Tháp Đồng Hồ (giữa), Kho Thóc (N).
  - Mỗi cờ là vùng 5×5. Phe nào đứng trong vùng đông hơn thì thanh chiếm chạy về phía mình.

**Vòng lặp**
1. **Chuẩn bị 10s:** mỗi phe thả ở căn cứ của mình.
2. **Hiệp đấu, 5 phút mỗi hiệp:**
   - Hạ 1 người được 1 điểm.
   - Giữ mỗi cờ được 1 điểm mỗi 5 giây.
   - Vỡ bóng thì hồi sinh sau 5 giây, cạnh đồng đội; đồng đội không còn ai sống thì về căn cứ.
   - Hiệp kết thúc khi:
     - phe nào đạt **150 điểm** trước, hoặc
     - hết 5 phút, khi đó phe nhiều điểm hơn thắng hiệp.
3. **Hết hiệp:** 10 giây nghỉ, tái tạo hộp, đổi căn cứ hai phe cho nhau, rồi sang hiệp sau.
4. **Phe thắng 2 hiệp thì thắng trận:**
   - Người phe thắng được +RP, phe thua bị −RP.
   - Mức RP dao động theo đóng góp cá nhân: hạ gục, cứu, thời gian giữ cờ.
   - Hiện bảng tổng kết trận 15 giây.
   - Chia lại phe để cân bằng (cả đội vẫn đi chung), rồi quay lại bước 1.

**Người vào giữa chừng:** vào ngay, xếp vào phe ít người hơn.

**Máy (AI):** 60% đi chiếm hoặc giữ cờ gần nhất, 40% săn địch trên chiến tuyến; máy nào đang ở gần căn cứ bị tấn công thì quay về.

---

## 2. 👾 SĂN BOSS — Chiến Dịch 3 Màn (đánh chung)

**Ý tưởng:** 100 người cùng đánh quái, nhưng **các đội vẫn nhốt được nhau**. Chạm quái là bị nhốt; đồng đội chạm vào để cứu.

**Bố trí bản đồ**
- **Ổ quái:** mỗi vùng có một ổ quái đặt tại công trình của vùng: 9 vùng ở Bản đồ 1, 8 vùng quanh Thị Trấn ở Bản đồ 2.
- **Loại quái theo vùng**, dùng hình quái gốc của game:
  - Bản đồ 1: quái băng ở Xứ Tuyết, quái lửa ở Núi Lửa…
  - Bản đồ 2: ma ở Hầm Mộ, quái kẹo ở Vương Quốc Kẹo…
- **Đấu trường Boss:**
  - Bản đồ 1: sân Lâu Đài (phía Bắc).
  - Bản đồ 2: Thị Trấn Đồ Chơi; hào nước tròn là vòng đấu, 8 cây cầu là cửa vào.

**Vòng lặp (một chiến dịch) — mở khoá theo từng đội**
1. **Quái thường** sinh liên tục ở mọi ổ quái. Mỗi đội (hoặc người chơi đi một mình) có bộ đếm riêng.
2. **Quái tinh anh** canh ở ổ quái của 4 vùng ngẫu nhiên.
   - Đội **chưa hạ đủ 100 quái thường**: bóng của đội đó **không gây sát thương** lên quái tinh anh (tia nước đi xuyên, hiện chữ "Cần 100 quái thường").
   - Đội hạ đủ 100: mở khoá, bóng đánh được quái tinh anh. HUD hiện tiến độ "Quái thường 63/100 🔒".
3. **Đại Boss** xuất hiện ở đấu trường Boss khi toàn bản đồ hạ hết quái tinh anh.
   - Chỉ đội **đã mở khoá** (đủ 100 quái thường) mới gây sát thương lên boss.
   - Máu boss tăng theo số người; mỗi 20 giây đổi chiêu; còn 30% máu thì nổi giận.
4. **Boss bị hạ:** thưởng theo % sát thương lên boss + số quái đã hạ; đòn cuối được thêm thưởng. Tổng kết 15 giây, tái tạo bản đồ, **bộ đếm 100 quái của mọi đội về 0**, chiến dịch sau khó hơn (quái +25% máu).

**Các đội vẫn được nhốt nhau** (không tắt bắn nhầm): vừa đánh quái vừa phải đề phòng đội khác.

**Hồi sinh:** sau 4 giây, cạnh đồng đội.

**Người vào giữa chừng:** vào ngay.

**Nếu không ai hạ được boss trong 6 phút:** boss bỏ đi, chiến dịch thất bại, không có thưởng boss. Tái tạo bản đồ rồi lặp lại cùng chu kỳ.

> **Cần làm mới:** hệ thống quái cho bản đồ lớn gồm di chuyển, AI đuổi người và chia lưới để chạy nhanh, giống cách máy chơi đang làm.

---

## 3. 🧟 XÁC SỐNG — Đại Dịch (vòng 5 phút)

**Ý tưởng:**
- Đầu vòng, **10% số người** (khoảng 10 người) bị chọn ngẫu nhiên làm xác sống.
- Xác sống chạm người là người đó trúng độc 6 giây. Uống thuốc giải kịp thì khỏi, không thì hoá xác sống.
- Bóng nước bắn trúng xác sống làm nó choáng 3 giây, không giết được.
- Xác sống chạy nước rút bằng Space/E.

**Bố trí bản đồ**
- **Ổ dịch, nơi xác sống xuất hiện:**
  - Bản đồ 1: Núi Lửa Đầu Lâu.
  - Bản đồ 2: Hầm Mộ Ma Ám.
- **Nhà an toàn:**
  - Bản đồ 1: 4 nhà; Bản đồ 2: 4 nhà ở 4 công trình.
  - Xác sống vào nhà an toàn bị chậm 50%.
  - Nhà an toàn **đóng dần** theo thời gian: phút 2 đóng 1 nhà, phút 3 đóng thêm 1…
- **Thuốc giải:**
  - Mỗi 30 giây rơi 6 lọ ở các quảng trường.
  - Bản đồ 2 có thêm 1 lọ cố định trên Tháp Đồng Hồ.
- **Ánh sáng:** bản đồ tối dần trong 60 giây cuối để tăng không khí.

**Vòng lặp**
1. **Chuẩn bị 10s:**
   - Mọi người thả ngẫu nhiên theo đội.
   - 10% xác sống đầu tiên xuất hiện ở ổ dịch.
   - Nếu được, ưu tiên chọn người chưa làm xác sống ở vòng trước.
2. **Đấu 5 phút.** Hai cách kết thúc:
   - Hết người thì **xác sống thắng**.
   - Hết giờ mà còn người sống thì **người sống thắng**; người sống sót được thưởng.
3. **Tổng kết:**
   - Thưởng người sống sót.
   - Xác sống được tính điểm theo số người lây nhiễm.
4. **Bắt đầu lại:** mọi người trở lại làm người, tái tạo bản đồ, quay lại bước 1.

**Thống kê luôn hiện trên đầu màn hình:** 🧟 số xác sống • 🙂 số người còn sống trên bản đồ (cập nhật trực tiếp).

**Không có vỡ bóng hay hồi sinh trong chế độ này:** bị lây thì chơi tiếp bằng vai xác sống.

**Người vào giữa chừng:**
- Nếu vòng mới qua chưa tới nửa thời gian thì vào làm người.
- Từ nửa vòng trở đi thì vào làm xác sống.

---

## 4. 🎨 TÔ MÀU SÀN — Đại Chiến 4 Màu (vòng 10 phút)

**Ý tưởng:**
- 4 phe: Đỏ, Xanh, Lục, Vàng.
- Tia nước sơn nền theo màu phe của người đặt bóng.
- Phe chiếm nhiều % sàn nhất khi hết vòng thì thắng.

**Bố trí bản đồ**
- **Căn cứ 4 phe:**
  - Bản đồ 1: Xứ Tuyết, Núi Lửa, Công Nghệ, Hải Tặc.
  - Bản đồ 2: Cây Thông, Hang Pha Lê, Kho Thóc, Tòa Thị Chính.
  - Đầu vòng, sàn quanh căn cứ (bán kính 8 ô) được sơn sẵn màu phe.
- **Thùng sơn:**
  - Mỗi 45 giây xuất hiện 9 thùng (Bản đồ 1) hoặc 8 thùng (Bản đồ 2) ở các công trình.
  - Nhặt được thì bóng tiếp theo sơn ô vuông 5×5 thay vì theo hình chữ thập.
- **Ô vàng ở tâm:**
  - Bản đồ 1: Đài phun nước; Bản đồ 2: Thị Trấn Đồ Chơi.
  - Sàn ở tâm **tính điểm gấp đôi**.
- Không sơn được nước, hào và vực.
- Bản đồ nhỏ hiện màu sơn trực tiếp.

**Vòng lặp**
1. **Chuẩn bị 10s:** thả ở căn cứ phe.
2. **Đấu 10 phút:**
   - Vỡ bóng thì hồi sinh sau 3 giây, cạnh đồng đội; không còn ai thì về căn cứ.
   - Thanh % của 4 phe luôn hiện trên đầu màn hình.
3. **Hết giờ:**
   - Phe nhiều % nhất thắng.
   - Hiện cảnh toàn bản đồ đã sơn trong 10 giây.
4. **Bắt đầu lại:**
   - Xoá sơn, tái tạo hộp.
   - **Xoay căn cứ** theo chiều kim đồng hồ để phe nào cũng được thử các góc.
   - Quay lại bước 1.

**Chia phe:** mỗi đội được thả **ngẫu nhiên** vào một phe, nhưng luôn **cân bằng số người** giữa 4 phe (lệch tối đa = cỡ 1 đội; máy lấp chỗ thiếu). Hết vòng chia lại.

**Người vào giữa chừng:** vào ngay, xếp vào phe ít người hơn.

---

## 5. 🚩 BẢO VỆ VIP — 4 Đội Trưởng (vòng tới khi còn 1 VIP)

**Ý tưởng:**
- 4 phe, mỗi phe có **1 Đội Trưởng (VIP)**:
  - VIP to hơn, có vương miện, và hiện trên bản đồ nhỏ cho **mọi người** thấy;
  - VIP có thêm 1 khiên, nhưng chạy chậm hơn 10%.
- Hạ VIP của phe địch thì phe đó **bị loại khỏi vòng**.

**Bố trí bản đồ**
- **4 pháo đài** ở 4 vị trí giống Tô Màu Sàn.
  - Mỗi pháo đài có tường khối cứng và **3 cổng**.
  - Tường bị phá thì mọc lại sau 60 giây.
- **Trạm hồi khiên** ở tâm:
  - Bản đồ 1: Đài phun nước; Bản đồ 2: Tháp Đồng Hồ.
  - Đây là chỗ nguy hiểm, nhưng VIP đứng đó 10 giây thì được thêm 1 khiên.

**Vòng lặp**
1. **Chuẩn bị 10s:**
   - Chọn VIP mỗi phe: ưu tiên người thật bấm "Muốn làm VIP", không có ai thì chọn ngẫu nhiên.
   - VIP xoay vòng, không ai làm 2 vòng liền.
2. **Đấu, tối đa 8 phút:**
   - Lính vỡ bóng thì hồi sinh sau 3,5 giây, **cạnh VIP phe mình**.
   - VIP bị nhốt thì lính được 4,2 giây để cứu; không cứu kịp thì VIP vỡ bóng **và cả phe bị loại**.
   - Lính phe bị loại thành người xem: camera theo phe khác, có thể chuyển qua lại.
   - Hết 8 phút mà còn từ 2 VIP trở lên: phe hạ nhiều VIP nhất thắng, hoà thì phe nhiều hạ gục hơn thắng.
3. **Kết thúc vòng:**
   - Còn 1 VIP thì phe đó thắng.
   - Người hạ VIP được thưởng lớn; VIP sống sót được danh hiệu "Đội Trưởng Thép".
4. **Bắt đầu lại:** tái tạo tường và hộp, xoay pháo đài, quay lại bước 1.

**Người vào giữa chừng:**
- Phe mình còn sống thì vào ngay.
- Phe đã bị loại thì xem tới vòng sau.

---

## 6. ⚔️ ANH HÙNG — Lên Cấp Mở Kỹ Năng (mùa 15 phút)

**Ý tưởng:**
- Đánh theo đội như Đấu Trường, nhưng có **cấp anh hùng 1→10**.
- Phá hộp được 1 EXP, hạ người được 5 EXP, cứu đồng đội được 2 EXP.
- Phím E dùng kỹ năng theo vai chọn trong phòng: Chiến Binh hoặc Pháp Sư.
- Cấp càng cao, kỹ năng càng mạnh và hồi chiêu càng nhanh:
  - Cấp 4: mở kỹ năng thứ 2 (phím R).
  - Cấp 8: mở chiêu cuối (phím T).

**Bố trí bản đồ**
- **Đền thờ:**
  - Có 9 đền ở 9 công trình (Bản đồ 1), hoặc 8 đền quanh tâm cộng 1 ở tâm (Bản đồ 2).
  - Đứng chiếm đền 8 giây thì đội được **+50% EXP trong 60 giây**.
  - Đội khác có thể cướp đền.
- **Đỉnh Anh Hùng ở tâm:**
  - Bản đồ 1: Đài phun nước; Bản đồ 2: Thị Trấn Đồ Chơi.
  - Đứng trong vùng này được nhân đôi EXP, nhưng **không có bụi** để trốn.
- **Hộp vàng:** 2% số hộp là hộp vàng, phá được 5 EXP.

**Vòng lặp (theo mùa)**
- **Mùa kéo dài 15 phút.**
  - Trong mùa, vỡ bóng thì hồi sinh sau 3 giây và **mất 1 cấp**. Chỉ số bom/tốc độ/độ dài vẫn reset như luật chung.
  - Hạ người cấp cao hơn mình được thưởng EXP theo chênh lệch cấp.
- **Hết mùa:**
  - Vinh danh **Top 3 Anh Hùng** (thưởng xu, danh hiệu hiện cạnh tên trong mùa sau).
  - Mọi người về cấp 1, tái tạo bản đồ, sang mùa mới.
- **Người vào giữa chừng:** vào ngay ở cấp 1. Nếu mùa đã qua hơn nửa thì vào cấp 3 để đuổi kịp.

---

## 7. 🌊 SINH TỒN — Đảo Sụp (vòng tới khi hết người sống)

**Ý tưởng (theo yêu cầu của bạn):**
- Không hồi sinh.
- **Các lớp nền biến mất dần** từ ngoài vào trong. Ai đứng trên nền sụp là rơi xuống và bị loại.
- Khi **trên bản đồ không còn ai sống**: tái tạo lại bản đồ, thả ngẫu nhiên mọi người theo đội, đấu tiếp. Không có lúc kết thúc trận.

**Cách nền biến mất**
- **Tâm vùng an toàn cuối:** mỗi vòng chọn ngẫu nhiên một công trình, nên mỗi vòng khác nhau.
- **Thứ tự sụp:**
  - Nền sụp theo từng **lớp hình tròn** quanh tâm đó.
  - Ô nằm ngoài vòng an toàn **nhấp nháy đỏ 8 giây** rồi mới sụp, thành vực hoặc nước.
  - Các lớp gần tâm sụp nhanh dần.
- **Theo từng bản đồ:**
  - Bản đồ 1: hình dạng đảo vuông bo góc nên sụp từ 4 góc vào trước.
  - Bản đồ 2: đảo tròn sụp đều. Sông vòng ở bán kính 150 cạn nước khi lớp sụp tới.
- **Lịch sụp:**

| Thời điểm | Bán kính vùng an toàn |
|---|---|
| 0–60s | Không sụp (giai đoạn nhặt đồ) |
| 60s | 200 |
| 120s | 150 |
| 180s | 100 |
| 240s | 60 |
| 300s | 30 |
| 360s | 12 |
| 420s | 0 (sụp hết) |

**Hỗ trợ trong vòng**
- **Hành trang đầu vòng:** 4 khiên và 2 kim (giống Sinh Tồn gốc).
- **Thùng tiếp tế:**
  - Mỗi 45 giây rơi 5 thùng **bên trong vùng an toàn**, có báo trên bản đồ nhỏ.
  - Trong thùng có khiên, kim, giày, bóng hoặc nước, và hiếm khi có thuốc chạy nhanh.
- **Hộp:** không mọc lại trong chế độ này.

**Vòng lặp**
1. **Chuẩn bị 10s:**
   - Tái tạo bản đồ: nền, hộp, sông.
   - **Rải đều** các đội và người chơi khắp bản đồ: cả đội đứng chung, các đội cách nhau ≥ 25 ô.
2. **Đấu:**
   - Vỡ bóng hoặc rơi xuống vực thì bị loại, chuyển sang xem đồng đội (hoặc người hạ mình).
   - **Còn 1 đội sống thì đội đó thắng vòng:**
     - Thông báo đội thắng.
     - Nền tiếp tục sụp thật nhanh, khoảng 15 giây là hết đảo, theo đúng ý "không còn người nào sống".
     - Đội thắng được thưởng ngay khi được công bố, nên rơi xuống lúc đó không bị tính thua.
3. **Không còn ai sống:** tổng kết 10 giây (Top đội, số hạ, thời gian sống), rồi quay lại bước 1.

**Người vào giữa vòng:** xem trận đang diễn ra, vào ở vòng sau. Nếu vòng mới bắt đầu dưới 30 giây thì vào ngay.

---

## 8. ⏰ BOM HẸN GIỜ — Chuyền Bom (liên tục, vòng tính điểm 5 phút)

**Ý tưởng:**
- Số bom = **10% số người đang có trên bản đồ** (100 người → 10 quả; ít người hơn thì ít bom hơn, tối thiểu 1). Phát ngẫu nhiên.
- Người cầm bom có 25 giây.
- Người cầm bom chạm người đội khác thì chuyền bom sang. Người vừa đưa bom không nhận lại được trong 2 giây.
- Người cầm bom chạy nhanh hơn 20% và hiện trên bản đồ nhỏ cho mọi người.
- **Giao diện riêng khi mình đang cầm bom:** khung cảnh báo đỏ nhấp nháy quanh màn hình + dòng chữ lớn "BẠN ĐANG CẦM BOM HẸN GIỜ!" + đồng hồ đếm ngược số giây còn lại; quả bom hiện trên đầu nhân vật.

**Bố trí bản đồ**
- **Bom xuất hiện** ở chỗ đông người nhất: quả bom mới được trao cho người đứng gần cụm đông nhất.
- **Ô chuyển phát nhanh:**
  - Bản đồ 1: 4 bệ phóng ở 4 cầu lớn.
  - Bản đồ 2: 8 cầu vào Thị Trấn.
  - Người cầm bom đứng trên đó thì bị "bắn" sang ô phóng đối diện, giúp thoát hoặc đuổi.
- **Vùng cấm ở tâm:**
  - Bản đồ 1: Đài phun nước; Bản đồ 2: Thị Trấn.
  - Ở đây bom đếm nhanh gấp 2, nên không ai muốn trốn ở đó.

**Khi bom nổ (hết 25 giây)**
- Người cầm bom **bị loại**, hồi sinh sau 5 giây.
- Vụ nổ to 5×5 nhốt mọi người xung quanh.
- 3 giây sau, một quả bom mới được trao cho người ngẫu nhiên khác.

**Tính điểm**
- Mỗi 10 giây sống mà không cầm bom: +1 điểm.
- Mỗi lần chuyền bom: +2 điểm.
- Bị nổ khi đang cầm bom: −5 điểm.
- Bị vụ nổ nhốt: −1 điểm.

**Vòng lặp**
- Trận chạy liên tục.
- Cứ mỗi 5 phút chốt bảng điểm vòng, thưởng Top 3, rồi về 0 điểm vòng. Điểm tổng vẫn giữ.
- Đầu mỗi vòng có 5 giây "tạm ngưng bom": mọi bom tạm tắt, tái tạo hộp, rồi trao lại 10 quả bom.

**Người vào giữa chừng:** vào ngay. Người mới vào không bị nhận bom trong 10 giây đầu.

---

## 9. Thứ tự làm đề xuất

| Bước | Việc | Ghi chú |
|---|---|---|
| A | Khung vòng lặp chung: pha vòng, chụp/khôi phục bản đồ, bảng xếp hạng vòng/tổng, người xem | Mọi chế độ dùng |
| B | Phe 2/4 + mốc địa hình từ 2 bộ sinh bản đồ + lớp phủ (vùng, cờ, căn cứ) trên bản đồ lớn và bản đồ nhỏ | |
| 1 | **Sinh Tồn** | Bạn đã nêu ví dụ, dùng thử luôn khung vòng lặp |
| 2 | **Xác Sống** | Đã có sẵn luật lây độc, thuốc giải |
| 3 | **Bom Hẹn Giờ** | |
| 4 | **Tô Màu Sàn** | Cần lớp sơn 500×500 vẽ nhanh |
| 5 | **Siêu Cấp** | Cờ chiếm giữ, RP |
| 6 | **Bảo Vệ VIP** | Pháo đài, tường mọc lại |
| 7 | **Anh Hùng** | Kỹ năng R/T mới |
| 8 | **Săn Boss** | Nặng nhất: hệ thống quái mới |
| C | Phòng chờ: thêm lựa chọn "Trận nhỏ / Bản đồ lớn" cho 8 chế độ; Hồi Sinh chỉ còn ở trận nhỏ | |

**Kiểm tra sau mỗi chế độ:**
- Chạy mô phỏng 100 máy qua ít nhất 3 vòng trên **cả 2 bản đồ**, đo tốc độ (ms/nhịp).
- Chụp màn hình các pha: chuẩn bị, đang đấu, tổng kết, tái tạo.
- Kiểm tra người vào giữa vòng.

## 10. Đã chốt (theo file "Chế độ.docx")
1. Chế độ trận nhỏ 8 người: **giữ cả hai**, không đổi bản đồ trận nhỏ. Phòng chờ có thêm lựa chọn "Trận nhỏ / Bản đồ lớn".
2. Sinh Tồn: còn 1 đội → công bố thắng, nền sụp nhanh tới hết, vòng mới rải đều các đội cách nhau ≥ 25 ô.
3. Anh Hùng: vỡ bóng **mất 1 cấp**.
4. Săn Boss: **vẫn cho các đội nhốt nhau**; mở khoá đánh quái tinh anh/boss khi đội hạ đủ 100 quái thường.
5. Xác Sống: 10% xác sống + HUD đếm xác sống / người còn sống.
6. Bom Hẹn Giờ: số bom = 10% số người trên bản đồ, chết được hồi sinh, có giao diện "đang cầm bom".
7. Tô Màu Sàn: vòng 10 phút, chia phe ngẫu nhiên nhưng cân bằng số người.
