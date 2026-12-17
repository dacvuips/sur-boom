"""Dùng chung cho tools/client/*.py: cách chia gói, sinh export_presets.cfg, settings_hash, băm file.

CÁCH CHIA GÓI (xem docs/DEPLOY.md):
  core       code (scripts/, scenes/) + màn đăng nhập (assets/ui/login, assets/ui/lobby, font, nhạc đăng nhập)
             -> bản Web: index.pck; APK: launcher tải trước khi hiện màn đăng nhập. CÔNG KHAI (chưa đăng nhập).
  còn lại    ảnh gốc Survivor Boom (boomviet/data, ~600 MB), âm thanh, ảnh giao diện... -> chỉ tải SAU KHI ĐĂNG NHẬP
             (cần token tải gói). Chia nhiều gói để sửa 1 phần chỉ phải tải lại phần đó.
Quy tắc chọn file nằm hết ở đây; export_presets.cfg do write_presets() sinh lại mỗi lần build (đừng sửa tay).
"""
from __future__ import annotations

import hashlib
import json
import os
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
BUILD = ROOT / "build"

# Không bao giờ đóng gói (công cụ, tài liệu, ảnh tham khảo...).
NEVER = ["tools/*", "docs/*", "build/*", "docker/*", "web/*", "launcher/*", "bnb_crazy_assets/*",
         "_images_to_translate/*", ".github/*", "*.py", "*.md", "*.txt", "*.sh", "*.bat",
         "conveyor_preview.png", "item_drop_compare.png", "export_presets.cfg"]

# Đi theo core (màn đăng nhập). Phần còn lại của assets/ và boomviet/ thuộc các gói nội dung.
CORE_KEEP_ASSETS = {"fonts", "ui"}            # assets/<thư mục>
CORE_KEEP_UI = {"login", "lobby"}              # assets/ui/<thư mục>
CORE_EXTRA = ["boomviet/audio/bgm/stagelogin.ogg"]

# Gói nội dung tĩnh: (tên, [glob]). Gói "ui" tính động (assets/ ngoài phần core) trong content_packs().
ART = "boomviet/data"
STATIC_PACKS = [
    ("audio", ["boomviet/audio/*"]),
    ("art_hd", [f"{ART}/hd/*"]),
    ("art_slot", [f"{ART}/slot/*"]),
    ("art_deco", [f"{ART}/deco/*"]),
    ("art_emote", [f"{ART}/emote/*"]),
    ("art_sd", [f"{ART}/sd/*"]),
    ("art_misc", [f"{ART}/orig/*", f"{ART}/blur/*", f"{ART}/pet/*", f"{ART}/*.json"]),
]


def _rel(p: Path) -> str:
    return p.relative_to(ROOT).as_posix()


def content_packs() -> list[tuple[str, list[str]]]:
    """[(tên gói, [glob])] — thứ tự cố định."""
    ui: list[str] = []
    for d in sorted((ROOT / "assets").iterdir()):
        if d.is_dir() and d.name not in CORE_KEEP_ASSETS:
            ui.append(f"assets/{d.name}/*")
    for d in sorted((ROOT / "assets" / "ui").iterdir()):
        if d.is_dir() and d.name not in CORE_KEEP_UI:
            ui.append(f"assets/ui/{d.name}/*")
        elif d.is_file() and not d.name.endswith(".import"):
            ui.append(f"assets/ui/{d.name}")
    return [("ui", ui)] + STATIC_PACKS


def _match(rel: str, globs: list[str]) -> bool:
    from fnmatch import fnmatchcase
    return any(fnmatchcase(rel, g) for g in globs)


def pack_files(globs: list[str], exclude: list[str]) -> list[Path]:
    """File nguồn của 1 gói (để tính dấu vân tay). Bỏ .import/.uid (đi kèm file gốc)."""
    out: list[Path] = []
    for dirpath, dirnames, filenames in os.walk(ROOT):
        d = Path(dirpath)
        dirnames[:] = sorted(n for n in dirnames if not n.startswith("."))
        for n in sorted(filenames):
            p = d / n
            rel = _rel(p)
            if _match(rel, globs) and not _match(rel, exclude):
                out.append(p)
    return out


