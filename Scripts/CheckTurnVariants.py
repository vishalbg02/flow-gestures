"""Independent synthetic validation using quarter ellipses with timing and position jitter.
Usage: python3 Scripts/CheckTurnVariants.py replay-binary [previous-replay-binary]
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
    assert len(rows)==3000
    matched=set()
    for row in rows:
        name=row['file']
        if int(row['turn']):
            assert row['turn']=='1' and row['hits'].endswith(':'+name[:2])
            matched.add(name)
    return matched

if __name__=='__main__':
    for seed in [812503,320889,744031]:
        stream=inputs(seed)
        new=check(sys.argv[1],stream)
        print('Quarter ellipses with jitter, seed',seed,'correct direction on lift',len(new),'of 3000')
        if len(sys.argv)>2:
            old=check(sys.argv[2],stream)
            print('Previous',len(old),'of 3000, recovered',len(new-old),'regressed',len(old-new))
        if len(new)<2940:
            raise SystemExit("Below the 98% synthetic regression threshold")
