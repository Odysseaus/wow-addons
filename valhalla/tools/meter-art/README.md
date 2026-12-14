# Valhalla meter art (box only)

Reproducible art for the Threat & DPS Meter (`Valhalla/Meter/Media`). Never run on the Mac.

- `src/` - the HD source art (AI concept art on black, JPG, ~3 MB): frames, parts sheet, 4x3 flame sheet,
  arcane ring and energy, the 3x3 class emblems, the rich bar strips, plus the three concept boards the looks follow.
  The fourth look, Valhalla, has no art of its own: it uses the game's heavy bronze atlases through UI/Style.lua.
- `bake_meter_art.py SRC OUT` - keys black to alpha, slices the frames into 9-slice pieces (emblems as separate
  overlays), cuts the banner, tab plates and spark, builds the textured bar fill from the rich bar strips, the Ember Forge
  crack glow, the nine class emblems, the pull-line gem (from the Dungeon Fire board), the rune glyphs (from the
  Arcane Ring board, laid into the ring art) and the 4x4 flame atlas (12 frames), and writes 48 power-of-two 32-bit
  TGAs (each at most 512 px, ~5.5 MB in all):

      python3 tools/meter-art/bake_meter_art.py tools/meter-art/src Valhalla/Meter/Media

- `preview.py ADDON OUT [lua] [pieces]` - composites the shipped TGAs at the layout in `Valhalla/Meter/Layout.lua`
  (read through `layout_json.lua`) with example data, one PNG per theme and tab plus the empty states, and `compare-<theme>.png` (the concept, or for
  Valhalla a render of its own window, beside the preview). `pieces` holds the heavy bronze atlases extracted from
  the game (default /workspace/valhalla/v042-data/pieces):

      python3 tools/meter-art/preview.py Valhalla /workspace/meter-art-src/previews /workspace/valhalla/bin/lua

  The previews use stand-ins for what only the game has: Cinzel / Marcellus for MORPHEUS.TTF / FRIZQT__.TTF,
  (the class emblems are the shipped TGAs).

Needs Python 3 with Pillow, NumPy and SciPy.
