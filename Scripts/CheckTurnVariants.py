"""Independent synthetic validation using quarter ellipses with timing and position jitter.
Usage: python3 Scripts/CheckTurnVariants.py replay-binary [previous-replay-binary] [--extended] [--additional] [--confirmation]
"""
import csv,io,math,random,subprocess,sys

def inputs(seed=812503):
    rng=random.Random(seed)
    stream=io.StringIO()
    for i in range(3000):
        side = 'L' if i%2 else 'R'
        sign = '+' if (i//2)%2 else '-'
        depth=rng.uniform(.060,.125)
        length=rng.uniform(.17,.32)
        radius=rng.uniform(.15,1)
        rise=min(.72*length,1.5*depth)*radius
        inset=rng.uniform(.025,.085)
        initial=rng.uniform(.35,.65)
        n=rng.randint(14,80)
        dt=rng.uniform(.005,.017)
        t=1
        print('@'+side+sign+'/'+str(i),file=stream)
        for j in range(n+1):
            f=(j+rng.uniform(-.25,.25))/n if j not in (0,n) else j/n
            phase=f*(depth*(1-radius)+math.pi*(depth*radius+rise)/4+length-rise)
            arc=math.pi*(depth*radius+rise)/4
            along=phase-depth*(1-radius)
            if along<0:
                x,y=phase,0
            elif along<arc:
                a=math.pi*along/(2*arc)
                x,y=depth*(1-radius+radius*math.sin(a)),rise*(1-math.cos(a))
            else:
                x,y=depth,rise+along-arc
            x+=inset+rng.uniform(-.0015,.0015)
            y+=rng.uniform(-.0015,.0015)
            print(t,1,1,4,x if side=='L' else 1-x,initial+(y if sign=='+' else -y),0,file=stream)
            t+=dt*rng.uniform(.7,1.3)
        print(t,0,0,0,0,0,0,file=stream)
        print('.',file=stream)
    return stream.getvalue()

def check(path,stream):
    data=subprocess.run([path],input=stream,text=True,check=True,capture_output=True).stdout
    rows=list(csv.DictReader(io.StringIO(data),delimiter='\t'))
    if len(rows)!=3000 or len({r["file"] for r in rows}) != 3000:
        raise ValueError("Incomplete or duplicate synthetic results")
    matched=set()
    for row in rows:
        name=row['file']
        if int(row['turn']):
            if row['turn']!='1' or not row['hits'].endswith(':'+name[:2]):
                raise ValueError("Duplicate or wrong direction on " + name)
            matched.add(name)
    return matched

if __name__=='__main__':
    args=sys.argv[1:]
    extended='--extended' in args
    if extended: args.remove('--extended')
    additional_sample='--additional' in args
    if additional_sample: args.remove('--additional')
    confirmation='--confirmation' in args
    if confirmation: args.remove('--confirmation')
    if len(args) not in (1,2): raise SystemExit(__doc__)
    primary=[812503,320889,744031]
    additional=[104729,130363,155921,181081,206369,231779,257053,282571] if extended else []
    # Extra paths reserved during the initial comparison of sparse leads.
    if additional_sample: additional.extend(range(451000,451010))
    # Independent batch added after the delayed confirmation change.
    if confirmation: additional.extend(range(612732,612742))
    total=0
    for seed in primary+additional:
        stream=inputs(seed)
        new=check(args[0],stream)
        total+=len(new)
        print('Quarter ellipses with jitter, seed',seed,'correct direction on lift',len(new),'of 3000')
        if len(args)>1:
            old=check(args[1],stream)
            print('Previous',len(old),'of 3000, recovered',len(new-old),'regressed',len(old-new))
            if old-new:
                raise SystemExit("Previously matched turns lost")
        minimum=3000
        if len(new)<minimum:
            raise SystemExit(f"Below the synthetic floor of {minimum} for seed {seed}")
    print("Total correct",total,"of",3000*(len(primary)+len(additional)))
