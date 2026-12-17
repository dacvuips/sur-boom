"""Chép icon Level và nhạc gốc Survivor Boom vào dự án Godot.

python build_level_music.py <raw> <audio> <out>
  raw   = thư mục đã giải mã ảnh (E:/bomviet_export/raw)
  audio = thư mục đã giải mã âm thanh (E:/bomviet_export/audio)
  out   = <dự án godot>/boomviet

Icon Level: sheet HD `V/Etc/LevelIcons` (92 ô 32×28, ô i ở x = 2 + 36·i, y = 2).
Cách ghép ô theo level xem scripts/level_icon.gd (lấy từ Survivor Boom.exe, hàm ở 0x429bf0).
"""
import os, shutil, sys

sys.stdout.reconfigure(encoding='utf-8')
RAW, AUDIO, OUT = sys.argv[1], sys.argv[2], sys.argv[3]

# nhạc nền gốc (vng/bgm) dùng trong game: màn hình + chủ đề bản đồ + nhạc kết quả
BGM = ['stagelogin', 'stagesquare', 'prepare', 'ntc_win', 'ntc_lose', 'ntc_draw',
       'village', 'desert', 'forest', 'ice', 'ocean', 'cookie', 'factory', 'camp', 'cemetery',
       'space', 'pangland', 'aqua', 'tomb', 'mine', 'patrit', 'boss']

os.makedirs(f'{OUT}/data/orig/ui', exist_ok=True)
shutil.copy(f'{RAW}/hd_vng/sprites2x/V/Etc/LevelIcons.png', f'{OUT}/data/orig/ui/LevelIcons.png')
print('icon level: data/orig/ui/LevelIcons.png')

os.makedirs(f'{OUT}/audio/bgm', exist_ok=True)
total = 0
for n in BGM:
    src = f'{AUDIO}/vng/vng/bgm/{n}.ogg'
    shutil.copy(src, f'{OUT}/audio/bgm/{n}.ogg')
    total += os.path.getsize(src)
print(f'nhạc: {len(BGM)} bản, {total / 1e6:.1f} MB → audio/bgm/')
