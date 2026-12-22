#!/bin/bash
# art/capture.sh <mod> setup | <step> | all | teardown
# Captures a mod's store images' raw material from the running game, on a fresh
# `tools/game.sh fixture`, into mods/<mod>/art/work/captures/ (art/AGENTS.md). The window grows
# toward 3840x2160 for the captures, the interface scaling with it, and art/capture.lua gives the
# scene helpers. The mod's scene is its own: mods/<mod>/art/capture.lua, sent after the helpers, and
# mods/<mod>/art/capture.sh, sourced here, which defines setup, teardown and each step, STEPS
# listing the steps `all` runs after setup, and calls the functions below.
set -u

cd "$(dirname "$0")/.." || exit

SHOTS="$HOME/.local/share/Steam/steamapps/compatdata/3215050/pfx/drive_c/users/steamuser/AppData/Roaming/Surviving Mars Relaunched/shots"

[ -n "${1:-}" ] || { sed -n 2p "$0"; exit 2; }
bun tools/mods.ts "$1" >/dev/null || exit 2
ART="mods/$1/art"
OUT="$ART/work/captures"
[ -f "$ART/capture.sh" ] || { echo "no $ART/capture.sh" >&2; exit 2; }

mkdir -p "$OUT" "$SHOTS"

lua() { bun tools/sm.ts "$1 return true" >/dev/null || { echo "failed: $1" >&2; exit 1; }; }

shot() { # NAME: the screen as it is, at the window's size.
  rm -f "$SHOTS/art-$1.png"
  lua 'Art.WindowFits()'
  lua 'Art.Shield(true)'; sleep 0.5
  lua "local s = UIL.GetScreenSize() WriteScreenshot(\"AppData/shots/art-$1.png\", true, s:x(), s:y())"
  for _ in $(seq 1 60); do [ -s "$SHOTS/art-$1.png" ] && break; sleep 0.3; done

  local before=0 after=1   # The file is written over a few frames.
  while [ "$before" != "$after" ]; do
    before=$(stat -c %s "$SHOTS/art-$1.png"); sleep 0.7; after=$(stat -c %s "$SHOTS/art-$1.png")
  done

  mv "$SHOTS/art-$1.png" "$OUT/$1.png"
  lua 'Art.Shield(false)'
  echo "$OUT/$1.png"
}

# NAME: the scene with no interface. The game runs, as a paused one shows its pause sign.
scene() {
  lua 'SetGameSpeed("normal")'; sleep 4.4
  lua 'Art.Light() Art.UI(false)'; sleep 0.6

  shot "$1"
  lua 'Art.UI(true) SetGameSpeed("pause")'
}

matte() { # NAME: the interface over black, then over white, for art/capture.py.
  for colour in black white; do lua "Art.Matte(\"$colour\")"; sleep 1.2; shot "$1-$colour"; done
  lua 'Art.Matte()'
}

# shellcheck source=/dev/null # the mod's own steps
. "$ART/capture.sh"

begin() {
  bun tools/sm.ts -f art/capture.lua >/dev/null || exit 1
  bun tools/sm.ts -f "$ART/capture.lua" >/dev/null || exit 1
  lua 'Art.Mode(3840, 2160)'; sleep 6
  lua 'Art.Begin()'
  setup
}

end() {
  lua 'Art.Mode(1920, 1080)'; sleep 6
  teardown
  lua 'Art.End()'
}

case "${2:-}" in
  setup) begin ;;
  teardown) end ;;
  all) begin; for step in $STEPS; do "$step"; done ;;
  *)
    case " $STEPS " in
      *" ${2:-} "*) "$2" ;;
      *) sed -n 2p "$0"; echo "steps: $STEPS" >&2; exit 2 ;;
    esac
    ;;
esac
