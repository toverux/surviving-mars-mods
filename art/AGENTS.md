# Art

The game-pack scripts every mod's art reads from, and the capture tools its store images start from; a mod's own art scripts sit in its `art/`, with their own `AGENTS.md`. Run the commands from the repo's root.

- `art/unpack.sh`, on a fresh clone and after a game update: the game's fonts and UI icons, into `art/work/game/` (git-ignored, the game's files). `art/fpk.py` reads and extracts the game's `.fpk` packs (`find` from a script); its usage is at its top.
- `art/dds.py`: decodes the game's DDS textures, and writes them with the game's own compressor, `<game>/ModTools/hgnvcompress.exe` through the game's Proton, in the game's format and mip chain, and their fallbacks.
- `art/capture.sh <mod> setup | <step> | all | teardown`: takes a mod's captures from the running game, on a fresh `tools/game.sh fixture`, into `mods/<mod>/art/work/captures/` (git-ignored). Setup grows the window toward 3840x2160, the interface scaling with it for sharper cuts, and teardown restores 1920x1080. Keep the game's window on the workspace in view: hidden on another one, it reports 1024x720, the interface keeping its size, and the capture stops with `window ... smaller than its interface`. Bring it into view (or ask the user to) and run setup again. The mod's scene is its own:
  - `mods/<mod>/art/capture.lua`, sent after `art/capture.lua`: builds the scene into the global `Art`, beside the helpers there (`Begin`, `Light`, `UI`, `Matte`, `Shield`, `Mode`, `WindowFits`, `End`).
  - `mods/<mod>/art/capture.sh`, sourced: defines `setup`, `teardown` and one function per step, and `STEPS`, the steps `all` runs after setup. A step calls `lua`, `shot` (the full-size screenshot), `scene` (the lit scene, no interface) and `matte` (the interface over black, then white), from `art/capture.sh`.
- The user places and frames a new scene: say what the shot must show, then read the sites and camera from the game.
- `art/capture.py`: `cut(captures, name, box)`, the interface cut from a `matte` pair with its own transparency rebuilt, for a mod's cut script.
- A script that rewrites an image in a mod's `mod/Images/` is followed by `mise images:optimize`, and the image opened to look at it.
- A store image shows the game's own icons where one fits, a drawn glyph only for a mod's own concept.
- The store images sit in the payload's `Images/`, named as `/smr-release` uploads them: `preview.jpg` (16:9, Paradox), `preview-steam.jpg` (square, Steam), `screenshot-*.jpg`. Each stays under 1 MB, the Steam upload's cap.
- Requirements: Python 3 with Pillow and NumPy, and `zstandard` before Python 3.14; a mod's `art/AGENTS.md` adds what its scripts need.
