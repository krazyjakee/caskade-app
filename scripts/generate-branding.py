#!/usr/bin/env python3
"""Generate Caskade mobile branding assets for iOS and Android.

Renders the official Caskade mark (matching `apps/native/icons/source.svg` and
`caskade.svg` in the parent Caskade repository) using pure Python stdlib
analytical signed-distance-field rasterisation with exact linear/radial
gradients and Gaussian drop shadows.

Outputs:
  - iOS AppIcon.appiconset (all 15 opaque 24-bit RGB PNG sizes)
  - iOS LaunchImage.imageset (1x / 2x / 3x Caskade mark on transparent alpha)
  - Android legacy launcher icons (mipmap-*/ic_launcher.png, rounded squircle)
  - Android adaptive icon layers (mipmap-*/ic_launcher_foreground.png and
    ic_launcher_monochrome.png sized to the 66dp safe zone of 108dp canvas)
  - Android pre-API-31 splash marks (mipmap-*/launch_image.png)

Zero external dependencies. Run from anywhere:
  python3 scripts/generate-branding.py
"""

from __future__ import annotations

import math
from pathlib import Path
import struct
import zlib

ROOT = Path(__file__).resolve().parents[1]

# Official Caskade palette (from source.svg and CaskadeTokens).
NEXUS_BASE = (6, 9, 20)  # #060914
BG_TOP = (17, 23, 38)  # #111726
BG_MID_IOS = (10, 14, 27)  # #0a0e1b
BG_MID_SQUIRCLE = (12, 16, 27)  # #0c101b
BG_EDGE_SQUIRCLE = (9, 12, 20)  # #090c14

GLOW_CYAN = (56, 189, 248)  # #38bdf8
GLOW_VIOLET = (167, 139, 250)  # #a78bfa

CYAN_0 = (86, 204, 249)  # #56ccf9
CYAN_1 = (56, 189, 248)  # #38bdf8
CYAN_2 = (14, 165, 233)  # #0ea5e9

VIOLET_0 = (196, 181, 253)  # #c4b5fd
VIOLET_1 = (167, 139, 250)  # #a78bfa
VIOLET_2 = (139, 92, 246)  # #8b5cf6

INV_SQRT2 = 1.0 / math.sqrt(2.0)
SQRT2 = math.sqrt(2.0)


def _clamp01(v: float) -> float:
    if v <= 0.0:
        return 0.0
    if v >= 1.0:
        return 1.0
    return v


def _lerp3(
    a: tuple[int, int, int],
    b: tuple[int, int, int],
    t: float,
) -> tuple[float, float, float]:
    return (
        a[0] + (b[0] - a[0]) * t,
        a[1] + (b[1] - a[1]) * t,
        a[2] + (b[2] - a[2]) * t,
    )


def _grad3(
    c0: tuple[int, int, int],
    c1: tuple[int, int, int],
    c2: tuple[int, int, int],
    t: float,
) -> tuple[float, float, float]:
    t = _clamp01(t)
    if t <= 0.5:
        return _lerp3(c0, c1, t * 2.0)
    return _lerp3(c1, c2, (t - 0.5) * 2.0)


def _blend_over_rgb(
    bg_r: float,
    bg_g: float,
    bg_b: float,
    fg_r: float,
    fg_g: float,
    fg_b: float,
    alpha: float,
) -> tuple[float, float, float]:
    inv = 1.0 - alpha
    return (
        fg_r * alpha + bg_r * inv,
        fg_g * alpha + bg_g * inv,
        fg_b * alpha + bg_b * inv,
    )


def _blend_over_rgba(
    dr: float,
    dg: float,
    db: float,
    da: float,
    sr: float,
    sg: float,
    sb: float,
    sa: float,
) -> tuple[float, float, float, float]:
    out_a = sa + da * (1.0 - sa)
    if out_a <= 1e-6:
        return 0.0, 0.0, 0.0, 0.0
    inv_sa = 1.0 - sa
    return (
        (sr * sa + dr * da * inv_sa) / out_a,
        (sg * sa + dg * da * inv_sa) / out_a,
        (sb * sa + db * da * inv_sa) / out_a,
        out_a,
    )


def _sdf_rounded_box(
    dx: float,
    dy: float,
    hw: float,
    hh: float,
    radius: float,
) -> float:
    qx = abs(dx) - (hw - radius)
    qy = abs(dy) - (hh - radius)
    ox = qx if qx > 0.0 else 0.0
    oy = qy if qy > 0.0 else 0.0
    outside = math.hypot(ox, oy)
    inside = min(max(qx, qy), 0.0)
    return outside + inside - radius


