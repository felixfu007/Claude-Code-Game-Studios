#!/bin/bash
# cwd = repo root. headless, no --import. 4 jobs in parallel; each job -> out/<name>.txt; then concatenated to run_output.txt.
E="C:/Users/felixfu007/Downloads/Godot_v4.7.1-stable_win64.exe/Godot_v4.7.1-stable_win64_console.exe"
D=prototypes/protocol2-computer-measure-v6
R=res://$D/protocol2_runner.gd
F=res://prototypes/heal-ab-check-2026-12-03/flip
G=res://$D/flip
mkdir -p $D/out; rm -f $D/out/*.txt
job(){ # name atkfloor args...
  n=$1; a=$2; shift 2
  { echo "=== $n atk_floor=$a ==="; timeout 3000 "$E" --headless --path . -s $R -- "$@" --heal-thr=50 --atk-floor=$a --seeds=4 --perms=3; echo "ENGINE EXIT $n: $?"; } > $D/out/$n.txt 2>&1
}
export -f job; export E D R F G
{
 echo "vs01_orig 50 --level=1 --r2=yes"
 echo "vs01_flip 50 --terrain=$G/vs01_terrain_flip.txt --roster=$G/vs01_roster_flip.txt --affinity=res://assets/data/affinity/vs01_affinity_links.txt --cards=res://assets/data/cards/vs01_cards.txt"
 for L in 2 3 4 5; do for a in 0 50; do
  echo "vs0${L}_orig_atk$a $a --level=$L --deck=default"
  echo "vs0${L}_flip_atk$a $a --terrain=$F/vs0${L}_terrain_flip.txt --roster=$F/vs0${L}_roster_flip.txt --affinity=res://assets/data/affinity/vs0${L}_affinity_links.txt --cards=res://assets/data/cards/vs02_cards.txt --deck=default"
 done; done
} > $D/jobs.txt
cat $D/jobs.txt | xargs -P4 -L1 bash -c 'job "$@"' _
cat $D/out/*.txt > $D/run_output.txt
echo ALLDONE >> $D/run_output.txt
