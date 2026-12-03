#!/bin/bash
# cwd = repo root. No --import. Headless. Rosters reused from route-c-sweep-2026-12-03 (not regenerated).
E="C:/Users/felixfu007/Downloads/Godot_v4.7.1-stable_win64.exe/Godot_v4.7.1-stable_win64_console.exe"
D=prototypes/route-c-with-heal-2026-12-03; O=$D/run_output.txt; : > $O
S=res://prototypes/route-c-sweep-2026-12-03
R=res://prototypes/heal-ab-check-2026-12-03/heal_runner.gd
for job in vs04_p0 vs04_p5 vs05_p0 vs05_p5 vs05_p7 vs05_boss30; do
 vs=${job:2:2}
 for ori in orig flip; do
  if [ $ori = orig ]; then T=res://assets/data/levels/vs${vs}_terrain.txt; RS=$S/rosters/$job.txt; else T=$S/flip/vs${vs}_terrain_flip.txt; RS=$S/flip/${job}_flip.txt; fi
  for thr in 0 50; do
   echo "=== $job $ori thr=$thr ===" >> $O
   timeout 900 "$E" --headless --path . -s $R -- --terrain=$T --roster=$RS --affinity=res://assets/data/affinity/vs${vs}_affinity_links.txt --cards=res://assets/data/cards/vs${vs}_cards.txt --heal-thr=$thr --deck=default >> $O 2>&1
   echo "ENGINE EXIT $job $ori thr=$thr: $?" >> $O
  done
 done
done
echo ALLDONE >> $O