def _mark_sdfs(
    x: float,
    y: float,
    scale: float,
) -> tuple[float, float, float, float]:
    """Return (ring_sdf, bar_sdf, bar_local_x, bar_local_y) in 1024-space."""
    dx = x - 512.0
    dy = y - 512.0

    # Cyan ring: r=290, stroke=76 (scaled).
    r = 290.0 * scale
    half_stroke = 38.0 * scale
    d_ring = abs(math.hypot(dx, dy) - r) - half_stroke

    # Violet bar: 376 x 104, rx=10, rotated -45 deg around (512, 512).
    # Rotate point by +45 deg to transform into the bar's unrotated local frame.
    lx = (dx - dy) * INV_SQRT2
    ly = (dx + dy) * INV_SQRT2
    d_bar = _sdf_rounded_box(lx, ly, 188.0 * scale, 52.0 * scale, 10.0 * scale)
    return d_ring, d_bar, lx, ly


def _sample_mark_rgba(
    x: float,
    y: float,
    scale: float,
    aa: float,
    with_shadow: bool,
    monochrome: bool,
) -> tuple[float, float, float, float]:
    """Sample Caskade mark at (x, y) in 1024-space, returning straight RGBA."""
    r = 290.0 * scale
    inv_r = 1.0 / r
    bar_w = 376.0 * scale
    bar_h = 104.0 * scale

    ar = ag = ab = aa_out = 0.0

    # Soft drop shadow matching source.svg feDropShadow(dx=0, dy=14, stdDev=16, opacity=0.45).
    if with_shadow and not monochrome:
        dy_off = 14.0 * scale
        sigma = 16.0 * scale
        d_ring_s, d_bar_s, _, _ = _mark_sdfs(x, y - dy_off, scale)
        d_union = d_ring_s if d_ring_s < d_bar_s else d_bar_s
        # Only compute erfc where shadow is non-negligible.
        if d_union < sigma * 3.5:
            sh_a = 0.45 * 0.5 * math.erfc(d_union / (SQRT2 * sigma))
            if sh_a > 0.002:
                ar, ag, ab, aa_out = 0.0, 0.0, 0.0, sh_a

    d_ring, d_bar, lx, ly = _mark_sdfs(x, y, scale)

    # Cyan circular ring.
    cov_ring = _clamp01(0.5 - d_ring / aa)
    if cov_ring > 0.0:
        if monochrome:
            cr, cg, cb = 255.0, 255.0, 255.0
        else:
            # Linear gradient from (20%, 15%) to (80%, 85%) on the circle's bbox.
            u = (x - (512.0 - r)) * 0.5 * inv_r
            v = (y - (512.0 - r)) * 0.5 * inv_r
            # Vector (0.60, 0.70), squared length = 0.36 + 0.49 = 0.85.
            t = ((u - 0.20) * 0.60 + (v - 0.15) * 0.70) / 0.85
            cr, cg, cb = _grad3(CYAN_0, CYAN_1, CYAN_2, t)
        ar, ag, ab, aa_out = _blend_over_rgba(
            ar, ag, ab, aa_out, cr, cg, cb, cov_ring
        )

    # Violet diagonal bar.
    cov_bar = _clamp01(0.5 - d_bar / aa)
    if cov_bar > 0.0:
        if monochrome:
            vr, vg, vb = 255.0, 255.0, 255.0
        else:
            # Linear gradient from (0%, 0%) to (100%, 100%) in rect local space.
            u = (lx + 0.5 * bar_w) / bar_w
            v = (ly + 0.5 * bar_h) / bar_h
            t = 0.5 * (u + v)
            vr, vg, vb = _grad3(VIOLET_0, VIOLET_1, VIOLET_2, t)
        ar, ag, ab, aa_out = _blend_over_rgba(
            ar, ag, ab, aa_out, vr, vg, vb, cov_bar
        )

    return ar, ag, ab, aa_out


