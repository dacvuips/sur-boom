"""Dựng APK launcher mỏng (và bản Windows để thử). Xem docs/DEPLOY.md mục "APK".

    GODOT=".../Godot_v4.7.2-stable_win64_console.exe" python tools/client/build_launcher_apk.py \
        --api-url https://bom.example.com [--release] [--publish] [--windows]

APK chỉ gồm: engine + launcher/launcher.gd + màn nền + font + khóa công khai kiểm manifest. KHÔNG có code game: code
nằm trong gói core tải từ máy chủ, nên phát bản mới = phát core mới, người chơi không phải cài lại APK.
Chỉ build lại APK khi: đổi project.godot (settings_hash), sửa launcher.gd (tăng LAUNCHER_VERSION), đổi khóa ký manifest,
nâng phiên bản Godot, đổi địa chỉ máy chủ.

Ký APK:
  --release  dùng keystore phát hành từ biến môi trường của Godot:
             GODOT_ANDROID_KEYSTORE_RELEASE_PATH / _USER / _PASSWORD  (CI: GitHub secrets)
             Giữ keystore này mãi mãi — đổi keystore thì Android không cho cài đè (người chơi phải gỡ app).
  (mặc định) debug keystore trong cài đặt editor — chỉ để thử.
Kết quả: build/launcher/bom-launcher.apk; --publish chép sang build/download/bom.apk (deploy.sh apk đưa lên VPS).
"""
from __future__ import annotations

import argparse
import os
import re
import shutil
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import common as c  # noqa: E402

PROJ = c.BUILD / "launcher_project"
OUT = c.BUILD / "launcher"
# Đường dẫn giữ nguyên như trong game (cùng uid) để core nạp đè không lệch.
FILES = ["launcher/launcher.gd", "launcher/launcher.tscn", "keys/manifest_pub.pem",
         "assets/fonts/Nunito.ttf", "assets/fonts/OFL-Nunito.txt", "assets/fonts/Baloo2.ttf", "assets/fonts/OFL-Baloo2.txt", "assets/ui/login/login_bg.webp",
         # ảnh khởi động + icon của game (tools/client/make_brand.py) — thay mọi hình của Godot
         "assets/ui/login/brand_splash.png", "assets/ui/login/brand_icon.png",
         "assets/ui/login/brand_icon_fg.png", "assets/ui/login/brand_icon_bg.png", "assets/ui/login/brand_icon_mono.png"]
ICONS = """launcher_icons/main_192x192="res://assets/ui/login/brand_icon.png"
launcher_icons/adaptive_foreground_432x432="res://assets/ui/login/brand_icon_fg.png"
launcher_icons/adaptive_background_432x432="res://assets/ui/login/brand_icon_bg.png"
launcher_icons/adaptive_monochrome_432x432="res://assets/ui/login/brand_icon_mono.png\""""


def copy_with_sidecars(rel: str) -> None:
    src = c.ROOT / rel
    if not src.exists():
        sys.exit(f"Thiếu {rel}" + (" — chạy tools/client/gen_manifest_key.py trước" if rel.startswith("keys/") else ""))
    for p in [src, Path(str(src) + ".import"), Path(str(src) + ".uid")]:
        if p.exists():
            dst = PROJ / p.relative_to(c.ROOT)
            dst.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(p, dst)


def project_godot(api_url: str, settings_hash: str) -> str:
    out = []
    for name, body in c.project_sections():
        if name in ("editor", "editor_plugins"):
            continue
        if name:
            out.append(f"[{name}]")
        lines = [ln for ln in body if not ln.startswith("run/main_scene") and not ln.startswith("network/api_url")
                 and not ln.startswith("launcher/")]
        if name == "application":
            lines.insert(0, 'run/main_scene="res://launcher/launcher.tscn"')
        if name == "bom":
            lines = [f'network/api_url="{api_url}"', f'launcher/settings_hash="{settings_hash}"'] + \
                    [ln for ln in lines if ln.strip()] + [""]
        out += lines
    text = "\n".join(out)
    if "[bom]" not in text:
        text += f'\n[bom]\n\nnetwork/api_url="{api_url}"\nlauncher/settings_hash="{settings_hash}"\n'
    return text


