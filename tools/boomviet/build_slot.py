"""Đóng gói trang trí ô người chơi (Slot/*) của Survivor Boom cho Godot.

python build_slot.py <raw> <out>
  raw = thư mục đã giải mã (E:/bomviet_export/raw)
  out = <dự án godot>/boomviet/data/slot

Nhóm (mục "slot:*" của Siêu Thị gốc) ↔ họ ảnh:
  sbg   Nền ô              Slot01_####   khung 100×100 phủ cả ô
  sprop Đồ trang trí ô     Slot06_####   100×100, đồ đặt ở đáy ô
  sfx   Hiệu ứng ô         Slot07_####   100×100, khung / hiệu ứng phủ lên ô
  slvl  Hiệu ứng cấp       Slot04_####   100×100, bảng "LEVEL" cạnh nhân vật
  sname Viền tên           IDDeco_C####  dải nền sau tên (icon: IDDeco_C####icon)
  slad  Viền đẳng          LadderDeco_A### huy hiệu đẳng ở góc ô
  sfan  Pháo mừng          Fanfare###    hoạt cảnh phủ ô khi thắng
Nhịp: bảng riêng trong Survivor Boom.exe (slot_seq.json: "khung,tick,khung,tick…"), thiếu thì 5 tick/khung.

Kết quả: <tên>.png (atlas HD), icons.png (icon Viền tên), index.json
  {"items": {tên: {"cat", "w", "h", "f": [[x, y, w, h, dx, dy] | 0, …], "seq"}}, "icons": {tên: [x, y, w, h]}}
  (dx, dy): góc mảnh so với góc trên-trái khung gốc đã trừ neo, px gốc.
"""
import json, os, re, sys
from PIL import Image

sys.stdout.reconfigure(encoding='utf-8')
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from build_godot_data import Packer  # noqa: E402

RAW, OUT = sys.argv[1], sys.argv[2]
SEQ = json.load(open(f'{HERE}/slot_seq.json'))
CAT = [(r'Slot01_\d+$', 'sbg'), (r'Slot06_\d+$', 'sprop'), (r'Slot07_\d+$', 'sfx'), (r'Slot04_\d+$', 'slvl'),
       (r'IDDeco_C\d+$', 'sname'), (r'LadderDeco_A\d+$', 'slad'), (r'Fanfare\d+$', 'sfan')]
src = {}
for pk in ('extra', 'vienhan', 'viendich', 'avatar'):
    mp = f'{RAW}/{pk}/{pk}/manifest.json'
    if not os.path.exists(mp):
        continue
    for k, v in json.load(open(mp, encoding='utf-8')).items():
        if not k.startswith('Slot/') or not v.get('frames') or k[5:] in src:
            continue
        n = k[5:]
        for hd in (f'{RAW}/hd_{pk}/sprites2x/Slot/{n}.png', f'{RAW}/{pk}/sprites2x/Slot/{n}.png'):
            if os.path.exists(hd):
                src[n] = (v, hd, True)
                break
        else:
            src[n] = (v, f'{RAW}/{pk}/sprites/Slot/{n}.png', False)


def load(path, is_hd):
    im = Image.open(path).convert('RGBA')
    return im if is_hd else im.resize((im.width * 2, im.height * 2), Image.LANCZOS)


def cat_of(n):
    for pat, c in CAT:
        if re.match(pat, n):
            return c
    return None


os.makedirs(OUT, exist_ok=True)
items = {}
for n in sorted(src):
    c = cat_of(n)
    if not c:
        continue
    v, path, is_hd = src[n]
    img = load(path, is_hd)
    pk = Packer(2048, 4096)
    frames = []
    f0 = v['frames'][0]
    for f in v['frames']:
        l, t, r, b = f['l'], f['t'], f['r'], f['b']
        im = img.crop((l * 2, t * 2, r * 2, b * 2))
        box = im.getbbox() if r > l and b > t else None
        if not box:
            frames.append(None)
            continue
        im = im.crop(box)
        frames.append((pk.add(im), box[0] / 2 - f.get('ax', 0) + f0.get('ax', 0), box[1] / 2 - f.get('ay', 0) + f0.get('ay', 0), im.width, im.height))
    if not pk.items:
        continue
    place, pages = pk.pack()
    if len(pages) != 1:
        print('  bỏ', n, '(atlas quá lớn)')
        continue
    pages[0].save(f'{OUT}/{n}.png', optimize=True)
    s = SEQ.get(n)
    seq = [[int(a), int(b)] for a, b in zip(*[iter(map(int, s.split(',')))] * 2)] if s else [[i, 5] for i in range(len(frames))]
    items[n] = {'cat': c, 'w': f0['r'] - f0['l'], 'h': f0['b'] - f0['t'],
                'a': [f0.get('ax', 0), f0.get('ay', 0)],
                'f': [0 if f is None else [place[f[0]][1], place[f[0]][2], f[3], f[4], f[1], f[2]] for f in frames],
                'seq': [e for e in seq if e[0] < len(frames)] or [[0, 5]]}
pk = Packer(1024, 4096)
ic = {}
for n, (v, path, is_hd) in src.items():
    m = re.match(r'(IDDeco_C\d+)icon$', n)
    if m and m.group(1) in items:
        f = v['frames'][0]
        im = load(path, is_hd).crop((f['l'] * 2, f['t'] * 2, f['r'] * 2, f['b'] * 2))
        ic[m.group(1)] = (pk.add(im), im.width, im.height)
place, pages = pk.pack()
pages[0].save(f'{OUT}/icons.png', optimize=True)
json.dump({'items': items, 'icons': {k: [place[i][1], place[i][2], w, h] for k, (i, w, h) in sorted(ic.items())}},
          open(f'{OUT}/index.json', 'w', encoding='utf-8'), separators=(',', ':'))
import collections
print('trang trí ô:', len(items), dict(collections.Counter(x['cat'] for x in items.values())), 'icon', len(ic))