def _sample_nexus_bg_rgb(
    x: float,
    y: float,
    mid_colour: tuple[int, int, int],
    edge_colour: tuple[int, int, int],
) -> tuple[float, float, float]:
    """Sample radial Nexus depth background with subtle cyan & violet nebula glows."""
    # Main radial depth gradient: cx=50% (512), cy=26% (266.24), r=74% (757.76).
    dist_bg = math.hypot(x - 512.0, y - 266.24) / 757.76
    if dist_bg <= 0.55:
        r, g, b = _lerp3(BG_TOP, mid_colour, dist_bg / 0.55)
    elif dist_bg < 1.0:
        r, g, b = _lerp3(mid_colour, edge_colour, (dist_bg - 0.55) / 0.45)
    else:
        r, g, b = float(edge_colour[0]), float(edge_colour[1]), float(edge_colour[2])

    # Cyan glow: cx=38% (389.12), cy=30% (307.2), r=52% (532.48), opacity=0.14.
    d_cyan = math.hypot(x - 389.12, y - 307.2) / 532.48
    if d_cyan < 1.0:
        r, g, b = _blend_over_rgb(
            r, g, b, GLOW_CYAN[0], GLOW_CYAN[1], GLOW_CYAN[2], 0.14 * (1.0 - d_cyan)
        )

    # Violet glow: cx=62% (634.88), cy=68% (696.32), r=50% (512.0), opacity=0.12.
    d_violet = math.hypot(x - 634.88, y - 696.32) / 512.0
    if d_violet < 1.0:
        r, g, b = _blend_over_rgb(
            r,
            g,
            b,
            GLOW_VIOLET[0],
            GLOW_VIOLET[1],
            GLOW_VIOLET[2],
            0.12 * (1.0 - d_violet),
        )

    return r, g, b


def _sample_ios_icon(x: float, y: float, aa: float) -> tuple[float, float, float]:
    """Full-bleed opaque iOS AppIcon pixel (RGB)."""
    r, g, b = _sample_nexus_bg_rgb(x, y, BG_MID_IOS, NEXUS_BASE)
    mr, mg, mb, ma = _sample_mark_rgba(
        x, y, scale=1.13, aa=aa, with_shadow=True, monochrome=False
    )
    if ma > 0.0:
        r, g, b = _blend_over_rgb(r, g, b, mr, mg, mb, ma)
    return r, g, b


def _sample_squircle_icon(
    x: float, y: float, aa: float
) -> tuple[float, float, float, float]:
    """Rounded-squircle legacy Android launcher icon matching source.svg (RGBA)."""
    dx = x - 512.0
    dy = y - 512.0
    d_sq = _sdf_rounded_box(dx, dy, 440.0, 440.0, 220.0)
    cov_sq = _clamp01(0.5 - d_sq / aa)

    ar = ag = ab = aa_out = 0.0
    if cov_sq > 0.0:
        br, bg, bb = _sample_nexus_bg_rgb(x, y, BG_MID_SQUIRCLE, BG_EDGE_SQUIRCLE)
        # Subtle top specular ellipse: cx=512, cy=88, rx=340, ry=64, white 0.045.
        ex = dx / 340.0
        ey = (y - 88.0) / 64.0
        ed = math.hypot(ex, ey)
        if ed < 1.05:
            ecov = _clamp01((1.0 - ed) / (aa / 64.0) + 0.5)
            br, bg, bb = _blend_over_rgb(br, bg, bb, 255.0, 255.0, 255.0, 0.045 * ecov)
        ar, ag, ab, aa_out = br, bg, bb, cov_sq

    # Subtle outer rim stroke: half=438, rx=218, stroke-width=4.
    d_rim = abs(_sdf_rounded_box(dx, dy, 438.0, 438.0, 218.0)) - 2.0
    cov_rim = _clamp01(0.5 - d_rim / aa)
    if cov_rim > 0.0:
        t = _clamp01((y - 74.0) / 876.0)
        if t <= 0.32:
            u = t / 0.32
            rr = 255.0 + (56.0 - 255.0) * u
            rg = 255.0 + (189.0 - 255.0) * u
            rb = 255.0 + (248.0 - 255.0) * u
            ra = (0.22 + (0.08 - 0.22) * u) * cov_rim
        else:
            u = (t - 0.32) / 0.68
            rr = 56.0 * (1.0 - u)
            rg = 189.0 * (1.0 - u)
            rb = 248.0 * (1.0 - u)
            ra = (0.08 + (0.35 - 0.08) * u) * cov_rim
        ar, ag, ab, aa_out = _blend_over_rgba(ar, ag, ab, aa_out, rr, rg, rb, ra)

    # Caskade mark on top (clipped softly by outer region — already well inside).
    mr, mg, mb, ma = _sample_mark_rgba(
        x, y, scale=1.0, aa=aa, with_shadow=True, monochrome=False
    )
    if ma > 0.0:
        ar, ag, ab, aa_out = _blend_over_rgba(ar, ag, ab, aa_out, mr, mg, mb, ma)

    return ar, ag, ab, aa_out


