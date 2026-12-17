"""Đóng gói bản cài game: gói nội dung + core + bản Web + manifest đã ký. Xem docs/DEPLOY.md.

    GODOT=".../Godot_v4.7.2-stable_win64_console.exe" python tools/client/build_client_update.py \
        --sign-key %USERPROFILE%/.bom-keys/manifest_signing.pem

Kết quả (build/):
  client/files/<gói>-<sha12>.pck   gói (tên có mã băm -> cache vĩnh viễn, không bao giờ ghi đè)
  client/manifest.json (+ .sig)    danh sách gói + sha256, ký RSA-SHA256 (launcher APK kiểm chữ ký)
  web/                             bản Web (index.html/js/wasm + index.pck = core)

Chỉ xuất lại gói có nội dung nguồn đổi (so dấu vân tay với manifest cũ — CI tải manifest đang chạy trên server về
build/client/manifest.json trước khi chạy). Gói không đổi giữ nguyên tên file -> người chơi không phải tải lại.
Danh sách gói nội dung được ghi vào res://content_packs.json và đóng VÀO core, nên code nào cũng đi với đúng dữ liệu
của nó; core (vài MB) luôn được xuất lại.
"""
from __future__ import annotations

import argparse
import base64
import datetime
import json
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import common as c  # noqa: E402

OUT = c.BUILD / "client"
LIST_FILE = c.ROOT / "content_packs.json"


def export(godot: str, flag: str, preset: str, dest: Path) -> None:
    dest.parent.mkdir(parents=True, exist_ok=True)
    c.run_godot(godot, [flag, preset, str(dest.resolve())], f"xuất '{preset}'")
    if not dest.exists() or dest.stat().st_size == 0:
        sys.exit(f"Xuất '{preset}' không ra file {dest}")


def sign(manifest: Path, key: Path) -> None:
    """RSA PKCS#1 v1.5 + SHA-256 (đúng kiểu Crypto.verify của Godot kiểm). Chữ ký base64 ở manifest.json.sig."""
    with tempfile.TemporaryDirectory() as td:
        raw = Path(td) / "sig.bin"
        subprocess.run(["openssl", "dgst", "-sha256", "-sign", str(key), "-out", str(raw), str(manifest)], check=True)
        sig = base64.b64encode(raw.read_bytes()).decode()
    pub = c.ROOT / "keys" / "manifest_pub.pem"
    with tempfile.TemporaryDirectory() as td:   # kiểm lại bằng khóa công khai trong game: ký nhầm khóa thì dừng ngay
        raw = Path(td) / "sig.bin"
        raw.write_bytes(base64.b64decode(sig))
        r = subprocess.run(["openssl", "dgst", "-sha256", "-verify", str(pub), "-signature", str(raw), str(manifest)],
                           capture_output=True, text=True)
        if r.returncode != 0:
            sys.exit("Chữ ký không khớp keys/manifest_pub.pem — khóa ký sai? (tools/client/gen_manifest_key.py)")
    (manifest.parent / (manifest.name + ".sig")).write_text(sig + "\n", encoding="ascii")


