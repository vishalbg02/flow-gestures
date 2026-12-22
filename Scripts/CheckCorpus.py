"""Regression gates for public data and constructed controls. Run replay-corpus.sh."""
import collections
import csv
import itertools
import pathlib
import subprocess
import sys

cache = pathlib.Path(".build/TraceSearch")


def table(file):
    with file.open() as stream:
        return list(csv.DictReader(stream,delimiter="\t"))


def require(condition, message):
    if not condition:
        raise ValueError(message)


def contact(rows, ordinal):
    # Only keep contiguous one-finger down frames in a segment used for synthesis.
    groups = itertools.groupby(rows,lambda r:r[1] == "1" and r[3] in ("3","4"))
    parts = [list(g) for active,g in groups if active]
    return [(float(r[0]),float(r[4]),float(r[5])) for r in parts[ordinal]]


def splice(horizontal, vertical, depth, up, rate, interrupted):
    start,x0,_ = horizontal[0]
    end = next(i for i,(_,x,_) in enumerate(horizontal) if x0-x >= depth)
    knee,px,py = horizontal[end]
    first,vx,vy = vertical[0]
    direction = 1 if vertical[-1][2] > vy else -1
    path = [(t-start,x,y) for t,x,y in horizontal[:end+1]]
    for t,x,y in vertical[1:]:
        if abs(y-vy) > 0.32:
            break
        path.append((knee-start+t-first,px+x-vx,py+(y-vy)*direction*(1 if up else -1)))
    result = []
    for i,(t,x,y) in enumerate(path):
        require(0<=x<=1 and 0<=y<=1,"invalid composed position")
        count = 2 if interrupted and i == len(path)-1 else 1
        result.append(f"{t/rate} {count} 1 4 {x} {y} 0")
    result.append(f"{(path[-1][0]+0.008)/rate} 0 0 0 0 0 0")
    return result


def controls():
    # Right swipe prefixes plus vertical travel from separate recordings. The
    # SlideSense segment includes its original direction reversal before lift.
    paths = {}
    for block in (cache/"inputs.txt").read_text().split("@")[1:]:
        name,*frames = block.strip().splitlines()
        if name.startswith(("01wil/OpenGestures/edgeswipe.right","garavitgabriel/edgy/inward-swipe",
                            "shresthaoshan/sidl/right-edge-slide","shashvat1965/slidesense/edge-slides")):
            paths[name.split("/")[1]] = [f.split() for f in frames[:-1]]
    expected = {}
    with (cache/"composed.txt").open("w") as stream:
        for h,v,depth,up,speed,fault in itertools.product(
            ["OpenGestures","edgy"],["sidl","slidesense"], [0.06,0.08,0.10,0.12],
            [True,False],[0.4,1,2.5],[False,True]):
            name = f"synthetic/{h}-{v}/{depth}-{'up' if up else 'down'}-{speed}-{'extra' if fault else 'clean'}"
            trace = splice(contact(paths[h],0),contact(paths[v],2 if v=="slidesense" else 0),
                           depth,up,speed,fault)
            print("@"+name,*trace,".",sep="\n",file=stream)
            expected[name] = "" if fault else "R+" if up else "R-"
    with (cache/"composed.txt").open() as inp, (cache/"controls.tsv").open("w") as out:
        subprocess.run([str(cache/"replay"),*sys.argv[1:]],stdin=inp,stdout=out,check=True)
    results = table(cache/"controls.tsv")
    require(len(results)==len(expected)==192,"missing constructed cases")
    for row in results:
        suffix = expected.pop(row["file"])
        require(int(row["turn"])==bool(suffix) and row["hits"].endswith(suffix),"failed "+str(row))
    print("Constructed from separate segments: 96/96 correct on lift, 96/96 second-contact interruptions blocked.")


def main():
    rows = table(cache/"results.tsv")
    groups = collections.defaultdict(collections.Counter)
    for row in rows:
        name = row["file"].rsplit("/",1)[0]
        if name.startswith("chromiumos/"):
            name = "chromiumos/platform/touchpad-tests"
        totals = collections.Counter({k:int(v) for k,v in row.items() if k not in ("file","hits")})
        totals.update(files=1,withSideStart=int(row["startsAtSide"]!="0"))
        for group in (name,"TOTAL"):
            groups[group].update(totals)
    print("source\tfiles\tframes\tlifts\tsingle\twithSideStart\tstartsAtSide\tpartialEnd\tdirect\tturn\tturnPreviewFrames")
    for group in sorted(groups,key=lambda k:(k=="TOTAL",k)):
        print(group,*(groups[group][k] for k in
              "files frames lifts single withSideStart startsAtSide partialEnd direct turn turnPreviewFrames".split()),sep="\t")
    require(len(groups)==20 and len(rows)==656,"incomplete replay, inspect skips.tsv")
    require(groups["TOTAL"]["turn"]==groups["TOTAL"]["turnPreviewFrames"]==0,"turn collision, inspect results.tsv")
    direct = {row["file"].split("/")[-1] for row in rows if int(row["direct"])>0}
    require(direct=={"edgeslide.right__real-1795274648-23.json","deliberate-slide-right-up.json","puneet_palm2.log"},
            "baseline changed, inspect results.tsv")
    controls()


if __name__ == "__main__":
    main()