def _png_chunk(chunk_type: bytes, data: bytes) -> bytes:
    crc = zlib.crc32(chunk_type)
    crc = zlib.crc32(data, crc) & 0xFFFFFFFF
    return struct.pack(">I", len(data)) + chunk_type + data + struct.pack(">I", crc)


def _write_png(
    path: Path,
    width: int,
    height: int,
    color_type: int,
    rows: list[bytes],
) -> None:
    """Encode an 8-bit RGB (color_type=2) or RGBA (color_type=6) PNG."""
    bpp = 3 if color_type == 2 else 4
    filtered = bytearray()
    for row in rows:
        # Sub filter (type 1) significantly improves compression on gradients.
        filtered.append(1)
        out = bytearray(len(row))
        for i in range(bpp):
            out[i] = row[i]
        for i in range(bpp, len(row)):
            out[i] = (row[i] - row[i - bpp]) & 0xFF
        filtered.extend(out)

    ihdr = struct.pack(">IIBBBBB", width, height, 8, color_type, 0, 0, 0)
    srgb = struct.pack(">B", 0)  # Perceptual sRGB intent
    idat = zlib.compress(bytes(filtered), level=6)

    png = bytearray(b"\x89PNG\r\n\x1a\n")
    png.extend(_png_chunk(b"IHDR", ihdr))
    png.extend(_png_chunk(b"sRGB", srgb))
    png.extend(_png_chunk(b"IDAT", idat))
    png.extend(_png_chunk(b"IEND", b""))

    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(png)


def _byte(v: float) -> int:
    iv = int(round(v))
    if iv <= 0:
        return 0
    if iv >= 255:
        return 255
    return iv


def render_rgb(path: Path, size: int, sampler) -> None:
    step = 1024.0 / size
    # Use 2x2 supersampling on small icons for ultra-crisp edges.
    supersample = size <= 192
    aa = step * (0.6 if supersample else 1.0)
    offsets = (-0.25, 0.25) if supersample else (0.0,)
    inv_n = 1.0 / (len(offsets) * len(offsets))

    rows: list[bytes] = []
    for py in range(size):
        row = bytearray(size * 3)
        base_y = (py + 0.5) * step
        idx = 0
        for px in range(size):
            base_x = (px + 0.5) * step
            if supersample:
                sr = sg = sb = 0.0
                for oy in offsets:
                    sy = base_y + oy * step
                    for ox in offsets:
                        r, g, b = sampler(base_x + ox * step, sy, aa)
                        sr += r
                        sg += g
                        sb += b
                row[idx] = _byte(sr * inv_n)
                row[idx + 1] = _byte(sg * inv_n)
                row[idx + 2] = _byte(sb * inv_n)
            else:
                r, g, b = sampler(base_x, base_y, aa)
                row[idx] = _byte(r)
                row[idx + 1] = _byte(g)
                row[idx + 2] = _byte(b)
            idx += 3
        rows.append(bytes(row))
    _write_png(path, size, size, 2, rows)


def render_rgba(path: Path, size: int, sampler) -> None:
    step = 1024.0 / size
    supersample = size <= 192
    aa = step * (0.6 if supersample else 1.0)
    offsets = (-0.25, 0.25) if supersample else (0.0,)
    inv_n = 1.0 / (len(offsets) * len(offsets))

    rows: list[bytes] = []
    for py in range(size):
        row = bytearray(size * 4)
        base_y = (py + 0.5) * step
        idx = 0
        for px in range(size):
            base_x = (px + 0.5) * step
            if supersample:
                # Average premultiplied RGBA so transparent neighbours never bleed black.
                pr = pg = pb = sa = 0.0
                for oy in offsets:
                    sy = base_y + oy * step
                    for ox in offsets:
                        r, g, b, a = sampler(base_x + ox * step, sy, aa)
                        pr += r * a
                        pg += g * a
                        pb += b * a
                        sa += a
                avg_a = sa * inv_n
                if avg_a > 1e-6:
                    inv_a = 1.0 / sa
                    row[idx] = _byte(pr * inv_a)
                    row[idx + 1] = _byte(pg * inv_a)
                    row[idx + 2] = _byte(pb * inv_a)
                    row[idx + 3] = _byte(avg_a * 255.0)
            else:
                r, g, b, a = sampler(base_x, base_y, aa)
                if a > 1e-6:
                    row[idx] = _byte(r)
                    row[idx + 1] = _byte(g)
                    row[idx + 2] = _byte(b)
                    row[idx + 3] = _byte(a * 255.0)
            idx += 4
        rows.append(bytes(row))
    _write_png(path, size, size, 6, rows)


