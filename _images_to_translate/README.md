# Ảnh có chữ cần làm bản tiếng Anh

Game giờ có 2 ngôn ngữ (English / Tiếng Việt, đổi trong Cài đặt). Ảnh gốc tiếng Việt **giữ nguyên**;
bản tiếng Anh đặt vào thư mục con `en/`, **cùng tên file**:

    assets/ui/title/en/<tên file>.webp

Khi chọn English: có ảnh trong `en/` thì dùng ảnh đó; chưa có thì game tự viết chữ thay ảnh (không lộ chữ Việt).
Khi chọn Tiếng Việt: luôn dùng ảnh gốc.

Gợi ý: giữ chiều cao 320 px, nền trong suốt (RGBA), cùng kiểu chữ/màu với ảnh gốc.

## Đang dùng trong game (thư mục `used/`)

| File | Chữ hiện tại | Chữ tiếng Anh | Hiện khi |
|---|---|---|---|
| bat_dau.webp | BẮT ĐẦU | START | Đầu trận |
| chien_thang.webp | CHIẾN THẮNG | VICTORY | Bảng kết quả – thắng |
| that_bai.webp | THẤT BẠI | DEFEAT | Bảng kết quả – thua |
| hoa.webp | HÒA | DRAW | Bảng kết quả – hòa |
| man_1.webp | MÀN 1 | STAGE 1 | Săn Boss |
| man_2.webp | MÀN 2 | STAGE 2 | Săn Boss |
| man_3.webp | MÀN 3 | STAGE 3 | Săn Boss (màn Đại Boss) |
| qua_man_1.webp | QUA MÀN 1 | STAGE 1 CLEAR | Săn Boss |
| qua_man_2.webp | QUA MÀN 2 | STAGE 2 CLEAR | Săn Boss |
| qua_man_3.webp | QUA MÀN 3 | STAGE 3 CLEAR | Săn Boss |

## Có trong dự án nhưng code chưa dùng (thư mục `unused/`, không bắt buộc)

| File | Chữ hiện tại | Chữ tiếng Anh |
|---|---|---|
| san_sang.webp | SẴN SÀNG | READY |
| hiep_1/2/3.webp | HIỆP 1/2/3 | ROUND 1/2/3 |
| het_hiep_1/2/3.webp | HẾT HIỆP 1/2/3 | END OF ROUND 1/2/3 |
| hoan_thanh.webp | HOÀN THÀNH | COMPLETE |
| tam_dung.webp | TẠM DỪNG | PAUSED |

Thư mục `assets/ui/title/glyphs/` (từng chữ cái có dấu tiếng Việt) cũng không được code dùng.

## Đã kiểm tra, không có chữ tiếng Việt
- `assets/` còn lại (bóng, vật phẩm, huy hiệu chế độ/hạng, nút cảm ứng, cửa hàng...) — chỉ có hình, không chữ.
- Ảnh trích từ game gốc `boomviet/data/` — chữ trong đó (START!!, WIN, LOSE, DRAW, EXIT) vốn là tiếng Anh.
