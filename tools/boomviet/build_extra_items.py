"""Thêm ảnh vật phẩm sàn không có trong gói boom.dat vào atlas fx (trang fx_1.png).

python build_extra_items.py <raw> <out>
  raw = thư mục đã giải mã (E:/bomviet_export/raw)
  out = <dự án godot>/boomviet/data/orig

Chạy lại SAU build_orig_assets.py (lệnh đó ghi đè fx.json và bỏ mất các mục này).
  - V/Item/RedDevil  : mặt quỷ đỏ (gói vng của bản Việt) — vật phẩm red_devil
  - V/Item/Niddle    : kim xanh (gói vng) — vật phẩm needle trên sàn
  - Item/ItemTurtleRed: rùa cướp biển đỏ, thu nhỏ từ assets/tpoison/pirateTurtle.webp (khung 0)
    về cỡ Item/ItemTurtle — bản gốc Survivor Boom không có rùa đỏ
  - Item/ItemRemote  : máy kích nổ (assets/ui/bagitems/remote.png, như ô túi đồ) — vật phẩm remote trên sàn
  - V/Item/GreenDevil, Scanner, Dart, Spring (gói vng): Quỷ Xanh + đồ túi rơi sàn (Kính soi, Phi tiêu, Lò xo)
"""
import json, os, sys
from PIL import Image

RAW, OUT = sys.argv[1], sys.argv[2]
GODOT = os.path.normpath(os.path.join(OUT, '..', '..', '..'))
PAGE = 1  # fx_0.png là trang của build_orig_assets.py


def vng(name):
    """ảnh V/Item/* 42×69, neo (0, 66) từ góc dưới-trái ô → (ảnh đã cắt viền, dx, dy) như build_orig_assets.cut"""
    im = Image.open(os.path.join(RAW, 'vng', 'sprites', 'V', 'Item', name + '.png')).convert('RGBA')
    im = im.crop((1, 1, 41, 68))
    box = im.getbbox()
    return im.crop(box), box[0], 40 - 66 + box[1]


def asset_icon(rel, ref_h, frames=1):
    """ảnh trong assets/ (dải `frames` khung ngang, lấy khung 0) thu nhỏ về cao ref_h như vật phẩm gốc"""
    im = Image.open(os.path.join(GODOT, 'assets', rel)).convert('RGBA')
    im = im.crop((0, 0, im.width // frames, im.height))
    im = im.crop(im.getbbox())
    k = ref_h / im.height
    im = im.resize((max(1, round(im.width * k)), ref_h), Image.LANCZOS)
    return im


fx_path = os.path.join(OUT, 'fx.json')
fx = json.load(open(fx_path, encoding='utf-8'))
turtle = fx['sprites']['Item/ItemTurtle']['f'][0]   # [trang, x, y, w, h, dx, dy]

items = []
for name in ('RedDevil', 'Niddle', 'GreenDevil', 'Scanner', 'Dart', 'Spring'):
    key = 'V/Item/' + name
    im, dx, dy = vng(name)
    items.append((key, im, dx, dy))
rt = asset_icon('tpoison/pirateTurtle.webp', turtle[4], 3)
items.append(('Item/ItemTurtleRed', rt, turtle[5] + (turtle[3] - rt.width) // 2, turtle[6]))
mine = fx['sprites']['Item/ItemMine']['f'][0]
rm = asset_icon('ui/bagitems/remote.png', 36)   # cao như quỷ/cú (~35–36), ItemMine chỉ cao 26 vì dẹt
items.append(('Item/ItemRemote', rm, mine[5] + (mine[3] - rm.width) // 2, mine[6] + mine[4] - rm.height))

pad = 2
page = Image.new('RGBA', (sum(i[1].width + pad for i in items) + pad, max(i[1].height for i in items) + 2 * pad))
x = pad
for key, im, dx, dy in items:
    page.alpha_composite(im, (x, pad))
    fx['sprites'][key] = {'f': [[PAGE, x, pad, im.width, im.height, dx, dy]], 'map': [0], 'seq': [[0, 7]]}
    x += im.width + pad
page.save(os.path.join(OUT, 'fx_%d.png' % PAGE))
fx['pages'] = max(int(fx['pages']), PAGE + 1)
with open(fx_path, 'w', encoding='utf-8') as f:
    json.dump(fx, f, ensure_ascii=False, separators=(',', ':'))
print('fx_%d.png:' % PAGE, [i[0] for i in items])
