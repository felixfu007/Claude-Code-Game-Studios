#!/bin/bash
# cwd = repo root. No --import. Headless only.
E="C:/Users/felixfu007/Downloads/Godot_v4.7.1-stable_win64.exe/Godot_v4.7.1-stable_win64_console.exe"
D=prototypes/heal-ab-check-2026-12-03; O=$D/run_output.txt; : > $O
R=res://prototypes/heal-ab-check-2026-12-03/heal_runner.gd
run(){ echo "=== $1 ===" >> $O; timeout 900 "$E" --headless --path . -s $R -- "${@:2}" >> $O 2>&1; echo "ENGINE EXIT $1: $?" >> $O; }
for L in 1 2 3 4 5; do for thr in 0 50; do run "TABLE orig vs0$L thr=$thr" --level=$L --r2=yes --heal-thr=$thr; done; done
for L in 2 3 4 5; do for thr in 0 50; do run "DEFAULTDECK orig vs0$L thr=$thr" --level=$L --heal-thr=$thr --deck=default; done; done
for L in 2 3 4 5; do v=0$L
 for thr in 0 50; do
  run "TABLE flip vs$v thr=$thr" --terrain=res://$D/flip/vs${v}_terrain_flip.txt --roster=res://$D/flip/vs${v}_roster_flip.txt --affinity=res://assets/data/affinity/vs${v}_affinity_links.txt --cards=res://assets/data/cards/vs${v}_cards.txt --heal-thr=$thr
  run "DEFAULTDECK flip vs$v thr=$thr" --terrain=res://$D/flip/vs${v}_terrain_flip.txt --roster=res://$D/flip/vs${v}_roster_flip.txt --affinity=res://assets/data/affinity/vs${v}_affinity_links.txt --cards=res://assets/data/cards/vs02_cards.txt --heal-thr=$thr --deck=default
 done; done
echo ALLDONE >> $O
