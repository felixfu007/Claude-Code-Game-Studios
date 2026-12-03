/^=== /{L=$0; sub(/^=== /,"",L); sub(/ ===$/,"",L); order[++n]=L; first[L]=NR}
/^RESULT/{split($2,a,"=");split($4,oc,"=");k=L"|"a[2];T[k]++; if(oc[2]=="VICTORY")W[k]++; last[L]=NR}
/^HEALSUM/{split($2,a,"=");split($4,p,"=");H[L"|"a[2]]+=p[2]}
/^HEALPLAY/{split($2,a,"=");split($3,v,"=");split($4,r,"="); c=$5; sub(/card=/,"",c); C[L"|"a[2]"|"c]++; rk=L"|"a[2]"|"v[2]"|"r[2]; RC[rk]++; if(RC[rk]==2)DBL[L"|"a[2]]++; ck=$0; match(ck,/cost_kind=[A-Z]+/); kind=substr(ck,RSTART+10,RLENGTH-10); match(ck,/cost_amount=[0-9]+/); amt=substr(ck,RSTART+12,RLENGTH-12)+0; K[L"|"a[2]"|"c"|"kind]++; KA[L"|"a[2]"|"c"|"kind]+=amt}
END{for(i=1;i<=n;i++){L=order[i]; printf "%-34s ign=%d/%d use=%d/%d plays ign=%d use=%d dbl ign=%d use=%d rows=%d~%d\n",L,W[L"|ignore"],T[L"|ignore"],W[L"|use"],T[L"|use"],H[L"|ignore"],H[L"|use"],DBL[L"|ignore"],DBL[L"|use"],first[L],last[L]}
 print "---per card/cost"; for(k in K)print k, K[k], "sum_amount="KA[k]}
