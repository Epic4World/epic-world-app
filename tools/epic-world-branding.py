#!/usr/bin/env python3
"""EPIC World branding: redraw the app's raster art with the fork's own globe mark.

Run from the repository root, on a tree that still carries the upstream artwork (a fresh fork):

    python3 tools/epic-world-branding.py

Every output keeps the upstream file's size, colours and placement, so no layout has to change.
Pixels are reproducible; bytes are not (the WebP/PNG encoders differ between Pillow versions).

Requires: numpy, pillow.
"""
import glob
import sys

import numpy as np
from PIL import Image, ImageDraw

BRAND = (91, 75, 232)      # #5B4BE8
ICON_BG = (233, 228, 253)  # #E9E4FD
SS = 4                     # supersampling for canvases up to 1k


def globe_mask(n=64):
    """The EPIC World globe on an n x n grid over the mark's 64 x 64 units."""
    y, x = np.mgrid[0:n, 0:n].astype(np.float64)
    x = (x + 0.5) * 64.0 / n
    y = (y + 0.5) * 64.0 / n
    dx, dy = x - 32.0, y - 32.0
    rr = np.sqrt(dx * dx + dy * dy)
    ring = (rr <= 29.5) & (rr >= 22.0)

    def annulus(rx1, ry1, rx2, ry2):
        o = (dx / rx1) ** 2 + (dy / ry1) ** 2 <= 1
        i = (dx / rx2) ** 2 + (dy / ry2) ** 2 <= 1
        return o & ~i

    meridian = annulus(12.0, 29.5, 7.5, 25.0)
    equator = (x >= 3) & (x <= 61) & (y >= 30) & (y <= 34)
    return ring | meridian | equator


M64 = globe_mask(64)


def render(box_w, box_h, off_x, off_y, size_w, size_h, color, bg=None, radius_pct=0.0, round_=False):
    """Draw the globe into a size_w x size_h image, fitting the mark into the given box.

    Canvases above 1k are drawn without supersampling: 4x on 2048 px needs ~270 MB per buffer.
    """
    ss = 1 if max(size_w, size_h) > 1024 else SS
    W, H = size_w * ss, size_h * ss
    if bg is not None and (round_ or radius_pct > 0):
        big = Image.new('RGBA', (W, H), (0, 0, 0, 0))
        r = min(W, H) / 2 if round_ else min(W, H) * radius_pct
        ImageDraw.Draw(big).rounded_rectangle([0, 0, W - 1, H - 1], radius=r, fill=bg + (255,))
    elif bg is not None:
        big = Image.new('RGBA', (W, H), bg + (255,))
    else:
        big = Image.new('RGBA', (W, H), (0, 0, 0, 0))

    ys, xs = np.mgrid[0:H, 0:W]
    mx = ((xs - off_x * ss) / (box_w * ss) * 64).astype(np.int32)
    my = ((ys - off_y * ss) / (box_h * ss) * 64).astype(np.int32)
    inside = (mx >= 0) & (mx < 64) & (my >= 0) & (my < 64)
    mask = np.zeros((H, W), bool)
    if inside.any():
        mask[inside] = M64[my[inside], mx[inside]]

    arr = np.array(big)
    arr[mask] = color + (255,)
    out = Image.fromarray(arr)
    return out if ss == 1 else out.resize((size_w, size_h), Image.LANCZOS)


def ink_of(path):
    """The ink colour of a transparent artwork = its median opaque colour."""
    a = np.array(Image.open(path).convert('RGBA'))
    op = a[..., 3] > 200
    cols = a[op][:, :3]
    if len(cols) == 0:
        return BRAND
    return tuple(int(v) for v in np.median(cols, axis=0))


def box_of(path):
    """The opaque bounding box of an artwork."""
    a = np.array(Image.open(path).convert('RGBA'))
    ys, xs = np.where(a[..., 3] > 200)
    if len(xs) == 0:
        return (0, 0, Image.open(path).size[0], Image.open(path).size[1])
    return (int(xs.min()), int(ys.min()), int(xs.max() + 1 - xs.min()), int(ys.max() + 1 - ys.min()))