def export_presets(code: int, name: str, package: str, release: bool) -> str:
    android = c.ANDROID_OPTIONS.format(code=code, name=name, package=package) + "\n" + ICONS
    if release:   # Godot đọc đường dẫn/mật khẩu keystore từ GODOT_ANDROID_KEYSTORE_RELEASE_* (không ghi vào file)
        android += '\nkeystore/release=""\nkeystore/release_user=""\nkeystore/release_password=""'
    # keys/*.pem không phải tài nguyên Godot: phải liệt kê, không thì APK thiếu khoá -> không kiểm được manifest
    p0 = c._preset(0, "Android Launcher", "Android", "all_resources", ["keys/*.pem"], ["*.txt"], android)
    p1 = c._preset(1, "Windows Launcher", "Windows Desktop", "all_resources", ["keys/*.pem"], ["*.txt"], c.WIN_OPTIONS)
    return p0 + "\n" + p1


def main() -> None:
    c.utf8_console()
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--godot", default=os.environ.get("GODOT", "godot"))
    ap.add_argument("--api-url", required=True, help="gốc máy chủ, vd https://bom.example.com (thử máy: http://127.0.0.1:8088)")
    ap.add_argument("--version-code", type=int, default=int(os.environ.get("APK_VERSION_CODE", "1")),
                    help="versionCode Android — mỗi APK phát hành phải LỚN HƠN bản trước")
    ap.add_argument("--version-name", default=os.environ.get("APK_VERSION_NAME", "1.0"))
    ap.add_argument("--package", default="vn.bomnuoc.game")
    ap.add_argument("--release", action="store_true", help="ký bằng keystore phát hành (GODOT_ANDROID_KEYSTORE_RELEASE_*)")
    ap.add_argument("--windows", action="store_true", help="dựng thêm bản Windows (build/launcher/win/) để thử trên máy")
    ap.add_argument("--no-android", action="store_true")
    ap.add_argument("--publish", action="store_true", help="chép APK sang build/download/bom.apk")
    args = ap.parse_args()

    url = args.api_url.rstrip("/")
    if not re.match(r"^https://[a-z0-9.-]+(:\d+)?$", url) and not re.match(r"^http://(127\.0\.0\.1|localhost|10\.0\.2\.2)(:\d+)?$", url):
        sys.exit("--api-url phải là https://<tên miền> (http chỉ cho máy dev)")
    if args.release:
        miss = [k for k in ("GODOT_ANDROID_KEYSTORE_RELEASE_PATH", "GODOT_ANDROID_KEYSTORE_RELEASE_USER",
                            "GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD") if not os.environ.get(k)]
        if miss:
            sys.exit("--release cần biến môi trường: " + ", ".join(miss))

    sh = c.settings_hash()
    engine = c.godot_version(args.godot)
    print(f"Godot {engine}, settings_hash {sh}, máy chủ {url}")
    shutil.rmtree(PROJ, ignore_errors=True)
    PROJ.mkdir(parents=True)
    (PROJ / "project.godot").write_text(project_godot(url, sh), encoding="utf-8", newline="\n")
    for rel in FILES:
        copy_with_sidecars(rel)
    (PROJ / "export_presets.cfg").write_text(export_presets(args.version_code, args.version_name, args.package,
                                                           args.release), encoding="utf-8", newline="\n")
    c.run_godot(args.godot, ["--import"], "nhập tài nguyên launcher", cwd=PROJ)

    OUT.mkdir(parents=True, exist_ok=True)
    mode = "--export-release" if args.release else "--export-debug"
    if not args.no_android:
        apk = OUT / "bom-launcher.apk"
        apk.unlink(missing_ok=True)
        c.run_godot(args.godot, [mode, "Android Launcher", str(apk.resolve())], "xuất APK", cwd=PROJ)
        if not apk.exists():
            sys.exit("Không ra APK — kiểm Android SDK/JDK trong cài đặt editor và export template 4.7.")
        import zipfile
        with zipfile.ZipFile(apk) as z:   # launcher cần khoá công khai để kiểm manifest — thiếu = APK hỏng
            if not any(n.endswith("keys/manifest_pub.pem") for n in z.namelist()):
                apk.unlink()
                sys.exit("APK thiếu keys/manifest_pub.pem (include_filter) — launcher sẽ không vào được game.")
        print(f"APK: {apk} ({apk.stat().st_size / 1048576:.1f} MB, versionCode {args.version_code})")
        if args.publish:
            dst = c.BUILD / "download" / "bom.apk"
            dst.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(apk, dst)
            print(f"  -> {dst}  (đưa lên VPS: bash deploy/deploy.sh apk trong repo bom-godot-server)")
    if args.windows:
        exe = OUT / "win" / "bom-launcher.exe"
        shutil.rmtree(exe.parent, ignore_errors=True)
        exe.parent.mkdir(parents=True)
        c.run_godot(args.godot, ["--export-debug", "Windows Launcher", str(exe.resolve())], "xuất bản Windows", cwd=PROJ)
        print(f"Windows: {exe}")


if __name__ == "__main__":
    main()
