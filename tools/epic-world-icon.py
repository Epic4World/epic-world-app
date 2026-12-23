#!/usr/bin/env python3
"""EPIC World: Iraj's own app icon (the orange tile and its dark + white shield emblem).

Run from the repository root, after tools/epic-world-branding.py:

    python3 tools/epic-world-icon.py

It reads the avatar art from tools/epic-world-icon.png, or from tools/epic-world-icon.b64 (the
same PNG, base64, for a repository that only takes text commits). EPIC_WORLD_ICON points at
another file. It then redraws every place the app shows its own mark:

  * Android launcher icons (legacy rounded tiles and round icons, WebP), the adaptive icon's
    foreground PNGs (108/162/216/324/432 px) and its orange background colours, the splash
    picture and backdrop, the notification icon, the banner picture;
  * Windows / Linux / macOS tray icons in each variant's own ink colour, the Windows .ico and
    the app's logo PNGs + the white silhouette;
  * the Dart references and pubspec entry of the old vector logo, which it removes.

Upstream licence and attribution files are not touched. Requires numpy and pillow.
"""
import base64
import glob
import math
import os
import re
import sys

import numpy as np
from PIL import Image, ImageDraw

ORANGE = (255, 117, 31)    # #FF751F: the avatar tile
WARM = (255, 246, 238)     # #FFF6EE: light splash backdrop
NIGHT = (20, 16, 12)       # #14100C: dark splash backdrop
DARK = (56, 56, 52)        # emblem dark paint
WHITE = (252, 252, 252)    # emblem white paint
PURE = (255, 255, 255)     # status-bar / notification silhouettes
RADIUS = 0.22              # tile corner radius, as a share of the side
EMBLEM = 0.80              # emblem height, as a share of the tile side
ICO_SIZES = [(s, s) for s in (16, 24, 32, 48, 64, 128, 256)]
SRC_ENV = 'EPIC_WORLD_ICON'
SRC_PNG = 'tools/epic-world-icon.png'
SRC_B64 = 'tools/epic-world-icon.b64'

REPORT, WARN = [], []


def note(line):
    REPORT.append(line)


def warn(line):
    WARN.append(line)


# ------------------------------------------------------------------ source art

def source_path():
    env = os.environ.get(SRC_ENV)
    if env:
        if not os.path.isfile(env):
            raise SystemExit(f'{SRC_ENV}={env}: no such file')
        return env
    if os.path.isfile(SRC_PNG):
        return SRC_PNG
    # the base64 may come in one file or in numbered parts (epic-world-icon.b64.part00, ...):
    # a repository that only takes text commits can be fed the art a piece at a time
    text = None
    if os.path.isfile(SRC_B64):
        text = open(SRC_B64, 'rb').read()
    else:
        parts = sorted(glob.glob(SRC_B64 + '.part*'))
        if parts:
            text = b''.join(open(part, 'rb').read() for part in parts)
            note(f'icon source: {len(parts)} parts ({len(text)} base64 bytes)')
    if text is not None:
        raw = base64.b64decode(re.sub(rb'\s+', b'', text))
        if raw[:8] != b'\x89PNG\r\n\x1a\n':
            raise SystemExit('icon source: the base64 does not decode to a PNG')
        tmp = os.path.join('tools', '.epic-world-icon.decoded.png')
        os.makedirs('tools', exist_ok=True)
        with open(tmp, 'wb') as f:
            f.write(raw)
        return tmp
    raise SystemExit(f'icon source not found: put the avatar at {SRC_PNG} or {SRC_B64} (+ .part* files)')


