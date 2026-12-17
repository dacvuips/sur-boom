"""Cắt + ghép các mảnh UI sảnh chờ từ sprite sheet (2000x2000, nền trong suốt) ra assets/ui/lobby/.
Cách dùng: python tools/lobby_ui/slice_lobby.py <sheet.webp>
Ảnh xuất ở tỉ lệ 1.5x so với kích thước hiển thị (viewport 1280x720) cho nét khi phóng to."""
import sys, os
from collections import deque
import numpy as np
from PIL import Image

SRC = Image.open(sys.argv[1]).convert('RGBA')
ARR = np.array(SRC)
OUT = os.path.join(os.path.dirname(__file__), '..', '..', 'assets', 'ui', 'lobby')
os.makedirs(OUT, exist_ok=True)
MASK = ARR[:, :, 3] > 40
H, W = MASK.shape


def comp(px, py):
    """mảnh liền khối chứa điểm (px, py) — trả ảnh đã cắt theo mặt nạ (không dính mảnh bên cạnh)"""
    seen = np.zeros_like(MASK)
    q = deque([(py, px)]); seen[py, px] = True
    while q:
        y, x = q.popleft()
        for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            ny, nx = y + dy, x + dx
            if 0 <= ny < H and 0 <= nx < W and MASK[ny, nx] and not seen[ny, nx]:
                seen[ny, nx] = True; q.append((ny, nx))
    ys, xs = np.nonzero(seen)
    y0, y1, x0, x1 = ys.min(), ys.max() + 1, xs.min(), xs.max() + 1
    a = ARR[y0:y1, x0:x1].copy()
    a[:, :, 3] = np.where(seen[y0:y1, x0:x1], a[:, :, 3], 0)
    return Image.fromarray(a), (x0, y0)


def find(px, py):
    """điểm bắt đầu: điểm có alpha gần (px,py) nhất"""
    for r in range(0, 40):
        for dy in range(-r, r + 1):
            for dx in range(-r, r + 1):
                if MASK[py + dy, px + dx]: return comp(px + dx, py + dy)
    raise RuntimeError((px, py))


def save(img, name, width=None, height=None):
    if width or height:
        w, h = img.size
        if width and height: size = (width, height)
        elif width: size = (width, round(h * width / w))
        else: size = (round(w * height / h), height)
        img = img.resize(size, Image.LANCZOS)
    img.save(os.path.join(OUT, name + '.png'))
    print(name, img.size)


def stretch(img, xs, ys, out_w, out_h):
    """9-slice nhiều đoạn: xs/ys = [(a,b,fixed?)...] theo toạ độ ảnh; đoạn không cố định chia đều phần dư"""
    def plan(segs, total):
        fixed = sum(b - a for a, b, f in segs if f)
        flex = [b - a for a, b, f in segs if not f]
        rest = total - fixed
        out = []; k = 0
        for a, b, f in segs:
            if f: out.append((a, b, b - a))
            else:
                out.append((a, b, round(rest * flex[k] / sum(flex)))); k += 1
        return out
    px, py = plan(xs, out_w), plan(ys, out_h)
    res = Image.new('RGBA', (sum(p[2] for p in px), sum(p[2] for p in py)))
    oy = 0
    for ya, yb, hh in py:
        ox = 0
        for xa, xb, ww in px:
            res.paste(img.crop((xa, ya, xb, yb)).resize((ww, hh), Image.LANCZOS), (ox, oy))
            ox += ww
        oy += hh
    return res

K = 1.5  # ảnh xuất = kích thước hiển thị × K

# ---------- logo
logo, _ = find(300, 1250); save(logo, 'logo', width=int(200 * K))

# ---------- biểu tượng thanh điều hướng (Đại Chiến, Nhiệm Vụ, Siêu Thị, Túi Đồ, Bạn Bè, Hướng Dẫn, Thêm)
for name, x in [('nav_home', 95), ('nav_quest', 210), ('nav_shop', 310), ('nav_bag', 410), ('nav_friends', 515), ('nav_guide', 620), ('nav_more', 730)]:
    im, _ = find(x, 1075); save(im, name, height=int(52 * K))

# ---------- thanh tiền tệ
im, _ = find(850, 1072); save(im, 'bar_gem', height=int(38 * K))
im, _ = find(1010, 1072); save(im, 'bar_coin', height=int(38 * K))

# ---------- thẻ chế độ (xanh lá, cam, tím, xanh zombie)
for name, x in [('card_green', 140), ('card_orange', 350), ('card_purple', 555), ('card_zombie', 760)]:
    im, _ = find(x, 960); save(im, name, width=int(176 * K))

