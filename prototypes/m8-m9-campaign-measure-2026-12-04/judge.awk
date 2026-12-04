# usage: awk -f judge.awk tally_output.txt   (thresholds fixed BEFORE measurement: spec section 3; do not edit after seeing results)
function cellW(name, L) { return W[name" "L] }
function mean_cells(name,   s, c, d, L) { s=0; c=0; for(d=0; d<2; d++) for(L=2; L<=5; L++){ s+=W[name"_"DIR[d]" "L]; c++ } return s/c }
function delta_mean(x, y,   s, d, L, c) { s=0; c=0; for(d=0; d<2; d++) for(L=2; L<=5; L++){ s+=W[x"_"DIR[d]" "L]-W[y"_"DIR[d]" "L]; c++ } return s/c }
function absv(x){return x<0?-x:x}
function color(g, fracpos, anyrev, ninfo,   a) {
  if (ninfo < 4) return "INSUFFICIENT"
  a = absv(g)
  if (a >= 20 && fracpos >= 0.75 && !anyrev) return (g>0)?"RED-positive":"RED-reverse"
  if (a >= 10) return "YELLOW"
  return "GREEN"
}
{ split($1,a,"_"); name=$1; L=$2; for(i=3;i<=NF;i++){split($i,p,"="); if(p[1]=="wins")w=p[2]; if(p[1]=="n")nn=p[2]; if(p[1]=="campplays")cp[name" "L]=p[2]}
  W[name" "L]=100.0*w/nn; N[name" "L]=nn }
END{
  DIR[0]="orig"; DIR[1]="flip"
  # primary cell table
  printf "CELL win%% (n=96 each)\n"
  split("B0 S1 S2 S3 S4 S5", SS, " ")
  for(i=1;i<=6;i++){ s=SS[i]; for(d=0;d<2;d++){ line=sprintf("%-3s %-4s", s, DIR[d]); for(L=2;L<=5;L++) line=line sprintf(" L%d=%5.1f(n=%d)", L, W[s"_"DIR[d]" "L], N[s"_"DIR[d]" "L]); print line } }
  for(i=2;i<=6;i++){ s=SS[i]; dm[s]=delta_mean(s,"B0"); printf "Dmean(%s,B0) = %+.2f\n", s, dm[s] }
  g2max=0; for(i=2;i<=6;i++){ if(absv(dm[SS[i]])>g2max) g2max=absv(dm[SS[i]]) }
  # P*, N*
  best=-1e9; for(s in W){}
  split("S1 S3 S4", PF, " "); split("S2 S5", NFA, " ")
  bp=-1e9; for(i=1;i<=3;i++){ m=mean_cells(PF[i]); printf "mean(%s)=%.2f\n", PF[i], m; if(m>bp){bp=m; P=PF[i]} }
  bn=-1e9; for(i=1;i<=2;i++){ m=mean_cells(NFA[i]); printf "mean(%s)=%.2f\n", NFA[i], m; if(m>bn){bn=m; Nn=NFA[i]} }
  G=delta_mean(P,Nn); printf "P*=%s N*=%s G=%+.2f\n", P, Nn, G
  # informative cells + G3
  ninfo=0; npos=0; anyrev=0; g3fail=0
  for(d=0;d<2;d++) for(L=2;L<=5;L++){
    wp=W[P"_"DIR[d]" "L]; wn=W[Nn"_"DIR[d]" "L]; dc=wp-wn
    info = !(wp>=95 && wn>=95)
    g3ok = (cp["S1_"DIR[d]" "L]>=0.5 && cp["S2_"DIR[d]" "L]>=0.5)
    printf "cell %s L%d: P*=%.1f N*=%.1f dcell=%+.1f informative=%s S1_campplays=%.2f S2_campplays=%.2f G3ok=%s\n", DIR[d], L, wp, wn, dc, info?"yes":"no", cp["S1_"DIR[d]" "L], cp["S2_"DIR[d]" "L], g3ok?"yes":"no"
    if(info && !g3ok){ g3fail++; continue }
    if(info){ ninfo++; if(dc>=10)npos++; if(dc<=-10)anyrev=1 }
  }
  frac=(ninfo>0)?npos/ninfo:0
  printf "informative(after G3)=%d  frac(dcell>=10)=%.2f  any(dcell<=-10)=%d  G3-excluded=%d\n", ninfo, frac, anyrev, g3fail
  printf "G2: max|Dmean(S,B0)|=%.2f  (need >=5) -> %s\n", g2max, (g2max>=5)?"PASS":"FAIL"
  # noise
  s=0; for(L=2;L<=5;L++) s+=W["CN_B0_seed4 "L]-W["B0_orig "L]; cn=s/4
  printf "NOISE: Dmean(CN_B0_seed4,B0_orig; 4 orig cells)=%+.2f (need |.|<7) -> %s\n", cn, (absv(cn)<7)?"PASS":"FAIL"
  col=color(G, frac, anyrev, ninfo)
  printf "G (pre-gate color) = %s\n", col
  # secondary
  printf "SEC1 (vs B0, >=20 flag):"; for(i=2;i<=6;i++) if(dm[SS[i]]>=20) printf " %s", SS[i]; printf "\n"
  printf "SEC2 Dmean(S4,S1)=%+.2f (>=10 flags McKenzie cost)\n", delta_mean("S4","S1")
  printf "SEC3 Dmean(S3,S1)=%+.2f (report only)\n", delta_mean("S3","S1")
  # cap arm
  s=0;c=0;ncap=0;npcap=0;revcap=0; for(d=0;d<2;d++) for(L=2;L<=5;L++){ x=W["S1cap_"DIR[d]" "L]-W["S2cap_"DIR[d]" "L]; s+=x; c++; wp=W["S1cap_"DIR[d]" "L]; wn=W["S2cap_"DIR[d]" "L]; if(!(wp>=95&&wn>=95)){ncap++; if(x>=10)npcap++; if(x<=-10)revcap=1} }
  gc=s/c; printf "SEC5 cap arm Dmean(S1cap,S2cap)=%+.2f color=%s (main G color=%s)\n", gc, color(gc,(ncap>0)?npcap/ncap:0,revcap,ncap), col
  # decomposition (orig only, 4 cells)
  s=0; for(L=2;L<=5;L++) s+=W["CB_S1_m0_cards "L]-W["CB_S2_m0_cards "L]; cb=s/4
  s=0; for(L=2;L<=5;L++) s+=W["CC_S1_nocards "L]-W["CC_S2_nocards "L]; cc=s/4
  s=0; for(L=2;L<=5;L++) s+=W["S1_orig "L]-W["S2_orig "L]; full=s/4
  printf "SEC6 (orig 4 cells) Dmean(S1,S2): full=%+.2f  C-B pure-card=%+.2f  C-C pure-relation=%+.2f\n", full, cb, cc
}
