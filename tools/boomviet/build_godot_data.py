"""Chuyển dữ liệu nhân vật Survivor Boom (đã giải bằng extract_bvpk.py) sang dạng Godot dùng trực tiếp.

  python build_godot_data.py E:/bomviet_export/raw D:/boomviet_godot/boomviet/data [--filter C01]

Tạo ra (mỗi thứ có bản sd và hd):
  <out>/<sd|hd>/chars/<ID>.json + <ID>_<trang>.png    nhân vật thường (C00..C29, N.., C31, C32, Z01...)
  <out>/<sd|hd>/avatar/<ID>.json + <ID>_<trang>.png   thân nhân vật mặc được đồ (C02, C06... lớp A/B/C)
  <out>/<sd|hd>/items/<mã đồ>.png                      ảnh đồ avatar (giữ nguyên atlas gốc)
  <out>/items.json                                     vị trí từng mảnh đồ theo khung + lay (động tác -> chỉ số khung)
  <out>/index.json                                     danh sách nhân vật / đồ

Tối ưu so với game gốc:
  - mỗi nhân vật gộp vào 1 atlas (game gốc: 1 ảnh cho mỗi động tác x mỗi lớp),
  - cắt viền trong suốt của từng khung, gộp các khung giống hệt nhau,
  - không tạo sẵn ảnh cho từng màu đội (đổi màu bằng shader lúc vẽ).

Mảnh (piece) trong JSON: [trang, x, y, w, h, ox, oy, adjust, lớp]
  (x,y,w,h) vùng trong atlas, (ox,oy) góc trên-trái so với điểm neo (chân nhân vật),
  adjust = 1 nếu là lớp màu đội, lớp = "" (nhân vật thường) hoặc "A"/"B"/"C" (thân avatar).
Toạ độ tính theo điểm ảnh của bản đó (hd = gấp đôi sd); trường "scale" cho biết hệ số.
"""
import argparse, glob, hashlib, json, os, re, shutil, sys
from PIL import Image

KEY_BODY = re.compile(r'^Character/(?P<id>[^-]+)-(?P<anim>.+?)Layer(?P<layer>Static|Adjust)$')
KEY_PART = re.compile(r'^(?P<anim>.+)_(?P<slot>[ABC])$')
RES = {'sd': 1, 'hd': 2}
PAGE_W = {'sd': 1024, 'hd': 2048}
PAGE_MAX_H = {'sd': 4096, 'hd': 8192}
DEFAULT_TICKS = 6


def find(raw, rel_candidates):
    for rel in rel_candidates:
        hits = glob.glob(os.path.join(raw, '*', rel))
        if hits:
            return hits[0]
    return None


class Packer:
    """Xếp các mảnh vào trang atlas theo hàng (shelf), gộp mảnh trùng."""

    def __init__(self, width, max_h):
        self.width, self.max_h = width, max_h
        self.items = []          # (img, key)
        self.by_hash = {}

    def add(self, img):
        h = hashlib.md5(img.tobytes() + bytes(str(img.size), 'ascii')).hexdigest()
        if h not in self.by_hash:
            self.by_hash[h] = len(self.items)
            self.items.append(img)
        return self.by_hash[h]

    def pack(self):
        order = sorted(range(len(self.items)), key=lambda i: (-self.items[i].height, -self.items[i].width))
        pages, place = [], {}
        x = y = row_h = 0
        page = []
        for i in order:
            im = self.items[i]
            w, h = im.width + 2, im.height + 2          # chừa 1px mỗi bên tránh lem khi lọc
            if x + w > self.width:
                x, y, row_h = 0, y + row_h, 0
            if y + h > self.max_h and page:
                pages.append((page, y + row_h)); page = []
                x = y = row_h = 0
            place[i] = (len(pages), x + 1, y + 1)
            page.append((i, x + 1, y + 1))
            x += w; row_h = max(row_h, h)
        if page:
            pages.append((page, y + row_h))
        images = []
        for entries, ph in pages:
            sheet = Image.new('RGBA', (self.width, max(1, ph)), (0, 0, 0, 0))
            for i, px, py in entries:
                sheet.paste(self.items[i], (px, py))
            images.append(sheet)
        return place, images


