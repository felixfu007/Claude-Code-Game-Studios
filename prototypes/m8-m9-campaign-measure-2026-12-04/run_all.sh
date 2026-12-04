#!/bin/bash
# cwd = repo root. headless, no --import. 4 parallel jobs; each -> out/<name>.txt with ENGINE EXIT line; merged to run_output.txt.
E="C:/Users/felixfu007/Downloads/Godot_v4.7.1-stable_win64.exe/Godot_v4.7.1-stable_win64_console.exe"
D=prototypes/m8-m9-campaign-measure-2026-12-04
R=res://$D/campaign_runner.gd
mkdir -p $D/out; rm -f $D/out/*.txt
job(){ n=$1; shift; { echo "=== $n ==="; timeout 5400 "$E" --headless --path . -s $R -- "$@"; echo "ENGINE EXIT $n: $?"; } > $D/out/$n.txt 2>&1; }
export -f job; export E D R
{
 echo "CA_S1_m0_nocards --strategy=S1 --dir=orig --m=0 --cards=no"
 echo "B0_orig --strategy=B0 --dir=orig --levels=1,2,3,4,5"
 echo "B0_flip --strategy=B0 --dir=flip --levels=1,2,3,4,5"
 for S in S1 S2 S3 S4 S5; do for d in orig flip; do echo "${S}_${d} --strategy=$S --dir=$d"; done; done
 for S in S1 S2; do for d in orig flip; do echo "${S}cap_${d} --strategy=$S --dir=$d --deckmax=99"; done; done
 echo "CB_S1_m0_cards --strategy=S1 --dir=orig --m=0"
 echo "CB_S2_m0_cards --strategy=S2 --dir=orig --m=0"
 echo "CC_S1_nocards --strategy=S1 --dir=orig --cards=no"
 echo "CC_S2_nocards --strategy=S2 --dir=orig --cards=no"
 echo "CN_B0_seed4 --strategy=B0 --dir=orig --seedoff=4"
} > $D/jobs.txt
cat $D/jobs.txt | xargs -P4 -L1 bash -c 'job "$@"' _
for f in $D/out/*.txt; do cat $f; done > $D/run_output.txt
echo ALLDONE >> $D/run_output.txt
