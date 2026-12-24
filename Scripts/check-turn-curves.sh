#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build/Coach
swiftc -package-name FLOW -parse-as-library Sources/FlowCore/*.swift Scripts/ReplayCorpus.swift -o .build/Coach/curve-replay
python3 - <<'PY' > .build/Coach/round.txt
import itertools,math
for edge,up,dx,dy,r,n in itertools.product(['R','L'],[1,-1],[0.06,0.065,0.07,0.08,0.09,0.10,0.11,0.12],[0.16,0.2,0.25],[0,0.25,0.5,0.75,1],[12,24,48,96]):
 print(f"@{edge}/{up}/{dx}/{dy}/{r}/{n}")
 for i in range(n+1):
  t=i/n
  u=max(0,min(1,(t-0.3*(1-r))/(0.45*r))) if r else 0
  x=(t/0.3 if t<0.3*(1-r) else 1-r*(1-u)**2)
  y=(r*u**2*min(1.5*dx,0.7*dy) if t<0.3+0.15*r else r*min(1.5*dx,0.7*dy)+(dy-r*min(1.5*dx,0.7*dy))*(t-.3-.15*r)/(.7-.15*r))
  print(1+i*.008,1,1,4,(.965-dx*x if edge=='R' else .035+dx*x),.5+up*y,0)
 print(1+(n+1)*.008,0,0,0,0,0,0)
 print(".")
PY
.build/Coach/curve-replay <.build/Coach/round.txt >.build/Coach/round.tsv
awk -F'\t' 'NR>1{split($1,a,"/");n[a[3]]++;m[a[3]]+=$8;x[a[5]]+=$8;t+=$8}END{for(i in n)print "depth",i,m[i],n[i];for(i in x)print "curve",i,x[i];print "total",t,NR-1; if (NR != 1921 || t != 1920 || n["0.08"] != 240 || m["0.08"] != 240) exit 1}' .build/Coach/round.tsv
swiftc -package-name FLOW -parse-as-library Sources/FlowCore/*.swift Scripts/CheckLongTurns.swift -o .build/Coach/long-turns
.build/Coach/long-turns