def mirror(path, color=None):
    """Redraw the same file with the globe where its old mark was: same size, colour and place."""
    im = Image.open(path)
    im.load()
    w, h = im.size
    a = np.array(im.convert('RGBA'))
    opaque = a[..., 3] > 200
    if opaque.mean() > 0.9:  # an opaque picture: keep its colour as the backdrop
        bg = tuple(int(v) for v in a[h // 2, w // 2, :3])
        ink = color or BRAND
        box = (w * 0.13, h * 0.13, w * 0.74, h * 0.74)
        return render(box[2], box[3], box[0], box[1], w, h, ink, bg=bg)
    b = box_of(path)
    if b[2] == 0 or b[3] == 0:
        return im.convert('RGBA')
    ink = color or ink_of(path)
    return render(b[2], b[3], b[0], b[1], w, h, ink)


def save_ico(im, path):
    im.save(path, 'ICO', sizes=[(s, s) for s in (16, 24, 32, 48, 64, 128, 256)])


def main():
    report = []
    # ---- Android launcher icons: the adaptive icon's own colours, in the same sizes
    for f in sorted(glob.glob('android/app/src/main/res/mipmap-*/ic_launcher*.webp')):
        w, h = Image.open(f).size
        round_ = 'round' in f
        box = min(w, h) * 0.62
        im = render(box, box, (w - box) / 2, (h - box) / 2, w, h, BRAND, bg=ICON_BG,
                    radius_pct=0.22, round_=round_)
        im.save(f, 'WEBP', quality=92, method=6)
        report.append(f"icon     {f}  {w}x{h} round={round_}")

    # ---- Android splash / notification / banner art: same size, same ink colour, same place
    for f in ['android/app/src/main/res/drawable-xxxhdpi/splash.png',
              'android/app/src/main/res/drawable-mdpi/ic_stat_logo.png',
              'android/app/src/main/res/drawable-hdpi/ic_stat_logo.png',
              'android/app/src/main/res/mipmap-xhdpi/ic_banner.png']:
        mirror(f).save(f)
        report.append(f"art      {f}  {Image.open(f).size}")

    # ---- the splash backdrops: a soft brand-tinted gradient, same size
    for f in ['android/app/src/main/res/drawable/background.png',
              'android/app/src/main/res/drawable-v21/background.png']:
        w, h = Image.open(f).size
        top = np.array([255, 255, 255], np.float64)
        bot = np.array([233, 226, 253], np.float64)
        ramp = np.linspace(0, 1, h)[:, None]
        arr = (top[None, :] * (1 - ramp) + bot[None, :] * ramp)[:, None, :].repeat(w, axis=1)
        Image.fromarray(arr.astype(np.uint8), 'RGB').convert('RGBA').save(f)
        report.append(f"backdrop {f}  {w}x{h}")

    # ---- the tray icons, in all their light/dark/connected variants
    for f in sorted(glob.glob('assets/images/tray_icon*.png') + glob.glob('assets/images/tray_icon*.ico')):
        im = mirror(f)
        save_ico(im, f) if f.endswith('.ico') else im.save(f)
        report.append(f"tray     {f}  {Image.open(f).size}")

    # ---- the app's own icon files
    for f in ['windows/runner/resources/app_icon.ico',
              'assets/images/source/hiddify.ico',
              'assets/images/source/ic_launcher_border.png',
              'assets/images/source/ic_notify.png',
              'assets/images/source/tray_icon.png']:
        im = Image.open(f)
        im.load()
        w, h = im.size
        if f.endswith('.ico'):
            box = min(w, h) * 0.68
            save_ico(render(box, box, (w - box) / 2, (h - box) / 2, w, h, (255, 255, 255),
                            bg=BRAND, radius_pct=0.18), f)
        else:
            mirror(f).save(f)
        report.append(f"app      {f}  {w}x{h}")


    # ---- the vector mark used in the app's own logo slots
    GLOBE_SVG = """<svg width="64" height="64" viewBox="0 0 64 64" fill="none" xmlns="http://www.w3.org/2000/svg">
<path fill-rule="evenodd" clip-rule="evenodd" d="M61.5,32 C61.5,48.2924 48.2924,61.5 32,61.5 C15.7076,61.5 2.5,48.2924 2.5,32 C2.5,15.7076 15.7076,2.5 32,2.5 C48.2924,2.5 61.5,15.7076 61.5,32 ZM54,32 C54,44.1503 44.1503,54 32,54 C19.8497,54 10,44.1503 10,32 C10,19.8497 19.8497,10 32,10 C44.1503,10 54,19.8497 54,32 Z" fill="#5B4BE8"/>
<path fill-rule="evenodd" clip-rule="evenodd" d="M44,32 C44,48.2924 38.6274,61.5 32,61.5 C25.3726,61.5 20,48.2924 20,32 C20,15.7076 25.3726,2.5 32,2.5 C38.6274,2.5 44,15.7076 44,32 ZM39.5,32 C39.5,45.8071 36.1421,57 32,57 C27.8579,57 24.5,45.8071 24.5,32 C24.5,18.1929 27.8579,7 32,7 C36.1421,7 39.5,18.1929 39.5,32 Z" fill="#5B4BE8"/>
<path d="M3,30 L61,30 L61,34 L3,34 Z" fill="#5B4BE8"/>
</svg>
"""
    for f in ['assets/images/logo.svg']:
        open(f, 'w', encoding='utf-8').write(GLOBE_SVG)
        report.append(f"vector   {f}")

    print('\n'.join(report))
    print(f"{len(report)} files redrawn")
    return 0


if __name__ == '__main__':
    sys.exit(main())
