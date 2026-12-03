/^=== /{L=$2" "$3} /^RESULT/{split($2,a,"=");split($4,o,"=");split($6,n,"=");k=L" "a[2]; if(o[2]=="VICTORY")w[k]++; t[k]++; nd[k]+=n[2]; if(!(L in first)){first[L]=NR}; ord[L]=1}
END{for(l in ord)for(i=1;i<=2;i++){m=(i==1)?"ignore":"use";k=l" "m;printf "%s %-6s win=%d/%d neardeath_avg=%.2f\n",l,m,w[k],t[k],(t[k]?nd[k]/t[k]:0)}}