def generate_all() -> None:
    # 1. iOS AppIcon.appiconset (all opaque RGB, no alpha channel).
    ios_appicon = ROOT / "ios/Runner/Assets.xcassets/AppIcon.appiconset"
    ios_icon_sizes: dict[str, int] = {
        "Icon-App-20x20@1x.png": 20,
        "Icon-App-20x20@2x.png": 40,
        "Icon-App-20x20@3x.png": 60,
        "Icon-App-29x29@1x.png": 29,
        "Icon-App-29x29@2x.png": 58,
        "Icon-App-29x29@3x.png": 87,
        "Icon-App-40x40@1x.png": 40,
        "Icon-App-40x40@2x.png": 80,
        "Icon-App-40x40@3x.png": 120,
        "Icon-App-60x60@2x.png": 120,
        "Icon-App-60x60@3x.png": 180,
        "Icon-App-76x76@1x.png": 76,
        "Icon-App-76x76@2x.png": 152,
        "Icon-App-83.5x83.5@2x.png": 167,
        "Icon-App-1024x1024@1x.png": 1024,
    }
    cache_rgb: dict[int, bytes] = {}
    for filename, size in ios_icon_sizes.items():
        target = ios_appicon / filename
        if size in cache_rgb:
            target.write_bytes(cache_rgb[size])
        else:
            render_rgb(target, size, _sample_ios_icon)
            cache_rgb[size] = target.read_bytes()
        print(f"wrote {target.relative_to(ROOT)} ({size}x{size} RGB)")

    # 2. iOS LaunchImage.imageset (144pt mark: 1x=144, 2x=288, 3x=432, RGBA).
    ios_launch = ROOT / "ios/Runner/Assets.xcassets/LaunchImage.imageset"
    splash_sampler = lambda x, y, aa: _sample_mark_rgba(
        x, y, scale=1.28, aa=aa, with_shadow=True, monochrome=False
    )
    for filename, size in [
        ("LaunchImage.png", 144),
        ("LaunchImage@2x.png", 288),
        ("LaunchImage@3x.png", 432),
    ]:
        target = ios_launch / filename
        render_rgba(target, size, splash_sampler)
        print(f"wrote {target.relative_to(ROOT)} ({size}x{size} RGBA)")

    # 3. Android mipmap assets.
    android_res = ROOT / "android/app/src/main/res"
    densities = [
        ("mipmap-mdpi", 48, 108, 144),
        ("mipmap-hdpi", 72, 162, 216),
        ("mipmap-xhdpi", 96, 216, 288),
        ("mipmap-xxhdpi", 144, 324, 432),
        ("mipmap-xxxhdpi", 192, 432, 576),
    ]

    # Adaptive icon mark sits inside 56% of 108dp (~60.5dp < 66dp safe circle)
    # and also fits inside Android 12+ SplashScreen's 160dp/192dp circular mask.
    adaptive_fg_sampler = lambda x, y, aa: _sample_mark_rgba(
        x, y, scale=0.874, aa=aa, with_shadow=True, monochrome=False
    )
    adaptive_mono_sampler = lambda x, y, aa: _sample_mark_rgba(
        x, y, scale=0.874, aa=aa, with_shadow=False, monochrome=True
    )

    for folder, legacy_px, adaptive_px, splash_px in densities:
        res_dir = android_res / folder

        legacy_path = res_dir / "ic_launcher.png"
        render_rgba(legacy_path, legacy_px, _sample_squircle_icon)
        print(f"wrote {legacy_path.relative_to(ROOT)} ({legacy_px}x{legacy_px} RGBA)")

        fg_path = res_dir / "ic_launcher_foreground.png"
        render_rgba(fg_path, adaptive_px, adaptive_fg_sampler)
        print(f"wrote {fg_path.relative_to(ROOT)} ({adaptive_px}x{adaptive_px} RGBA)")

        mono_path = res_dir / "ic_launcher_monochrome.png"
        render_rgba(mono_path, adaptive_px, adaptive_mono_sampler)
        print(
            f"wrote {mono_path.relative_to(ROOT)} ({adaptive_px}x{adaptive_px} RGBA)"
        )

        splash_path = res_dir / "launch_image.png"
        render_rgba(splash_path, splash_px, splash_sampler)
        print(f"wrote {splash_path.relative_to(ROOT)} ({splash_px}x{splash_px} RGBA)")


if __name__ == "__main__":
    generate_all()