def extract_emblem(path):
    """The emblem of the avatar as RGBA: orange backdrop -> alpha, dark and white paint kept.

    Every pixel is either orange backdrop, white paint, dark paint or an anti-aliased mix of those.
    The backdrop is peeled off the edges (its blue channel is 31 against the white 255, its red
    255 against the dark ~55); the emblem's inside stays fully opaque so the orange never bleeds
    through the white strokes when the art is scaled down.
    """
    rgb = np.asarray(Image.open(path).convert('RGB')).astype(np.float64)
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    far = np.abs(r - 255) + np.abs(g - 117) + np.abs(b - 31)
    mask = far > 45

    inner = mask.copy()
    inner[1:, :] &= mask[:-1, :]
    inner[:-1, :] &= mask[1:, :]
    inner[:, 1:] &= mask[:, :-1]
    inner[:, :-1] &= mask[:, 1:]

    a_white = np.clip(((g - 117) + (b - 31)) / 362.0, 0.0, 1.0)
    a_dark = np.clip(((255 - r) + (117 - g)) / 262.0, 0.0, 1.0)
    edge = np.maximum(a_white, a_dark) * (far > 6)
    alpha = np.where(inner, 1.0, edge)

    white = (0.3 * r + 0.6 * g + 0.1 * b) > 140
    paint = np.where(white[..., None], np.array(WHITE, float), np.array(DARK, float))
    out = np.dstack([paint, alpha[..., None] * 255.0])
    im = Image.fromarray(np.clip(out + 0.5, 0, 255).astype(np.uint8), 'RGBA')

    box = im.getchannel('A').point(lambda v: 255 if v > 8 else 0).getbbox()
    if box is None:
        raise SystemExit(f'{path}: the emblem was not found (is the orange #FF751F backdrop there?)')
    emblem = im.crop(box)
    ew, eh = emblem.size
    if eh < 64 or not (0.35 <= ew / eh <= 1.2):
        raise SystemExit(f'{path}: the emblem looks wrong ({ew}x{eh} px at {box})')
    return emblem


# ------------------------------------------------------------------ compositing

def resize_rgba(im, w, h):
    """LANCZOS resize on premultiplied alpha: no dark fringe around a scaled-down emblem."""
    a = np.asarray(im.convert('RGBA')).astype(np.float32)
    al = a[..., 3] / 255.0

    def chan(arr):
        return np.asarray(Image.fromarray(arr, 'F').resize((w, h), Image.LANCZOS))

    ach = np.clip(chan(a[..., 3]), 0, 255)
    rgb = []
    for c in range(3):
        pm = chan(a[..., c] * al)
        with np.errstate(divide='ignore', invalid='ignore'):
            v = np.where(ach > 0.5, pm * 255.0 / ach, 0.0)
        rgb.append(np.clip(v, 0, 255))
    return Image.fromarray(np.clip(np.dstack(rgb + [ach]) + 0.5, 0, 255).astype(np.uint8), 'RGBA')


def emblem_at(emblem, height):
    ew, eh = emblem.size
    h = max(1, int(round(height)))
    w = max(1, int(round(height * ew / eh)))
    return resize_rgba(emblem, w, h)


