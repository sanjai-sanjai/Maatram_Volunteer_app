# Compares two folders of pictures made by views.mjs: python tools/compare.py <before> <after> [out folder for difference pictures]
import sys, os
import numpy as np
from PIL import Image
a, b = sys.argv[1:3]; out = sys.argv[3] if len(sys.argv) > 3 else None; bad = 0
if out: os.makedirs(out, exist_ok=True)
for f in sorted(os.listdir(a)):
    if not f.endswith('.png') or not os.path.exists(os.path.join(b, f)): continue
    x, y = (np.asarray(Image.open(os.path.join(d, f)).convert('RGB')).astype(int) for d in (a, b))
    if x.shape != y.shape: print(f, 'SIZE', x.shape, y.shape); bad += 1; continue
    d = np.abs(x - y); m = d.max(axis=2); mse = (d ** 2).mean(); psnr = 99 if mse == 0 else 10 * np.log10(255 ** 2 / mse)
    print(f'{f:28} PSNR {psnr:6.2f}  mean {d.mean():.4f}  max {m.max():3d}  changed>2 {100 * (m > 2).mean():.3f}%  >12 {100 * (m > 12).mean():.3f}%')
    if out and m.max() > 2: Image.fromarray(np.clip(d * 8, 0, 255).astype('uint8')).save(os.path.join(out, f))
