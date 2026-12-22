import Foundation
@main enum Replay {
    static func main() {
        var e=Edge(), n=0
        func frame(_ y:Double, x:Double=0.98, phase:Int=4, count:Int=1,
                   id:Int=1, blocked:Bool=false, gap:Double=0) {
            n+=1
            e.receive(Sample("F \(n) \(Double(n)*0.016+gap) \(count) \(id) \(phase) \(x) \(y)")!, blocked:blocked)
        }
        func run(_ name:String, _ body:()->Void) {
            e=Edge(); n=0; body(); print("PASS \(name)")
        }
        run("one activation and reversal") {
            frame(0.4,phase:3); frame(0.46); precondition(e.slides==0)
            frame(0.5); frame(0.7); frame(0.3)
            precondition(e.up==1 && e.down==0 && e.meter<0.5)
        }
        run("release and rearm") {
            for _ in 0..<2 {frame(0.6,phase:3);frame(0.59);frame(0.4);frame(0,phase:5)}
            precondition(e.down==2 && e.state == .idle)
        }
        run("center entry") {frame(0.4,x:0.3,phase:3);frame(0.5);frame(0.6);precondition(e.slides==0)}
        run("multi finger") {frame(0.4,phase:3);frame(0.5,count:2);frame(0.6);precondition(e.slides==0)}
        run("finger swap") {frame(0.4,phase:3);frame(0.5,id:2);frame(0.6);precondition(e.slides==0)}
        run("corners") {frame(0.96,phase:3);frame(0.8);frame(0.6);precondition(e.slides==0)}
        run("timeout") {frame(0.4,phase:3);frame(0.5,gap:0.15);precondition(e.slides==0 && !e.armed)}
        run("drag") {frame(0.4,phase:3);frame(0.5,blocked:true);frame(0.6);precondition(e.slides==0)}
        run("leave zone") {frame(0.4,phase:3);frame(0.45,x:0.8);frame(0.6);precondition(e.slides==0)}
        run("stationary noise") {frame(0.4,phase:3);for _ in 0..<50 {frame(0.41)};precondition(e.slides==0)}
        run("partial start") {frame(0.4);frame(0.5);frame(0.6);precondition(e.slides==0)}
        run("hold rejects quick swipe") {
            e.requireHold=true
            frame(0.4,phase:3);frame(0.43);frame(0.6)
            precondition(e.rushed==1 && e.slides==0)
        }
        run("hold then upward slide") {
            e.requireHold=true
            frame(0.4,phase:3);for _ in 0..<12 {frame(0.405)}
            precondition(e.held && e.slides==0)
            frame(0.6);frame(0,phase:5);precondition(e.up==1 && e.state == .idle)
        }
        run("hold and second contact") {
            e.requireHold=true
            frame(0.6,phase:3);for _ in 0..<12 {frame(0.6)}
            frame(0.5,count:2);frame(0.4);precondition(e.multiStops==1 && e.slides==0)
        }
        run("held slide remains latched through an arc inside the strip") {
            e.width=0.12;e.requireHold=true
            frame(0.40,x:0.99,phase:3)
            for _ in 0..<11 {frame(0.40,x:0.99)}
            frame(0.53,x:0.98)
            frame(0.65,x:0.89)
            precondition(e.state == .sliding && e.up==1)
            frame(0.70,x:0.80)
            precondition(e.state == .cancelled)
        }
        run("audio cap and floor") {
            var g=LevelGuard(0.5)
            for _ in 0..<20 {g.expected=g.target(-1,current:g.expected)!}
            precondition(abs(g.expected-0.45)<0.00001)
            for _ in 0..<20 {g.expected=g.target(1,current:g.expected)!}
            precondition(g.expected==0.5)
            precondition(g.target(0.01,current:0.6)==nil && LevelGuard(0).target(1,current:0)==nil)
        }
        run("bad input") {precondition(Sample("F 1 0 1 0 3 nan 0")==nil && Sample("bad")==nil)}
    }
}