def core_exclude() -> list[str]:
    ex = list(NEVER)
    for _, globs in content_packs():
        ex += globs
    return ex


def pack_exclude(name: str) -> list[str]:
    ex = list(NEVER)
    if name == "audio":
        ex += CORE_EXTRA
    return ex


# ---------------------------------------------------------------- export_presets.cfg

def _preset(idx: int, name: str, platform: str, export_filter: str, include: list[str], exclude: list[str],
            options: str, path: str = "") -> str:
    return f"""[preset.{idx}]

name="{name}"
platform="{platform}"
runnable=false
advanced_options=false
dedicated_server=false
custom_features=""
export_filter="{export_filter}"
include_filter="{', '.join(include)}"
exclude_filter="{', '.join(exclude)}"
export_path="{path}"
export_files=PackedStringArray()
patches=PackedStringArray()
patch_delta_encoding=false
encryption_include_filters=""
encryption_exclude_filters=""
seed=0
encrypt_pck=false
encrypt_directory=false
script_export_mode=2

[preset.{idx}.options]

{options}
"""


ANDROID_OPTIONS = """custom_template/debug=""
custom_template/release=""
gradle_build/use_gradle_build=false
architectures/armeabi-v7a=false
architectures/arm64-v8a=true
architectures/x86=false
architectures/x86_64=false
version/code={code}
version/name="{name}"
package/unique_name="{package}"
package/name="Bóng Nước Đại Náo"
package/signed=true
package/app_category=2
package/retain_data_on_uninstall=false
package/exclude_from_recents=false
package/show_in_android_tv=false
package/show_in_app_library=true
package/show_as_launcher_app=false
screen/immersive_mode=true
screen/support_small=true
screen/support_normal=true
screen/support_large=true
screen/support_xlarge=true
user_data_backup/allow=false
permissions/internet=true
permissions/access_network_state=true"""

WEB_OPTIONS = """custom_template/debug=""
custom_template/release=""
variant/extensions_support=false
variant/thread_support=false
vram_texture_compression/for_desktop=true
vram_texture_compression/for_mobile=false
html/export_icon=true
html/custom_html_shell="res://docker/web/shell.html"
html/head_include="<meta name=\\"referrer\\" content=\\"no-referrer\\">"
html/canvas_resize_policy=2
html/focus_canvas_on_start=true
html/experimental_virtual_keyboard=true
progressive_web_app/enabled=false"""

WIN_OPTIONS = """custom_template/debug=""
custom_template/release=""
debug/export_console_wrapper=1
binary_format/embed_pck=false
texture_format/s3tc_bptc=true
texture_format/etc2_astc=false
binary_format/architecture="x86_64"
"""

CORE_INCLUDE = ["*.json", "keys/*.pem"] + CORE_EXTRA
PACK_INCLUDE_JSON = ["*.json"]


def write_presets(android_code: int = 1, android_name: str = "1.0", package: str = "vn.bomnuoc.game") -> None:
    """Sinh lại export_presets.cfg từ quy tắc chia gói ở trên."""
    core_ex = core_exclude()
    blocks = [
        _preset(0, "Web", "Web", "all_resources", CORE_INCLUDE, core_ex, WEB_OPTIONS, "build/web/index.html"),
        _preset(1, "Client Core", "Android", "all_resources", CORE_INCLUDE, core_ex,
                ANDROID_OPTIONS.format(code=android_code, name=android_name, package=package)),
        # Bản Windows để thử launcher + gói trên máy dev (tools/client/build_launcher_apk.py --windows).
        _preset(2, "Windows Test Core", "Windows Desktop", "all_resources", CORE_INCLUDE, core_ex, WIN_OPTIONS),
    ]
    for i, (name, globs) in enumerate(content_packs()):
        blocks.append(_preset(3 + i, f"Client Pack {name}", "Android", "resources", globs, pack_exclude(name),
                              ANDROID_OPTIONS.format(code=android_code, name=android_name, package=package)))
    text = "\n".join(blocks)
    (ROOT / "export_presets.cfg").write_text(text, encoding="utf-8", newline="\n")


