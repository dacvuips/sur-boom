"""Đóng gói vệt chạy (Blur/*) của Survivor Boom cho Godot.

python build_blur.py <raw> <out>
  raw = thư mục đã giải mã (E:/bomviet_export/raw)
  out = <dự án godot>/boomviet/data/blur

Khung gốc cỡ 86×163 (đi lên/xuống) hoặc 163×86 (trái/phải). Survivor Boom.exe (hàm 0x447b50) vẽ MỘT hình
vệt lặp vòng gắn sau lưng nhân vật, lệch theo hướng (OrigArt.BLUR_SHIFT); FloorEffect1xx là dấu thả trên
sàn. Ở đây tâm khung đặt ở tâm ô 40×40, phần lệch theo hướng do Godot cộng thêm.

Kết quả:
  <tên>.png    atlas HD (bộ chỉ có bản thường được phóng ×2)
  index.json   {tên: {Down|Up|Left|Right: {f: [[x, y, w, h, dx, dy] | 0, …], seq: [[khung, tick], …]}}}
               (dx, dy): góc trên-trái mảnh so với góc trên-trái ô, px gốc; seq 30 tick/giây
"""
import json, os, sys
from PIL import Image

sys.stdout.reconfigure(encoding='utf-8')
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from build_godot_data import Packer  # noqa: E402

RAW, OUT = sys.argv[1], sys.argv[2]
DIRS = ['Down', 'Up', 'Left', 'Right']
SKIP = ('RainbowBlur', 'StripeBlur', 'Blur_FloorEffect')   # vệt tốc độ của game / ảnh dự phòng của FloorEffect
TICK = 4                                  # exe đổi khung mỗi 4 nhịp (~0,12 s)
packs = [('extra', 'hd_extra/sprites2x'), ('dothieu', None), ('docu', 'docu/sprites2x')]
sheets = {}
for pk_name, hd in packs:
    man = json.load(open(f'{RAW}/{pk_name}/{pk_name}/manifest.json', encoding='utf-8'))
    for k, v in man.items():
        if not k.startswith('Blur/'):
            continue
        if '_' not in k[5:]:
            continue
        base, d = k[5:].rsplit('_', 1)
        if d not in DIRS or base.startswith(SKIP):
            continue
        hdp = f'{RAW}/{hd}/Blur/{k[5:]}.png' if hd else ''
        sheets.setdefault(base, {})[d] = (v, hdp if hd and os.path.exists(hdp) else f'{RAW}/{pk_name}/sprites/Blur/{k[5:]}.png', bool(hd and os.path.exists(hdp)))
os.makedirs(OUT, exist_ok=True)
index = {}
for name in sorted(sheets):
    dd = sheets[name]
    if len(dd) != 4:
        continue
    pk = Packer(1024, 4096)
    out = {}
    for d, (v, path, is_hd) in dd.items():
        img = Image.open(path).convert('RGBA')
        if not is_hd:
            img = img.resize((img.width * 2, img.height * 2), Image.LANCZOS)
        frames = []
        for f in v['frames']:
            l, t, r, b = f['l'], f['t'], f['r'], f['b']
            im = img.crop((l * 2, t * 2, r * 2, b * 2))
            box = im.getbbox() if r > l and b > t else None
            if not box:
                frames.append(None)
                continue
            im = im.crop(box)
            if name.startswith('FloorEffect'):   # dấu sàn: đặt theo neo gốc (tính từ góc dưới-trái ô)
                ox, oy = -f.get('ax', 0), 40 - f.get('ay', 0)
            else:
                ox, oy = 20 - (r - l) / 2, 20 - (b - t) / 2
            frames.append((pk.add(im), ox + box[0] / 2, oy + box[1] / 2, im.width, im.height))
        seq = v.get('seq') or [[i, f.get('delay') or TICK] for i, f in enumerate(v['frames'])]
        out[d] = (frames, [[int(i), int(t) if 0 < int(t) < 100000 else TICK] for i, t in seq])
    if not pk.items:
        continue
    place, pages = pk.pack()
    if len(pages) != 1:
        print('  bỏ', name, '(atlas quá lớn)')
        continue
    pages[0].save(f'{OUT}/{name}.png', optimize=True)
    index[name] = {d: {'f': [0 if f is None else [place[f[0]][1], place[f[0]][2], f[3], f[4], f[1], f[2]] for f in fr], 'seq': seq}
                   for d, (fr, seq) in out.items()}
json.dump(index, open(f'{OUT}/index.json', 'w', encoding='utf-8'), separators=(',', ':'))
print(f'vệt chạy: {len(index)} loại')
