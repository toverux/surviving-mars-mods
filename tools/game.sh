#!/usr/bin/env bash
# Drives Surviving Mars: Relaunched (Steam appid 3215050, Proton) for dev runs; the commands are
# described in docs/agents/game.md and the usage line at the bottom. dismiss closes message boxes
# ("Mod Flagged" after a mod Lua error). A [mod] argument is a folder name under mods/
# (tools/mods.ts): that mod, or every mod with none.
set -euo pipefail

APPID=3215050
HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(dirname "$HERE")"
MODS="$ROOT/mods"
BRIDGE="$ROOT/dev/DevBridge"
APPDATA="$HOME/.local/share/Steam/steamapps/compatdata/$APPID/pfx/drive_c/users/steamuser/AppData/Roaming/Surviving Mars Relaunched"
LOGS="$APPDATA/logs"

# Each mod as "<folder>\t<id>\t<title>", from tools/mods.ts.
mod_table() { bun "$HERE/mods.ts"; }

mod_folders() { mod_table | cut -f1; }

# Exits listing the mods unless $1 is one.
need_mod() {
  [ -n "${1:-}" ] && [ -e "$MODS/$1/manifest.json" ] && return
  echo "${1:+no such mod: $1; }mods: $(mod_folders | paste -sd ' ')" >&2
  exit 2
}

# $1, checked, or every mod.
mods_for() {
  if [ -n "${1:-}" ]; then need_mod "$1"; echo "$1"; else mod_folders; fi
}

# A mod's id or title: mod_field when-built id.
mod_field() {
  mod_table | awk -F '\t' -v folder="$1" -v field="$2" \
    '$1 == folder { print field == "id" ? $2 : $3 }'
}

pid() { pgrep -x Mars.exe || true; }

# -nointro skips the boot logos, which play before mods load.
start() {
  [ -n "$(pid)" ] && { echo "already running: $(pid)"; return; }
  systemd-run --user --collect --quiet steam -applaunch "$APPID" -nointro
  echo started
}

# The Mod Editor runs as a second Mars.exe: pid lists one per line, and each is stopped.
stop() {
  local p; p="$(pid)"

  [ -z "$p" ] && { echo "not running"; return; }
  # shellcheck disable=SC2086 # one PID per word
  kill $p
  for _ in $(seq 1 30); do [ -z "$(pid)" ] && { echo stopped; return; }; sleep 1; done
  # shellcheck disable=SC2086
  kill -9 $p 2>/dev/null || true
  echo killed
}

# Waits until the DevBridge eval server answers. Steam can take a while to start Mars.exe (shader
# processing or a Proton prefix upgrade after an update), hence the long grace.
wait_bridge() {
  local limit="${1:-240}" start=$SECONDS
  while (( SECONDS - start < limit )); do
    if bun "$HERE/sm.ts" 'true' >/dev/null 2>&1; then
      echo "bridge up after $((SECONDS - start))s"; return
    fi
    [ -z "$(pid)" ] && (( SECONDS - start > 120 )) && { echo "game not running" >&2; return 1; }
    sleep 2
  done
  echo "bridge down after ${limit}s" >&2
  return 1
}

# The current session's game log.
newest_log() { ls -t "$LOGS"/Mars.exe-*.log | head -1; }

log() {
  local file; file="$(newest_log)"

  echo "== $file"
  if [ -n "${1:-}" ]; then grep -n -E "$1" "$file" || true; else tail -40 "$file"; fi
}

# Waits up to $2 seconds for the "[DevBridge] <marker>" line a real-time thread prints, and prints
# what follows the marker on it.
await_marker() {
  local marker="$1" file; file="$(newest_log)"

  for _ in $(seq 1 "$2"); do
    local line; line="$(grep -h "\[DevBridge\] $marker" "$file" || true)"
    if [ -n "$line" ]; then
      line="${line#*$marker }"; echo "${line%%$'\t'*}"; return
    fi
    sleep 1
  done

  return 1
}

