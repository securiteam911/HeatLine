#!/usr/bin/env python3
"""Heat Line app icon — 1024x1024 PNG, colour type 2 (truecolour, NO alpha).

Why hand-rolled: sips, qlmanage, PIL and every screenshot path emit colour
type 6 (RGBA). App Store submission rejects an icon with an alpha channel, and
CLAUDE.md G1 greps IHDR for a 2. So the raster and the encoder are both here,
using only the standard library.

The image is the splash construction frozen at one frame: the 240deg arc open
at the bottom, with a hard-edged shadow falling across it as if the sun had
moved. No wordmark -- 1024px reduces to 60px on the home screen and the arc
plus the shadow edge carry the identity on their own. No thermometer: a
thermometer would state exactly the misconception onboarding page 1 exists to
correct.

Run from the repo root:  python3 tools/make_icon.py
"""

import math
import struct
import zlib

W = 1024
# Screen coordinates: y grows downward, so atan2(dy, dx) puts 0deg right,
# 90deg DOWN, 180deg left, 270deg UP. The 120deg gap is therefore centred on
# 90deg, which is what makes the arc open at the bottom -- a sundial gnomon
# shadow, not a closed gauge.
CX, CY = 512.0, 600.0
R_OUT, R_IN = 352.0, 280.0   # 72px track
ARC_START, ARC_END = 150.0, 30.0     # sweeping clockwise through 270 (up)
SHADOW_X = 636.0             # the hard shadow edge -- one pixel, no feather

TICK_IN, TICK_OUT = 360.0, 376.0     # tick ladder outside the track
TICK_MAJOR_OUT = 390.0

# Lit palette / shaded palette. The shadow does not darken by multiplication --
# it swaps to a parallel set of tokens, which is what keeps the edge hard.
LIT = {
    "bg":    (0xF0, 0xEB, 0xE1),   # chalk
    "track": (0xDD, 0xD5, 0xC7),   # bone
    "work":  (0xC0, 0x60, 0x3C),   # clay
    "rest":  (0x3E, 0x5C, 0x6B),   # shade blue
    "tick":  (0x6C, 0x64, 0x5B),   # textSecondary
}
SHADE = {
    "bg":    (0x2E, 0x2A, 0x26),
    "track": (0x4A, 0x40, 0x38),
    "work":  (0x8C, 0x2F, 0x1D),   # ember
    "rest":  (0x24, 0x34, 0x3D),
    "tick":  (0xA7, 0x9E, 0x92),
}


def blend(dst, src, a):
    if a <= 0.0:
        return dst
    if a >= 1.0:
        return src
    return tuple(int(round(d + (s - d) * a)) for d, s in zip(dst, src))


def on_arc(theta):
    """True inside the 240deg sweep. The gap is centred on 270deg (screen-down)."""
    return not (ARC_END < theta < ARC_START)


def sweep_position(theta):
    """0 at the arc's start (330deg), 1 at its end (210deg), going clockwise."""
    return ((theta - ARC_START) % 360.0) / 240.0


def gap_distance_deg(theta):
    """Angular distance in degrees to the nearer gap edge."""
    return min(abs((theta - ARC_START) % 360.0), abs((ARC_END - theta) % 360.0))


def clamp01(v):
    return 0.0 if v < 0.0 else (1.0 if v > 1.0 else v)


def build_rows():
    # Ratio split: the icon reads as the app's canonical 40/20 answer, so the
    # work sector takes two thirds of the sweep and rest takes the last third.
    split = 2.0 / 3.0
    rows = []
    for y in range(W):
        dy = y + 0.5 - CY
        row = bytearray()
        for x in range(W):
            dx = x + 0.5 - CX
            pal = SHADE if x >= SHADOW_X else LIT
            px = pal["bg"]

            r = math.hypot(dx, dy)

            # --- track + sectors ---------------------------------------------
            if R_IN - 2.0 < r < R_OUT + 2.0:
                theta = math.degrees(math.atan2(dy, dx)) % 360.0
                # analytic one-pixel feather, radial and angular
                cov = clamp01(min(r - R_IN, R_OUT - r) + 0.5)
                if cov > 0.0:
                    if on_arc(theta):
                        ang_px = gap_distance_deg(theta) * math.radians(1.0) * r
                        cov *= clamp01(ang_px + 0.5)
                        pos = sweep_position(theta)
                        key = "work" if pos < split else "rest"
                        # hard sector boundary, feathered by one pixel of arc
                        edge_px = abs(pos - split) * 240.0 * math.radians(1.0) * r
                        if edge_px < 0.5:
                            other = "rest" if key == "work" else "work"
                            px = blend(px, blend(pal[other], pal[key],
                                                 clamp01(edge_px + 0.5)), cov)
                        else:
                            px = blend(px, pal[key], cov)
                    else:
                        # bone track continues across the open bottom, so the
                        # arc reads as a measurement against a scale
                        ang_px = -gap_distance_deg(theta) * math.radians(1.0) * r
                        px = blend(px, pal["track"], cov * clamp01(ang_px + 0.5))

            # --- tick ladder --------------------------------------------------
            elif TICK_IN - 2.0 < r < TICK_MAJOR_OUT + 2.0:
                theta = math.degrees(math.atan2(dy, dx)) % 360.0
                if on_arc(theta):
                    pos = sweep_position(theta)
                    units = pos * 60.0              # the arc spans 60 minutes
                    nearest = round(units)
                    if 0 <= nearest <= 60:
                        major = (nearest % 5 == 0)
                        outer = TICK_MAJOR_OUT if major else TICK_OUT
                        if TICK_IN <= r <= outer:
                            half_w = 3.0 if major else 1.6
                            d_units = abs(units - nearest)
                            d_px = d_units / 60.0 * 240.0 * math.radians(1.0) * r
                            cov = clamp01(half_w - d_px + 0.5)
                            cov *= clamp01(min(r - TICK_IN, outer - r) + 0.5)
                            px = blend(px, pal["tick"], cov)

            row += bytes(px)
        rows.append(row)
    return rows


def chunk(tag, data):
    return (struct.pack(">I", len(data)) + tag + data
            + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF))


def main():
    rows = build_rows()
    raw = b"".join(b"\x00" + bytes(r) for r in rows)   # filter type 0 per scanline
    ihdr = struct.pack(">IIBBBBB", W, W, 8, 2, 0, 0, 0)   # bit depth 8, COLOUR TYPE 2
    png = (b"\x89PNG\r\n\x1a\n"
           + chunk(b"IHDR", ihdr)
           + chunk(b"IDAT", zlib.compress(raw, 9))
           + chunk(b"IEND", b""))

    out = "HeatLine/Assets.xcassets/AppIcon.appiconset/AppIcon.png"
    with open(out, "wb") as f:
        f.write(png)

    # G1's own verification command, inlined so the script proves itself.
    d = open(out, "rb").read()
    i = d.index(b"IHDR")
    w, h, depth, colour = struct.unpack(">IIBB", d[i + 4:i + 14])
    assert (w, h, depth, colour) == (1024, 1024, 8, 2), (w, h, depth, colour)
    print(f"{out}: {w}x{h} depth {depth} colour type {colour} "
          f"({len(png) / 1024:.1f} KB) -- no alpha channel")


if __name__ == "__main__":
    main()
