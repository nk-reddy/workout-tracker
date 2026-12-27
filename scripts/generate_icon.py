#!/usr/bin/env python3
"""Generate an opaque 1024x1024 Ironline AppIcon.png using only Python stdlib.

Produces a crisp, anti-aliased dark-charcoal + electric-lime geometric monogram
combining a bold vertical 'I' power pillar with symmetric forged-steel weight plates.
"""

from __future__ import annotations

import math
import os
import struct
import zlib
from pathlib import Path


WIDTH = 1024
HEIGHT = 1024
OUT_PATH = Path(__file__).resolve().parent.parent / "Ironline" / "Assets.xcassets" / "AppIcon.appiconset" / "AppIcon.png"


def clamp(v: float, lo: float = 0.0, hi: float = 1.0) -> float:
    return lo if v < lo else (hi if v > hi else v)


def smoothstep(edge0: float, edge1: float, x: float) -> float:
    t = clamp((x - edge0) / (edge1 - edge0))
    return t * t * (3.0 - 2.0 * t)


def lerp(a: float, b: float, t: float) -> float:
    return a + (b - a) * t


def sd_rounded_box(px: float, py: float, cx: float, cy: float, hx: float, hy: float, r: float) -> float:
    """Signed distance to an axis-aligned rounded rectangle centered at (cx, cy)."""
    dx = abs(px - cx) - (hx - r)
    dy = abs(py - cy) - (hy - r)
    outside = math.hypot(max(dx, 0.0), max(dy, 0.0))
    inside = min(max(dx, dy), 0.0)
    return outside + inside - r


def sd_ring(px: float, py: float, cx: float, cy: float, radius: float, half_thickness: float) -> float:
    return abs(math.hypot(px - cx, py - cy) - radius) - half_thickness


def blend(dst: tuple[float, float, float], src: tuple[float, float, float], alpha: float) -> tuple[float, float, float]:
    a = clamp(alpha)
    ia = 1.0 - a
    return (
        dst[0] * ia + src[0] * a,
        dst[1] * ia + src[1] * a,
        dst[2] * ia + src[2] * a,
    )


def coverage(sd: float, aa: float = 1.3) -> float:
    """Convert signed distance into anti-aliased alpha coverage."""
    return clamp(0.5 - sd / aa)


def write_rgb_png(path: Path, width: int, height: int, rgb_bytes: bytes) -> None:
    """Write an 8-bit opaque RGB PNG (color type 2, no alpha channel)."""
    def chunk(tag: bytes, data: bytes) -> bytes:
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    raw_rows = bytearray()
    stride = width * 3
    for y in range(height):
        raw_rows.append(0)  # Filter type 0 (None)
        raw_rows.extend(rgb_bytes[y * stride : (y + 1) * stride])

    ihdr = struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0)
    idat = zlib.compress(bytes(raw_rows), level=6)

    png = bytearray(b"\x89PNG\r\n\x1a\n")
    png.extend(chunk(b"IHDR", ihdr))
    png.extend(chunk(b"IDAT", idat))
    png.extend(chunk(b"IEND", b""))

    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(bytes(png))


