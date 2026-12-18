#!/usr/bin/env bash
# tests/e2e/run_e2e.sh
# Boots the real game headless under xvfb with our mods and one test plan.
# The plan is copied into the e2e_driver mod, which runs it from the core.update hook.
# Works on copies of the extracted data folder, so the originals are never touched.
#   run_e2e.sh <game> <plan.lua> [seconds]
# MODS, SLOT, KEEP_OPTIONS, E2E_RUN and LINES_MAX change what it copies and shows.
# E2E_FILES is a folder laid over the copied data folder before the game
# starts (an imported file under mods/<id>/baseroms/, say), so nothing
# private has to sit in the repo.
# ------------------
set -u
GAME=$1; PLAN=$2; SECS=${3:-60}; shift 3 || true
HERE=$(cd "$(dirname "$0")" && pwd)
PROJECT=$(cd "$HERE/../.." && pwd)
ENGINE=${ENGINE:-/home/claude/engine}
SRC=${GAMEDATA:-/home/claude/src_extract/pokemon-love2d}
RUN=${E2E_RUN:-$(mktemp -d)}
SAVE="$RUN/love/pokemon-love2d"
mkdir -p "$SAVE/mods" "$SAVE/saves"
cp -r "$SRC/$GAME" "$SAVE/"
[ -d "$SRC/saves/$GAME" ] && cp -r "$SRC/saves/$GAME" "$SAVE/saves/"
[ -n "${KEEP_OPTIONS:-}" ] && cp "$SRC/options.lua" "$SAVE/" 2>/dev/null
for m in ${MODS:-recomp_achievements achievement_sandbox}; do cp -r "$PROJECT/$m" "$SAVE/mods/"; done
cp -r "$HERE/e2e_driver" "$SAVE/mods/"
cp "$PLAN" "$SAVE/mods/e2e_driver/plan.lua"
[ -n "${E2E_FILES:-}" ] && cp -r "$E2E_FILES"/. "$SAVE/"
echo "run dir: $RUN"
XDG_DATA_HOME="$RUN" timeout "$SECS" stdbuf -oL xvfb-run -a -s "-screen 0 800x720x24" \
  love "$ENGINE" --game="$GAME" ${SLOT:+--slot=$SLOT} 2>&1 | grep -v "^ALSA\|^AL lib" | tee "$RUN/stdout.log" | grep -E "E2E|rror|recomp|sandbox|warn" | head -${LINES_MAX:-80}
echo "exit: ${PIPESTATUS[0]}"
