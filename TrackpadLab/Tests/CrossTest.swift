import Foundation
@main enum CrossTest {
    static func main() throws {
        var a=CrossTrial(),t=1.0,n=0
        var key=ModifierSample.clear
        func settle() {
            a.tick(t,verified:a.app);t+=2;a.tick(t,verified:a.app)
            precondition(a.stage == .place)
        }
        func frame(_ x:Double=0.95,_ y:Double=0.5,count:Int=1,button:Bool=false,valid:Bool=true,fresh:Bool=true) {
            n+=1;t+=0.01
            let f=Sample("F \(n) \(t) \(count) 1 \(count==0 ? 0:4) \(x) \(y)")!
            a.consume(f,verified:valid ? a.app:nil,button:button,fresh:fresh,modifier:key)
        }
        func rest(_ frames:Int) {for _ in 0..<frames {frame()}}
        func lift(){frame(count:0)}
        for app in CrossTrial.apps {
            precondition(a.app==app && a.stage == .switching)
            for step in CrossTrial.block {
                settle()
                rest(step.delayMS/10)
                precondition(a.stage == .holding)
                rest(3)
                precondition(a.stage == .move)
                frame(step.task=="left" || step.task=="diagonal" ? 0.76:0.95,0.5+Double(step.sign)*0.22)
                precondition(a.stage == .lift)
                lift()
                precondition(a.records.last?["outcome"] as? String=="observed")
            }
            precondition(a.tally(app,true)==(4,4) && a.tally(app,false)==(4,8))
        }
        precondition(a.done && a.records.count==36 && a.verifiedApps==CrossTrial.apps)
        precondition(JSONSerialization.isValidJSONObject(a.summary))
        if CommandLine.arguments.count==2 {
            try JSONSerialization.data(withJSONObject:a.summary).write(to:URL(fileURLWithPath:CommandLine.arguments[1]))
        }
        print("PASS 36 background prompts, 500 ms hold, independent 650 and 1000 ms cues, counts across three targets")
        a=CrossTrial()
        a.tick(t,verified:"Safari");precondition(a.stage == .switching)
        settle();rest(57);frame(0.95,0.72);lift()
        precondition(a.index==0 && a.retries==1 && a.records.last?["direction"] as? String=="up")
        settle();rest(76);frame(0.95,0.72);frame(valid:false);lift()
        precondition(a.index==0 && a.retries==2 && a.unverified==1 && a.records.last?["direction"] as? String=="up")
        settle();rest(10);frame(fresh:false);lift()
        precondition(a.stale==1 && a.retries==3)
        settle();rest(15);t+=0.2;frame();lift()
        precondition(a.gaps==1 && a.retries==4)
        print("PASS wrong app, early motion, mid-slide focus loss, stale input, and gap retain retry evidence")
        settle();rest(72);frame(count:2);frame(0.95,0.72);lift()
        precondition(a.records.last?["direction"] as? String=="none")
        settle();rest(72);frame(button:true);frame(0.95,0.72);lift()
        precondition(a.records.last?["direction"] as? String=="none")
        a.skip(t);a.skip(t);settle();rest(10);frame(0.95,0.75);lift()
        precondition(a.index==3 && a.tally("Finder",true)==(0,1))
        settle();rest(70);frame(0.95,0.25);lift()
        precondition(a.tally("Finder",true)==(1,2))
        print("PASS second contact, click veto, skip, early intentional miss and fresh rearm")
        for chosen in SlideKey.allCases {
            a=CrossTrial(key:chosen)
            precondition(chosen != chosen.alternate)
            for app in CrossTrial.apps {
                for step in CrossTrial.keyBlock {
                    settle()
                    key=a.expectedKey
                    a.tick(t,verified:app,modifier:key)
                    precondition(a.keyReady)
                    rest(5)
                    if a.changing {precondition(a.stage == .holding);key=a.movementKey}
                    rest(2+step.delayMS/10)
                    precondition(a.stage == .move)
                    frame(step.task=="left" ? 0.76:0.95,0.5+Double(step.sign)*0.22)
                    precondition(a.stage == .lift)
                    lift();key = .clear
                    let row=a.records.last!
                    precondition(row["outcome"] as? String=="observed")
                    let expected=step.intended || step.task=="heldPoint" ? step.direction:"none"
                    precondition(row["direction"] as? String==expected)
                }
                precondition(a.tally(app,true)==(4,4) && a.tally(app,false)==(2,8))
            }
            precondition(a.done && a.retries==0 && a.verifiedApps==CrossTrial.apps)
            precondition(JSONSerialization.isValidJSONObject(a.summary))
            if CommandLine.arguments.count==3 && chosen == .option {
                try JSONSerialization.data(withJSONObject:a.summary).write(to:URL(fileURLWithPath:CommandLine.arguments[2]))
            }
        }
        print("PASS four configurable modifiers, three targets, matched key-held pointing conflicts and independent prompts")
        for value in [ModifierSample.clear,.other,.alternate] {
            var gate=ModifierGate()
            gate.sample(.selected,ms:0);precondition(gate.allowed)
            gate.sample(value,ms:40);precondition(!gate.allowed)
            gate.sample(.selected,ms:100);precondition(!gate.allowed && gate.mixed)
            a=CrossTrial(key:.option);a.skip(t);a.skip(t);settle()
            key = .selected;rest(6);key=value;rest(3);key = .selected
            frame(0.95,0.75);lift()
            precondition(a.records.last?["direction"] as? String=="none" && a.tally("Finder",true)==(0,1))
        }
        print("PASS modifier release, other key and extra key latch off through repress")
        a=CrossTrial(key:.option);a.skip(t);a.skip(t)
        a.tick(t+2,verified:a.app,modifier:.selected);precondition(a.stage == .wait)
        settle();key = .selected;rest(10);frame(valid:false);lift()
        precondition(a.retries==1 && a.stage == .switching)
        settle();key = .clear;frame();key = .selected;frame(0.95,0.75);lift()
        precondition(a.index==2 && a.retries==2 && a.records.last?["direction"] as? String=="none")
        settle();key = .selected;frame();frame(0.95,0.78);lift()
        precondition(a.tally("Finder",true)==(1,1))
        print("PASS key-up wait, focus interruption, late key rejection, fresh immediate slide")
    }
}