# ---------- nút
for name, x in [('btn_blue_pad', 120), ('btn_gold_plus', 290), ('btn_blue', 440), ('btn_gold', 585), ('btn_blue2', 705)]:
    im, _ = find(x, 615); save(im, name, height=42)   # 1x: dùng làm StyleBoxTexture
im, _ = find(1340, 605); save(im, 'arrow_left', height=int(30 * K))
im, _ = find(1280, 605); save(im, 'arrow_right', height=int(30 * K))

# ---------- khung thẻ phòng (kem viền cam) — dùng NinePatch
# room_card.png: ảnh riêng do người dùng cung cấp (372x159) — không cắt từ sheet để khỏi ghi đè

# ---------- khung danh sách phòng: kéo giãn để vừa 920x350 hiển thị
im, _ = find(600, 300)
w, h = im.size  # ~1298x525
panel = stretch(im, [(0, 430, True), (430, 715, False), (715, 1100, True), (1100, w - 60, False), (w - 60, w, True)],
                [(0, 175, True), (175, h - 60, False), (h - 60, h, True)], int(920 * K), int(350 * K))
# cột kéo giãn thứ nhất phải hẹp hơn thứ hai: dựng lại với tỉ lệ cụ thể
def stretch_fixed(img, xs, ys):
    res = Image.new('RGBA', (sum(s[3] for s in xs), sum(s[3] for s in ys)))
    oy = 0
    for ya, yb, _, hh in ys:
        ox = 0
        for xa, xb, _, ww in xs:
            res.paste(img.crop((xa, ya, xb, yb)).resize((ww, hh), Image.LANCZOS), (ox, oy)); ox += ww
        oy += hh
    return res
TW, TH = int(920 * K), int(350 * K)
fixed_w = 430 + 385 + 60
st1 = 120
panel = stretch_fixed(im, [(0, 430, 1, 430), (430, 715, 0, st1), (715, 1100, 1, 385), (1100, w - 60, 0, TW - fixed_w - st1), (w - 60, w, 1, 60)],
                      [(0, 175, 1, 175), (175, h - 60, 0, TH - 235), (h - 60, h, 1, 60)])
save(panel, 'rooms_panel')

# ---------- hồ sơ nhân vật: xoá nhân vật vẽ sẵn (gà) để vẽ nhân vật thật của người chơi
im, (ox, oy) = find(1560, 400)
a = np.array(im)
x0, x1, y0, y1 = 1426 - ox, 1547 - ox, 334 - oy, 475 - oy
for y in range(y0, y1):
    a[y, x0:x1] = a[y, 1550 - ox]   # chép màu nền ngay bên phải cùng hàng (giữ dải chuyển màu dọc)
save(Image.fromarray(a), 'profile_panel', width=int(290 * K))

# ---------- bảng thông báo & chat
im, _ = find(1420, 900); save(im, 'notice_panel', width=int(290 * K))
im, _ = find(1750, 900); save(im, 'chat_panel', width=290)   # 1x: StyleBoxTexture kéo dọc

# ---------- nền: trời + đền đài + tiền cảnh ghép thành 1920x1080
BW, BH = 1920, 1080
bg = Image.new('RGBA', (BW, BH))
sky = np.zeros((BH, BW, 4), np.uint8)
top, bot = np.array([70, 160, 235]), np.array([190, 230, 255])
for y in range(BH):
    t = min(1, y / 600)
    sky[y, :, :3] = top * (1 - t) + bot * t
sky[:, :, 3] = 255
# sân: cỏ → đá lát, lấp khoảng giữa đền đài phía sau và tiền cảnh
g0, g1 = np.array([126, 196, 92]), np.array([214, 186, 150])
for y in range(600, BH):
    t = min(1, (y - 600) / 380)
    sky[y, :, :3] = g0 * (1 - t) + g1 * t
bg = Image.fromarray(sky)
pano, _ = find(1000, 1250)
pano = pano.resize((BW, round(pano.size[1] * BW / pano.size[0])), Image.LANCZOS)
bg.alpha_composite(pano, (0, 150))
fore, _ = find(200, 1500)
fore = fore.resize((BW, round(fore.size[1] * BW / fore.size[0])), Image.LANCZOS)
bg.alpha_composite(fore, (0, BH - fore.size[1]))
bg.convert('RGB').save(os.path.join(OUT, 'bg.jpg'), quality=88)
print('bg', bg.size)