def tile(emblem, size, round_=False, radius=RADIUS, frac=EMBLEM, ss=4):
    """The app icon: an orange tile (or circle) with the emblem at frac of its height."""
    big = size * ss
    out = Image.new('RGBA', (big, big), (0, 0, 0, 0))
    d = ImageDraw.Draw(out)
    if round_:
        d.ellipse([0, 0, big - 1, big - 1], fill=ORANGE + (255,))
    else:
        d.rounded_rectangle([0, 0, big - 1, big - 1], radius=big * radius, fill=ORANGE + (255,))
    em = emblem_at(emblem, big * frac)
    out.alpha_composite(em, ((big - em.width) // 2, (big - em.height) // 2))
    return out.resize((size, size), Image.LANCZOS) if ss != 1 else out


def adaptive_fg(emblem, size, ss=4):
    """The adaptive icon's foreground: emblem inside the 66/108 dp safe circle, transparent rest."""
    big = size * ss
    ew, eh = emblem.size
    half_diag = math.hypot(ew / 2.0, eh / 2.0) / eh
    safe = big * (33.0 / 108.0) * 0.985
    out = Image.new('RGBA', (big, big), (0, 0, 0, 0))
    em = emblem_at(emblem, safe / half_diag)
    out.alpha_composite(em, ((big - em.width) // 2, (big - em.height) // 2))
    return out.resize((size, size), Image.LANCZOS)


def mask_at(emblem, height):
    ew, eh = emblem.size
    h = max(1, int(round(height)))
    w = max(1, int(round(height * ew / eh)))
    return emblem.getchannel('A').resize((w, h), Image.LANCZOS)


def solid(mask, color):
    layer = Image.new('RGBA', mask.size, color + (255,))
    layer.putalpha(mask)
    return layer


def silhouette(emblem, cw, ch, color=PURE, frac=0.94):
    """A monochrome version of the emblem, frac of the canvas height, centred."""
    layer = solid(mask_at(emblem, ch * frac), color)
    out = Image.new('RGBA', (cw, ch), (0, 0, 0, 0))
    out.alpha_composite(layer, ((cw - layer.width) // 2, (ch - layer.height) // 2))
    return out


def silhouette_box(emblem, cw, ch, box, color):
    """A monochrome emblem fitted inside box = (x, y, w, h) of a cw x ch canvas."""
    x, y, bw, bh = box
    ew, eh = emblem.size
    layer = solid(mask_at(emblem, min(bh, bw * eh / ew)), color)
    out = Image.new('RGBA', (cw, ch), (0, 0, 0, 0))
    px = int(round(x + (bw - layer.width) / 2.0))
    py = int(round(y + (bh - layer.height) / 2.0))
    out.alpha_composite(layer, (px, py))
    return out


def ink_of(im):
    """The median colour of an icon's opaque pixels: the colour its silhouette is painted in."""
    a = np.asarray(im.convert('RGBA'))
    op = a[a[..., 3] > 200]
    if len(op) == 0:
        return PURE
    med = np.median(op[:, :3], axis=0)
    return tuple(int(round(v)) for v in med)


def box_of(im):
    al = im.convert('RGBA').getchannel('A').point(lambda v: 255 if v > 40 else 0)
    bb = al.getbbox()
    if bb is None:
        return None
    return (bb[0], bb[1], bb[2] - bb[0], bb[3] - bb[1])


def redraw_silhouette(emblem, rel):
    """Replace a monochrome icon's mark with the emblem, keeping its size, place and ink colour."""
    im = Image.open(rel)
    im.load()
    rgba = im.convert('RGBA')
    w, h = rgba.size
    box = box_of(rgba)
    if box is None:
        warn(f'{rel}: no opaque pixels, left as it was')
        return
    out = silhouette_box(emblem, w, h, box, ink_of(rgba))
    if rel.endswith('.ico'):
        out.save(rel, 'ICO', sizes=ICO_SIZES)
    else:
        out.save(rel, optimize=True)
    note(f"tray     {rel}  {w}x{h}")


# ------------------------------------------------------------------ text edits

def sub(rel, pattern, repl, already=None, count=1, flags=0):
    """Regex substitution in a text file; returns True when the file changed.

    already: text that tells a second run has nothing left to do here (the files are already
    branded); without it a missing pattern stops the run.
    """
    if not os.path.isfile(rel):
        raise SystemExit(f'{rel}: missing')
    old = open(rel, encoding='utf-8').read()
    if already is not None and already in old and not re.search(pattern, old):
        return False
    new, n = re.subn(pattern, repl, old, count=count, flags=flags)
    if n == 0:
        raise SystemExit(f'{rel}: pattern not found: {pattern[:80]!r}')
    if new != old:
        with open(rel, 'w', encoding='utf-8') as f:
            f.write(new)
    return new != old


def swap(rel, pairs, required=False):
    """Literal replacements, each one optional unless the file already carries the new text."""
    if not os.path.isfile(rel):
        if required:
            raise SystemExit(f'{rel}: missing')
        warn(f'{rel}: missing, skipped')
        return
    src = open(rel, encoding='utf-8').read()
    out, changed = src, False
    for old, new in pairs:
        if old in out:
            out = out.replace(old, new)
            changed = True
        elif new not in out:
            if required:
                raise SystemExit(f'{rel}: neither the old nor the new text is there: {old[:70]!r}')
            warn(f'{rel}: not found (left as it is): {old[:60]!r}')
    if changed and out != src:
        with open(rel, 'w', encoding='utf-8') as f:
            f.write(out)
        note(f'dart     {rel}')


def remove(rel, why):
    if os.path.isfile(rel):
        os.remove(rel)
        note(f'removed  {rel}  ({why})')


# ------------------------------------------------------------------ the icon set

def android_launcher(emblem):
    res = 'android/app/src/main/res'
    for f in sorted(glob.glob(f'{res}/mipmap-*/ic_launcher*.webp')):
        size = Image.open(f).size[0]
        round_ = 'round' in os.path.basename(f)
        tile(emblem, size, round_=round_).save(f, 'WEBP', quality=95, method=6)
        note(f'launcher {f}  {size}x{size} round={round_}')

    for q, size in (('mdpi', 108), ('hdpi', 162), ('xhdpi', 216), ('xxhdpi', 324), ('xxxhdpi', 432)):
        d = f'{res}/drawable-{q}'
        if not os.path.isdir(d):
            os.makedirs(d)
        f = f'{d}/ic_launcher_foreground.png'
        adaptive_fg(emblem, size).save(f, optimize=True)
        note(f'adaptive {f}  {size}x{size}')

    # the old vector globe: its foreground drawables and the Android 12 splash picture
    for f in (f'{res}/drawable/ic_launcher_foreground.xml',
              f'{res}/drawable/ic_banner_foreground.xml',
              f'{res}/drawable/android12splash.xml'):
        remove(f, 'the upstream globe, replaced by the avatar')

    # the adaptive backgrounds become the orange tile; the banner borrows the launcher foreground
    sub(f'{res}/values/ic_launcher_background.xml',
        r'(<color name="ic_launcher_background">)[^<]*(</color>)', r'\g<1>#FF751F\g<2>',
        already='#FF751F<')
    sub(f'{res}/values/ic_banner_background.xml',
        r'(<color name="ic_banner_background">)[^<]*(</color>)', r'\g<1>#FF751F\g<2>',
        already='#FF751F<')
    sub(f'{res}/drawable/ic_launcher_background.xml',
        r'android:fillColor="#[0-9A-Fa-f]+"', 'android:fillColor="#FFFF751F"',
        already='#FFFF751F')
    sub(f'{res}/mipmap-anydpi-v26/ic_banner.xml',
        r'android:drawable="@drawable/ic_banner_foreground"',
        'android:drawable="@drawable/ic_launcher_foreground"', count=0,
        already='@drawable/ic_launcher_foreground')
    note('colors   adaptive backgrounds -> #FF751F, banner foreground -> launcher foreground')

    # splash backdrop: the warm surface (light) and near-black brown (dark); Android 12 splash = icon
    sub(f'{res}/values/colors.xml',
        r'(<color name="splash_background">)[^<]*(</color>)', r'\g<1>#FFF6EE\g<2>',
        already='#FFF6EE<')
    sub(f'{res}/values-night/colors.xml',
        r'(<color name="splash_background">)[^<]*(</color>)', r'\g<1>#14100C\g<2>',
        already='#14100C<')
    for f in (f'{res}/values-v31/styles.xml', f'{res}/values-night-v31/styles.xml'):
        sub(f, r'@drawable/android12splash', '@mipmap/ic_launcher', count=0,
            already='@mipmap/ic_launcher')
    for f in (f'{res}/drawable/background.png', f'{res}/drawable-v21/background.png'):
        Image.new('RGBA', (1, 1), WARM + (255,)).save(f, optimize=True)
        note(f'backdrop {f}  1x1 #FFF6EE')
    note('styles   android12 splash icon -> @mipmap/ic_launcher')

    # the checked-in launch picture: a 188 px orange tile in the middle of the 324 px canvas
    f = f'{res}/drawable-xxxhdpi/splash.png'
    w, h = Image.open(f).size
    out = Image.new('RGBA', (w, h), (0, 0, 0, 0))
    t = tile(emblem, 188, ss=2)
    out.alpha_composite(t, ((w - t.width) // 2, (h - t.height) // 2))
    out.save(f, optimize=True)
    note(f'splash   {f}  {w}x{h}, 188 px tile')

    # status bar / notification icons: white silhouettes, 84% of the height
    for q, size in (('mdpi', 24), ('hdpi', 36)):
        f = f'{res}/drawable-{q}/ic_stat_logo.png'
        if not os.path.isfile(f):
            warn(f'{f}: missing')
            continue
        silhouette(emblem, size, size, PURE, 0.84).save(f, optimize=True)
        note(f'notify   {f}  {size}x{size}')

    # Android TV banner 320x180: warm backdrop and the orange tile
    f = f'{res}/mipmap-xhdpi/ic_banner.png'
    if os.path.isfile(f):
        w, h = Image.open(f).size
        out = Image.new('RGBA', (w, h), WARM + (255,))
        t = tile(emblem, 150, ss=2)
        out.alpha_composite(t, ((w - t.width) // 2, (h - t.height) // 2))
        out.save(f, optimize=True)
        note(f'banner   {f}  {w}x{h}')


def desktop_art(emblem):
    for f in sorted(glob.glob('assets/images/tray_icon*.png') + glob.glob('assets/images/tray_icon*.ico')):
        redraw_silhouette(emblem, f)
    for f in ['assets/images/source/tray_icon.png',
              'assets/images/source/tray_icon_connected.png',
              'assets/images/source/tray_icon_disconnected.png',
              'assets/images/source/ic_notify.png']:
        if os.path.isfile(f):
            redraw_silhouette(emblem, f)
        else:
            warn(f'{f}: missing')

    # the source launcher tile (1024 px, 754 px tile at 135,135) stays the same size
    f = 'assets/images/source/ic_launcher_border.png'
    if os.path.isfile(f):
        w, h = Image.open(f).size
        out = Image.new('RGBA', (w, h), (0, 0, 0, 0))
        t = tile(emblem, 754, ss=2)
        out.alpha_composite(t, ((w - t.width) // 2, (h - t.height) // 2))
        out.save(f, optimize=True)
        note(f'source   {f}  {w}x{h}, 754 px tile')

    # Windows .ico files: the orange tile in every size Windows asks for
    for f in ['windows/runner/resources/app_icon.ico', 'assets/images/source/hiddify.ico']:
        if os.path.isfile(f):
            tile(emblem, 256, ss=2).save(f, 'ICO', sizes=ICO_SIZES)
            note(f'ico      {f}  16..256')
        else:
            warn(f'{f}: missing')

    # the in-app logo: a 512 px tile; the silhouette is for tinted slots
    t = tile(emblem, 512, ss=2)
    t.save('assets/images/logo.png', optimize=True)
    note('logo     assets/images/logo.png  512x512')
    s = silhouette(emblem, 256, 256, PURE, 0.94)
    s.save('assets/images/logo_mono.png', optimize=True)
    note('logo     assets/images/logo_mono.png  256x256')


def dart_refs():
    swap('lib/features/about/widget/about_page.dart', [(
        'Assets.images.logo.svg(width: 64, height: 64),',
        "Image.asset('assets/images/logo.png', width: 64, height: 64),",
    )])
    swap('lib/features/intro/widget/intro_page.dart', [(
        'return Assets.images.logo.svg(width: size, height: size);',
        "return Image.asset('assets/images/logo.png', width: size, height: size);",
    )])
    swap('lib/features/common/qr_code_dialog.dart', [(
        'child: Assets.images.logo.svg(colorFilter: ColorFilter.mode(colors.onPrimary, BlendMode.srcIn)),',
        "child: Image.asset('assets/images/logo_mono.png', color: colors.onPrimary, fit: BoxFit.contain),",
    )])
    swap('lib/features/proxy/widget/proxy_tile.dart', [(
        """            child: Assets.images.logo.svg(
              width: size,
              height: size,
              colorFilter: ColorFilter.mode(colors[b], BlendMode.srcIn),
            ),""",
        """            child: Image.asset(
              'assets/images/logo_mono.png',
              width: size,
              height: size,
              color: colors[b],
            ),""",
    )])
    swap('lib/core/widget/native_splash.dart', [
        ("const _logo = 'assets/images/logo.svg';", "const _logo = 'assets/images/logo_mono.png';"),
        ('await SvgAssetLoader(_logo).loadBytes(null);',
         'await Future<void>.value(); // EPIC World: a PNG logo needs no SVG parsing'),
        ('child: Center(child: SvgPicture.asset(_logo, width: 96, height: 96)),',
         'child: Center(child: Image.asset(_logo, width: 96, height: 96)),'),
    ])
    swap('pubspec.yaml', [(
        '    - assets/images/logo.svg\n',
        '    - assets/images/logo.png\n    - assets/images/logo_mono.png\n',
    )], required=True)


def main():
    emblem = extract_emblem(source_path())
    note(f'emblem   {emblem.size[0]}x{emblem.size[1]} px')

    android_launcher(emblem)
    desktop_art(emblem)
    dart_refs()

    if os.path.isfile('assets/images/logo.svg'):
        # comments that mention the old art are documentation, not a reference: only code counts
        left = []
        for base in ('lib', 'test'):
            for root, _, files in os.walk(base):
                for name in files:
                    if not name.endswith('.dart') or name.endswith('.g.dart') or name.endswith('.freezed.dart'):
                        continue
                    p = os.path.join(root, name)
                    for line in open(p, encoding='utf-8', errors='ignore'):
                        code = line.strip()
                        if 'images/logo.svg' in code and not code.startswith('//'):
                            left.append(p)
                            break
        if left:
            warn('the old logo.svg is still referenced by: ' + ', '.join(left))
        else:
            remove('assets/images/logo.svg', 'the avatar replaces it')

    print('\n'.join(REPORT))
    for w in WARN:
        print(f'WARNING: {w}')
    print(f"{len(REPORT)} outputs; {len(WARN)} warnings")
    return 0


if __name__ == '__main__':
    sys.exit(main())
