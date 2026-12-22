import Foundation
@main enum GuideTest {
    static func main() {
        var clock=0.0,n=0
        var g=Guide(time:0), e=Edge()
        e.requireHold=true;e.width=0.12
        func settle(){
            clock+=2.1;g.tick(clock);e.prepareForGuide()
            precondition(g.stage == .place)
        }
        func frame(_ x:Double=0.95,_ y:Double=0.5,count:Int=1,click:Bool=false) {
            n+=1;clock+=0.016
            let f=Sample("F \(n) \(clock) \(count) 1 \(count==0 ? 0:4) \(x) \(y)")!
            let before=e.slides,u=e.up
            if !g.quiet {e.receive(f,blocked:click)}
            let hit:Guide.Task? = before==e.slides ? nil : (u<e.up ? .up:.down)
            g.consume(f,edge:e,hit:hit,blocked:click,background:true)
        }
        frame();frame(count:0);settle()
        let bad=Sample("F 1 3.0 1 1 3 0.95 0.50")!
        g.consume(bad,edge:e,hit:nil,blocked:false,background:false)
        precondition(g.stage == .reset && g.results.isEmpty)
        frame(count:0);settle()
        g=Guide(time:clock);settle()
        frame();frame(click:true);frame(count:0)
        precondition(g.results.isEmpty && g.interrupted==1);settle()
        frame();frame(count:2);frame(count:0)
        precondition(g.interrupted==2);settle()
        frame(0.5);frame(count:0);precondition(g.outside==1);settle()
        frame();frame(0.95,0.57);frame(count:0)
        precondition(g.early==1 && g.results.isEmpty)
        print("PASS pre-cue input, click, extra finger, misplaced start and early movement do not score")
        for i in 0..<8 {
            settle()
            let x=i<6 ? 0.95:0.5
            let start=i==0 ? 0.85 : i==1 ? 0.15 : 0.5
            for _ in 0...11 {frame(x,start)}
            precondition(g.stage == .move)
            if i==7 {frame(0.92)} else {frame(x,start+(i==6 || i%2==1 ? 0.16 : -0.16))}
            precondition(g.stage == .lift && g.results.count==i)
            frame(count:0)
            precondition(g.results.count==i+1)
        }
        precondition(g.done && g.correct==8 && g.backgroundSteps==8 && e.up==3 && e.down==3)
        print("PASS 8 prompts, one score per lift, 3 up, 3 down, 2 controls")
    }
}