load_save() {
  local save="${1:-SmrTest}" marker="loaded-$(date +%s%N)"

  save="${save%.savegame.sav}.savegame.sav"

  bun "$HERE/sm.ts" "CreateRealTimeThread(function() local err = LoadGame(\"$save\") print(\"[DevBridge] $marker\", tostring(err)) FlushLogFile() end)" >/dev/null

  local err; err="$(await_marker "$marker" 90)" || { echo "load timed out" >&2; return 1; }
  [ "$err" = nil ] && { echo loaded; return; }
  echo "load error: $err" >&2; return 1
}

# Re-runs the local copy's code. Every loaded copy of a mod reads its files from the one path
# Mod/<ModId>/, where the last copy mounted hides the others: with a store copy loaded too, the
# local one could run the store's files, so it is an error. Disabling the store copy in the running
# game unmounts that path, and leaves the local one no file until a restart.
reload() {
  need_mod "${1:-}"
  bun "$HERE/sm.ts" "
    local id, here = '$(mod_field "$1" id)', false

    for _, d in ipairs(ModsLoaded) do
      if d.id == id then
        if d.source ~= 'appdata' then
          error('the ' .. d.source .. ' copy of ' .. id .. ' is loaded: disable it and restart', 0)
        end
        here = d
      end
    end
    if not here then error(id .. ' is not loaded', 0) end

    local errors = here:LoadCode()
    if errors then error(table.concat(errors, '\\n'), 0) end

    local s = SelectedObj
    SelectObj(false)
    CreateRealTimeThread(function() Sleep(300) SelectObj(s) end)
    return 'reloaded'"
}

# Prints the save's file name.
save_game() {
  local name="${1:-SmrTest}" marker="saved-$(date +%s%N)"

  bun "$HERE/sm.ts" "CreateRealTimeThread(function() local err, file = SaveGame(\"$name\", { savename = \"$name.savegame.sav\", silent = true }) print(\"[DevBridge] $marker\", tostring(err), tostring(file)) FlushLogFile() end)" >/dev/null

  local line; line="$(await_marker "$marker" 60)" || { echo "save timed out" >&2; return 1; }
  local err="${line%% *}" file="${line#* }"

  [ "$err" = nil ] || [ "$err" = false ] && { echo "$file"; return; }
  echo "save error: $err" >&2; return 1
}

# Runs the Lua on stdin in the game as the step $1 of $SMOKE_MOD, with a longer limit than sm.ts's
# own: a hidden window slows the game to a crawl, and a step can wait for many frames. One that does
# not run (a Lua error, no reply) prints its error and a FAIL line, and ends the run where the game
# answers nothing more. The call moving the bar is on the Lua's own first line, for its errors to
# keep their line numbers.
run_step() {
  local label="${1//[\"\\]/}"

  {
    printf 'SmrPlay.Progress("%s: %s", %d, %d) ' "$SMOKE_MOD" "$label" "$STEPS_DONE" "$STEPS"
    cat
  } | SM_TIMEOUT_MS="${SM_TIMEOUT_MS:-180000}" bun "$HERE/sm.ts" - 2>&1 \
    || {
      echo "FAIL $1: no result"
      still_there "$1"
    }
  STEPS_DONE=$((STEPS_DONE + 1))
}

# Ends the shell of smoke's steps, and so the run, where the game answers nothing for 60 s after $1,
# a step or a wait, failed: each one left would wait its whole time for a reply.
still_there() {
  wait_bridge 60 >/dev/null 2>&1 && return
  echo "FAIL $1: the game stopped answering (restart it: tools/game.sh restart)"
  exit 1
}

# Runs mods/$SMOKE_MOD/smoke/$1.lua as a step.
step() {
  run_step "$1" < <(cat "$MODS/$SMOKE_MOD/smoke/$1.lua" || echo "error('no smoke/$1.lua')")
}

