"""Đóng gói ảnh gốc Survivor Boom (bản đồ, bóng, tia nước, vật phẩm, skin bóng, cảnh nền) cho Godot.

python build_orig_assets.py <raw> <out>
  raw = thư mục đã giải mã (E:/bomviet_export/raw)
  out = <dự án godot>/boomviet/data/orig
Sau đó chạy build_extra_items.py (thêm quỷ đỏ, kim xanh, rùa đỏ vào fx_1.png — lệnh này ghi đè fx.json).

Quy ước toạ độ trong JSON: mỗi khung là [trang, x, y, w, h, dx, dy] — (dx, dy) là góc trên-trái
của khung so với góc trên-trái ô 40×40 mà vật đứng (đã cắt viền trong suốt).
  - ảnh O/ (vật tĩnh của bản đồ): neo (ax, ay) tính từ góc trên-trái ô  → dx=-ax, dy=-ay
  - ảnh A/ và sprites của boom (bóng, tia, vật phẩm…): neo tính từ góc dưới-trái ô → dx=-ax, dy=40-ay
seq = [[chỉ số khung, số tick], ...] như game gốc.
"""
import json, os, sys, shutil, re
from PIL import Image

sys.stdout.reconfigure(encoding='utf-8')
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from build_godot_data import Packer  # noqa: E402

RAW, OUT = sys.argv[1], sys.argv[2]
PAGE_W = 1024
_open = {}


def sheet(path):
    if path not in _open:
        _open[path] = Image.open(path).convert('RGBA')
    return _open[path]


def cut(img, f, conv):
    """cắt khung, bỏ viền trong suốt → (ảnh, dx, dy) hoặc None"""
    l, t, r, b = f['l'], f['t'], f['r'], f['b']
    if r - l <= 1 and b - t <= 1:
        return None
    im = img.crop((l, t, r, b))
    box = im.getbbox()
    if not box:
        return None
    im = im.crop(box)
    ax, ay = f.get('ax', 0), f.get('ay', 0)
    dx = -ax + box[0]
    dy = (-ay if conv == 'O' else 40 - ay) + box[1]
    return im, dx, dy


class SpriteSet:
    """gom nhiều sprite vào chung atlas, xuất json {pages, sprites:{tên:{f, ...}}}"""

    def __init__(self, max_h=2048):
        self.packer = Packer(PAGE_W, max_h)
        self.sprites = {}

    def add_frames(self, frames_out, img, frames, conv):
        idx = []
        for f in frames:
            c = cut(img, f, conv)
            if c is None:
                idx.append(None)
                continue
            im, dx, dy = c
            frames_out.append((self.packer.add(im), dx, dy, im.width, im.height))
            idx.append(len(frames_out) - 1)
        return idx

    def write(self, base):
        place, images = self.packer.pack()
        for i, im in enumerate(images):
            im.save(f'{base}_{i}.png', optimize=True)
        out = {}
        for name, s in self.sprites.items():
            d = dict(s)
            d['f'] = [[*place[k], w, h, dx, dy] for k, dx, dy, w, h in s['f']]
            # place = (trang, x, y) → [trang, x, y, w, h, dx, dy]
            out[name] = d
        with open(base + '.json', 'w', encoding='utf-8') as fp:
            json.dump({'pages': len(images), 'sprites': out}, fp, ensure_ascii=False, separators=(',', ':'))
        return len(images), sum(im.width * im.height for im in images)


def remap_seq(seq, idx):
    out = []
    for fr, ticks in seq:
        if 0 <= fr < len(idx) and idx[fr] is not None:
            out.append([idx[fr], int(ticks)])
    return out


