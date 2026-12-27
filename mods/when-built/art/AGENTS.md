# Art

When Built's icons and its store images, each written to its `mod/Images/` by a script of this folder. `work/` holds what the scripts regenerate (git-ignored): captures, cuts. The repo's `art/AGENTS.md` holds the rules every mod's art follows: read it first. Run the commands below from the repo's root.

## Rebuild an image

1. The repo's `art/unpack.sh`, when its `art/AGENTS.md` says.
2. The script that owns what changed:
   - `python3 mods/when-built/art/icons.py`: the mod's section and notification icons, the bell of an upgrade's row, the preview's logo glyph and screenshot 4's glyphs. Styles and motifs sit at its top; each style copies one family of the game's glyphs.
   - `python3 mods/when-built/art/strip.py`: the Notify and Set as Default buttons, `mod/Images/notify*.png` and `default*.png`, on the game's strip hexes, the blue one its green recoloured. The glyphs' shapes and shading, and what hovering does to a glyph, sit at its top; `--check` holds the latter, and the hexes, to the game's sprites (`checks/strip.ts`).
   - `python3 mods/when-built/art/store.py`: the preview, its square Steam version and the four screenshots, from `texts.txt`, `backgrounds/` and `work/`. Give it a folder to write there instead of `mod/Images/`: a variant to compare never overwrites a shipped image. A fresh clone has no `work/`: run `icons.py`, then capture, first.
3. `mise images:optimize`, then open every image rewritten. For an icon, also look at it in game: `tools/game.sh reload when-built`, then a construction site's panel; the notification icon shows once its notification is removed for a few seconds and raised again, greyed: only its light and shade count.

## Capture

The panels and scenes of the screenshots come from the running game, on a fresh `tools/game.sh fixture`, with nobody at its mouse or camera.

1. `art/capture.sh when-built all`: builds the scene of `capture.lua` and takes the steps of `capture.sh` into `work/captures/`.
2. `python3 mods/when-built/art/cut.py`: `work/cuts/` and `work/scenes/`.
3. `python3 mods/when-built/art/store.py`, then compare each image with the one in git. The Steam preview shows a band of one panel, in the pixels of its cut: when a retake moves the panel's rows, set the crop in `steam_preview` again.
4. `art/capture.sh when-built teardown`: removes the scene and restores the window.

`art/capture.sh when-built panels`, `steam`, `factory` or `dome` retakes one part of a scene already set up.

To reframe the dome shot: `bun tools/sm.ts 'Art.View("unbuilt")'`, move the camera by hand, then write `cameraRTS.GetPosLookAt()` into `DOME_VIEW` (`capture.lua`).

## Rules

- `store.py` prints each store image's size, against the repo's 1 MB cap.
- Screenshot 4 shows the README's "Also included", the titles of its "Safe to use" and its call for reports: change the image with them.
- `backgrounds/` are Morgan's own night shots of a colony; no script makes them.
- A game update that restyles the interface shows in a capture first: retake, then compare the icons' styles with the game's glyphs (`art/work/game/IconsRemaster/`), and `HEXES` (`store.py`) with its section hexes.

## Requirements

The repo's art requirements, plus SciPy and inkscape.
