#!/usr/bin/env python3
"""Generate a minimalist opaque 1024x1024 Ironline AppIcon.png using only Python stdlib.

Flat Warm Obsidian (#111113) background with a bold, sharp Burnished Copper (#D9743B)
architectural I-beam mark. Zero gradients, shadows, glows, bevels, or decorative rings.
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


def sd_box(px: float, py: float, cx: float, cy: float, hx: float, hy: float, r: float = 0.0) -> float:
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


def coverage(sd: float, aa: float = 1.2) -> float:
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
    bg = (17.0 / 255.0, 17.0 / 255.0, 19.0 / 255.0)         # #111113
    copper = (217.0 / 255.0, 116.0 / 255.0, 59.0 / 255.0)   # #D9743B

    # Bold architectural I-beam (concept 01)
    # Total width: 560 px | Total height: 540 px | Flange height: 128 px | Stem width: 188 px
    flange_hx = 280.0
    flange_hy = 64.0
    flange_dy = 206.0
    stem_hx = 94.0
    stem_hy = 270.0
    corner_r = 2.0

    buf = bytearray(WIDTH * HEIGHT * 3)

    for y in range(HEIGHT):
        py = y + 0.5
        row_offset = y * WIDTH * 3

        for x in range(WIDTH):
            px = x + 0.5
            sd_top = sd_box(px, py, cx, cy - flange_dy, flange_hx, flange_hy, corner_r)
            sd_bot = sd_box(px, py, cx, cy + flange_dy, flange_hx, flange_hy, corner_r)
            sd_stem = sd_box(px, py, cx, cy, stem_hx, stem_hy, corner_r)
            sd = min(sd_top, sd_bot, sd_stem)

            r, g, b = blend(bg, copper, coverage(sd))
            idx = row_offset + x * 3
            buf[idx] = int(clamp(r) * 255.0 + 0.5)
            buf[idx + 1] = int(clamp(g) * 255.0 + 0.5)
            buf[idx + 2] = int(clamp(b) * 255.0 + 0.5)

    return bytes(buf)


def main() -> None:
    print(f"Rendering minimalist opaque {WIDTH}x{HEIGHT} Ironline I-beam app icon...")
    rgb = render_icon()
    write_rgb_png(OUT_PATH, WIDTH, HEIGHT, rgb)
    size_kb = os.path.getsize(OUT_PATH) / 1024.0
    print(f"Wrote {OUT_PATH} ({size_kb:.1f} KB)")


if __name__ == "__main__":
    main()
