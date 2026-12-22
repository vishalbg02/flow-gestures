import Foundation
@main enum StressTest {
    static func main() {
        var s=Stress(),n=0,t=0.0
        func settle(){
            t+=2;s.tick(t,active:true,inside:true)
            precondition(s.stage == .place)
        }
        func frame(_ x:Double=0.95,_ y:Double=0.5,count:Int=1,press:Bool=false) {
            n+=1;t+=0.02
            let f=Sample("F \(n) \(t) \(count) 1 \(count==0 ? 0:4) \(x) \(y)")!
            s.consume(f,active:true,inside:true,button:press)
        }
        func lift(){frame(count:0)}
        func rest(_ frames:Int=12){for _ in 0..<frames {frame()}}
        s.tick(t,active:true,inside:false)
        precondition(s.stage == .position)
        s.tick(t,active:true,inside:true);settle()
        frame(0.5);lift();settle()
        frame();s.tick(t,active:false,inside:true);lift();settle()
        rest();frame(0.95,0.61);lift()
        precondition(s.index==0 && s.retries==3 && s.negativeHits==1 && s.misplaced==1)
        print("PASS cursor positioning, missed zone, loss of focus and activation retained on retry")
        s=Stress()
        for action in Stress.tasks {
            settle();frame()
            switch action {
            case .nudge:preconditionFailure()
            case .tap:break
            case .rest:rest(55)
            case .sideways:frame(0.75)
            case .drag:s.localEvent(drag:true);frame(0.86,press:true)
            case .scroll:frame(count:2);s.localEvent(scroll:true);frame(count:2)
            case .palm:rest(10);for _ in 0..<25 {frame(count:2)}
            case .up:rest();frame(0.95,0.62)
            case .down:rest();frame(0.95,0.38)
            }
            lift()
        }
        precondition(s.done && s.controls==2 && s.negativeHits==0 && s.negatives==18 && s.records.count==20)
        precondition(JSONSerialization.isValidJSONObject(s.records))
        print("PASS all 18 labeled actions plus both positive controls")
        s=Stress()
        for _ in 0..<9 {s.skip(t)}
        settle();frame();frame(0.70);lift()
        precondition(s.index==9 && s.retries==1)
        for _ in 0..<3 {s.skip(t)}
        settle();frame();frame(count:2);lift()
        precondition(s.index==12 && s.retries==2)
        for _ in 0..<3 {s.skip(t)}
        settle();rest(50);lift()
        precondition(s.index==16 && s.negatives==0 && s.skips==16)
        settle();frame();t+=0.2;frame();lift()
        precondition(s.index==16 && s.gaps==1)
        print("PASS missing drag and scroll events, unconfirmed palm, skip and signal gap")
        s=Stress()
        for _ in 0..<6 {s.skip(t)}
        settle();frame();precondition(!s.canStabilize)
        rest();precondition(!s.canStabilize)
        frame(0.95,0.51);precondition(s.canStabilize)
        func location(_ x:Double,_ cursor:Double) {
            n+=1;t+=0.02
            let f=Sample("F \(n) \(t) 1 1 4 \(x) 0.5")!
            s.consume(f,active:true,inside:true,button:false,snapshot:.init(cursor:CGPoint(x:cursor,y:0),filtered:5,nonzero:2,dx:3,dy:0))
        }
        location(0.93,0);precondition(!s.canStabilize)
        location(0.88,0);precondition(!s.canStabilize)
        location(0.75,28)
        n+=1;t+=0.02
        s.consume(Sample("F \(n) \(t) 0 0 0 0 0")!,active:true,inside:true,button:false,snapshot:.init(cursor:CGPoint(x:28,y:0),filtered:5,nonzero:2,dx:3,dy:0))
        let row=s.records.last!
        precondition(row["filteredMoves"] as? Int==5 && row["nonzeroMoves"] as? Int==2 && row["cursorPeakPoints"] as? Double==28)
        precondition(!s.canStabilize && s.negativeHits==0)
        settle();rest();frame(0.95,0.51);precondition(s.canStabilize);s.localEvent(button:true);precondition(!s.canStabilize);lift()
        settle();rest();frame(0.95,0.51);precondition(s.canStabilize);frame(count:2);precondition(!s.canStabilize);lift()
        settle();rest();frame(0.95,0.51);precondition(s.canStabilize);s.tick(t,active:false,inside:true);precondition(!s.canStabilize)
        print("PASS foreground hold, sideways release, counters, lift, button, multiple contacts and focus loss")
        s=Stress()
        for _ in 0..<6 {s.skip(t)}
        settle();rest();precondition(!s.canStabilize)
        frame(0.944,0.502);precondition(!s.canStabilize)
        frame(0.943,0.59);precondition(!s.canStabilize)
        frame(0.77,0.52);lift()
        precondition(s.records.last?["sidewaysRejected"] as? Bool==true && s.negativeHits==0)
        for _ in 0..<2 {s.skip(t)}
        settle();rest();frame(0.95,0.45)
        precondition(s.canStabilize && s.edge.slides==0)
        s.localEvent(button:true);precondition(!s.canStabilize)
        s.localEvent(drag:true);frame(0.82,0.43,press:true);lift()
        precondition(s.records.last?["referenceDirection"] as? String=="down" && s.negativeHits==0)
        print("PASS sideways latch until lift and synthetic pre-click downward drift below commit")
        for sign:Double in [-1,1] {
            s=Stress();settle();rest()
            for _ in 0..<10 {frame(0.951,0.5+sign*0.003);precondition(!s.canStabilize)}
            frame(0.951,0.5+sign*0.008);precondition(s.canStabilize && s.edge.slides==0)
            frame(0.952,0.5+sign*0.07);precondition(s.canStabilize && s.edge.slides==1)
            frame(0.93,0.5+sign*0.07);precondition(!s.canStabilize)
            lift()
        }
        print("PASS noise dead zone, both signs of early intent, later recognition and sideways exit")
        var veto=PalmGuard()
        func sample(_ area:Double,_ count:Int=1)->Sample {
            Sample("F 1 1 \(count) 1 4 0.94 0.5 \(area)")!
        }
        for i in 0..<15 {veto.receive(sample(12),age:0.05+Double(i)*0.008,button:false)}
        precondition(veto.calibrated && !veto.veto)
        veto.receive(sample(36),age:0.25,button:false)
        veto.receive(sample(36),age:0.26,button:false)
        precondition(veto.veto)
        veto.begin();veto.receive(sample(0,2),age:0.25,button:false)
        veto.receive(sample(12),age:0.26,button:false)
        precondition(veto.veto && veto.secondContact)
        precondition(Sample("F 1 1 1 1 4 0.94 0.5 nan")==nil)
        print("PASS contact area calibration, broad contact and latched second contact veto")
        s=Stress(speeds:true)
        for _ in 0..<10 {s.skip(t)}
        for i in 0..<18 {
            settle();rest()
            precondition(s.mayGuardOnset && !s.canStabilize)
            let steps=[48,20,6][i/6],sign=i%2==0 ? 1.0 : -1.0
            for j in 1...steps {frame(0.95,0.5+sign*0.18*Double(j)/Double(steps))}
            lift()
            let record=s.records.last!
            precondition(record["measuredPace"] as? String == record["requestedPace"] as? String)
        }
        precondition(s.done && s.controls==18)
        print("PASS 18 repeated strokes with interpolated speed and direction")
        s=Stress(speeds:true);settle();rest();frame(count:2)
        precondition(!s.canStabilize && !s.mayGuardOnset)
        frame();precondition(!s.mayGuardOnset)
        print("PASS immediate multi-contact release without same-stroke rearming")
        s=Stress(fastOnly:true)
        for i in 0..<6 {
            settle();rest()
            precondition(s.paceName=="fast")
            _=s.label
            for j in 1...6 {frame(0.95,0.5+(i%2==0 ? 1.0 : -1.0)*Double(j)*0.03)}
            lift()
        }
        precondition(s.done && s.controls==6 && s.records.allSatisfy{$0["measuredPace"] as? String=="fast"})
        print("PASS six-flick supplement with unchanged motion rules")
        for ms in Stress.holds {
            for pause in [75,85,115,125,145,155] {
                var e=Edge();e.requireHold=true;e.directionAware=true;e.holdMS=ms
                for i in 0...pause/5 {
                    e.receive(Sample("F \(i) \(Double(i)*0.005) 1 1 \(i==0 ? 3:4) 0.97 0.5")!)
                }
                precondition(e.held == (pause>=ms))
            }
        }
        print("PASS hold thresholds before and after 80, 120 and 150 ms")
        s=Stress(comparison:true)
        var assignments=[Int:Int]()
        for action in Stress.holdTasks {
            settle();frame()
            assignments[s.assignedMS,default:0]+=1
            _=s.label;_=s.hint;_=s.title
            switch action {
            case .tap:break
            case .rest:rest(55)
            case .sideways:rest();frame(0.75)
            case .drag:rest();s.localEvent(drag:true);frame(0.86,press:true)
            case .scroll:rest();frame(count:2);s.localEvent(scroll:true);frame(count:2)
            case .palm:rest();for _ in 0..<25 {frame(count:2)}
            case .nudge:frame(0.95,0.63)
            case .up,.down:rest(s.quick ? 5:12);frame(0.95,action == .up ? 0.7:0.3)
            }
            lift()
            let r=s.records.last!, scores=r["scores"] as! [String:[String:Any]]
            precondition(r["outcome"] as? String=="observed")
            let live=String(r["holdMS"] as! Int)
            precondition(scores[live]?["direction"] as? String == r["direction"] as? String)
            for ms in Stress.holds {
                let quick=r["style"] as? String=="natural"
                let success=action.positive && (!quick || ms==80)
                let score=scores[String(ms)]!
                precondition(score["direction"] as? String == (success ? action.rawValue:"none"))
                if quick {precondition(score["rushed"] as? Bool == (ms>100))}
            }
        }
        precondition(assignments == [80:11,120:11,150:11] && s.done && s.negatives==21 && s.negativeHits==0 && s.controls==8)
        precondition(JSONSerialization.isValidJSONObject(s.records))
        print("PASS 33 prompts, matched scoring, 100 ms natural starts and 21 accidental activation checks")
        s=Stress(comparison:true);settle();rest();frame(0.95,0.62);lift()
        precondition(s.negativeHits==1 && s.retries==1 && s.index==0 && s.assignedMS==80)
        s.skip(t)
        precondition(s.records.last?["holdMS"] as? Int==80 && s.assignedMS==120)
        print("PASS retry keeps its hold and preserves unintended activations")
        for (x,band) in [(0.97,4),(0.94,8),(0.89,12)] {
            for (pause,limit) in [(3,0),(5,80),(7,120),(9,150)] {
                for travel in [0.09,0.14,0.25] {
                    s=Stress(probe:true)
                    for _ in 0..<6 {s.skip(t)}
                    settle();frame(x)
                    for _ in 0..<pause {frame(x)}
                    frame(x,0.5+travel)
                    precondition(!s.mayGuardOnset && !s.canStabilize)
                    lift()
                    let row=s.records.last!, scores=row["grid"] as! [String:String]
                    precondition(row["startBandPercent"] as? Int==band && scores.count==27)
                    for w in ProbeGrid.widths {
                        for delta in ProbeGrid.travels {
                            for ms in Stress.holds {
                                let detect=w>=band && ms<=limit && travel>=Double(delta)/1000
                                precondition(scores["\(w)-\(delta)-\(ms)"] == (detect ? "up":"none"))
                            }
                        }
                    }
                }
            }
        }
        print("PASS independent 27-way grid across entry bands, movement starts and travel cutoffs")
        s=Stress(probe:true)
        for p in ProbePrompt.schedule {
            settle();frame()
            _=s.title;_=s.hint;_=s.label
            switch p.task {
            case .tap:break
            case .rest:rest(55)
            case .sideways:rest();frame(0.75)
            case .drag:rest();s.localEvent(drag:true);frame(0.86,press:true)
            case .scroll:rest();frame(count:2);s.localEvent(scroll:true);frame(count:2)
            case .palm:rest();for _ in 0..<25 {frame(count:2)}
            case .up,.down,.nudge:
                rest(p.style=="instant" ? 1:p.style=="quick" ? 5:12)
                frame(0.95,0.5+Double(p.sign)*(p.length==1 ? 0.13:0.24))
            }
            precondition(!s.mayGuardOnset && !s.canStabilize)
            lift()
            let row=s.records.last!,scores=row["grid"] as! [String:String]
            precondition(scores[ProbeGrid.baseline]==row["direction"] as? String)
            if p.style=="control" {precondition(scores.values.allSatisfy{$0=="none"})}
        }
        precondition(s.done && s.negatives==14 && s.controls==8 && s.negativeHits==8 && s.records.count==30)
        precondition(JSONSerialization.isValidJSONObject(s.records))
        print("PASS all passive prompts, no pointer leases, matched intent labels and early misses")
        s=Stress(probe:true);settle();rest();frame(0.95,0.75);lift()
        precondition(s.retries==1 && s.negativeHits==1)
        settle();rest();frame(count:2);frame(0.95,0.75);lift()
        precondition((s.records.last!["grid"] as! [String:String]).values.allSatisfy{$0=="none"})
        print("PASS accidental activation on retry and multi-contact veto on all candidates")
    }
}
