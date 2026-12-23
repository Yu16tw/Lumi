#!/bin/bash
# Full picture sets of the ten friends, one friend at a time (never two big scenes in memory).
#   friends_run.sh pass1  [options] <id ...>   48 samples (walking 24) + OIDN: the first complete set, so that the app can be played
#   friends_run.sh formal [options] <id ...>   256 samples; replaces pass 1 batch by batch, commits and pushes each
# Options:
#   --batch B    large (turn, pose, expression: 16 pictures + card) | walk (island, 80) | loops (idle, happy, sleep, 48)
#                | all (default; in this order)
#   --spp N      samples of the chosen batches (default: formal 256; pass1 48, walk 24)
#   --size N     pixels of the large pictures (default 768; 1152 for the big close-ups). Loops stay 512, walking 384.
#   --branch B   branch to push to; it must be the one checked out (default: the one checked out)
#   --no-push    commit only          --dry-run   print what would run, change nothing
# Resumable: finished pictures and finished batches are skipped. `touch <raw>/stop` ends before the next batch.
# Settings: LUMI_PY (python with bpy), LUMI_RAW_ROOT (raw pictures, outside git), LUMI_MIN_MB (stop below this much
# free memory), LUMI_COMMIT_TRAILER (appended to commit messages).
die() { echo "friends_run.sh: $*" >&2; exit 2; }
MODE=$1; shift
BATCH=all; SPP=; SIZE=768; BRANCH=; PUSH=1; DRY=; IDS=()
while [ $# -gt 0 ]; do
  case $1 in
    --batch|--spp|--size|--branch) [ -n "$2" ] || die "$1 needs a value";;
  esac
  case $1 in
    --batch) BATCH=$2; shift 2;;
    --spp) SPP=$2; shift 2;;
    --size) SIZE=$2; shift 2;;
    --branch) BRANCH=$2; shift 2;;
    --no-push) PUSH=; shift;;
    --dry-run) DRY=1; shift;;
    -*) die "unknown option $1";;
    *) IDS+=("$1"); shift;;
  esac
done
case $MODE in pass1|formal) ;; *) die "first argument is pass1 or formal";; esac
case $BATCH in all) BATCHES="large walk loops";; large|walk|loops) BATCHES=$BATCH;; *) die "--batch is large, walk, loops or all";; esac
[[ $SIZE =~ ^[0-9]+$ && ( -z $SPP || $SPP =~ ^[0-9]+$ ) ]] || die "--size and --spp take numbers"
[ ${#IDS[@]} -gt 0 ] || die "name at least one friend"
for c in "${IDS[@]}"; do
  case $c in lumia|puffy|fiona|noah|milulu|yulian|nimo|vera|doris|chichiro) ;; *) die "unknown friend $c";; esac
done
W=$(cd "$(dirname "$0")/../.." && pwd); PY=${LUMI_PY:-python3}; R=${LUMI_RAW_ROOT:-$W/../lumi_raw}
cd "$W" || die "no repository"
HEAD_NOW=$(git symbolic-ref --short -q HEAD)
if [ "$MODE" = formal ]; then
  BRANCH=${BRANCH:-$HEAD_NOW}
  [ -n "$BRANCH" ] || die "no branch is checked out"
  [ "$BRANCH" = "$HEAD_NOW" ] || die "--branch $BRANCH but ${HEAD_NOW:-no branch} is checked out"
  S=${SPP:-256}; RAW=$R/formal_s${S}_r${SIZE}
else
  RAW=$R/pass1
fi
L=$RAW/friends.log
[ -n "$DRY" ] || mkdir -p "$RAW"
say() { if [ -n "$DRY" ]; then echo "$*"; else echo "$(date -u +%T) $*" >> "$L"; fi; }
T=${LUMI_COMMIT_TRAILER:+$'\n\n'$LUMI_COMMIT_TRAILER}

