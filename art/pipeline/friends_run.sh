#!/bin/bash
# Full picture sets of the ten friends, one friend at a time (never two big scenes in memory).
#   friends_run.sh pass1  <id ...>  48 samples (island 24) + OIDN: the first complete set, so that the app can be played
#   friends_run.sh formal <id ...>  256 samples; replaces pass 1 friend by friend and saves a clean .blend of each
# Resumable: finished pictures are skipped.
MODE=$1; W=/home/user/Lumi; S=/tmp/claude-0/s/058284949948/scratchpad; F=$S/wt4; PY=$S/bpyenv/bin/python
if [ "$MODE" = formal ]; then A=256; B=256; RAW=/home/user/lumi_raw/formal; else A=48; B=24; RAW=/home/user/lumi_raw/pass1; fi
L=$RAW/friends.log; mkdir -p $RAW; cd $W
T="

Co-Authored-By: Claude Opus 5.6 <noreply@anthropic.com>
Claude-Session: https://claude.ai/code/session_01WpWdi3ZWGNqvvypDFPaR2p"
r() { LUMI_RAW=$RAW nice -n 5 $PY art/pipeline/render_ultra.py "$@" 2>&1 | grep --line-buffered -v "Saved\|Fra:\|CUEW\|cycles  " >> $RAW/$c.log; }
echo "$(date -u +%T) start $MODE ${*:2}" >> $L
for c in ${@:2}; do
  [ -e $RAW/$c.done ] && continue
  [ -e $RAW/stop ] && break
  echo "$(date -u +%T) $c begins" >> $L
  r $c move --spp $B --res 384
  r $c turn,poses,expr,anim --spp $A --res 768
  ( cd $F && LUMI_RAW=$RAW $PY art/pipeline/export_ultra.py $c --check >> $RAW/$c.log 2>&1; LUMI_RAW=$RAW $PY art/pipeline/export_ultra.py $c >> $RAW/$c.log 2>&1 ) && [ -e $RAW/creatures/$c/island_interact_15.png ] && touch $RAW/$c.done
  if [ ! -e $RAW/$c.done ]; then echo "$(date -u +%T) $c NOT COMPLETE" >> $L; continue; fi
  echo "$(date -u +%T) $c exported ($A samples)" >> $L
  if [ "$MODE" = formal ]; then
    ( cd $F; git add -f app/assets/creatures/$c art/sheets/friends10/${c}_sheet.png; git commit -q -m "Final picture set of $c, $A samples$T" -- app/assets/creatures/$c art/sheets/friends10/${c}_sheet.png && for i in 1 2 3; do git push -q origin feat/v1.4-management && break; sleep 10; done )
  fi
done
echo "$(date -u +%T) end $MODE" >> $L