# The shared health step (dev/health.lua) on $SMOKE_MOD's namespace.
health() {
  run_step health < <(printf 'local ID = "%s"\n' "$(mod_field "$SMOKE_MOD" id)"
    cat "$ROOT/dev/health.lua")
}

# What a mod's smoke/wide.sh calls for each step of its wide run: its label, then its Lua.
plan() {
  WIDE_LABELS+=("$1")
  WIDE_LUA+=("$2")
}

# Fills WIDE_LABELS and WIDE_LUA with the wide run of $SMOKE_MOD, none where it has no smoke/wide.sh
# or the command had no --wide.
plan_wide() {
  WIDE_LABELS=() WIDE_LUA=()
  [ -n "$WIDE_SEED" ] && [ -e "$MODS/$SMOKE_MOD/smoke/wide.sh" ] || return 0
  # shellcheck source=/dev/null # each mod's own plan
  . "$MODS/$SMOKE_MOD/smoke/wide.sh"
}

# How many steps the smoke of $SMOKE_MOD runs: its sequence's, its wide run's, and the health step.
count_steps() {
  plan_wide
  echo $(($(grep -c '^step ' "$MODS/$SMOKE_MOD/smoke/sequence.sh" || true) + ${#WIDE_LUA[@]} + 1))
}

# The smoke of $SMOKE_MOD, no step of it where its generated payload is not current.
smoke_mod() {
  local i

  payload "$SMOKE_MOD" || return 0
  # shellcheck source=/dev/null # each mod's own sequence
  . "$MODS/$SMOKE_MOD/smoke/sequence.sh" || echo "FAIL sequence"

  plan_wide
  for i in "${!WIDE_LUA[@]}"; do run_step "${WIDE_LABELS[i]}" <<<"${WIDE_LUA[i]}"; done
  health
}

# A mod's generated payload (mods/<mod>/art/payload.py): PASS when current, else one FAIL line,
# a check that crashes included.
payload() {
  local script="$MODS/$1/art/payload.py" out status=0

  [ -e "$script" ] || return 0
  out="$(python3 "$script" --check)" || status=$?
  [ $status = 0 ] || [[ $out == *FAIL* ]] || out+="${out:+$'\n'}FAIL payload: the check crashed"
  echo "$out"
  return $status
}

# Smoke runs paused under the play harness (dev/play.lua): a popup or disaster cannot reach it.
# Each mod's mods/<mod>/smoke/sequence.sh calls step and sleep, its steps and waits its own, then
# with --wide its smoke/wide.sh plans more, and the health step runs on its namespace; the mods run
# in folder-name order, each one's lines under its name as they come.
smoke() {
  local folders failed="" gone="" lines
  local -A starts
  folders="$(mods_for "${1:-}")"
  lines="$(mktemp)"

  STEPS=0
  for SMOKE_MOD in $folders; do starts[$SMOKE_MOD]=$STEPS STEPS=$((STEPS + $(count_steps))); done

  bun "$HERE/sm.ts" -f "$ROOT/dev/play.lua" >/dev/null
  bun "$HERE/sm.ts" 'SmrPlay.Begin("pause") return true' >/dev/null
  for SMOKE_MOD in $folders; do
    STEPS_DONE=${starts[$SMOKE_MOD]}
    echo "== $SMOKE_MOD"
    smoke_mod \
      | sed -u -e 's/^"//' -e 's/"$//' -e 's/\\$//' -e 's/\\"/"/g' | tee "$lines" || gone=1
    [ -z "$gone" ] || echo "FAIL $SMOKE_MOD: its steps ended early, and the run with them" \
      | tee -a "$lines"
    ! grep -q FAIL "$lines" || failed+=" $SMOKE_MOD"
    [ -z "$gone" ] || break
  done
  rm -f "$lines"
  [ -n "$gone" ] || bun "$HERE/sm.ts" 'SmrPlay.End() return true' >/dev/null || failed+=" play"

  [ -z "$failed" ] && return
  echo "FAIL smoke:$failed"
  return 1
}

fixture() {
  bun "$HERE/sm.ts" -f "$ROOT/dev/fixture.lua" >/dev/null
  local result start=$SECONDS

  while ((SECONDS - start < 240)); do
    sleep 3
    result="$(bun "$HERE/sm.ts" 'return tostring(rawget(_G, "SmrFixture"))' \
      2>/dev/null || true)"
    case "$result" in
      '"true"') echo "fixture ready"; return 0 ;;
      '"nil"' | '') ;;
      *) echo "fixture failed: $result" >&2; return 1 ;;
    esac
  done

  echo "fixture timed out" >&2
  return 1
}

