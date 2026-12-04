# usage: awk -f tally.awk run_output.txt   (per "=== name ... ===" block)
/^=== /{L=$2; atk=$3; if(!(L in seen)){seen[L]=1; order[++n]=L}; A[L]=atk}
/^RESULT/{arm=$2; sub(/arm=/,"",arm); oc=$4; sub(/outcome=/,"",oc); T[L"|"arm]++; if(oc=="VICTORY")W[L"|"arm]++
  # sig = every field except arm, v, seed, perm, phi_avg (distinct different games)
  s=""; for(i=4;i<=NF;i++){ if($i ~ /^(seed|perm)=/) continue; s=s" "$i }
  if(!((L"|"arm"|"s) in S)){S[L"|"arm"|"s]=1; D[L"|"arm]++}}
/^ATKSUM/{arm=$2; sub(/arm=/,"",arm); p=$6; sub(/plays=/,"",p); k=$7; sub(/kills=/,"",k); P[L"|"arm]+=p; K[L"|"arm]+=k; if(p+0>0)G[L"|"arm]++}
END{ printf "%-16s %-8s | %-12s %-12s | %-9s %-9s | %-12s %-12s | atk plays ign/use  kills ign/use  games_with_atk ign/use\n","block","atk","ign win","use win","distinct","distinct","","";
 for(i=1;i<=n;i++){L=order[i]; printf "%-16s %-8s | %4d/%-4d %4.1f%% %4d/%-4d %4.1f%% | %d / %d | plays %d/%d kills %d/%d games %d/%d\n",L,A[L],W[L"|ignore"],T[L"|ignore"],100*W[L"|ignore"]/T[L"|ignore"],W[L"|use"],T[L"|use"],100*W[L"|use"]/T[L"|use"],D[L"|ignore"],D[L"|use"],P[L"|ignore"],P[L"|use"],K[L"|ignore"],K[L"|use"],G[L"|ignore"],G[L"|use"]}}