def trim(img):
    box = img.getbbox()
    if not box:
        return None, 0, 0
    return img.crop(box), box[0], box[1]


def seq_of(meta):
    if meta.get('seq'):
        return meta['seq']
    out = []
    for i, f in enumerate(meta['frames']):
        t = f.get('delay', DEFAULT_TICKS)
        out.append([i, t if 0 < t < 100000 else DEFAULT_TICKS])
    return out


def load_sheet(raw, key, res, cache):
    """Ảnh sheet cho một khoá manifest ở độ phân giải res; thiếu HD thì phóng ×2 từ SD."""
    ck = (key, res)
    if ck in cache:
        return cache[ck]
    name = key[len('Character/'):] if key.startswith('Character/') else key
    img = None
    if res == 'hd':
        p = find(raw, [f'sprites2x/Character/{name}.png'])
        if p:
            img = Image.open(p).convert('RGBA')
    if img is None:
        p = find(raw, [f'sprites/Character/{name}.png'])
        if p:
            img = Image.open(p).convert('RGBA')
            if res == 'hd':
                img = img.resize((img.width * 2, img.height * 2), Image.NEAREST)
    cache[ck] = img
    return img


def build_character(raw, char_id, entries, res, out_dir, kind):
    """entries: {anim: {slot: {layer: (key, meta)}}} -> ghi json + atlas."""
    s = RES[res]
    packer = Packer(PAGE_W[res], PAGE_MAX_H[res])
    cache = {}
    anims = {}
    for anim, slots in sorted(entries.items()):
        ref_meta = None
        for slot in slots.values():
            for key, meta in slot.values():
                ref_meta = meta; break
            if ref_meta:
                break
        nframes = len(ref_meta['frames'])
        frames = [[] for _ in range(nframes)]
        for slot_name in sorted(slots):               # A, B, C (hoặc '')
            layers = slots[slot_name]
            for layer in ('Adjust', 'Static'):        # Adjust nằm dưới Static
                if layer not in layers:
                    continue
                key, meta = layers[layer]
                sheet = load_sheet(raw, key, res, cache)
                if sheet is None:
                    continue
                for i, f in enumerate(meta['frames'][:nframes]):
                    l, t, r, b = (int(f[k] * s) for k in ('l', 't', 'r', 'b'))
                    if r <= l or b <= t:
                        continue
                    piece, dx, dy = trim(sheet.crop((l, t, r, b)))
                    if piece is None:
                        continue
                    idx = packer.add(piece)
                    ox = dx - int(f.get('ax', 0) * s)
                    oy = dy - int(f.get('ay', 0) * s)
                    frames[i].append([idx, ox, oy, 1 if layer == 'Adjust' else 0, slot_name])
        anims[anim] = {'frames': frames, 'seq': seq_of(ref_meta)}
    if not packer.items:
        return None
    place, pages = packer.pack()
    os.makedirs(out_dir, exist_ok=True)
    page_files = []
    for pi, img in enumerate(pages):
        fn = f'{char_id}_{pi}.png'
        img.save(os.path.join(out_dir, fn), optimize=True)
        page_files.append(fn)
    for a in anims.values():
        a['frames'] = [[[place[idx][0], place[idx][1], place[idx][2],
                         packer.items[idx].width, packer.items[idx].height, ox, oy, adj, slot]
                        for idx, ox, oy, adj, slot in fr] for fr in a['frames']]
    data = {'id': char_id, 'kind': kind, 'scale': s, 'pages': page_files, 'anims': anims}
    with open(os.path.join(out_dir, f'{char_id}.json'), 'w', encoding='utf-8') as fp:
        json.dump(data, fp, separators=(',', ':'))
    return data


