import Foundation

@main enum FieldTest {
    static func main() {
        var level=LevelGuard(0.5)
        for down in [true,false] {
            var changes=0
            for i in 0...100 {
                let old=level.expected
                let value=level.guidedTarget(down:down,fraction:Double(i)/100,current:old)!
                precondition(value>=0.45999 && value<=0.5 && abs(value-old)<=0.01001)
                precondition(down ? value<=old:value>=old)
                if value != old {changes+=1}
                level.expected=value
            }
            precondition(changes>10)
        }
        precondition(level.expected==level.baseline)
        precondition(level.guidedTarget(down:true,fraction:1,current:0.3)==nil)
        precondition(level.guidedTarget(down:false,fraction:.nan,current:0.5)==nil)
        print("PASS continuous directional volume targets, bounds and external change rejection")
        let expected=["Finder","Finder","Safari","Safari","TextEdit","TextEdit","Finder","Finder"]
        precondition((0..<8).map(FieldTrial.app)==expected)
        var trial=FieldTrial()
        trial.phase = .ordinary
        trial.tick(0,valid:true)
        trial.tick(1,valid:false)
        precondition(trial.ordinarySeconds==0)
        for i in 0...510 {trial.tick(Double(i)*0.04,valid:true)}
        precondition(!trial.enoughInput)
        for i in 0...4 {
            for count in [1,1,0,2,0] {
                let frame=Sample("F 1 0.5 \(count) 1 4 0.95 0.5")!
                trial.observe(frame,recognized:i==2 && count==2,newlyHeld:false)
            }
        }
        precondition(trial.enoughInput && trial.touches==5 && trial.multiTouches==5 && trial.falseSlides==1)
        print("PASS app order, foreground time, incomplete controls and false activation counting")
        trial.phase = .sleep
        trial.systemWake()
        precondition(!trial.woke && trial.phase == .sleep)
        trial.systemSleep();trial.systemWake()
        precondition(trial.slept && trial.woke && trial.phase == .wake)
        print("PASS system sleep required before wake, unrelated wake ignored")
        var guide=Guide(time:0,live:true,recovery:true), edge=Edge()
        var seq=0, t=2.2
        edge.width=0.12;edge.requireHold=true
        for down in [true,false] {
            guide.tick(t);edge.prepareForGuide()
            precondition(guide.stage == .place)
            for n in 0...46 {
                seq+=1;t+=0.02
                let y=0.5+(down ? -1:1)*Double(max(0,n-10))*0.007
                let f=Sample("F \(seq) \(t) \(n==46 ? 0:1) 1 4 0.94 \(y)")!
                let before=edge.slides
                edge.receive(f)
                guide.consume(f,edge:edge,hit:edge.slides>before ? (down ? .down:.up):nil,blocked:false,background:true)
                if n==28 {precondition(guide.stage == .move && guide.travelFraction>0.5)}
                if n==45 {precondition(guide.stage == .lift)}
            }
            t+=1.5
        }
        precondition(guide.done && guide.correct==2)
        print("PASS post-wake two-stroke guide and longer live travel")
    }
}