# Builds $1's test map from a new game (docs/agents/game.md, Test maps): sends dev/testmap/lib.lua,
# the mod's testmap/*.lua scenes and dev/testmap/build.lua, then prints SmrMapBuild.step as it
# changes until it ends. Step names after the mod run only those steps, on the map as it stands.
testmap() {
  need_mod "${1:-}"
  local mod="$1" only="" step last="" heard=$SECONDS
  shift

  [ -d "$MODS/$mod/testmap" ] || { echo "no test map: mods/$mod/testmap" >&2; return 1; }
  [ $# -gt 0 ] && only="SmrMapBuild_Only = { $(printf '"%s", ' "$@") }"
  { echo "$only"; cat "$ROOT/dev/testmap/lib.lua" "$MODS/$mod"/testmap/*.lua \
    "$ROOT/dev/testmap/build.lua"; } | bun "$HERE/sm.ts" - >/dev/null

  # A bridge call can go unanswered while the new game loads, for less than these 180 s.
  for _ in $(seq 1 300); do
    ((SECONDS - heard < 180)) || break
    sleep 2
    step="$(timeout 15 bun "$HERE/sm.ts" 'return SmrMapBuild and SmrMapBuild.step' 2>/dev/null \
      | tail -1 || true)"
    step="${step#\"}"; step="${step%\"}"
    [ -z "$step" ] || heard=$SECONDS
    [ -n "$step" ] && [ "$step" != "$last" ] && { echo "$step"; last="$step"; }
    case "$step" in done*) return 0 ;; failed*) return 1 ;; esac
  done

  echo "test map timed out" >&2
  return 1
}

# Lines of the newest log that report a mod failure: a mod's own (its title then "failed"), or a
# [LUA ERROR] whose stack runs through Mod/<ModId>/, except those smoke injects, their message
# opening with the word "injected": the rule the bridge's ReportModLuaError keeps boxes by.
mod_errors() {
  bun "$HERE/sm.ts" 'FlushLogFile() return true' >/dev/null
  local injected='^(\[string "[^]]*"\]:[0-9]+: )?injected([^[:alnum:]_]|$)'
  local file folder ids="" titles="" quote='s/[][\.*^$+?(){}|/]/\\&/g'
  file="$(newest_log)"

  for folder in $(mod_folders); do
    ids+="${ids:+|}$(mod_field "$folder" id | sed "$quote")"
    titles+="${titles:+|}$(mod_field "$folder" title | sed "$quote")"
  done
  # Through the environment: awk -v would unescape the regex's backslashes.
  STACK="Mod/($ids)/" OWN="($titles): .* failed" INJECTED="$injected" awk '
    function real(line) {
      if (match(line, /^\[LUA ERROR\] | failed: /)) line = substr(line, RSTART + RLENGTH)
      return line !~ ENVIRON["INJECTED"]
    }
    function flush() {
      if (mod && real(head)) print head
      head = ""; mod = 0
    }
    /^\[LUA ERROR\]/ { flush(); head = $0; next }
    head != "" && $0 ~ ENVIRON["STACK"] { mod = 1 }
    $0 ~ ENVIRON["OWN"] && real($0) { print }
    /^$/ { flush() }
    END { flush() }
  ' "$file"
}

# Points %AppData%/Mods/$1 at $2: replaces a link pointing elsewhere, leaves anything else alone.
link_one() {
  local at="$APPDATA/Mods/$1" to="$2"

  if [ -L "$at" ]; then
    [ "$(readlink "$at")" = "$to" ] && { echo "linked $1"; return; }
    ln -sfn "$to" "$at"; echo "relinked $1 -> $to"
  elif [ -e "$at" ]; then
    echo "not a link, left alone: $at" >&2; return 1
  else
    ln -s "$to" "$at"; echo "linked $1 -> $to"
  fi
}

# Links Mods/<ModId> to each mod's payload (or $1's to $2, a worktree's payload) and Mods/DevBridge
# to the bridge.
link() {
  if [ -n "${1:-}" ]; then
    need_mod "$1"
    local to="${2:-$MODS/$1/mod}"
    [ -f "$to/metadata.lua" ] || { echo "not a mod payload: $to" >&2; return 1; }
    link_one "$(mod_field "$1" id)" "$(realpath "$to")"
    return
  fi

  local folder status=0
  for folder in $(mod_folders); do
    link_one "$(mod_field "$folder" id)" "$MODS/$folder/mod" || status=1
  done
  link_one DevBridge "$BRIDGE" || status=1
  return $status
}

# The lines of a list the game's Lua chunk $1 answers, as sm.ts prints it: one quoted string.
bridge_lines() { bun "$HERE/sm.ts" "$1" | sed -e 's/^"//' -e 's/"$//' -e 's/\\$//'; }

# The store copies of the repo's mods the game has loaded or its playset enables, one
# "<provider> <provider id> <mod id>" per line. The two differ until the game applies a change to
# its playset.
store_copies() {
  local folder ids=""

  for folder in $(mod_folders); do ids+="['$(mod_field "$folder" id)'] = true, "; done
  bridge_lines "
    local ids, loaded, t = { $ids }, {}, {}

    for _, d in ipairs(ModsLoaded) do loaded[d.source .. ' ' .. d.id] = true end
    for _, e in ipairs(g_ModManager.active_playset.subscribed_mods) do
      if e.provider ~= 'local' and ids[e.id]
        and (e.is_enabled or loaded[e.provider .. ' ' .. e.id]) then
        t[#t + 1] = e.provider .. ' ' .. e.provider_id .. ' ' .. e.id
      end
    end
    return table.concat(t, '\\n')"
}

# A FAIL line for the store copies of the repo's mods in the running game, each loading beside its
# link's payload. Read once the account's sync is over, which can enable one the game then loads.
check_copies() {
  local copies

  { playset_settled && copies="$(store_copies)"; } \
    || { echo "FAIL link: the game's playset could not be read"; return 1; }
  [ -z "$copies" ] && return
  echo "FAIL link: store copy in the game, disable it and restart (docs/agents/game.md, wait):" \
    "$(sed -E 's/^(.*) (.*)$/\2 (\1)/' <<<"$copies" | paste -sd , | sed 's/,/, /g')"
  return 1
}

# FAIL lines for each link of `link` that is missing or points elsewhere, and those of
# check_copies.
check_links() {
  local folder id status=0

  for folder in $(mod_folders); do
    id="$(mod_field "$folder" id)"
    [ "$(readlink "$APPDATA/Mods/$id" || true)" = "$MODS/$folder/mod" ] \
      || { echo "FAIL link: Mods/$id is not mods/$folder/mod (run: tools/game.sh link)"; status=1; }
  done
  check_copies || status=1
  [ "$(readlink "$APPDATA/Mods/DevBridge" || true)" = "$BRIDGE" ] \
    || {
      echo "FAIL link: Mods/DevBridge is not dev/DevBridge (run: tools/game.sh link)"
      status=1
    }
  [ $status = 0 ] && echo "PASS links"
  return $status
}

# Other mods on for a test, on top of the player's own set, and that set back afterwards. The game
# holds the set (its playset), so its file here is the only copy of what the player had: it is
# written before any change, never over one still waiting, and stays until the set is back. A
# crashed run is thus undone by `mods off`, which then keeps it as $PLAYSET.last: a sync of the
# Paradox account landing later can still change the set.
PLAYSET="$APPDATA/SmrPlayset.txt"

# The playset's enabled mods, one "<provider> <provider id>" per line.
enabled_mods() {
  bridge_lines 'local t = {} for _, e in ipairs(g_ModManager.active_playset.subscribed_mods) do if e.is_enabled then t[#t + 1] = e.provider .. " " .. e.provider_id end end return table.concat(t, "\n")'
}

playset_is() { [ "$(enabled_mods | sort)" = "$1" ]; }

playset_saved() {
  [ "$(bun "$HERE/sm.ts" 'return not IsValidThread(SaveAccountStorageThread)')" = true ]
}

# Waits until the Paradox account's sync is over: it starts with the engine, ends well after the
# bridge answers, and can change the set. Fails at once where no game answers.
playset_settled() {
  bun "$HERE/sm.ts" 'return true' >/dev/null || return 1
  retry 60 playset_synced || { echo "the game's mods did not sync" >&2; return 1; }
}

# mod_data_synced holds the sync's thread, then true before its last part, which changes the set:
# the thread is kept in SmrSync, to see it end.
playset_synced() {
  [ "$(bun "$HERE/sm.ts" '
    local synced = g_ModManager:GetProviderManager("paradox").mod_data_synced

    if synced ~= true then rawset(_G, "SmrSync", synced) end
    return synced == true and not IsValidThread(rawget(_G, "SmrSync"))')" = true ]
}

# Runs a command each second until it succeeds, up to $1 times.
retry() {
  local tries="$1"; shift
  for _ in $(seq 1 "$tries"); do "$@" && return; sleep 1; done
  return 1
}

# Enables exactly the mods on stdin (enabled_mods' lines) and restarts the game, which loads them.
# Fails, changing nothing, where one is not subscribed. SetActivePlayset saves the set and reloads
# nothing; AsyncApplyPlayset would ask to restart first.
enable_mods() {
  local input line wanted="" reply

  input="$(sort)"
  while read -r line; do [ -z "$line" ] || wanted+="[\"$line\"] = true, "; done <<<"$input"
  reply="$(bun "$HERE/sm.ts" "
    local wanted, set, missing = { $wanted }, g_ModManager.active_playset, {}
    local found = {}

    for _, e in ipairs(set.subscribed_mods) do
      found[e.provider .. ' ' .. e.provider_id] = true
    end
    for mod in sorted_pairs(wanted) do
      if not found[mod] then missing[#missing + 1] = mod end
    end
    if #missing > 0 then return 'not subscribed: ' .. table.concat(missing, ', ') end

    for _, e in ipairs(set.subscribed_mods) do
      local on = wanted[e.provider .. ' ' .. e.provider_id] or false
      if (e.is_enabled or false) ~= on then set:SetEntryEnabled(e, on) end
    end
    g_ModManager:SetActivePlayset(set:Clone())
    return 'set'")" || return 1
  [ "$reply" = '"set"' ] || { echo "${reply//\"/}" >&2; return 1; }

  # The save is queued for a second later, and for after the engine's start in a game just up.
  retry 60 playset_saved || { echo "the game did not save the set" >&2; return 1; }
  stop; start
  wait_bridge || { echo "the game did not come back up" >&2; return 1; }

  playset_settled || return 1
  playset_is "$input" || { echo "the game did not keep the set" >&2; return 1; }
}

# The mods $1's tests also run beside, mods/$1/smoke/mods.txt: a Steam Workshop id, then its title,
# one per line.
test_mods() { sed -nE 's/^([0-9]+) .*/steam \1/p' "$MODS/$1/smoke/mods.txt"; }

mods() {
  case "${1:-}" in
    on)
      need_mod "${2:-}"
      [ -e "$MODS/$2/smoke/mods.txt" ] \
        || { echo "no test mods: mods/$2/smoke/mods.txt" >&2; return 1; }
      [ -e "$PLAYSET" ] && {
        echo "test mods are on already, the player's set waiting in $PLAYSET:" \
          "tools/game.sh mods off" >&2
        return 1
      }
      playset_settled || return 1
      enabled_mods >"$PLAYSET.new"
      mv "$PLAYSET.new" "$PLAYSET"
      # Without the store copies, on which verify fails: each loads beside its link.
      { grep -vxFf <(store_copies | cut -d ' ' -f 1,2) "$PLAYSET"; test_mods "$2"; } \
        | sort -u | enable_mods \
        || { echo "undo it: tools/game.sh mods off" >&2; return 1; }
      echo "test mods of $2 on, $(wc -l <"$PLAYSET") of the player's kept for:" \
        "tools/game.sh mods off"
      ;;
    off)
      [ -e "$PLAYSET" ] || { echo "no player's set waiting: nothing to undo"; return; }
      playset_settled && enable_mods <"$PLAYSET" || return 1
      mv "$PLAYSET" "$PLAYSET.last"
      echo "the player's set is back, a copy kept in $PLAYSET.last"
      ;;
    *) echo "usage: $0 mods on <mod>|off" >&2; return 2 ;;
  esac
}

