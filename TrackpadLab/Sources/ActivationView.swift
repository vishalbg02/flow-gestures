import SwiftUI

struct ActivationView:View {
    @ObservedObject var lab:Session
    @State private var started=false
    private var a:ActivationTrial {lab.activation}
    private var p:ActivationPrompt {a.prompt}
    private var cue:Bool {p.action=="hold" && a.ready}
    private var waiting:Bool {lab.isSettling || a.stage == .wait || a.stage == .lift}
    private var position:Bool {a.stage == .position}
    private var total:Int {ActivationPrompt.plan.count}
    private var label:String {
        switch p.action {
        case "single":return "Single slide"
        case "tap":return "Tap + slide"
        case "hold":return "Hold + slide"
        default:return "Everyday action"
        }
    }
    private var instruction:(String,String,String) {
        if !started {return ("Compare three gestures","Click Start and keep the lab in front. Use the built-in trackpad. Each step advances after you lift.","hand.draw")}
        if !lab.running {
            if lab.saveFailure {return ("Couldn’t save results","Capture is off. The counts below are still available.","stop.circle")}
            return (a.done ? "Test complete":"Test interrupted",a.done ? "Capture is off. Results saved on this Mac. You can return to the chat." : lab.message+" · Capture is off. Partial results saved.","stop.circle")
        }
        if position {return ("Center the pointer","Use the middle of the trackpad to move the cursor over the circle in the diagram. Lift without clicking.","cursorarrow")}
        if waiting {
            return ("Lift all fingers",a.stage == .lift ? "Lift now. Wait for the next action." : a.note,"hand.raised.fill")
        }
        let finger="hand.point.up.left.fill",arrow=p.sign>0 ? "arrow.up.circle.fill":"arrow.down.circle.fill"
        let dir=p.direction.uppercased(),move=p.pace=="fast" ? "Flick":"Slide"
        let start="Start at the white ring on the physical right edge. "
        switch p.action {
        case "rest":return ("Rest one finger",start+"Keep still and wait for Lift. No click.",finger)
        case "touch":return ("One light tap",start+"Tap once and lift immediately. Don’t press down.",finger)
        case "double":return ("Two light taps","Tap the white ring twice in quick succession. Lift between taps. Keep the finger in the same spot.",finger)
        case "left":return ("Move left",start+"Move one finger left about 3 cm, then lift. No click.","arrow.left.circle.fill")
        case "drag":return ("Click and drag left",start+"Press until it clicks, drag left about 2 cm while pressing, then release and lift.","arrow.left.circle.fill")
        case "scroll":return ("Scroll with two fingers",start+"Land one finger first, then add another just to the left. Move both up and lift.",finger)
        case "palm":return ("Add your palm",start+"Keep one fingertip still. Rest the side of your palm beside it for one second and lift both.",finger)
        case "tapLeft":return ("Tap, then point LEFT","Tap the ring lightly, lift, then immediately touch the same spot and move the cursor left about 3 cm.","arrow.left.circle.fill")
        case "point","pause":
            let pause=p.action=="pause" ? "Rest for about a second, then ":""
            return ("Point \(dir)",start+pause+"Move the cursor \(p.direction) normally with 2–3 cm of finger movement. Lift without clicking.",arrow)
        case "tapPoint":return ("Tap, then point \(dir)","Lightly tap the ring and lift. Return to the same spot right away and move the cursor \(p.direction) normally for 2–3 cm. Lift.",arrow)
        case "single":return ("\(move) \(dir) · \(p.distance)",start+"Use one natural \(move.lowercased()) \(p.direction), then lift. No tap or cue.",arrow)
        case "tap":
            if a.second {return ("\(move) \(dir) now","Touch the same spot again and \(move.lowercased()) \(p.direction) \(p.distance). Lift without reversing.",arrow)}
            return ("Tap, then \(move.lowercased()) \(dir)","Lightly tap the ring, lift, then touch the same spot again within half a second and \(move.lowercased()) \(p.direction) \(p.distance). Do it in one sequence.",arrow)
        default:
            if cue {return ("\(move) \(dir) now","Keep the same finger down. \(move) \(p.direction) \(p.distance), then lift.",arrow)}
            return ("Hold for the green arrow",start+"Rest lightly for half a second. When the arrow turns green, \(move.lowercased()) \(p.direction) \(p.distance) and lift. If you moved early, lift to retry.",finger)
        }
    }
    private var diagram:some View {
        GeometryReader { box in
            let w=box.size.width,h=box.size.height
            ZStack {
                RoundedRectangle(cornerRadius:18).fill(Color(nsColor:.controlBackgroundColor))
                RoundedRectangle(cornerRadius:18).stroke(Color.secondary.opacity(0.4))
                RoundedRectangle(cornerRadius:8).fill(cue ? Color.green:Color.blue)
                    .frame(width:w*0.12,height:h*0.8).position(x:w*0.94,y:h/2)
                if !lab.running || (!position && !waiting) {
                    Circle().stroke(.white,lineWidth:3).frame(width:22,height:22).position(x:w*0.94,y:h/2)
                }
                if position && lab.running {
                    Circle().stroke(.blue,style:StrokeStyle(lineWidth:2,dash:[6,4])).frame(width:106,height:106)
                    Text("Pointer here").foregroundStyle(.blue)
                } else if lab.running && waiting {
                    Label("Lift all fingers",systemImage:"hand.raised.fill").foregroundStyle(.orange)
                } else if lab.running && cue {
                    Image(systemName:instruction.2).font(.system(size:56)).foregroundStyle(.green)
                } else {Text("Built-in trackpad").foregroundStyle(.secondary)}
                if lab.running,let dot=a.point {
                    Circle().fill(Color.orange).overlay(Circle().stroke(.white,lineWidth:2))
                        .frame(width:16,height:16).position(x:w*min(1,max(0,dot.x)),y:h*(1-min(1,max(0,dot.y))))
                }
            }
        }.frame(width:325,height:198)
    }
    var body:some View {
        VStack(alignment:.leading,spacing:16) {
            HStack {
                Text("FLOW   /   Activation test").font(.headline)
                Spacer()
                if lab.running {
                    Text("Step \(min(total,a.index+1)) of \(total)   ·   \(lab.remaining)s left").monospacedDigit()
                } else {
                    Button(started ? "Start again":"Start"){started=true;lab.start()}
                        .buttonStyle(.borderedProminent).controlSize(.large).disabled(!lab.canStart)
                }
            }.frame(height:36)
            ProgressView(value:Double(a.index),total:Double(total))
            HStack(spacing:18) {
                Image(systemName:instruction.2).font(.system(size:38)).frame(width:54)
                    .foregroundStyle(cue ? Color.green:lab.running && waiting ? Color.orange:Color.blue)
                VStack(alignment:.leading,spacing:6) {
                    Text(instruction.0).font(.system(size:23,weight:.semibold))
                    Text(instruction.1).font(.system(size:14)).fixedSize(horizontal:false,vertical:true)
                }
            }.frame(height:108,alignment:.leading)
            HStack(spacing:20) {
                diagram
                VStack(alignment:.leading,spacing:10) {
                    if lab.running {
                        Text(label).font(.headline)
                        Text("White ring · start\nOrange dot · finger")
                        Divider()
                        Text(p.pair ? "Two touches. Lift between them. No hard press.":"Use one finger unless asked. Only click for a drag.")
                        Text("The cursor moves freely.").foregroundStyle(.secondary)
                    } else if started {
                        Text("Matched · False").font(.headline)
                        ForEach(ActivationDetector.methods,id:\.self) { name in
                            let good=a.tally(name,positive:true),bad=a.tally(name,positive:false)
                            Text("\(name.capitalized)   \(good.0)/\(good.1)   ·   \(bad.0)/\(bad.1)").monospacedDigit()
                        }
                        Divider()
                        Text("Retries \(a.retries) · Unclear \(a.skips)").foregroundStyle(.secondary)
                    } else {
                        Text("\(total) steps · 3–5 min").font(.headline)
                        Text("14 everyday checks and 6 gestures per method.")
                        Divider()
                        Text("Single slide\nTap + slide\nHold + slide").fontWeight(.medium)
                    }
                }.frame(width:205,alignment:.leading)
            }
            Divider()
            Text("Observation only. Volume and pointer filtering are off. Taps and clicks stay live. Only step summaries are saved on this Mac.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            HStack {
                if lab.running {
                    Button("Stop"){lab.stop("Stopped by you")}
                    Spacer()
                    Button("Skip this step"){lab.skipStress()}.disabled(lab.isSettling)
                } else {
                    Button("Cross-app test"){lab.crossMode=true}.buttonStyle(.link).disabled(!lab.canStart)
                    Button("Other tests"){lab.activationMode=false}.buttonStyle(.link).disabled(!lab.canStart)
                }
            }.frame(height:30)
        }.padding(24).frame(width:600)
    }
}
