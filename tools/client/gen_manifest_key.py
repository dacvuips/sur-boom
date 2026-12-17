"""Tạo cặp khóa RSA-3072 để ký manifest bản cài (chạy 1 lần).

    python tools/client/gen_manifest_key.py [--out %USERPROFILE%/.bom-keys/manifest_signing.pem]

- Khóa RIÊNG: ghi ra --out (mặc định ~/.bom-keys/, NGOÀI repo). Sao lưu an toàn + dán nội dung vào GitHub secret
  MANIFEST_SIGNING_KEY của repo game. Mất khóa = phải phát APK mới có khóa công khai mới.
- Khóa CÔNG KHAI: ghi vào keys/manifest_pub.pem (commit cùng game — launcher APK và bản Web dùng để kiểm chữ ký).
"""
from __future__ import annotations

import argparse
import os
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--out", type=Path, default=Path.home() / ".bom-keys" / "manifest_signing.pem")
    ap.add_argument("--force", action="store_true", help="ghi đè khóa đã có (APK cũ sẽ không tin manifest mới!)")
    for st in (sys.stdout, sys.stderr):
        if hasattr(st, "reconfigure"):
            st.reconfigure(encoding="utf-8", errors="replace")
    args = ap.parse_args()
    if args.out.exists() and not args.force:
        print(f"Đã có khóa {args.out} — chỉ ghi lại khóa công khai.")
    else:
        args.out.parent.mkdir(parents=True, exist_ok=True)
        subprocess.run(["openssl", "genpkey", "-algorithm", "RSA", "-pkeyopt", "rsa_keygen_bits:3072",
                        "-out", str(args.out)], check=True)
        if os.name != "nt":
            os.chmod(args.out, 0o600)
        print(f"Khóa riêng: {args.out}  (KHÔNG commit, sao lưu + đưa vào GitHub secret MANIFEST_SIGNING_KEY)")
    pub = ROOT / "keys" / "manifest_pub.pem"
    pub.parent.mkdir(exist_ok=True)
    subprocess.run(["openssl", "pkey", "-in", str(args.out), "-pubout", "-out", str(pub)], check=True)
    print(f"Khóa công khai: {pub}")


if __name__ == "__main__":
    sys.exit(main())
