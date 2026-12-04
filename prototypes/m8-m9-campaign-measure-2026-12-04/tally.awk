# usage: awk -f tally.awk run_output.txt  -> one line per (job, level): wins n campplays_mean phi_mean links_open_min ledger_len camp_in_deck
/^=== /{name=$2; next}
/^RESULT /{
  delete kv; for(i=2;i<=NF;i++){split($i,p,"="); kv[p[1]]=p[2]}
  key=name" "kv["level"]; n[key]++; if(kv["outcome"]=="VICTORY")w[key]++;
  cp[key]+=kv["camp_plays"]; ph[key]+=kv["phi_avg"]; ch[key]+=kv["camp_hand_rounds"];
  lo[key]=kv["links_open"]; ll[key]=kv["ledger_len"]; cd[key]=kv["camp_in_deck"];
  if(!(key in ps)) ps[key]=kv["ps_open"]; else if(ps[key]!=kv["ps_open"]) psdiff[key]=1;
  if(kv["ps_open"]!=kv["ps_end"]) psend[key]=1;
}
END{for(k in n) printf "%s wins=%d n=%d campplays=%.2f handrounds=%.2f phi=%.3f links_open=%s ledger=%s camp_in_deck=%s ps_open=%s ps_identical=%s ps_end_eq_open=%s\n",k,w[k]+0,n[k],cp[k]/n[k],ch[k]/n[k],ph[k]/n[k],lo[k],ll[k],cd[k],ps[k],(k in psdiff)?"NO":"yes",(k in psend)?"NO":"yes"}