verify() {
  local status=0

  [ -z "${1:-}" ] || need_mod "$1"
  (cd "$ROOT" && mise build ${1:+"$1"}) || status=1
  (cd "$ROOT" && mise check ${1:+"$1"}) || status=1
  stop >/dev/null; start >/dev/null
  wait_bridge
  check_links || status=1
  fixture
  smoke "${1:-}" || status=1
  local errors; errors="$(mod_errors)"

  if [ -n "$errors" ]; then printf 'FAIL log\n%s\n' "$errors"; status=1; else echo "PASS log"; fi
  return $status
}

dismiss() {
  bun "$HERE/sm.ts" '
    local n = 0
    for i = #terminal.desktop, 1, -1 do
      local w = terminal.desktop[i]
      if w.class == "StdMessageDialog" then w:Close("ok") n = n + 1 end
    end
    return n'
}

# Runs a Lua file that starts SmrPlay.Watch, then prints the watch's lines as the game logs them,
# until its end line, or "end gone" once 90 s pass with none, its "alive" ones included, which are
# not printed.
watch() {
  local file; file="$(newest_log)"
  local from; from=$(($(wc -l <"$file") + 1))

  bun "$HERE/sm.ts" -f "$1" >/dev/null || return 1
  local line heard=$SECONDS
  exec 3< <(tail -n "+$from" -F "$file" 2>/dev/null)
  TAILING=$! # Global: the trap runs after the function has returned.
  trap 'kill "$TAILING" 2>/dev/null || true' EXIT
  trap 'exit 130' INT TERM

  while ((SECONDS - heard < 90)); do
    IFS= read -r -t 10 line <&3 || continue
    [[ $line == "SMRPLAY "* ]] || continue
    heard=$SECONDS line="${line#SMRPLAY }"

    case "$line" in
      alive*) ;;
      end*) printf '%s\n' "$line"; return ;;
      *) printf '%s\n' "$line" ;;
    esac
  done

  echo "end gone"
  return 1
}

