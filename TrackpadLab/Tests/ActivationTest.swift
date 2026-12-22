import Foundation
@main enum ActivationTest {
    static func main() throws {
        var t=0.0,n=0,a=ActivationTrial()
        func frame(_ y:Double=0.5,x:Double=0.95,count:Int=1,button:Bool=false) {
            n+=1;t+=0.01
            let f=Sample("F \(n) \(t) \(count) 1 \(count==0 ? 0:4) \(x) \(y)")!
            a.consume(f,active:true,inside:true,button:button)
        }
        func rest(_ count:Int){for _ in 0..<count {frame()}}
        func lift(){frame(count:0)}
        func next(){t+=2;a.tick(t,active:true,inside:true);precondition(a.stage == .place)}
        func skipTo(_ name:String){
            a=ActivationTrial()
            while !a.done && a.prompt.action != name {a.skip(t)}
            next()
        }
        for p in ActivationPrompt.plan {
            next()
            if p.pair {rest(10);lift();precondition(a.stage == .again);t+=0.12}
            switch p.action {
            case "rest":rest(110)
            case "touch","double":rest(8)
            case "left","tapLeft":frame();frame(x:0.74)
            case "drag":frame();a.localEvent(drag:true);frame(x:0.8,button:true)
            case "scroll":frame();frame(count:2);a.localEvent(scroll:true);frame(count:2)
            case "palm":rest(60);frame(count:2)
            default:
                if p.action=="hold" || p.action=="pause" {
                    rest(50);precondition(!a.ready);rest(4);precondition(a.ready)
                } else if p.action=="single" {rest(20)}
                else {frame()}
                frame(0.5+Double(p.sign)*(p.pace=="short" ? 0.12:0.22))
            }
            lift()
            precondition(a.records.last!["outcome"] as? String=="observed")
        }
        precondition(a.done && a.records.count==32 && a.retries==0)
        for name in ActivationDetector.methods {
            precondition(a.tally(name,positive:true)==(6,6))
            precondition(a.tally(name,positive:false)==(2,14))
        }
        precondition(JSONSerialization.isValidJSONObject(a.summary))
        if CommandLine.arguments.count==2 {
            try JSONSerialization.data(withJSONObject:a.summary).write(to:URL(fileURLWithPath:CommandLine.arguments[1]))
        }
        print("PASS 32 prompts, independent scores, tap pointing conflicts, cue and both directions")
        for kind in ["long","late","far","click","multi","valid"] {
            skipTo("tap")
            rest(kind=="long" ? 35:10)
            if kind=="click" {a.localEvent(button:true)}
            lift();t+=kind=="late" ? 0.6:0.1
            let y=kind=="far" ? 0.32:0.5
            frame(y)
            if kind=="multi" {frame(count:2)}
            frame(y+0.2);lift()
            precondition(a.tally("tap",positive:true).0 == (kind=="valid" ? 1:0))
            precondition(a.retries==(kind=="multi" ? 1:0))
        }
        print("PASS long, late, distant, pressed and multi-contact tap rejection and valid immediate stroke")
        skipTo("tap");rest(10);lift()
        a.tick(t+0.1,active:false,inside:true)
        precondition(a.retries==1 && !a.second)
        next();rest(10);lift();t+=1.3;a.tick(t,active:true,inside:true)
        precondition(a.retries==2 && !a.second)
        next();rest(10);lift();a.interrupt(t,"stale",old:true)
        precondition(a.stale==1 && !a.second)
        next();rest(10);lift();a.skip(t)
        precondition(!a.second && a.stage == .wait)
        print("PASS pending taps cancelled on focus loss, timeout, stale frame and skip")
        skipTo("hold");rest(20);frame(0.76);lift()
        precondition(a.tally("hold",positive:true)==(0,1) && a.retries==0)
        skipTo("touch");rest(60);frame(0.76);lift()
        precondition(a.retries==1 && (a.records.last!["scores"] as! [String:String])["hold"]=="up")
        skipTo("touch");rest(10);t+=0.2;frame();lift()
        precondition(a.gaps==1 && a.retries==1)
        print("PASS early hold miss retained, false activation retained on retry, gap release")
    }
}
