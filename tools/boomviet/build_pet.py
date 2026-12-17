"""Đóng gói thú cưng (Pet001…Pet094) của Survivor Boom cho Godot.

python build_pet.py <raw> <out>
  raw = thư mục đã giải mã (E:/bomviet_export/raw)
  out = <dự án godot>/boomviet/data/pet

Kết quả:
  <PetXXX>.png   atlas HD mọi khung của con thú (đã cắt viền trong suốt)
  index.json     {PetXXX: {động tác: {f: [[x, y, w, h, dx, dy], …], seq: [[khung, tick], …]}}}
    động tác: WalkingDown/Left/Right/Up (đi theo chủ), Blink (đứng), Start (đầu trận), Win (thắng),
              Fluster (chủ bị nhốt), Out (chủ vỡ bóng)
    (x, y, w, h): vùng trên atlas HD; (dx, dy): góc trên-trái khung so với góc trên-trái ô 40×40 mà
    con thú đứng, px gốc (= px HD / 2). Neo gốc (ax, ay) tính từ góc dưới-trái ô → dx = -ax, dy = 40 - ay.
    seq: nhịp 30 tick/giây như Survivor Boom.exe (delay thiếu = 5 tick).
"""
import json, os, re, sys
from PIL import Image

sys.stdout.reconfigure(encoding='utf-8')
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from build_godot_data import Packer  # noqa: E402

RAW, OUT = sys.argv[1], sys.argv[2]
ANIMS = ['WalkingDown', 'WalkingLeft', 'WalkingRight', 'WalkingUp', 'Blink', 'Start', 'Win', 'Fluster', 'Out']
man = json.load(open(f'{RAW}/extra/extra/manifest.json', encoding='utf-8'))
ids = sorted({m.group(1) for k in man for m in [re.match(r'Pet/(Pet\d+)_', k)] if m})
os.makedirs(OUT, exist_ok=True)
index = {}
for pid in ids:
    pk = Packer(1024, 4096)
    anims = {}
    for a in ANIMS:
        v = man.get(f'Pet/{pid}_{a}')
        p = f'{RAW}/hd_extra/sprites2x/Pet/{pid}_{a}.png'
        if v is None or not os.path.exists(p):
            continue
        img = Image.open(p).convert('RGBA')
        frames = []
        for f in v['frames']:
            l, t, r, b = f['l'], f['t'], f['r'], f['b']
            im = img.crop((l * 2, t * 2, r * 2, b * 2))
            box = im.getbbox() if r > l and b > t else None
            if not box:
                frames.append(None)
                continue
            im = im.crop(box)
            frames.append((pk.add(im), -f.get('ax', 0) + box[0] / 2, 40 - f.get('ay', 0) + box[1] / 2, im.width, im.height))
        seq = v.get('seq') or [[i, f.get('delay', 0)] for i, f in enumerate(v['frames'])]
        seq = [[int(i), int(t) if 0 < int(t) < 100000 else 5] for i, t in seq]
        anims[a] = (frames, seq)
    if 'Blink' not in anims:
        print('  bỏ', pid)
        continue
    place, pages = pk.pack()
    if len(pages) != 1:
        print('  bỏ', pid, '(atlas quá lớn)')
        continue
    pages[0].save(f'{OUT}/{pid}.png', optimize=True)
    index[pid] = {a: {'f': [0 if f is None else [place[f[0]][1], place[f[0]][2], f[3], f[4], f[1], f[2]] for f in fr],
                      'seq': seq} for a, (fr, seq) in anims.items()}
json.dump(index, open(f'{OUT}/index.json', 'w', encoding='utf-8'), separators=(',', ':'))
print(f'thú cưng: {len(index)} con')
