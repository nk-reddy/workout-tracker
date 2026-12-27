#!/usr/bin/env python3
"""Generate a minimalist opaque 1024x1024 Ironline AppIcon.png using only Python stdlib.

Flat Warm Obsidian (#111113) background with a crisp 2-color geometric barbell mark:
a single warm off-white horizontal bar (#F4F2EE) and two symmetric Burnished Copper
weight plates (#D9743B). Zero gradients, shadows, glows, bevels, or decorative rings.
"""

from __future__ import annotations

import math
import os
import struct
import zlib
from pathlib import Path


WIDTH = 1024
HEIGHT = 1024
OUT_PATH = (
    Path(__file__).resolve().parent.parent
    / "Ironline"
    / "Assets.xcassets"
    / "AppIcon.appiconset"
    / "AppIcon.png"
)


def clamp(v: float, lo: float = 0.0, hi: float = 1.0) -> float:
    return lo if v < lo else (hi if v > hi else v)


def sd_rounded_box(px: float, py: float, cx: float, cy: float, hx: float, hy: float, r: float) -> float:
    dx = abs(px - cx) - (hx - r)
    dy = abs(py - cy) - (hy - r)
    outside = math.hypot(max(dx, 0.0), max(dy, 0.0))
    inside = min(max(dx, dy), 0.0)
    return outside + inside - r


def blend(
    dst: tuple[float, float, float],
    src: tuple[float, float, float],
    alpha: float,
) -> tuple[float, float, float]:
    a = clamp(alpha)
    ia = 1.0 - a
    return (
        dst[0] * ia + src[0] * a,
        dst[1] * ia + src[1] * a,
        dst[2] * ia + src[2] * a,
    )


def coverage(sd: float, aa: float = 1.25) -> float:
    return clamp(0.5 - sd / aa)


def write_rgb_png(path: Path, width: int, height: int, rgb_bytes: bytes) -> None:
    """Write an 8-bit opaque RGB PNG (color type 2, no alpha channel)."""
    def chunk(tag: bytes, data: bytes) -> bytes:
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    raw_rows = bytearray()
    stride = width * 3
    for y in range(height):
        raw_rows.append(0)
        raw_rows.extend(rgb_bytes[y * stride : (y + 1) * stride])

    ihdr = struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0)
    idat = zlib.compress(bytes(raw_rows), level=9)

    png = bytearray(b"\x89PNG\r\n\x1a\n")
    png.extend(chunk(b"IHDR", ihdr))
    png.extend(chunk(b"IDAT", idat))
    png.extend(chunk(b"IEND", b""))

    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(bytes(png))


def render_icon() -> bytes:
    cx = WIDTH * 0.5
    cy = HEIGHT * 0.5

    # Exact Ironline Warm Obsidian & Burnished Copper tokens (flat, zero gradients)
    bg = (17.0 / 255.0, 17.0 / 255.0, 19.0 / 255.0)       # #111113
    bar_col = (244.0 / 255.0, 242.0 / 255.0, 238.0 / 255.0)  # #F4F2EE
    plate_col = (217.0 / 255.0, 116.0 / 255.0, 59.0 / 255.0)  # #D9743B

    # Minimalist geometry (only 3 flat shapes total)
    # 1. Crisp horizontal barbell line (652 x 54 px)
    bar_hx = 326.0
    bar_hy = 27.0
    bar_r = 27.0

    # 2. Symmetric Burnished Copper primary weight plates (108 x 360 px, centered at +-196 px)
    plate_dx = 196.0
    plate_hx = 54.0
    plate_hy = 180.0
    plate_r = 24.0

    buf = bytearray(WIDTH * HEIGHT * 3)

    for y in range(HEIGHT):
        py = y + 0.5
        row_offset = y * WIDTH * 3

        for x in range(WIDTH):
            px = x + 0.5
            r, g, b = bg

            # Horizontal bar
            sd_bar = sd_rounded_box(px, py, cx, cy, bar_hx, bar_hy, bar_r)
            a_bar = coverage(sd_bar)
            if a_bar > 0.0:
                r, g, b = blend((r, g, b), bar_col, a_bar)

            # Symmetric weight plates (drawn cleanly over bar)
            ax = cx + abs(px - cx)
            sd_plate = sd_rounded_box(ax, py, cx + plate_dx, cy, plate_hx, plate_hy, plate_r)
            a_plate = coverage(sd_plate)
            if a_plate > 0.0:
                r, g, b = blend((r, g, b), plate_col, a_plate)

            idx = row_offset + x * 3
            buf[idx] = int(clamp(r) * 255.0 + 0.5)
            buf[idx + 1] = int(clamp(g) * 255.0 + 0.5)
            buf[idx + 2] = int(clamp(b) * 255.0 + 0.5)

    return bytes(buf)


def main() -> None:
    print(f"Rendering minimalist opaque {WIDTH}x{HEIGHT} Ironline app icon...")
    rgb = render_icon()
    write_rgb_png(OUT_PATH, WIDTH, HEIGHT, rgb)
    size_kb = os.path.getsize(OUT_PATH) / 1024.0
    print(f"Wrote {OUT_PATH} ({size_kb:.1f} KB)")


if __name__ == "__main__":
    main()
