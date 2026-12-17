"""Sinh ảnh thương hiệu cho màn khởi động + icon (thay mọi hình của Godot). Chạy lại khi đổi logo:

    python tools/client/make_brand.py

Nguồn: web/assets/ui/logo.png (logo "Survivor Boom"), web/assets/ui/mascot.webp (bóng nước), font Baloo 2.
Kết quả (assets/ui/login/ — đi theo core và APK launcher):
  brand_splash.png    1280x720  ảnh khởi động (application/boot_splash/image) + nền màn tải bản Web (index.png)
  brand_icon.png      512x512   icon app (application/config/icon): favicon Web, icon Android
  brand_icon_fg.png   432x432   Android adaptive icon — lớp trước (nhân vật nằm trong vùng an toàn)
  brand_icon_bg.png   432x432   Android adaptive icon — lớp nền
  brand_icon_mono.png 432x432   Android 13+ icon đơn sắc (theo chủ đề)
"""
from __future__ import annotations

import math
import random
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "assets" / "ui" / "login"
LOGO = ROOT / "web" / "assets" / "ui" / "logo.png"
MASCOT = ROOT / "web" / "assets" / "ui" / "mascot.webp"
FONT = ROOT / "assets" / "fonts" / "Baloo2.ttf"

TOP = (10, 46, 102)       # xanh đậm (khớp application/boot_splash/bg_color)
MID = (14, 116, 196)
GLOW = (56, 189, 248)


def lerp(a, b, t):
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(3))