def render_icon() -> bytes:
    cx = WIDTH * 0.5
    cy = HEIGHT * 0.5

    # Palette (0..1 float RGB) — Warm Obsidian & Burnished Copper
    bg_outer = (17.0 / 255.0, 17.0 / 255.0, 19.0 / 255.0)     # #111113
    bg_inner = (34.0 / 255.0, 32.0 / 255.0, 30.0 / 255.0)     # #22201E
    lime_hi = (234.0 / 255.0, 146.0 / 255.0, 92.0 / 255.0)    # #EA925C
    lime_mid = (217.0 / 255.0, 116.0 / 255.0, 59.0 / 255.0)   # #D9743B
    lime_lo = (172.0 / 255.0, 76.0 / 255.0, 28.0 / 255.0)     # #AC4C1C

    plate_hi = (244.0 / 255.0, 241.0 / 255.0, 236.0 / 255.0)  # #F4F1EC
    plate_lo = (182.0 / 255.0, 177.0 / 255.0, 170.0 / 255.0)  # #B6B1AA

    outer_hi = (112.0 / 255.0, 108.0 / 255.0, 103.0 / 255.0)  # #706C67
    outer_lo = (64.0 / 255.0, 61.0 / 255.0, 58.0 / 255.0)     # #403D3A

    bar_hi = (150.0 / 255.0, 145.0 / 255.0, 138.0 / 255.0)    # #96918A
    bar_lo = (80.0 / 255.0, 76.0 / 255.0, 72.0 / 255.0)       # #504C48

    buf = bytearray(WIDTH * HEIGHT * 3)
    inv_diag = 1.0 / (WIDTH * 0.68)

    # Geometry dimensions (symmetric monogram centered at 512, 512)
    # 1. Horizontal precision barbell shaft connecting plates
    shaft_hx = 352.0
    shaft_hy = 24.0
    shaft_r = 14.0

    # 2. Outer collar plates (gunmetal)
    outer_dx = 286.0
    outer_hx = 30.0
    outer_hy = 138.0
    outer_r = 14.0

    # 3. Inner primary plates (crisp forged titanium)
    inner_dx = 176.0
    inner_hx = 48.0
    inner_hy = 222.0
    inner_r = 18.0

    # 4. Central electric-lime Ironline vertical power bar ("I")
    core_hx = 44.0
    core_hy = 294.0
    core_r = 22.0

    # 5. Subtle electric-lime top/bottom horizon serif caps forming a sharp geometric 'I'
    cap_hx = 104.0
    cap_hy = 22.0
    cap_dy = 272.0
    cap_r = 12.0

    # Subtle framing ring
    ring_radius = 408.0
    ring_half_w = 2.0

    for y in range(HEIGHT):
        py = y + 0.5
        dy_center = py - cy
        row_offset = y * WIDTH * 3

        # Precompute vertical gradient factors
        t_plate = clamp((py - (cy - inner_hy)) / (2.0 * inner_hy))
        t_outer = clamp((py - (cy - outer_hy)) / (2.0 * outer_hy))
        t_core = clamp((py - (cy - core_hy)) / (2.0 * core_hy))
        t_shaft = clamp((py - (cy - shaft_hy)) / (2.0 * shaft_hy))

        inner_col = (
            lerp(plate_hi[0], plate_lo[0], t_plate),
            lerp(plate_hi[1], plate_lo[1], t_plate),
            lerp(plate_hi[2], plate_lo[2], t_plate),
        )
        outer_col = (
            lerp(outer_hi[0], outer_lo[0], t_outer),
            lerp(outer_hi[1], outer_lo[1], t_outer),
            lerp(outer_hi[2], outer_lo[2], t_outer),
        )
        shaft_col = (
            lerp(bar_hi[0], bar_lo[0], t_shaft),
            lerp(bar_hi[1], bar_lo[1], t_shaft),
            lerp(bar_hi[2], bar_lo[2], t_shaft),
        )

        # 3-stop lime gradient for electric energy
        if t_core < 0.45:
            lt = t_core / 0.45
            core_col = (
                lerp(lime_hi[0], lime_mid[0], lt),
                lerp(lime_hi[1], lime_mid[1], lt),
                lerp(lime_hi[2], lime_mid[2], lt),
            )
        else:
            lt = (t_core - 0.45) / 0.55
            core_col = (
                lerp(lime_mid[0], lime_lo[0], lt),
                lerp(lime_mid[1], lime_lo[1], lt),
                lerp(lime_mid[2], lime_lo[2], lt),
            )

        for x in range(WIDTH):
            px = x + 0.5
            dx_center = px - cx

            # Background radial dark-slate gradient (slight upper offset for studio lighting)
            bg_dist = math.hypot(dx_center, py - (cy - 70.0)) * inv_diag
            bg_t = smoothstep(0.0, 1.0, bg_dist)
            r = lerp(bg_inner[0], bg_outer[0], bg_t)
            g = lerp(bg_inner[1], bg_outer[1], bg_t)
            b = lerp(bg_inner[2], bg_outer[2], bg_t)

            # Soft ambient electric-lime glow directly behind the center 'I'
            glow_dist = math.hypot(dx_center * 1.15, dy_center * 0.88) / 360.0
            glow = math.exp(-glow_dist * glow_dist * 3.1) * 0.16
            r += lime_mid[0] * glow
            g += lime_mid[1] * glow
            b += lime_mid[2] * glow

            # Subtle precision outer plate hairline ring
            sd_r = sd_ring(px, py, cx, cy, ring_radius, ring_half_w)
            ring_alpha = coverage(sd_r, 1.8) * 0.10
            if ring_alpha > 0.0:
                r, g, b = blend((r, g, b), (1.0, 1.0, 1.0), ring_alpha)

            # Subtle corner technical ticks on the ring (top/bottom/left/right)
            if (abs(dx_center) < 3.0 and 382.0 < abs(dy_center) < 434.0) or (
                abs(dy_center) < 3.0 and 382.0 < abs(dx_center) < 434.0
            ):
                r, g, b = blend((r, g, b), lime_mid, 0.22)

            # 1. Barbell horizontal shaft
            sd_s = sd_rounded_box(px, py, cx, cy, shaft_hx, shaft_hy, shaft_r)
            if sd_s < 18.0:
                # Subtle drop shadow
                sh = math.exp(-max(sd_s, 0.0) * 0.22) * 0.45
                if sd_s > 0.0:
                    r, g, b = blend((r, g, b), (0.0, 0.0, 0.0), sh)
                a = coverage(sd_s, 1.4)
                if a > 0.0:
                    r, g, b = blend((r, g, b), shaft_col, a)

            # 2. Outer gunmetal plates (symmetric via abs(dx_center))
            ax = cx + abs(dx_center)
            sd_o = sd_rounded_box(ax, py, cx + outer_dx, cy, outer_hx, outer_hy, outer_r)
            if sd_o < 22.0:
                if sd_o > 0.0:
                    sh = math.exp(-sd_o * 0.18) * 0.55
                    r, g, b = blend((r, g, b), (0.0, 0.0, 0.0), sh)
                a = coverage(sd_o, 1.4)
                if a > 0.0:
                    # Subtle top-edge highlight inside plate
                    spec = smoothstep(26.0, 0.0, py - (cy - outer_hy)) * 0.14
                    oc = (min(1.0, outer_col[0] + spec), min(1.0, outer_col[1] + spec), min(1.0, outer_col[2] + spec))
                    r, g, b = blend((r, g, b), oc, a)

            # 3. Inner forged-titanium primary plates
            sd_i = sd_rounded_box(ax, py, cx + inner_dx, cy, inner_hx, inner_hy, inner_r)
            if sd_i < 28.0:
                if sd_i > 0.0:
                    sh = math.exp(-sd_i * 0.16) * 0.62
                    r, g, b = blend((r, g, b), (0.0, 0.0, 0.0), sh)
                a = coverage(sd_i, 1.4)
                if a > 0.0:
                    # Crisp vertical edge bevel sheen
                    edge_dist = (inner_hx - abs((ax - (cx + inner_dx))))
                    sheen = smoothstep(14.0, 0.0, edge_dist) * 0.08
                    ic = (min(1.0, inner_col[0] + sheen), min(1.0, inner_col[1] + sheen), min(1.0, inner_col[2] + sheen))
                    r, g, b = blend((r, g, b), ic, a)

            # 4. Central electric-lime geometric 'I' (vertical bar + top/bottom caps union)
            sd_v = sd_rounded_box(px, py, cx, cy, core_hx, core_hy, core_r)
            sd_c_top = sd_rounded_box(px, py, cx, cy - cap_dy, cap_hx, cap_hy, cap_r)
            sd_c_bot = sd_rounded_box(px, py, cx, cy + cap_dy, cap_hx, cap_hy, cap_r)
            sd_i_mark = min(sd_v, sd_c_top, sd_c_bot)

            if sd_i_mark < 34.0:
                # Tight luminous lime halo directly around the mark
                if sd_i_mark > 0.0:
                    halo = math.exp(-sd_i_mark * 0.11) * 0.24
                    r = min(1.0, r + lime_mid[0] * halo)
                    g = min(1.0, g + lime_mid[1] * halo)
                    b = min(1.0, b + lime_mid[2] * halo)
                a = coverage(sd_i_mark, 1.35)
                if a > 0.0:
                    # Fine specular highlight down left-center edge
                    inner_glint = math.exp(-((dx_center + 14.0) / 18.0) ** 2) * 0.08
                    cc = (
                        min(1.0, core_col[0] + inner_glint),
                        min(1.0, core_col[1] + inner_glint),
                        min(1.0, core_col[2] + inner_glint),
                    )
                    r, g, b = blend((r, g, b), cc, a)

            # Subtle dark-charcoal precision horizontal pulse notch at very center of the 'I'
            sd_notch = sd_rounded_box(px, py, cx, cy, 44.0, 5.5, 2.75)
            notch_a = coverage(sd_notch, 1.2)
            if notch_a > 0.0:
                r, g, b = blend((r, g, b), (14.0 / 255.0, 17.0 / 255.0, 20.0 / 255.0), notch_a * 0.85)

            # Quantize with gentle micro-dither to prevent banding in dark gradients
            dither = (((x * 17 + y * 31) & 15) / 15.0 - 0.5) * (0.65 / 255.0)
            idx = row_offset + x * 3
            buf[idx] = int(clamp(r + dither) * 255.0 + 0.5)
            buf[idx + 1] = int(clamp(g + dither) * 255.0 + 0.5)
            buf[idx + 2] = int(clamp(b + dither) * 255.0 + 0.5)

    return bytes(buf)


def main() -> None:
    print(f"Rendering opaque {WIDTH}x{HEIGHT} Ironline app icon...")
    rgb = render_icon()
    write_rgb_png(OUT_PATH, WIDTH, HEIGHT, rgb)
    size_kb = os.path.getsize(OUT_PATH) / 1024.0
    print(f"Wrote {OUT_PATH} ({size_kb:.1f} KB)")


if __name__ == "__main__":
    main()
