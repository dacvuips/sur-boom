"""Xuất ảnh từ source Godot sang web/assets cho trang giới thiệu.
Chạy: python tools/web/export_assets.py  (từ thư mục gốc dự án)"""
import json, random, shutil
from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "web" / "assets"
for sub in ("chars", "avatars", "pets", "items", "maps", "ui"):
    (OUT / sub).mkdir(parents=True, exist_ok=True)

# Nhân vật 3D + avatar
for f in (ROOT / "assets/standees").glob("*.webp"):
    shutil.copy(f, OUT / "chars" / f.name)
for f in (ROOT / "assets/avatars").glob("*.webp"):
    shutil.copy(f, OUT / "avatars" / f.name)

# UI
for src, dst in [("assets/ui/login/login_logo_crest.webp", "crest.webp"),
                 ("assets/ui/login/login_mascot_waterbomb.webp", "mascot.webp"),
                 ("assets/ui/login/login_mascot_waterbomb_shy.webp", "mascot_shy.webp"),
                 ("assets/ui/login/login_bg.webp", "login_bg.webp"),
                 ("assets/ui/lobby/bg.jpg", "lobby_bg.jpg"),
                 ("assets/ui/lobby/logo.png", "logo.png")]:
    shutil.copy(ROOT / src, OUT / "ui" / dst)

# Vật phẩm
for f in list((ROOT / "assets/modes").glob("item_*.webp")) + list((ROOT / "assets/modes").glob("prop_*.webp")) \
        + list((ROOT / "assets/modes").glob("emblem_*.webp")):
    shutil.copy(f, OUT / "items" / f.name)
for n in ("item_shield.webp", "item_skull.webp", "item_spring.webp", "supply_parachute.webp"):
    shutil.copy(ROOT / "assets/items" / n, OUT / "items" / n)

# Đạo cụ gốc trong trận (atlas boomviet/data/orig/fx.json), phóng to 3x
(OUT / "items" / "orig").mkdir(exist_ok=True)
fx = json.load(open(ROOT / "boomviet/data/orig/fx.json"))
pages = [Image.open(ROOT / f"boomviet/data/orig/fx_{i}.png").convert("RGBA") for i in range(fx["pages"])]
for key, spr in fx["sprites"].items():
    if not (key.startswith("Item/") or key.startswith("ItemUse/") or key.startswith("V/Item/")):
        continue
    p, x, y, w, h = spr["f"][0][:5]
    fr = pages[p].crop((x, y, x + w, y + h)).resize((w * 3, h * 3), Image.NEAREST)
    fr.save(OUT / "items" / "orig" / (key.replace("/", "_") + ".png"))

# Thú cưỡi: khung đầu của WalkingDown, phóng to 3x
idx = json.load(open(ROOT / "boomviet/data/pet/index.json"))
pets = []
for pid in list(idx)[:24]:
    a = idx[pid].get("WalkingDown") or next(iter(idx[pid].values()))
    x, y, w, h = a["f"][0][:4]
    sheet = Image.open(ROOT / f"boomviet/data/pet/{pid}.png").convert("RGBA")
    fr = sheet.crop((x, y, x + w, y + h))
    fr = fr.resize((w * 3, h * 3), Image.LANCZOS)
    fr.save(OUT / "pets" / f"{pid}.png")
    pets.append(pid)

# Xem trước bản đồ: lưới 9x7 ô từ bộ ô của chủ đề
T = 64
random.seed(7)
themes = ["town", "ice", "desert", "pirate", "xmas", "underwater", "space", "grave", "factory", "camp"]
for th in themes:
    d = ROOT / "assets/map" / th
    def ld(n):
        p = d / n
        return Image.open(p).convert("RGBA").resize((T, T)) if p.exists() else None
    floor = ld("floor.webp")
    hard = ld("stone.webp")
    soft = ld("brick.webp") or ld("box.webp")
    extra = ld("box.webp") or ld("gift_box.webp") or soft
    bush = ld("bush.webp")
    W, H = 9, 7
    im = Image.new("RGBA", (W * T, H * T))
    for j in range(H):
        for i in range(W):
            im.alpha_composite(floor, (i * T, j * T))
            if i % 2 == 1 and j % 2 == 1 and hard:
                im.alpha_composite(hard, (i * T, j * T))
            elif (i, j) not in ((0, 0), (1, 0), (0, 1), (8, 6), (7, 6), (8, 5)):
                r = random.random()
                if r < 0.35 and soft:
                    im.alpha_composite(soft, (i * T, j * T))
                elif r < 0.45 and extra:
                    im.alpha_composite(extra, (i * T, j * T))
                elif r < 0.5 and bush:
                    im.alpha_composite(bush, (i * T, j * T))
    im.convert("RGB").save(OUT / "maps" / f"{th}.jpg", quality=88)

print("pets:", len(pets), "maps:", len(themes))
