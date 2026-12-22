import SwiftUI

struct StressView:View {
    @ObservedObject var lab:Session
    @State private var started=false
    private var s:Stress {lab.stress}
    private var running:Bool {lab.running}
    private var positioning:Bool {running && s.stage == .position}
    private var stepCount:Int {lab.probeTrial ? ProbePrompt.tasks.count:lab.holdTrial ? Stress.holdTasks.count:lab.fastTrial ? 6:lab.speedTrial ? 28:20}
    private var title:String {
        if lab.waitingForAccess {return lab.message=="Access needed" ? "Pointer access needed":"Pointer filter unavailable"}
        if !started && lab.probeTrial {return "Pointing or edge gesture?"}
        if !started && lab.holdTrial {return "Compare three hold times"}
        if !started && lab.fastTrial {return "Quick flick check"}
        if !started && lab.speedTrial {return "Slide speed & palm retest"}
        if !started {return lab.pointerStress ? "Direction-aware edge test":"Right-edge stress test"}
        if running {return lab.isSettling ? "Lift all fingers":s.title}
        if lab.saveFailure {return "Couldn’t save results"}
        return s.done ? "Test complete":"Test interrupted"
    }
    private var hint:String {
        if lab.waitingForAccess {
            return lab.message=="Access needed" ? "Open Privacy & Security from the macOS prompt. Enable only FLOW Trackpad Lab under Accessibility or Device Control and Data Access, then return here. The test retries automatically." : "The filter couldn’t start. No trial is running. Cancel and try again."
        }
        if !started {return "Click Start. Use the built-in trackpad and follow one instruction at a time. Keep this window in front."}
        if running {
            if lab.isSettling {return "Wait for the target. Each step advances when you lift."}
            if s.task == .sideways && (s.speeds || s.index>6) && (s.stage == .place || s.stage == .acting) {
                if s.probe {return "Start at the ring. Wait for the left arrow, then move left about 3 cm without pressing. Lift when asked."}
                return "Pause on the right edge until the arrow, then move left about 3 cm. Watch for a pause in the pointer. Lift when asked."
            }
            return s.hint
        }
        if lab.saveFailure {return "Capture is off. The counts below are still available."}
        return s.done ? "Capture is off. Results saved on this Mac. You can return to the chat." : lab.message+" · Capture is off. Partial results saved."
    }
    private var icon:String {
        if !started {return "hand.draw"}
        if !running {return "stop.circle"}
        if positioning {return "cursorarrow"}
        if s.stage == .wait || s.stage == .lift {return "hand.raised.fill"}
        if s.probeMove {return s.prompt.sign>0 ? "arrow.up.circle.fill":"arrow.down.circle.fill"}
        if s.task.positive && (s.quick || (s.stage == .acting && (s.edge.held || (s.comparison && s.edge.state == .cancelled)))) {
            return s.task == .up ? "arrow.up.circle.fill":"arrow.down.circle.fill"
        }
        if (s.task == .sideways && (s.speeds || s.index>6) || s.task == .drag && s.speeds) && (s.stage == .place || !s.edge.held) {return "hand.point.up.left.fill"}
        if s.task == .sideways || s.task == .drag {return "arrow.left.circle.fill"}
        return "hand.point.up.left.fill"
    }
    private var diagram:some View {
        GeometryReader { box in
            let w=box.size.width,h=box.size.height
            ZStack {
                RoundedRectangle(cornerRadius:18).fill(Color(nsColor:.controlBackgroundColor))
                RoundedRectangle(cornerRadius:18).stroke(Color.secondary.opacity(0.4))
                RoundedRectangle(cornerRadius:8).fill(Color.blue.opacity(positioning ? 0.25:0.85))
                    .frame(width:w*0.12,height:h*0.8).position(x:w*0.94,y:h/2)
                if !running || s.stage == .place || s.stage == .acting {
                    Circle().stroke(.white,lineWidth:3).frame(width:22,height:22).position(x:w*0.94,y:h/2)
                }
                if positioning {
                    Circle().stroke(.blue,style:StrokeStyle(lineWidth:2,dash:[6,4])).frame(width:106,height:106)
                    Text("Pointer here").foregroundStyle(.blue).fontWeight(.medium)
                } else if running && (s.stage == .wait || s.stage == .lift) {
                    Label("Lift all fingers",systemImage:"hand.raised.fill").foregroundStyle(.orange).font(.headline)
                } else {
                    Text("Built-in trackpad").foregroundStyle(.secondary)
                }
                if running,let p=s.point {
                    Circle().fill(Color.orange).overlay(Circle().stroke(.white,lineWidth:2))
                        .frame(width:16,height:16).position(x:w*min(1,max(0,p.x)),y:h*(1-min(1,max(0,p.y))))
                }
            }
        }.frame(width:335,height:198)
    }
    var body:some View {
        VStack(alignment:.leading,spacing:16) {
            HStack {
                Text(lab.probeTrial ? "FLOW   /   Edge detection":lab.holdTrial ? "FLOW   /   Hold comparison":"FLOW   /   Edge stress").font(.headline)
                Spacer()
                if lab.waitingForAccess {
                    Button("Cancel"){lab.cancelAccess();started=false}
                    Button("Retry"){lab.start()}
                } else if running {
                    Text("Step \(min(s.index+1,stepCount)) of \(stepCount)   ·   \(lab.remaining)s left")
                        .monospacedDigit().foregroundStyle(.secondary)
                } else {
                    Button(started ? "Start again":"Start"){started=true;lab.start()}
                        .buttonStyle(.borderedProminent).controlSize(.large).disabled(!lab.canStart)
                }
            }.frame(height:36)
            ProgressView(value:started ? Double(s.index):0,total:Double(stepCount))
            HStack(spacing:18) {
                Image(systemName:icon).font(.system(size:38,weight:.medium)).frame(width:54)
                    .foregroundStyle(running && (s.stage == .lift || s.stage == .wait) ? Color.orange:Color.blue)
                VStack(alignment:.leading,spacing:6) {
                    Text(title).font(.system(size:23,weight:.semibold))
                    Text(hint).font(.system(size:14)).fixedSize(horizontal:false,vertical:true)
                }
            }.frame(height:108,alignment:.leading)
            HStack(spacing:22) {
                diagram
                VStack(alignment:.leading,spacing:11) {
                    if running {
                        Text(s.label) .font(.headline)
                        Text("White ring · start\nOrange dot · finger")
                        Divider()
                        if s.probeMove {
                            Text(s.probeFlick ? "Flick without a cue.":"Move along the edge.").fontWeight(.semibold)
                        } else if s.comparison && s.task.positive {
                            Text(s.quick ? "No cue · flick naturally":"Wait for the arrow.").fontWeight(.semibold)
                        } else if s.speeds && s.task.positive {
                            Text(s.paceName=="slow" ? "Slow · 2 seconds":s.paceName=="medium" ? "Medium · ½ second":"Fast · one quick flick").fontWeight(.semibold)
                        } else {Text("Lift after each action. Only click when asked.")}
                        if s.probeFlick,s.prompt.style=="quick",let last=s.records.last,let ms=last["onsetMS"] as? Int {
                            Text("Last start · \(ms) ms\n\(ms>150 ? "Try a shorter pause.":ms<80 ? "Try a tiny pause.":"In the target range.")").foregroundStyle(.secondary)
                        } else if !s.probe && !s.comparison && s.speeds && s.task.positive,let last=s.records.last,let ms=last["travelMS"] as? Double {
                            Text("Last stroke · \(Int(ms)) ms\n\(s.paceName=="fast" ? "Aim below 170 ms":s.paceName=="medium" ? "Aim for 170–450 ms":"Aim above 450 ms")").foregroundStyle(.secondary)
                        } else {Text(s.comparison ? "Lift after each step. Follow the next prompt.":"Missed attempts repeat automatically.").foregroundStyle(.secondary)}
                    } else if started && s.probe {
                        Text("Baseline · 150 ms").font(.headline)
                        Text("Slides   \(s.controls) / \(s.records.filter{($0["positive"] as? Bool)==true && ($0["outcome"] as? String)=="observed"}.count)")
                        Text("False slides   \(s.detections) / \(s.negatives)")
                        Text("Retries   \(s.retries) · Skips   \(s.skips)")
                        Text("27 settings scored locally.").foregroundStyle(.secondary)
                    } else if started && s.fastOnly {
                        Text("Matched slides   \(s.controls) / 6")
                        Text("Under 170 ms   \(s.records.filter{($0["measuredPace"] as? String)=="fast" && ($0["outcome"] as? String)=="observed"}.count)")
                        Text("Retries   \(s.retries)")
                    } else if started {
                        Text("\(s.negatives) / \(s.comparison ? 21:s.speeds ? 10:18) everyday actions").font(.headline)
                        Text("Possible slides   \(s.negativeHits)")
                        Text("Filtered moves   \(lab.pointer.filtered)")
                        Text("Matched slides   \(s.controls) / \(s.comparison ? 12:s.speeds ? 18:2)")
                        Text("Retries   \(s.retries)")
                        Text("Skipped or unclear   \(s.skips)")
                    } else if lab.probeTrial {
                        Text("30 steps · 3–5 min").font(.headline)
                        Text("6 everyday actions, 8 pointer moves, 8 slides and 8 quick flicks.")
                        Divider()
                        Text("Use the right edge. The cursor will move freely, even during slides.").foregroundStyle(.secondary)
                    } else if lab.holdTrial {
                        Text("33 steps · 3–5 min").font(.headline)
                        Text("80, 120 and 150 ms rotate automatically. Each action repeats three times.")
                        Divider()
                        Text("21 everyday actions, then 6 slides with arrows and 6 natural flicks.").foregroundStyle(.secondary)
                    } else if lab.fastTrial {
                        Text("6 flicks · under a minute").font(.headline)
                        Text("Three up/down pairs. Wait for each arrow. Flick quickly, then lift.")
                        Divider()
                        Text("Aim below 170 ms. Your last time appears after each flick.").foregroundStyle(.secondary)
                    } else if lab.speedTrial {
                        Text("28 steps · 3–5 min").font(.headline)
                        Text("Rest, palm, sideways and drag checks first.")
                        Divider()
                        Text("Then three up/down pairs each at slow, medium and fast speeds.").foregroundStyle(.secondary)
                    } else {
                        Text("20 steps · 2–4 min").font(.headline)
                        Text("Taps, rests, sideways moves, drags, scrolling and palm contact.")
                        Divider()
                        Text("Finish with two deliberate slides to check detection.").foregroundStyle(.secondary)
                    }
                }.frame(width:193,alignment:.leading).fixedSize(horizontal:false,vertical:true)
            }
            Divider()
            Text(lab.pointerStress ? "Volume changes are off. A vertical movement after a hold can steady the pointer. Lift to release. Clicks and drags stay live. Step summaries stay on this Mac." : "Observation only. No volume changes or pointer filtering. Clicks and drags stay live. Only local summaries are saved.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            HStack {
                if running {
                    Button("Stop"){lab.stop("Stopped by you")}
                    Spacer()
                    Button("Skip this step"){lab.skipStress()}.disabled(lab.isSettling)
                } else {
                    if !lab.waitingForAccess {
                        if lab.probeTrial {
                            Button("Activation test"){lab.activationMode=true}.buttonStyle(.link).disabled(!lab.canStart).foregroundStyle(.secondary)
                            Spacer()
                            Button("Other tests"){lab.probeMode=false;started=false}.buttonStyle(.link).disabled(!lab.canStart)
                        } else {
                        if lab.fastTrial {
                            Button("Full run"){lab.probeMode=false;lab.fastOnly=false;lab.comparisonMode=false;started=false}.buttonStyle(.link).disabled(!lab.canStart)
                        } else if lab.holdTrial {
                            Button("Speed test"){lab.comparisonMode=false;started=false}.buttonStyle(.link).disabled(!lab.canStart)
                        } else {
                        Button("Compare holds"){lab.comparisonMode=true;lab.speedMode=true;lab.stabilizeStress=true;started=false}.buttonStyle(.link).disabled(!lab.canStart)
                        Button(lab.speedTrial ? "20-step test":"Speed test"){lab.speedMode = !lab.speedTrial;lab.stabilizeStress=true;started=false}.buttonStyle(.link).disabled(!lab.canStart)
                        }
                        if lab.holdTrial || lab.fastTrial {Button("Edge detection"){lab.fastOnly=false;lab.probeMode=true;started=false}.buttonStyle(.link).disabled(!lab.canStart)}
                        Button("Everyday test"){lab.stressMode=false}.buttonStyle(.link).disabled(!lab.canStart)
                        Spacer()
                        Toggle("Pointer stabilization",isOn:$lab.stabilizeStress)
                            .disabled(!lab.canStart || lab.speedTrial).onChange(of:lab.stabilizeStress){started=false}
                        }
                    }
                }
            }.frame(height:30)
        }.padding(24).frame(width:600)
    }
}
