"""Rebuild the original smoke-test font with fontTools. No system fonts needed."""
from pathlib import Path

from fontTools.feaLib.builder import addOpenTypeFeaturesFromString
from fontTools.fontBuilder import FontBuilder
from fontTools.pens.ttGlyphPen import TTGlyphPen

# At 32 ppem each cell is 4px. The ligature removes the gap between f and i.
glyphs = {
    ".notdef": (4, []),
    "f": (4, [(1, 0, 2, 5), (0, 3, 3, 4), (1, 5, 3, 6)]),
    "i": (2, [(0, 0, 1, 4), (0, 5, 1, 6)]),
    "fi": (5, [(1, 0, 2, 5), (0, 3, 4, 4), (1, 5, 4, 6), (3, 0, 4, 3)]),
}
font = FontBuilder(1024, isTTF=True)
font.setupGlyphOrder(list(glyphs))
font.setupCharacterMap({102: "f", 105: "i"})
outlines = {}
for name, (_, boxes) in glyphs.items():
    pen = TTGlyphPen(None)
    for x, y, right, top in boxes:
        pen.moveTo((128 * x, 128 * y))
        for a, b in [(x, top), (right, top), (right, y)]:
            pen.lineTo((128 * a, 128 * b))
        pen.closePath()
    outlines[name] = pen.glyph()
font.setupGlyf(outlines)
font.setupHorizontalMetrics({k: (128 * v[0], 0) for k, v in glyphs.items()})
font.setupHorizontalHeader(ascent=896, descent=-128)
font.setupNameTable({"familyName": "SDL Smoke", "styleName": "Regular"})
font.setupOS2(sTypoAscender=896, sTypoDescender=-128, usWinAscent=896, usWinDescent=128)
font.setupPost()
addOpenTypeFeaturesFromString(font.font, "feature liga { sub f i by fi; } liga;")
font.font["head"].created = font.font["head"].modified = 3800000000
font.save(Path(__file__).resolve().parents[1] / "src" / "smoke.ttf")