def main() -> None:
    c.utf8_console()
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--godot", default=os.environ.get("GODOT", "godot"))
    ap.add_argument("--sign-key", default=os.environ.get("MANIFEST_SIGNING_KEY_FILE", ""),
                    help="khóa RSA riêng (PEM) để ký manifest — KHÔNG để trong repo")
    ap.add_argument("--force", default="", help="gói ép xuất lại, cách nhau dấu phẩy (all = tất cả)")
    ap.add_argument("--no-web", action="store_true", help="không xuất bản Web")
    ap.add_argument("--min-launcher", type=int, help="LAUNCHER_VERSION tối thiểu (launcher cũ -> báo tải APK mới)")
    ap.add_argument("--apk-url", help="link tải APK mới, hiện khi launcher quá cũ")
    ap.add_argument("--dry-run", action="store_true")
    args = ap.parse_args()

    files_dir = OUT / "files"
    mpath = OUT / "manifest.json"
    old = json.loads(mpath.read_text(encoding="utf-8")) if mpath.exists() else {}
    old_packs = {p["name"]: p for p in old.get("packs", [])}
    force = {s.strip() for s in args.force.split(",") if s.strip()}

    engine = c.godot_version(args.godot)
    c.write_presets()
    c.load_hash_cache()
    print(f"Godot {engine} — dấu vân tay nguồn:")
    plan = []
    for name, globs in c.content_packs():
        files = c.pack_files(globs, c.pack_exclude(name))
        src = c.fingerprint(files, f"{engine}\n{name}\n{globs}\n{c.pack_exclude(name)}")
        prev = old_packs.get(name)
        changed = "all" in force or name in force or prev is None or prev.get("src") != src
        plan.append((name, src, changed, len(files)))
        print(f"  {'XUẤT LẠI' if changed else 'giữ nguyên'}: {name} ({len(files)} file)")
    c.save_hash_cache()
    sh = c.settings_hash()
    if old.get("settings_hash") and old["settings_hash"] != sh:
        print(f"CHÚ Ý: settings_hash đổi {old['settings_hash']} -> {sh}: phải phát APK mới TRƯỚC "
              f"(tools/client/build_launcher_apk.py), không thì APK cũ báo 'cần cài bản mới'.")
    if args.dry_run:
        return
    key = Path(args.sign_key) if args.sign_key else None
    if key is None or not key.is_file():
        sys.exit("Thiếu --sign-key (khóa ký manifest). Tạo bằng: python tools/client/gen_manifest_key.py")

    files_dir.mkdir(parents=True, exist_ok=True)
    tmp = c.BUILD / "temp_packs"
    shutil.rmtree(tmp, ignore_errors=True)
    packs: list[dict] = []
    try:
        for name, src, changed, _ in plan:
            if not changed:
                packs.append(old_packs[name])
                continue
            dest = tmp / f"{name}.pck"
            export(args.godot, "--export-pack", f"Client Pack {name}", dest)
            sha = c.file_sha256(dest)
            file = f"{name}-{sha[:12]}.pck"
            shutil.move(str(dest), files_dir / file)
            packs.append({"name": name, "file": file, "size": (files_dir / file).stat().st_size, "sha256": sha,
                          "public": False, "src": src})
            print(f"    -> {file} ({packs[-1]['size'] / 1048576:.1f} MB)")

        # Danh sách gói nội dung đóng VÀO core (và index.pck bản Web) — chỉ tồn tại trong lúc xuất.
        LIST_FILE.write_text(json.dumps({"packs": [{k: p[k] for k in ("name", "file", "size", "sha256")} for p in packs]},
                                        indent=1), encoding="utf-8")
        try:
            dest = tmp / "core.pck"
            export(args.godot, "--export-pack", "Client Core", dest)
            sha = c.file_sha256(dest)
            core_file = f"core-{sha[:12]}.pck"
            shutil.move(str(dest), files_dir / core_file)
            core = {"name": "core", "file": core_file, "size": (files_dir / core_file).stat().st_size, "sha256": sha,
                    "public": True}
            print(f"    -> {core_file} ({core['size'] / 1048576:.1f} MB)")
            if not args.no_web:
                web = c.BUILD / "web"
                shutil.rmtree(web, ignore_errors=True)
                export(args.godot, "--export-release", "Web", web / "index.html")
        finally:
            LIST_FILE.unlink(missing_ok=True)
    finally:
        shutil.rmtree(tmp, ignore_errors=True)

    all_packs = [core] + packs
    changed_any = [p["file"] for p in all_packs] != [p["file"] for p in old.get("packs", [])]
    version = int(old.get("version", 0)) + (1 if changed_any else 0)
    manifest = {
        "version": version,
        "build": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "engine": engine,
        "min_launcher": args.min_launcher if args.min_launcher is not None else int(old.get("min_launcher", 1)),
        "apk_url": args.apk_url if args.apk_url is not None else old.get("apk_url", ""),
        # project.godot mà engine chỉ đọc từ APK. Khác mã của APK -> launcher báo cài APK mới.
        "settings_hash": sh,
        "packs": all_packs,
    }
    tmpm = mpath.with_suffix(".json.tmp")
    tmpm.write_text(json.dumps(manifest, ensure_ascii=False, indent=1), encoding="utf-8")
    os.replace(tmpm, mpath)
    sign(mpath, key)
    # Giữ gói của bản này + bản trước (người đang tải dở); xoá gói cũ hơn.
    keep = {p["file"] for p in all_packs} | {p["file"] for p in old.get("packs", [])}
    for f in files_dir.glob("*.pck"):
        if f.name not in keep:
            f.unlink()
    total = sum(p["size"] for p in all_packs) / 1048576
    print(f"Bản {version} — {len(all_packs)} gói, {total:.0f} MB (core {core['size'] / 1048576:.1f} MB) -> {mpath}")


if __name__ == "__main__":
    main()
