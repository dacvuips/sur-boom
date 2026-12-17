"""Đóng gói biểu cảm gốc (Emotion/*) của Survivor Boom cho Godot.

python build_emote.py <raw> <audio> <out> <audio_out>
  raw   = thư mục ảnh đã giải mã (E:/bomviet_export/raw)
  audio = thư mục âm thanh đã giải mã (E:/bomviet_export/audio)
  out   = <dự án godot>/boomviet/data/emote
  audio_out = <dự án godot>/boomviet/audio/emote

Biểu cảm gốc là cả nhân vật diễn hoạt cảnh bằng ngoại hình mặc định (Cxx-Emotion<mã>Layer{Static,Adjust}),
lớp Adjust tô màu đội. Survivor Boom.exe (0x46e300…) chọn ảnh của chính nhân vật, thiếu thì C9999 rồi C00…C07.

Kết quả:
  <Cxx>-<mã>.png  atlas HD (bản chỉ có ảnh thường được phóng ×2)
  icons.png       icon ô chọn biểu cảm (icon_<mã>)
  index.json      {"anims": {"Cxx-mã": {"l": [[adjust 0/1, [[x, y, w, h, dx, dy] | 0, …]], …], "seq": [[khung, tick], …]}},
                   "icons": {mã: [x, y, w, h]}, "sound": [mã có tiếng]}
                  (dx, dy): góc trên-trái mảnh so với góc trên-trái ô 40×40, px gốc (neo gốc: dx = -ax, dy = 40 - ay)
"""
import glob, json, os, re, shutil, sys
from PIL import Image

sys.stdout.reconfigure(encoding='utf-8')
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from build_godot_data import Packer  # noqa: E402

RAW, AUD, OUT, AOUT = sys.argv[1:5]
src = {}   # tên trong manifest (bỏ "Emotion/") → (khung, đường ảnh, là HD)
for pk in ('extra', 'dothieu'):
    for k, v in json.load(open(f'{RAW}/{pk}/{pk}/manifest.json', encoding='utf-8')).items():
        if not k.startswith('Emotion/') or not v.get('frames'):
            continue
        n = k[8:]
        hd = f'{RAW}/hd_{pk}/sprites2x/Emotion/{n}.png'
        if os.path.exists(hd):
            src[n] = (v, hd, True)
        else:
            src[n] = (v, f'{RAW}/{pk}/sprites/Emotion/{n}.png', False)


def load(path, is_hd):
    im = Image.open(path).convert('RGBA')
    return im if is_hd else im.resize((im.width * 2, im.height * 2), Image.LANCZOS)


os.makedirs(OUT, exist_ok=True)
anims = {}
groups = {}
for n in src:
    m = re.match(r'(C\d+)-Emotion([A-H]\d+)Layer(Static|Adjust)$', n)
    if m:
        groups.setdefault(f'{m.group(1)}-{m.group(2)}', {})[m.group(3)] = n
for key in sorted(groups):
    pk = Packer(1024, 4096)
    layers, seq = [], None
    for lay in ('Adjust', 'Static'):   # lớp màu đội nằm dưới
        n = groups[key].get(lay)
        if not n:
            continue
        v, path, is_hd = src[n]
        img = load(path, is_hd)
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
        layers.append((1 if lay == 'Adjust' else 0, frames))
        if seq is None:
            seq = v.get('seq') or [[i, round((f.get('delay') or 166) * 0.03)] for i, f in enumerate(v['frames'])]
    if not pk.items:
        continue
    place, pages = pk.pack()
    if len(pages) != 1:
        print('  bỏ', key, '(atlas quá lớn)')
        continue
    pages[0].save(f'{OUT}/{key}.png', optimize=True)
    anims[key] = {'l': [[adj, [0 if f is None else [place[f[0]][1], place[f[0]][2], f[3], f[4], f[1], f[2]] for f in fr]]
                        for adj, fr in layers],
                  'seq': [[int(i), max(1, int(t))] for i, t in seq]}

pk = Packer(1024, 4096)
icon_ids = {}
for n, (v, path, is_hd) in src.items():
    if n.startswith('icon_'):
        f = v['frames'][0]
        im = load(path, is_hd).crop((f['l'] * 2, f['t'] * 2, f['r'] * 2, f['b'] * 2))
        icon_ids[n[5:]] = (pk.add(im), im.width, im.height)
place, pages = pk.pack()
pages[0].save(f'{OUT}/icons.png', optimize=True)
icons = {c: [place[i][1], place[i][2], w, h] for c, (i, w, h) in sorted(icon_ids.items())}

os.makedirs(AOUT, exist_ok=True)
sound = set()
for p in glob.glob(f'{AUD}/**/Emotion*.ogg', recursive=True):
    code = os.path.basename(p)[7:-4]
    if code not in sound:
        shutil.copyfile(p, f'{AOUT}/{code}.ogg')
        sound.add(code)
json.dump({'anims': anims, 'icons': icons, 'sound': sorted(sound)}, open(f'{OUT}/index.json', 'w', encoding='utf-8'), separators=(',', ':'))
print(f'biểu cảm: {len(anims)} hoạt cảnh, {len(icons)} icon, {len(sound)} tiếng')