# Prints the path of a shot of the game. With no crop ($2), the whole screen as a 1280x720 JPEG.
# With one, a PNG at the game's own size cut to it, grown by $3 pixels on each side: `panel` for
# the infopanel, grown by its icons' overhang unless $3 says otherwise, a rectangle x1,y1,x2,y2 in
# the game's screen pixels, or a Lua expression giving a window or a box.
shot() {
  local name="${1:-shot}-$(date +%H%M%S)" crop="${2:-}" pad="${3:-0}"
  local dir="$APPDATA/shots" full rect target

  mkdir -p "$dir"

  if [ -z "$crop" ]; then
    bun "$HERE/sm.ts" \
      "return WriteScreenshot(\"AppData/shots/$name.jpg\", true, 1280, 720, nil, 75)" >/dev/null
    for _ in $(seq 1 20); do [ -s "$dir/$name.jpg" ] && break; sleep 0.25; done
    echo "$dir/$name.jpg"
    return
  fi

  case "$crop" in
    panel) target='GetDialog("Infopanel")' pad="${3:-24}" ;; # Its icons hang over its left edge.
    *[!0-9,]*) target="$crop" ;;
    *) target="box($crop)" ;;
  esac

  full="$dir/$name-full.png"
  rect="$(bun "$HERE/sm.ts" "
    local target = $target
    local b = type(target) == 'table' and target.box or target
    local rect = string.format('%d %d %d %d', b:minx(), b:miny(), b:maxx(), b:maxy())
    local screen = UIL.GetScreenSize()

    WriteScreenshot('AppData/shots/$name-full.png', true, screen:x(), screen:y())

    return rect" | tr -d '"')"

  # The file is written over a few frames.
  local before=0 after=1
  for _ in $(seq 1 40); do [ -s "$full" ] && break; sleep 0.25; done
  while [ "$before" != "$after" ]; do
    before=$(stat -c %s "$full"); sleep 0.5; after=$(stat -c %s "$full")
  done

  # shellcheck disable=SC2086 # rect is four numbers
  python3 -c '
