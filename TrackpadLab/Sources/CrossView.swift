import SwiftUI

struct CrossView:View {
    @ObservedObject var lab:Session
    @State private var started=false
    private var a:CrossTrial {lab.cross}
    private var step:CrossStep {a.step}
    private var moving:Bool {lab.running && a.stage == .move}
    private var tint:Color {step.intended ? .green:.blue}
    private var direction:String {step.task=="diagonal" ? step.direction.uppercased()+" and LEFT":step.direction.uppercased()}
    private var arrow:String {
        switch step.task {
        case "left":return "arrow.left.circle.fill"
        case "diagonal":return step.sign>0 ? "arrow.up.left.circle.fill":"arrow.down.left.circle.fill"
        default:return step.sign>0 ? "arrow.up.circle.fill":"arrow.down.circle.fill"
        }
    }
    private var keyStatus:String {
        guard let key=a.key else {return ""}
        switch a.state {
        case .selected:return key.label+" down"
        case .alternate:return key.alternate.label+" down"
        case .clear:return "No modifier"
        case .other:return "Other keys down"
        }
    }
    private func keyPrompt(_ key:SlideKey)->(String,String,String) {
        let icon="hand.point.up.left.fill"
        switch a.stage {
        case .place:
            if !a.keyReady {
                return (a.keyInstruction,"Keep the trackpad clear. Use only the key shown. Wait for the white ring before touching.","keyboard")
            }
            let keep=a.expectedKey == .clear ? "Keep all keys up.":"Keep the key down."
            return ("Touch the white ring",keep+" Rest one light finger halfway up the physical right edge. Wait for the next prompt. No click.",icon)
        case .holding:
            if step.task=="release" {
                return ("Release "+key.label,"Keep your finger still on the edge. Let go of the key only. Wait for the blue arrow.","keyboard")
            }
            if step.task=="late" {
                return ("Now hold "+key.label,"Keep your finger still on the edge while pressing the key. Wait for the blue arrow.","keyboard")
            }
            return ("Keep still",a.keyInstruction+". Wait for the blue arrow, then point normally. No click.",icon)
        case .move:
            let keep=a.movementKey == .clear ? "Keep all keys up.":a.movementKey == .alternate ? "Keep "+key.alternate.label+" down.":"Keep "+key.label+" down."
            let action=step.intended ? "Slide 2 cm along the edge, then lift.":"Move the cursor normally, about 2 cm of finger travel. Lift without clicking."
            return ((step.intended ? "Slide ":"Point ")+direction,keep+" "+action,arrow)
        case .lift:return ("Lift, then release","Lift your finger off the trackpad first. Then release the key.","hand.raised.fill")
        default:return ("Release all keys and lift",a.state == .clear ? a.note:"Let go of the keyboard and trackpad. The next step starts automatically.","hand.raised.fill")
        }
    }
    private var instruction:(String,String,String) {
        if !started && lab.modifierTrial {
            return ("Modifier + slide across apps","Click Start to use "+lab.slideKey.label+". Follow this floating guide as the apps switch. Only use the key shown on each step.","hand.draw")
        }
        if !started {return ("Hold + slide across apps","Click Start. The lab brings each app forward automatically. Follow this floating guide and keep using the built-in trackpad.","hand.draw")}
        if !lab.running {
            if lab.saveFailure {return ("Couldn’t save results","Capture is off. The counts below are still available.","stop.circle")}
            return (a.done ? "Test complete":"Test interrupted",a.done ? "Capture is off. Results saved on this Mac. You can return to the chat." : lab.message+" · Capture is off. Partial results saved.","stop.circle")
        }
        if lab.isSettling || !lab.focusVerified || a.stage == .switching {
            return ("Switching to "+a.app,"Lift all fingers. The lab checks the active app automatically. If it stays here, use Command-Tab to select "+a.app+".","hand.raised.fill")
        }
        if let key=a.key {return keyPrompt(key)}
        switch a.stage {
        case .place:
            return (step.intended ? "Prepare an edge slide":"Prepare a pointer move",
                    "Rest one light finger at the white ring on the physical right edge. Keep still until the "+(step.intended ? "green":"blue")+" arrow. No click.","hand.point.up.left.fill")
        case .holding:
            return ("Hold still",step.intended ? "Keep the finger down. Wait for the green arrow, then slide." : "Keep the finger down. Wait for the blue arrow, then point normally.","hand.point.up.left.fill")
        case .move:
            return (step.intended ? "Slide "+direction:"Point "+direction,
                    step.intended ? "Slide straight along the edge about 2 cm. Lift without reversing. The cursor moves freely." : "Move the pointer normally in the arrow direction. Move your finger about 2–3 cm, then lift. No click.",arrow)
        case .lift:return ("Lift now","Release the trackpad and wait for the next prompt.","hand.raised.fill")
        default:return ("Lift all fingers",a.note,"hand.raised.fill")
        }
    }
    private var diagram:some View {
        GeometryReader { box in
            let w=box.size.width,h=box.size.height
            ZStack {
                RoundedRectangle(cornerRadius:18).fill(Color(nsColor:.controlBackgroundColor))
                RoundedRectangle(cornerRadius:18).stroke(Color.secondary.opacity(0.4))
                RoundedRectangle(cornerRadius:8).fill(moving ? tint:Color.blue.opacity(0.7))
                    .frame(width:w*0.12,height:h*0.8).position(x:w*0.94,y:h/2)
                if !lab.running || (a.stage == .place && a.keyReady) || a.stage == .holding {
                    Circle().stroke(.white,lineWidth:3).frame(width:22,height:22).position(x:w*0.94,y:h/2)
                }
                if moving {
                    Image(systemName:arrow).font(.system(size:78,weight:.medium)).foregroundStyle(tint)
                } else if lab.running {
                    Text(a.stage == .place ? (a.keyReady ? "Start at the ring":a.keyInstruction) : a.stage == .holding ? "Keep still":"Lift all fingers").font(.headline)
                } else {Text("Built-in trackpad").foregroundStyle(.secondary)}
                if lab.running,let dot=a.point {
                    Circle().fill(Color.orange).overlay(Circle().stroke(.white,lineWidth:2))
                        .frame(width:16,height:16).position(x:w*min(1,max(0,dot.x)),y:h*(1-min(1,max(0,dot.y))))
                }
            }
        }.frame(width:320,height:192)
    }
    var body:some View {
        VStack(alignment:.leading,spacing:16) {
            HStack {
                Text(lab.modifierTrial ? "FLOW   /   Modifier test":"FLOW   /   Hold test").font(.headline)
                Spacer()
                if lab.running {
                    Text("Step \(min(CrossTrial.total,a.index+1)) of \(CrossTrial.total)   ·   \(lab.remaining)s left").monospacedDigit()
                } else {
                    Button(started ? "Start again":"Start"){started=true;lab.start()}
                        .buttonStyle(.borderedProminent).controlSize(.large).disabled(!lab.canStart)
                }
            }.frame(height:36)
            ProgressView(value:Double(a.index),total:Double(CrossTrial.total))
            HStack(spacing:18) {
                Image(systemName:instruction.2).font(.system(size:38)).frame(width:54)
                    .foregroundStyle(moving ? tint:lab.running ? Color.orange:Color.blue)
                VStack(alignment:.leading,spacing:6) {
                    Text(instruction.0).font(.system(size:23,weight:.semibold))
                    Text(instruction.1).font(.system(size:14)).fixedSize(horizontal:false,vertical:true)
                }
            }.frame(height:108,alignment:.leading)
            HStack(spacing:20) {
                diagram
                VStack(alignment:.leading,spacing:10) {
                    if lab.running {
                        Text(a.app+" · "+(lab.focusVerified ? "verified":"switching")).font(.headline)
                        Text("White ring · start\nOrange dot · finger")
                        Divider()
                        Text("Blue arrow · point").foregroundStyle(.blue).fontWeight(.semibold)
                        Text("Green arrow · slide").foregroundStyle(.green).fontWeight(.semibold)
                        Text(a.key == nil ? "No clicking or typing.":keyStatus).foregroundStyle(.secondary)
                    } else if started {
                        Text("Slides · False triggers").font(.headline)
                        ForEach(CrossTrial.apps,id:\.self) { name in
                            let good=a.tally(name,true),bad=a.tally(name,false)
                            Text("\(name)   \(good.0)/\(good.1)   ·   \(bad.0)/\(bad.1)").monospacedDigit()
                        }
                        Divider()
                        Text("Retries \(a.retries) · Skips \(a.skips)").foregroundStyle(.secondary)
                    } else {
                        Text("36 steps · 3–5 min").font(.headline)
                        Text("Finder, Safari and TextEdit will take turns in front.")
                        Divider()
                        Text(lab.modifierTrial ? "Each app gets 4 slides and 8 checks for unintended activation.":"Per app, 8 paused pointer moves and 4 deliberate edge slides.").foregroundStyle(.secondary)
                    }
                }.frame(width:210,alignment:.leading)
            }
            Divider()
            if !started {
                HStack(spacing:6) {
                    Text("Use").fontWeight(.medium)
                    ForEach(SlideKey.allCases,id:\.rawValue) { key in
                        Button((lab.useModifier && key==lab.slideKey ? "✓ ":"")+key.label) {lab.slideKey=key;lab.useModifier=true}
                            .disabled(!lab.canStart)
                    }
                    Button(lab.useModifier ? "Hold 500 ms":"✓ Hold 500 ms"){lab.useModifier=false}.disabled(!lab.canStart)
                }.controlSize(.small)
            }
            Text(lab.modifierTrial ? "Volume and pointer filtering are off. No typing or clicking. The lab checks modifier state only and saves local step summaries." : "Observation only. Volume and pointer filtering are off. Your cursor moves freely. Do not click while moving. Only step summaries are saved locally.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            HStack {
                if lab.running {
                    Button("Stop"){lab.stop("Stopped by you")}
                    Spacer()
                    Button("Skip this step"){lab.skipStress()}.disabled(lab.isSettling || !lab.focusVerified)
                } else {
                    if started {Button("Change activation"){started=false}.disabled(!lab.canStart)}
                    Button("Other tests"){lab.crossMode=false}.buttonStyle(.link).disabled(!lab.canStart)
                }
            }.frame(height:30)
        }.padding(24).frame(width:600)
    }
}
