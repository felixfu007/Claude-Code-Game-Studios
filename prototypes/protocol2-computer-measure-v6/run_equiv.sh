#!/bin/bash
# cwd = repo root. headless, no --import.
E="C:/Users/felixfu007/Downloads/Godot_v4.7.1-stable_win64.exe/Godot_v4.7.1-stable_win64_console.exe"
D=prototypes/protocol2-computer-measure-v6/equiv
R5=res://prototypes/protocol2-computer-measure-v5/protocol2_runner.gd
RH=res://prototypes/heal-ab-check-2026-12-03/heal_runner.gd
R6=res://prototypes/protocol2-computer-measure-v6/protocol2_runner.gd
flt(){ grep -v "^HEADER\|^DECKSRC\|^Godot Engine\|^Godot_" "$1" > "$2"; }
run(){ timeout 900 "$E" --headless --path . -s $1 -- "${@:2}" > $OUT 2>&1; echo "ENGINE EXIT=$?" >> $OUT; }
: > $D/cmp_results.txt
for L in 1 2 3 4 5; do for thr in 0 50; do
  extra=""; [ $L = 1 ] && extra="--r2=yes"
  OUT=$D/v5_L${L}_thr$thr.txt; run $R5 --level=$L $extra --heal-thr=$thr
  OUT=$D/v6_L${L}_thr$thr.txt; run $R6 --level=$L $extra --heal-thr=$thr
  flt $D/v5_L${L}_thr$thr.txt $D/f5_L${L}_thr$thr; flt $D/v6_L${L}_thr$thr.txt $D/f6_L${L}_thr$thr
  if cmp -s $D/f5_L${L}_thr$thr $D/f6_L${L}_thr$thr; then echo "TABLE L$L thr=$thr IDENTICAL ($(grep -c '^RESULT' $D/f6_L${L}_thr$thr) RESULT)" >> $D/cmp_results.txt; else echo "TABLE L$L thr=$thr DIFFERENT" >> $D/cmp_results.txt; fi
done; done
for L in 2 3 4 5; do
  OUT=$D/h_L${L}_deck.txt; run $RH --level=$L --heal-thr=50 --deck=default
  OUT=$D/v6_L${L}_deck.txt; run $R6 --level=$L --heal-thr=50 --deck=default
  flt $D/h_L${L}_deck.txt $D/fh_L${L}_deck; flt $D/v6_L${L}_deck.txt $D/f6d_L${L}_deck
  # heal_runner HEALPLAY lines carry extra cost_* fields; compare RESULT/SIGSUM/GUARDSUM/DONE/EXIT only
  grep "^RESULT\|^SIGSUM\|^GUARDSUM\|^DONE\|^ENGINE EXIT" $D/fh_L${L}_deck > $D/g1; grep "^RESULT\|^SIGSUM\|^GUARDSUM\|^DONE\|^ENGINE EXIT" $D/f6d_L${L}_deck > $D/g2
  if cmp -s $D/g1 $D/g2; then echo "DECK L$L thr=50 IDENTICAL ($(grep -c '^RESULT' $D/g2) RESULT)" >> $D/cmp_results.txt; else echo "DECK L$L thr=50 DIFFERENT" >> $D/cmp_results.txt; fi
done
echo ALLDONE >> $D/cmp_results.txt