import sys
from PIL import Image

path, out, pad = sys.argv[1], sys.argv[2], int(sys.argv[3])
x1, y1, x2, y2 = (int(n) for n in sys.argv[4:8])
image = Image.open(path)
area = (max(x1 - pad, 0), max(y1 - pad, 0), min(x2 + pad, image.width), min(y2 + pad, image.height))

if area[0] >= area[2] or area[1] >= area[3]:
  sys.exit(f"shot: nothing of {x1},{y1},{x2},{y2} is on a {image.width}x{image.height} screen")

image.crop(area).save(out)
' "$full" "$dir/$name-crop.png" "$pad" $rect || { rm -f "$full"; exit 1; }
  rm -f "$full"
  echo "$dir/$name-crop.png"
}

# --wide, or --wide=<seed>, anywhere after the command: smoke and verify run each mod's wide run
# too, its random clicks from the seed, by default a new one each time.
WIDE_SEED="" ARGS=()
for arg in "$@"; do
  case "$arg" in
    --wide) WIDE_SEED=$((RANDOM + 2)) ;;
    --wide=*)
      WIDE_SEED="${arg#*=}"
      [[ $WIDE_SEED =~ ^[0-9]+$ ]] || {
        echo "the seed of --wide= is a number: $arg" >&2
        exit 2
      }
      ;;
    *) ARGS+=("$arg") ;;
  esac