# ---------------------------------------------------------------- bản đồ
def build_maps():
    om = json.load(open(f'{RAW}/omap/omap/manifest.json', encoding='utf-8'))
    an = json.load(open(f'{RAW}/omap/omap/anim.json', encoding='utf-8'))
    os.makedirs(f'{OUT}/map', exist_ok=True)
    sets = sorted({k.split('/')[1] for k in om if k.startswith('O/')})
    index = {}
    total = 0
    for t in sets:
        ss = SpriteSet()
        cats = {'floor': [], 'solid': [], 'box': [], 'bush': [], 'push': [], 'big': []}
        for k in sorted(om):
            if not k.startswith(f'O/{t}/'):
                continue
            name = k.split('/', 2)[2]
            png = f'{RAW}/omap/sprites/O/{t}/{name}.png'
            if not os.path.exists(png):
                continue
            v = om[k]
            frames = []
            o_idx = ss.add_frames(frames, sheet(png), v['frames'][:1], 'O')
            if o_idx[0] is None:
                continue
            spr = {'f': frames}
            anims = {a[0]: a for a in an.get(k, [])}
            loaded = {}          # mỗi động tác có thể dùng một ảnh A/ riêng (vd. WoodBox00break)
            for aname, a in anims.items():
                akey = a[1]
                a_png = f'{RAW}/omap/sprites/{akey}.png'
                if akey not in om or not os.path.exists(a_png):
                    continue
                if akey not in loaded:
                    loaded[akey] = ss.add_frames(frames, sheet(a_png), om[akey]['frames'], 'A')
                seq = remap_seq(a[2], loaded[akey])
                if seq:
                    spr[{'Default': 'def', 'Broken': 'brk'}.get(aname, aname)] = seq
            f0 = v['frames'][0]
            w, h = f0['r'] - f0['l'], f0['b'] - f0['t']
            ax, ay = f0.get('ax', 0), f0.get('ay', 0)
            if 'brk' in spr:
                cat = 'box'
            elif any('Shaken' in a for a in anims):
                cat = 'bush'
            elif re.search(r'movable|_Mov', name, re.I):
                cat = 'push'
            elif w > 44 or ax < -4 or ax > 4:
                cat = 'big'
            elif w == 40 and h == 40 and ax == 0 and ay == 0:
                cat = 'floor'
            else:
                cat = 'solid'
            spr['cat'] = cat
            cats[cat].append(name)
            ss.sprites[name] = spr
        if not ss.sprites:
            continue
        pages, px = ss.write(f'{OUT}/map/{t}')
        total += px
        index[t] = {k: v for k, v in cats.items() if v}
        print(f'  {t}: {len(ss.sprites)} vật, {pages} trang')
    json.dump(index, open(f'{OUT}/map/index.json', 'w', encoding='utf-8'), ensure_ascii=False, indent=0)
    print(f'bản đồ: {len(index)} bộ ô, {total / 1e6:.1f} Mpx')


# ---------------------------------------------------------------- bóng, tia nước, vật phẩm, giao diện trận
FX_KEYS = ('Bomb/', 'Item/', 'ItemUse/', 'Shadow/', 'Game/', 'Ship/')


def build_fx():
    bm = json.load(open(f'{RAW}/boom/sprites/manifest.json', encoding='utf-8'))
    ss = SpriteSet()
    for k in sorted(bm):
        if not k.startswith(FX_KEYS):
            continue
        png = f'{RAW}/boom/sprites/{k}.png'
        if not os.path.exists(png):
            continue
        v = bm[k]
        frames = []
        # Game/* (chữ BẮT ĐẦU, THẮNG, số giờ…) không có neo ô → giữ toạ độ 0
        conv = 'O' if k.startswith('Game/') and k != 'Game/UndergroundWater' and k != 'Game/SelfIndicator' else 'A'
        idx = ss.add_frames(frames, sheet(png), v['frames'], conv)
        spr = {'f': frames, 'map': [i if i is not None else -1 for i in idx]}
        delays = [f.get('delay', 0) for f in v['frames']]
        if any(0 < d < 100000 for d in delays):
            spr['seq'] = [[idx[i], d] for i, d in enumerate(delays) if idx[i] is not None]
        ss.sprites[k] = spr
    pages, _ = ss.write(f'{OUT}/fx')
    print(f'fx: {len(ss.sprites)} sprite, {pages} trang')


def build_bombdeco():
    bm = json.load(open(f'{RAW}/boom/sprites/manifest.json', encoding='utf-8'))
    ss = SpriteSet()
    n = 0
    for k in sorted(bm):
        if not k.startswith('BombDeco/'):
            continue
        png = f'{RAW}/boom/sprites/{k}.png'
        if not os.path.exists(png):
            continue
        v = bm[k]
        frames = []
        idx = ss.add_frames(frames, sheet(png), v['frames'], 'A')
        if not frames:
            continue
        spr = {'f': frames}
        delays = [f.get('delay', 0) for f in v['frames']]
        spr['seq'] = [[idx[i], d if 0 < d < 100000 else 5] for i, d in enumerate(delays) if idx[i] is not None]
        ss.sprites[k.split('/')[1]] = spr
        n += 1
    pages, _ = ss.write(f'{OUT}/bombdeco')
    print(f'skin bóng: {n}, {pages} trang')


def copy_bg():
    os.makedirs(f'{OUT}/bg', exist_ok=True)
    for d in os.listdir(f'{RAW}/boom/game/bg'):
        for f in os.listdir(f'{RAW}/boom/game/bg/{d}'):
            shutil.copy(f'{RAW}/boom/game/bg/{d}/{f}', f'{OUT}/bg/{d}.jpg')
    print('cảnh nền:', os.listdir(f'{OUT}/bg'))


if __name__ == '__main__':
    os.makedirs(OUT, exist_ok=True)
    what = sys.argv[3].split(',') if len(sys.argv) > 3 else ['map', 'fx', 'deco', 'bg']
    if 'fx' in what: build_fx()
    if 'deco' in what: build_bombdeco()
    if 'bg' in what: copy_bg()
    if 'map' in what: build_maps()
