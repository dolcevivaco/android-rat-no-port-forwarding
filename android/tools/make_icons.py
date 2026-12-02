#!/usr/bin/env python3
"""Generate the launcher icon PNGs for pre-API-26 densities.

Writes a simple shield mark matching the adaptive icon's foreground, so the
APK has a launcher icon on every supported API level.
"""
import struct
import zlib
import os

BG = (0x10, 0x15, 0x1F)
FG = (0x9F, 0xB4, 0xD8)
ACCENT = (0x27, 0x54, 0x8F)


def make_png(size, path):
    """Draw a simple shield glyph into an RGBA raster and write a PNG."""
    px = [[(0, 0, 0, 0) for _ in range(size)] for _ in range(size)]

    cx = size / 2.0
    top = size * 0.24
    bottom = size * 0.76
    half = size * 0.26

    # Shield body: a rounded vertical shape.
    for y in range(int(top), int(bottom)):
        t = (y - top) / (bottom - top)
        # Width tapers toward the bottom point.
        w = half * (1.0 - 0.35 * (t ** 2))
        for x in range(int(cx - w), int(cx + w) + 1):
            if 0 <= x < size and 0 <= y < size:
                px[y][x] = FG + (255,)

    # Two accent dots down the middle.
    for cy, r in ((0.44, 0.055), (0.60, 0.045)):
        ddy = size * cy
        rpx = size * r
        for y in range(int(ddy - rpx), int(ddy + rpx) + 1):
            for x in range(int(cx - rpx), int(cx + rpx) + 1):
                if 0 <= x < size and 0 <= y < size:
                    if (x - cx) ** 2 + (y - ddy) ** 2 <= rpx * rpx:
                        px[y][x] = ACCENT + (255,)

    raw = bytearray()
    for row in px:
        raw.append(0)  # filter type 0
        for r, g, b, a in row:
            raw += bytes((r, g, b, a))

    def chunk(tag, data):
        c = struct.pack(">I", len(data)) + tag + data
        return c + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    png = b"\x89PNG\r\n\x1a\n"
    png += chunk(b"IHDR", struct.pack(">IIBBBBB", size, size, 8, 6, 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(bytes(raw), 9))
    png += chunk(b"IEND", b"")

    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "wb") as f:
        f.write(png)
    return len(png)


HERE = os.path.dirname(os.path.abspath(__file__))
RES = os.path.join(HERE, "..", "app", "src", "main", "res")

DENSITIES = {
    "mipmap-mdpi": 48,
    "mipmap-hdpi": 72,
    "mipmap-xhdpi": 96,
    "mipmap-xxhdpi": 144,
    "mipmap-xxxhdpi": 192,
}

for folder, size in DENSITIES.items():
    out = os.path.join(RES, folder, "ic_launcher.png")
    n = make_png(size, out)
    print("%-24s %4dx%-4d %6d bytes" % (folder, size, size, n))
