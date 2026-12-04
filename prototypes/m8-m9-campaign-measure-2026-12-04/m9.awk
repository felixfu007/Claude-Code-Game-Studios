# usage: awk -f m9.awk run_output.txt  -> M9 table A (POS/NEG/NONE pair counts) per strategy x k x level (orig dir; pool does not depend on map dir)
/^=== /{name=$2; next}
/^CAMPLEVEL /{ delete kv; for(i=2;i<=NF;i++){split($i,p,"="); kv[p[1]]=p[2]}
  if(kv["dir"]!="orig") next
  key=kv["strategy"]" "kv["level"]" "name; split(kv["v"],vs,","); for(i=1;i<=10;i++) V[key,i]=vs[i]; K[key]=1; LV[key]=kv["level"]; ST[key]=name }
END{ nk=split("0 50 100",KS," ")
  for(key in K){ for(ki=1;ki<=nk;ki++){ k=KS[ki]/100.0; pos=0;neg=0;none=0
      for(i=1;i<=10;i++){ split(V[key,i],vn,"/"); v=vn[1]+0; n=vn[2]+0
        if(n==0 || (v<=k && v>=-k)) none++; else if(v>0) pos++; else neg++ }
      printf "%s level=%s k=%d POS=%d NEG=%d NONE=%d\n", ST[key], LV[key], KS[ki], pos,neg,none } } }