def load_manifests(raw):
    out = {}
    for p in glob.glob(os.path.join(raw, '*', '**', '*.json'), recursive=True):
        if os.path.getsize(p) < 2000:
            continue
        try:
            d = json.load(open(p, encoding='utf-8'))
        except Exception:
            continue
        if isinstance(d, dict) and d:
            v = next(iter(d.values()))
            if isinstance(v, dict) and 'frames' in v:
                for k, val in d.items():
                    if k.startswith('Character/'):
                        out.setdefault(k, val)
    return out


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('raw'); ap.add_argument('out')
    ap.add_argument('--filter', help='chỉ làm nhân vật/đồ có mã chứa chuỗi này')
    ap.add_argument('--res', default='sd,hd')
    ap.add_argument('--skip-items', action='store_true')
    a = ap.parse_args()
    sys.stdout.reconfigure(encoding='utf-8')
    resl = a.res.split(',')

    manifest = load_manifests(a.raw)
    bodies, avatars = {}, {}
    for key, meta in manifest.items():
        m = KEY_BODY.match(key)
        if not m:
            continue
        cid, anim, layer = m['id'], m['anim'], m['layer']
        pm = KEY_PART.match(anim)
        if pm:   # thân avatar: <anim>_<A|B|C>
            avatars.setdefault(cid, {}).setdefault(pm['anim'], {}).setdefault(pm['slot'], {})[layer] = (key, meta)
        else:
            bodies.setdefault(cid, {}).setdefault(anim, {}).setdefault('', {})[layer] = (key, meta)

    index = {'chars': [], 'avatar': [], 'items': []}
    for kind, group, sub in (('body', bodies, 'chars'), ('avatar', avatars, 'avatar')):
        for cid in sorted(group):
            if a.filter and a.filter not in cid:
                continue
            for res in resl:
                d = build_character(a.raw, cid, group[cid], res, os.path.join(a.out, res, sub), kind)
            if d:
                index[sub].append(cid)
                print(f'  {sub}/{cid}: {len(d["anims"])} động tác, {len(d["pages"])} trang atlas', flush=True)

    if not a.skip_items:
        lay_p = find(a.raw, ['avatar/lay.json'])
        items = {}
        for jp in sorted(glob.glob(os.path.join(a.raw, '*', 'avatar', 'A*.json'))):
            code = os.path.splitext(os.path.basename(jp))[0]
            if a.filter and a.filter not in code:
                continue
            png = jp[:-5] + '.png'
            if not os.path.exists(png) or code in items:
                continue
            j = json.load(open(jp, encoding='utf-8'))
            for res in resl:
                dst = os.path.join(a.out, res, 'items', code + '.png')
                os.makedirs(os.path.dirname(dst), exist_ok=True)
                if res == 'sd':
                    shutil.copyfile(png, dst)
                else:
                    hd = find(a.raw, [f'avatar2x/{code}.png'])
                    if hd:
                        shutil.copyfile(hd, dst)
                    else:
                        im = Image.open(png)
                        im.resize((im.width * 2, im.height * 2), Image.NEAREST).save(dst)
            items[code] = {'type': code[4:6], 'S': j.get('S') or [], 'A': j.get('A') or []}
        with open(os.path.join(a.out, 'items.json'), 'w', encoding='utf-8') as fp:
            json.dump({'lay': json.load(open(lay_p, encoding='utf-8')), 'items': items}, fp, separators=(',', ':'))
        index['items'] = sorted(items)
        print(f'  items: {len(items)} món', flush=True)

    idx_p = os.path.join(a.out, 'index.json')
    if a.filter and os.path.exists(idx_p):
        old = json.load(open(idx_p, encoding='utf-8'))
        for k in index:
            index[k] = sorted(set(old.get(k, [])) | set(index[k]))
    with open(idx_p, 'w', encoding='utf-8') as fp:
        json.dump(index, fp, ensure_ascii=False, indent=1)
    print('Xong.')


if __name__ == '__main__':
    main()