# batch -> jobs, resolution, default pass-1 samples, expected pictures
plan() {
  case $1 in
    large) JOBS=turn,poses,expr; RES=$SIZE; LOW=48; WANT=17; MATCH='^(turn_|pose_|expr_|card_src)';;
    walk)  JOBS=move; RES=384; LOW=24; WANT=80; MATCH='^island_.*\.png$';;
    loops) JOBS=anim; RES=768; LOW=48; WANT=48; MATCH='^anim_';;
  esac
  if [ "$MODE" = formal ]; then N=${SPP:-256}; else N=${SPP:-$LOW}; fi
}
pictures() { ls "$RAW/creatures/$1" 2>/dev/null | grep -E "$MATCH" | grep -E '\.png$' | grep -vc '\.part\.'; }

render() {   # id
  if [ -n "$DRY" ]; then echo "LUMI_RAW=$RAW $PY art/pipeline/render_ultra.py $1 $JOBS --spp $N --res $RES"; return; fi
  LUMI_RAW=$RAW nice -n 5 $PY art/pipeline/render_ultra.py "$1" "$JOBS" --spp "$N" --res "$RES" 2>&1 \
    | grep --line-buffered -v "Saved\|Fra:\|CUEW\|cycles  " >> "$RAW/$1.log"
}
export_() {  # id
  if [ -n "$DRY" ]; then echo "LUMI_RAW=$RAW $PY art/pipeline/export_ultra.py $1 --large $SIZE"; return 0; fi
  LUMI_RAW=$RAW $PY art/pipeline/export_ultra.py "$1" --check >> "$RAW/$1.log" 2>&1
  LUMI_RAW=$RAW $PY art/pipeline/export_ultra.py "$1" --large "$SIZE" >> "$RAW/$1.log" 2>&1
}
publish() {  # id batch
  local paths=(app/assets/creatures/$1) sheet=art/sheets/friends10/$1_sheet.png
  [ -f "$sheet" ] && paths+=("$sheet")
  local msg="Final pictures of $1: $2, $N samples$T"
  if [ -n "$DRY" ]; then
    echo "git add -f ${paths[*]} && git commit -m 'Final pictures of $1: $2, $N samples'"
    [ -n "$PUSH" ] && echo "git push origin HEAD:refs/heads/$BRANCH"
    return
  fi
  git add -f "${paths[@]}"
  git diff --cached --quiet -- "${paths[@]}" || git commit -q -m "$msg" -- "${paths[@]}" || { say "$1 $2 COMMIT FAILED"; return; }
  [ -n "$PUSH" ] || return
  for wait in 2 4 8 16; do git push -q origin "HEAD:refs/heads/$BRANCH" && return; sleep $wait; done
  say "$1 $2 PUSH FAILED (the commit is kept; the next push takes it along)"
}

say "start $MODE $BATCH ${IDS[*]}"
for c in "${IDS[@]}"; do
  [ "$MODE" = pass1 ] && [ -e "$RAW/$c.done" ] && continue
  for b in $BATCHES; do
    [ -e "$RAW/$c.$b.done" ] && continue
    [ -e "$RAW/stop" ] && break 2
    free=$(awk '/MemAvailable/ {print int($2/1024)}' /proc/meminfo 2>/dev/null)
    if [ -z "$DRY" ] && [ -n "$free" ] && [ "$free" -lt "${LUMI_MIN_MB:-4000}" ]; then
      say "only ${free} MB free, stopping before $c"; break 2; fi
    plan $b
    say "$c $b begins ($N samples, $RES px)"
    render "$c"
    if [ -z "$DRY" ] && [ "$(pictures "$c")" -lt "$WANT" ]; then
      say "$c $b NOT COMPLETE: $(pictures "$c") of $WANT pictures"; continue; fi
    export_ "$c" || { say "$c $b EXPORT FAILED"; continue; }
    [ -n "$DRY" ] || touch "$RAW/$c.$b.done"
    say "$c $b exported"
    [ "$MODE" = formal ] && publish "$c" $b
  done
done
say "end $MODE"
