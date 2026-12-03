#!/bin/bash
# usage: run_all.sh  (cwd = repo root)
E="C:/Users/felixfu007/Downloads/Godot_v4.7.1-stable_win64.exe/Godot_v4.7.1-stable_win64_console.exe"
D=prototypes/route-c-sweep-2026-12-03; O=$D/run_output.txt; : > $O
for job in vs04_p3 vs04_p5 vs04_p7 vs05_p5 vs05_p7 vs05_p10 vs05_boss24 vs05_boss30 vs04_p0 vs05_p0; do
 vs=${job:2:2}
 for ori in orig flip; do
  if [ $ori = orig ]; then T=res://assets/data/levels/vs${vs}_terrain.txt; RS=res://$D/rosters/$job.txt; else T=res://$D/flip/vs${vs}_terrain_flip.txt; RS=res://$D/flip/${job}_flip.txt; fi
  echo "=== $job $ori ===" >> $O
  timeout 600 "$E" --headless --path . -s res://prototypes/protocol2-computer-measure-v4/protocol2_runner.gd -- --terrain=$T --roster=$RS --affinity=res://assets/data/affinity/vs${vs}_affinity_links.txt >> $O 2>&1
  echo "ENGINE EXIT $job $ori: $?" >> $O
 done
done
echo ALLDONE >> $O