def water_bg(w: int, h: int, seed: int = 7) -> Image.Image:
    """Nền nước: chuyển màu dọc + quầng sáng giữa + bong bóng + gợn sóng đáy."""
    img = Image.new("RGB", (w, h))
    px = img.load()
    cx, cy = w / 2, h * 0.42
    rmax = math.hypot(w, h) / 2
    for y in range(h):
        base = lerp(TOP, MID, (y / h) ** 1.1)
        for x in range(w):
            d = math.hypot(x - cx, (y - cy) * 1.3) / rmax
            g = max(0.0, 1.0 - d * 1.6) ** 2 * 0.55
            px[x, y] = lerp(base, GLOW, g)
    img = img.convert("RGBA")
    layer = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    dr = ImageDraw.Draw(layer)
    rnd = random.Random(seed)
    for _ in range(int(w * h / 9000)):
        r = rnd.choice([3, 4, 6, 8, 11, 15, 22, 30])
        x, y = rnd.uniform(0, w), rnd.uniform(0, h)
        a = rnd.randint(25, 70)
        dr.ellipse([x - r, y - r, x + r, y + r], outline=(200, 240, 255, a + 40), width=max(1, r // 8), fill=(255, 255, 255, a // 3))
        hr = max(1, r // 3)
        dr.ellipse([x - r * 0.45 - hr, y - r * 0.45 - hr, x - r * 0.45 + hr, y - r * 0.45 + hr], fill=(255, 255, 255, a + 60))
    for k in range(3):   # gợn sóng đáy
        yb = h * (0.80 + 0.06 * k)
        pts = [(x, yb + math.sin(x / w * math.pi * (3 + k) + k) * h * 0.02) for x in range(0, w + 8, 8)]
        dr.polygon(pts + [(w, h), (0, h)], fill=(120, 210, 255, 28 + 14 * k))
    layer = layer.filter(ImageFilter.GaussianBlur(0.6))
    img.alpha_composite(layer)
    vig = Image.new("L", (w, h), 0)
    ImageDraw.Draw(vig).ellipse([-w * 0.25, -h * 0.35, w * 1.25, h * 1.35], fill=255)
    vig = vig.filter(ImageFilter.GaussianBlur(min(w, h) / 6))
    dark = Image.new("RGBA", (w, h), (4, 20, 50, 150))
    dark.putalpha(Image.eval(vig, lambda v: int((255 - v) * 0.55)))
    img.alpha_composite(dark)
    return img


def shadowed(src: Image.Image, blur: int, off: tuple[int, int], alpha: int = 140) -> Image.Image:
    pad = blur * 3 + max(abs(off[0]), abs(off[1]))
    out = Image.new("RGBA", (src.width + pad * 2, src.height + pad * 2), (0, 0, 0, 0))
    sh = Image.new("RGBA", src.size, (2, 18, 48, 0))
    sh.putalpha(src.getchannel("A").point(lambda v: v * alpha // 255))
    out.alpha_composite(sh, (pad + off[0], pad + off[1]))
    out = out.filter(ImageFilter.GaussianBlur(blur))
    out.alpha_composite(src, (pad, pad))
    return out


def outlined_text(dr: ImageDraw.ImageDraw, xy, text, font, fill, stroke, sw):
    dr.text(xy, text, font=font, fill=fill, stroke_width=sw, stroke_fill=stroke, anchor="mm")


def splash() -> None:
    w, h = 1280, 720
    img = water_bg(w, h)
    logo = Image.open(LOGO).convert("RGBA")
    lw = 600
    logo = logo.resize((lw, int(logo.height * lw / logo.width)), Image.LANCZOS)
    logo = shadowed(logo, 14, (0, 10))
    img.alpha_composite(logo, ((w - logo.width) // 2, int(h * 0.43 - logo.height / 2)))
    dr = ImageDraw.Draw(img)
    f = ImageFont.truetype(str(FONT), 56)
    try:   # Baloo 2 là font biến thiên: lấy độ đậm ExtraBold
        f.set_variation_by_axes([800])
    except Exception:
        pass
    outlined_text(dr, (w / 2, h * 0.72), "BÓNG NƯỚC ĐẠI NÁO", f, (255, 255, 255), (8, 52, 110), 7)
    img.convert("RGB").save(OUT / "brand_splash.png", optimize=True)


def mascot(size: int) -> Image.Image:
    m = Image.open(MASCOT).convert("RGBA")
    bbox = m.getchannel("A").getbbox()
    m = m.crop(bbox)
    s = size / max(m.size)
    return m.resize((max(1, int(m.width * s)), max(1, int(m.height * s))), Image.LANCZOS)


def icon() -> None:
    n = 512
    bg = water_bg(n, n, seed=3)
    mask = Image.new("L", (n, n), 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, n - 1, n - 1], radius=110, fill=255)
    out = Image.new("RGBA", (n, n), (0, 0, 0, 0))
    out.paste(bg, (0, 0), mask)
    m = shadowed(mascot(380), 10, (0, 8))
    out.alpha_composite(m, ((n - m.width) // 2, (n - m.height) // 2 + 6))
    out.save(OUT / "brand_icon.png", optimize=True)

    n = 432   # Android adaptive: vùng an toàn là hình tròn đường kính 264 ở giữa
    water_bg(n, n, seed=3).convert("RGB").save(OUT / "brand_icon_bg.png", optimize=True)
    fg = Image.new("RGBA", (n, n), (0, 0, 0, 0))
    m = shadowed(mascot(250), 6, (0, 5))
    fg.alpha_composite(m, ((n - m.width) // 2, (n - m.height) // 2 + 4))
    fg.save(OUT / "brand_icon_fg.png", optimize=True)
    # Android 13+ "icon theo chủ đề": chỉ dùng kênh alpha (hệ thống tự tô màu) — hình bóng nước trắng
    mono = Image.new("RGBA", (n, n), (0, 0, 0, 0))
    m = mascot(250)
    sil = Image.new("RGBA", m.size, (255, 255, 255, 255))
    sil.putalpha(m.getchannel("A").point(lambda v: 255 if v > 128 else 0))
    mono.alpha_composite(sil, ((n - m.width) // 2, (n - m.height) // 2 + 4))
    mono.save(OUT / "brand_icon_mono.png", optimize=True)


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    splash()
    icon()
    for f in ("brand_splash.png", "brand_icon.png", "brand_icon_fg.png", "brand_icon_bg.png", "brand_icon_mono.png"):
        p = OUT / f
        print(f"{p.relative_to(ROOT)}  {Image.open(p).size}  {p.stat().st_size // 1024} KB")