done
set -- "${ARGS[@]}"

case "${1:-}" in
  start) start ;;
  stop) stop ;;
  restart) stop; start ;;
  wait) wait_bridge "${2:-}"; check_copies >&2 ;;
  load) load_save "${2:-}" ;;
  save) save_game "${2:-}" ;;
  reload) reload "${2:-}" ;;
  fixture) fixture ;;
  testmap) shift; testmap "$@" ;;
  smoke) smoke "${2:-}" ;;
  watch) watch "$2" ;;
  verify) verify "${2:-}" ;;
  link) link "${2:-}" "${3:-}" ;;
  mods) mods "${2:-}" "${3:-}" ;;
  errors) mod_errors ;;
  dismiss) dismiss ;;
  log) log "${2:-}" ;;
  shot) shot "${2:-}" "${3:-}" "${4:-}" ;;
  *)
    echo "usage: $0 start|stop|restart|wait [s]|load [save]|save [name]|reload <mod>|fixture|testmap <mod> [step...]|smoke [mod] [--wide[=seed]]|watch file.lua|verify [mod] [--wide[=seed]]|link [mod [payload]]|mods on <mod>|mods off|errors|dismiss|log [pattern]|shot [name] [panel|x1,y1,x2,y2|<lua window>] [pad]" >&2
    exit 2
    ;;
esac
