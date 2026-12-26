#!/usr/bin/env python3
"""Makes firmware/display/fonts.h: 1-bit fonts with joined Arabic letter forms.

    pip install freetype-py
    python3 tools/make_fonts.py NotoSansArabic-Bold.ttf NotoSansArabic-Regular.ttf DejaVuSansCondensed-Bold.ttf DejaVuSans.ttf

Fonts: Noto Sans Arabic (SIL Open Font License 1.1) for Arabic, DejaVu Sans for the rest.
"""
import pathlib, sys
import freetype as ft
arB, arR, laB, laR = sys.argv[1:5]
LATIN = [*range(0x20, 0x7F), *range(0xA1, 0x100), 0x2013, 0x2014, 0x2018, 0x2019, 0x201C, 0x201D, 0x2022, 0x2026, 0x20AC]
ARABIC = [0x60C, 0x61B, 0x61F, 0x640, *range(0x660, 0x66D), *range(0xFE80, 0xFEFD), *range(0xFB56, 0xFB5A), *range(0xFB6A, 0xFB6E),
          *range(0xFB7A, 0xFB7E), 0xFB8A, 0xFB8B, *range(0xFB8E, 0xFB96), *range(0xFBFC, 0xFC00)]
FONTS = {"F_SLOT": (laB, 11, arB, 12), "F_SMALL": (laR, 12, arR, 14), "F_BODY": (laB, 14, arB, 16), "F_BIG": (laB, 21, arB, 22)}
out = ["// Made by tools/make_fonts.py. Arabic: Noto Sans Arabic (SIL OFL 1.1). Other: DejaVu Sans.", "#pragma once", "#include <stdint.h>",
       "struct Glyph { uint16_t cp, at; uint8_t w, h; int8_t x, y; uint8_t adv; };   // y: top, relative to the baseline",
       "struct Font { const Glyph *g; uint16_t n; const uint8_t *bits; uint8_t ascent, line; };"]
for name, (lf, ls, af, as_) in FONTS.items():
    bits, rows = bytearray(), []
    for path, size, cps in ((lf, ls, LATIN), (af, as_, ARABIC)):
        f = ft.Face(path); f.set_pixel_sizes(0, size)
        for cp in cps:
            if not f.get_char_index(cp):
                sys.exit(f"{path} has no U+{cp:04X}")
            f.load_char(chr(cp), ft.FT_LOAD_RENDER | ft.FT_LOAD_TARGET_MONO)
            b = f.glyph.bitmap
            rows.append((cp, len(bits), b.width, b.rows, f.glyph.bitmap_left, -f.glyph.bitmap_top, f.glyph.advance.x >> 6))
            for r in range(b.rows):
                bits += bytes(b.buffer[r * b.pitch:r * b.pitch + (b.width + 7) // 8])
    rows.sort(); assert len(bits) < 65536
    out.append(f"static const uint8_t {name}_B[] = {{{','.join(map(str, bits))}}};")
    out.append(f"static const Glyph {name}_G[] = {{{','.join('{' + ','.join(map(str, r)) + '}' for r in rows)}}};")
    asc = max(ls, as_)
    out.append(f"static const Font {name} = {{{name}_G, {len(rows)}, {name}_B, {round(asc * .86)}, {round(asc * 1.12)}}};")
(pathlib.Path(__file__).parent.parent / "firmware/display/fonts.h").write_text("\n".join(out) + "\n")
print("ok")
