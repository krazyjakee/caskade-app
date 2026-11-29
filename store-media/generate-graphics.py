#!/usr/bin/env python3
"""Generate Google Play store graphics from the Caskade branding sources.

Reuses the analytic samplers in scripts/generate-branding.py (the same Nexus
background and Caskade mark as the app icons), so the store graphics stay in
step with the launcher icons. Pure stdlib, deterministic output.

Outputs (opaque 24-bit RGB PNG):
  - store-media/graphics/android/icon-512.png        512x512 hi-res icon
  - store-media/graphics/android/feature-graphic.png 1024x500 feature graphic

Run from anywhere:
  python3 store-media/generate-graphics.py
"""

from __future__ import annotations

import importlib.util
import math
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "store-media" / "graphics" / "android"


def _load_branding():
    path = ROOT / "scripts" / "generate-branding.py"
    spec = importlib.util.spec_from_file_location("caskade_branding", path)
    if spec is None or spec.loader is None:
        raise SystemExit(f"cannot load {path}")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def render_feature_graphic(branding, path: Path) -> None:
    """1024x500: Nexus background with the Caskade mark centred.

    No text: Play shows the app name and icon beside the graphic, and keeping
    the mark centred survives Play's cropping on small layouts.
    """
    width, height = 1024, 500
    # Pixels per unit of the mark's 1024-unit canvas. The ring's outer
    # diameter is 656 units, so the mark is ~300 px across.
    k = 300.0 / 656.0
    aa = 1.0 / k
    # Mark plus its drop shadow stays within this radius (units).
    mark_reach = 420.0
    # Shift the background's 1024x1024 canvas so its bright centre sits mid-frame.
    bg_offset_y = 266.0 - height / 2.0

    rows: list[bytes] = []
    for py in range(height):
        row = bytearray(width * 3)
        y = py + 0.5
        my = 512.0 + (y - height / 2.0) / k
        idx = 0
        for px in range(width):
            x = px + 0.5
            r, g, b = branding._sample_nexus_bg_rgb(
                x, y + bg_offset_y, branding.BG_MID_IOS, branding.NEXUS_BASE
            )
            mx = 512.0 + (x - width / 2.0) / k
            if math.hypot(mx - 512.0, my - 512.0) < mark_reach:
                mr, mg, mb, ma = branding._sample_mark_rgba(
                    mx, my, scale=1.0, aa=aa, with_shadow=True, monochrome=False
                )
                if ma > 0.0:
                    r, g, b = branding._blend_over_rgb(r, g, b, mr, mg, mb, ma)
            row[idx] = branding._byte(r)
            row[idx + 1] = branding._byte(g)
            row[idx + 2] = branding._byte(b)
            idx += 3
        rows.append(bytes(row))
    branding._write_png(path, width, height, 2, rows)


def main() -> None:
    branding = _load_branding()

    icon = OUT / "icon-512.png"
    # Full-bleed opaque icon, same artwork as the iOS App Store icon; Play
    # applies its own corner mask.
    branding.render_rgb(icon, 512, branding._sample_ios_icon)
    print(f"wrote {icon.relative_to(ROOT)} (512x512 RGB)")

    feature = OUT / "feature-graphic.png"
    render_feature_graphic(branding, feature)
    print(f"wrote {feature.relative_to(ROOT)} (1024x500 RGB)")


if __name__ == "__main__":
    main()
