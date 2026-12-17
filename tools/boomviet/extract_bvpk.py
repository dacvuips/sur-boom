"""Giải nén file .dat (định dạng BVPK1) của Survivor Boom.
Cách dùng: python extract_bvpk.py <file.dat> <thư_mục_ra> [lọc_đường_dẫn]"""
import struct, sys, os

def read_index(f):
    if f.read(5) != b'BVPK1': raise ValueError('Không phải file BVPK1')
    n = struct.unpack('<I', f.read(4))[0]; ents = []
    for _ in range(n):
        l = struct.unpack('<H', f.read(2))[0]; name = f.read(l).decode('utf-8')
        off, sz = struct.unpack('<II', f.read(8)); ents.append((name, off, sz))
    return f.tell(), ents

# Khoá chỉ phụ thuộc (vị trí & 0xFFFF) nên tính sẵn một bảng 65.536 byte
_KEY = bytes((((p * 0x9E3779B1) >> 13) ^ (p >> 7) ^ 0x5A) & 0xFF for p in range(0x10000))
try:
    import numpy as _np
    _KEY_NP = _np.frombuffer(_KEY, dtype=_np.uint8)
except ImportError:
    _np = None

def decrypt(buf, off):
    if _np is not None:
        data = _np.frombuffer(buf, dtype=_np.uint8)
        idx = (_np.arange(len(data), dtype=_np.int64) + off) & 0xFFFF
        return (data ^ _KEY_NP[idx]).tobytes()
    out = bytearray(buf)
    for i in range(len(out)):
        out[i] ^= _KEY[(off + i) & 0xFFFF]
    return bytes(out)

def main(src, dst, filt=None):
    with open(src, 'rb') as f:
        base, ents = read_index(f)
        cnt = 0
        for name, off, sz in ents:
            if filt and filt.lower() not in name.lower(): continue
            f.seek(base + off); data = decrypt(f.read(sz), off)
            path = os.path.join(dst, *name.split('/'))
            os.makedirs(os.path.dirname(path), exist_ok=True)
            open(path, 'wb').write(data); cnt += 1
    print(f'{src}: đã giải {cnt}/{len(ents)} file vào {dst}')

if __name__ == '__main__':
    sys.stdout.reconfigure(encoding='utf-8')
    main(sys.argv[1], sys.argv[2], sys.argv[3] if len(sys.argv) > 3 else None)
