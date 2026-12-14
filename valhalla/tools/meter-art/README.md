# Valhalla meter art (box only)

Reproducible art for the Threat & DPS Meter (`Valhalla/Meter/Media`). Never run on the Mac.

- `src/` - the HD source art (AI concept art on black, JPG, ~2.3 MB): frames, parts sheet, 4x3 flame sheet,
  arcane ring and energy, plus the three concept boards the look follows.
- `bake_meter_art.py SRC OUT` - keys black to alpha, slices the frames into 9-slice pieces (emblems as separate
  overlays), cuts the banner, tab plates, grey bar strip and spark, builds the 4x4 flame atlas (12 frames), and
  writes 31 power-of-two 32-bit TGAs (each at most 512 px, ~4.8 MB in all):

      python3 tools/meter-art/bake_meter_art.py tools/meter-art/src Valhalla/Meter/Media

- `preview.py ADDON OUT [lua]` - composites the shipped TGAs at the layout in `Valhalla/Meter/Layout.lua`
  (read through `layout_json.lua`) with example data, one PNG per theme and tab plus the empty states:

      python3 tools/meter-art/preview.py Valhalla /workspace/meter-art-src/previews /workspace/valhalla/bin/lua

  The previews use stand-ins for what only the game has: Cinzel / Marcellus for MORPHEUS.TTF / FRIZQT__.TTF,
  and coloured discs for the round class icons (UI-Classes-Circles).

Needs Python 3 with Pillow, NumPy and SciPy.
