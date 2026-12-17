"""Đóng gói đồ trang trí nhân vật (deco) của Survivor Boom cho Godot — nhóm "Trang Phục" của cửa hàng gốc.

python build_deco.py <raw> <out>
  raw = thư mục đã giải mã (E:/bomviet_export/raw)
  out = <dự án godot>/boomviet/data/deco

Mã món → mục (theo tab cửa hàng gốc trong Survivor Boom.exe):
  A… dhead "Mũ & tóc"   B… dtop "Trên đầu"   D… dbody "Áo"   E… dback "Cánh"   G… dfx "Hiệu ứng"

Kết quả:
  <mã>.png           atlas HD mọi khung của món (đã cắt viền trong suốt)
  icons_<i>.png      atlas icon (ảnh ô hàng)
  index.json         {mã: {cat, z, dirs: {Down|Left|Right|Up|*: [[adj, [[x, y, w, h, dx, dy], …]], …]},
                           st: {hướng: [[khung, tick], …]}, icon: [trang, x, y, w, h]}}
  - (x, y, w, h): vùng trên atlas HD (px HD); (dx, dy): góc trên-trái so với điểm neo nhân vật
    (góc dưới-trái ô 40×40), tính bằng px gốc (= px HD / 2).
  - adj = 1: lớp tô màu đội (vẽ dưới lớp thường). z < 0: vẽ sau lưng nhân vật (trừ khi quay lưng).
  - st: nhịp hoạt cảnh 30 tick/giây như Survivor Boom.exe; thiếu thì mỗi khung 5 tick.
"""
import json, os, sys
from PIL import Image

sys.stdout.reconfigure(encoding='utf-8')
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from build_godot_data import Packer  # noqa: E402

RAW, OUT = sys.argv[1], sys.argv[2]
CAT = {'A': 'dhead', 'B': 'dtop', 'D': 'dbody', 'E': 'dback', 'G': 'dfx'}
SD, HD = f'{RAW}/boom/deco', f'{RAW}/hd_boom/deco2x'

man = json.load(open(f'{SD}/manifest.json', encoding='utf-8'))
os.makedirs(OUT, exist_ok=True)
index = {}
icons = Packer(1024, 2048)
icon_of = {}
_sheets = {}


def sheet(src):
    if src not in _sheets:
        p = f'{HD}/{src}.png'
        _sheets.clear()          # mỗi món chỉ dùng vài ảnh → giữ ít trong bộ nhớ
        _sheets[src] = Image.open(p).convert('RGBA') if os.path.exists(p) else None
    return _sheets[src]


for code in sorted(man):
    v = man[code]
    cat = CAT.get(code[0])
    if cat is None:
        continue
    pk = Packer(1024, 4096)
    dirs = {}
    for d, layers in v['dirs'].items():
        out_layers = []
        for layer in layers:
            img = sheet(layer['src'])
            if img is None:
                continue
            frames = []
            for x, y, w, h, dx, dy in layer['f']:
                if w <= 0 or h <= 0:
                    frames.append(None)
                    continue
                im = img.crop((x * 2, y * 2, (x + w) * 2, (y + h) * 2))
                box = im.getbbox()
                if not box:
                    frames.append(None)
                    continue
                im = im.crop(box)
                frames.append((pk.add(im), dx + box[0] / 2, dy + box[1] / 2, im.width, im.height))
            out_layers.append((1 if layer['src'].endswith('LayerAdjust') else 0, frames))
        if out_layers:
            dirs[d] = out_layers
    if not dirs:
        continue
    place, pages = pk.pack()
    if len(pages) != 1:
        print('  bỏ', code, '(atlas quá lớn)')
        continue
    pages[0].save(f'{OUT}/{code}.png', optimize=True)
    entry = {'cat': cat, 'dirs': {}}
    for d, layers in dirs.items():
        entry['dirs'][d] = [[adj, [0 if f is None else [place[f[0]][1], place[f[0]][2], f[3], f[4], f[1], f[2]]
                                   for f in frames]] for adj, frames in layers]
    if 'z' in v:
        entry['z'] = v['z']
    st = {}
    for d, s in v.get('st', {}).items():
        st[d] = [[int(a), int(b)] for a, b in s['s']]
    if st:
        entry['st'] = st
    ip = f'{SD}/icon/{code}.png'
    if os.path.exists(ip):
        icon_of[code] = icons.add(Image.open(ip).convert('RGBA'))
    index[code] = entry

place, pages = icons.pack()
for i, im in enumerate(pages):
    im.save(f'{OUT}/icons_{i}.png', optimize=True)
for code, k in icon_of.items():
    pg, x, y = place[k]
    w, h = icons.items[k].size
    index[code]['icon'] = [pg, x, y, w, h]
json.dump(index, open(f'{OUT}/index.json', 'w', encoding='utf-8'), ensure_ascii=False, separators=(',', ':'))
cnt = {}
for e in index.values():
    cnt[e['cat']] = cnt.get(e['cat'], 0) + 1
print(f'deco: {len(index)} món {cnt}, icon {len(pages)} trang')