# ---------------------------------------------------------------- băm

HASH_CACHE = BUILD / "client_hash_cache.json"
_cache: dict[str, list] = {}


def load_hash_cache() -> None:
    if HASH_CACHE.exists():
        _cache.update(json.loads(HASH_CACHE.read_text(encoding="utf-8")))


def save_hash_cache() -> None:
    HASH_CACHE.parent.mkdir(parents=True, exist_ok=True)
    HASH_CACHE.write_text(json.dumps(_cache), encoding="utf-8")


def file_sha256(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def cached_sha256(path: Path) -> str:
    st = path.stat()
    key = _rel(path)
    hit = _cache.get(key)
    if hit and hit[0] == st.st_size and hit[1] == st.st_mtime_ns:
        return hit[2]
    sha = file_sha256(path)
    _cache[key] = [st.st_size, st.st_mtime_ns, sha]
    return sha


def fingerprint(files: list[Path], extra: str) -> str:
    """Dấu vân tay nội dung nguồn (theo sha256 file, không theo thời gian sửa) — giống nhau thì không xuất lại gói."""
    h = hashlib.sha256(extra.encode())
    for f in files:
        h.update(f"{_rel(f)}\0{cached_sha256(f)}\n".encode())
    return h.hexdigest()


# ---------------------------------------------------------------- settings_hash (cái engine chỉ đọc từ APK)

def project_sections() -> list[tuple[str, list[str]]]:
    lines = (ROOT / "project.godot").read_text(encoding="utf-8").replace("\r\n", "\n").split("\n")
    out: list[tuple[str, list[str]]] = [("", [])]
    for ln in lines:
        m = re.match(r"^\[([^\]]+)\]\s*$", ln)
        if m:
            out.append((m.group(1), []))
        else:
            out[-1][1].append(ln)
    return out


def settings_hash() -> str:
    """project.godot (trừ main_scene, địa chỉ server, mục editor) — APK và core phải cùng mã này.
    Engine chỉ đọc project.godot từ APK lúc mở app: core đổi cài đặt màn hình / render / input thì phải phát APK mới."""
    h = hashlib.sha256()
    for name, body in project_sections():
        if name in ("editor", "editor_plugins"):
            continue
        h.update(f"[{name}]\n".encode())
        for ln in body:
            s = ln.strip()
            if not s or s.startswith(";") or s.startswith("run/main_scene") or s.startswith("network/api_url") \
                    or s.startswith("launcher/"):
                continue
            h.update((ln.rstrip() + "\n").encode())
    return h.hexdigest()[:16]


# ---------------------------------------------------------------- Godot

def godot_version(godot: str) -> str:
    v = subprocess.run([godot, "--version"], capture_output=True, text=True, check=True).stdout.strip()
    m = re.match(r"(\d+)\.(\d+)(?:\.(\d+))?", v.splitlines()[-1])
    if not m:
        sys.exit(f"Không đọc được phiên bản Godot: {v!r}")
    return ".".join(x for x in m.groups() if x is not None)


def run_godot(godot: str, args: list[str], what: str, cwd: Path = ROOT) -> None:
    print(f"  {what} ...", flush=True)
    r = subprocess.run([godot, "--headless", "--path", str(cwd), *args], capture_output=True, text=True,
                       encoding="utf-8", errors="replace")
    errs = [ln for ln in (r.stdout + r.stderr).splitlines() if "SCRIPT ERROR" in ln or "ERROR: " in ln]
    for ln in errs[:15]:
        print("    " + ln)
    if r.returncode != 0:
        sys.stderr.write((r.stdout + r.stderr)[-3000:])
        sys.exit(f"{what} thất bại (mã {r.returncode})")


def utf8_console() -> None:
    for stream in (sys.stdout, sys.stderr):
        if hasattr(stream, "reconfigure"):
            stream.reconfigure(encoding="utf-8", errors="replace")
