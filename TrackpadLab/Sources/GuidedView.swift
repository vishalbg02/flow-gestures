import SwiftUI

struct LabView:View {
    @ObservedObject var lab:Session
    var body:some View {
        if lab.crossTrial {
            CrossView(lab:lab)
        } else if lab.activationTrial {
            ActivationView(lab:lab)
        } else if lab.stressMode {
            StressView(lab:lab)
        } else if lab.everyday {
            EverydayView(lab:lab)
        } else if lab.guided {
            Walkthrough(lab:lab)
        } else {
            VStack {
                ManualView(lab:lab)
                Button("Back to guided test") {lab.guided=true;lab.wantAudio=false}
                    .disabled(lab.running).padding(.bottom,12)
            }
        }
    }
}

struct Walkthrough:View {
    @ObservedObject var lab:Session
    @State private var started=false
    private var guide:Guide {lab.guide}
    private var active:Bool {lab.running}
    private var setup:Bool {lab.waitingForAccess}
    private var waiting:Bool {active && !lab.focusVerified}
    private var field:FieldTrial {lab.field}
    private var extra:Bool {lab.sleepingTest || (active && field.phase != .slides)}
    private var symbol:String {
        if setup {return "hand.raised.fill"}
        if waiting {return "macwindow"}
        if lab.sleepingTest {return field.woke ? "sun.max.fill":"moon.fill"}
        if active && field.phase == .ordinary {return "hand.draw.fill"}
        if active && field.phase == .mouse {return "computermouse.fill"}
        return active ? guide.symbol : (guide.done ? "checkmark.circle.fill":"hand.raised.fill")
    }
    private var tint:Color {
        if waiting || setup {return .orange}
        switch guide.stage {
        case .move,.done:return .green
        case .reset,.lift:return .orange
        default:return .blue
        }
    }
    private var title:String {
        if setup {return lab.message=="Access needed" ? "Allow pointer control" : "Pointer filter unavailable"}
        if waiting {return "Switching to \(lab.targetName)"}
        if lab.sleepingTest {return field.woke ? "Wake detected" : "Try a real sleep cycle"}
        if active && field.phase == .ordinary {return "Move around normally"}
        if active && field.phase == .mouse {return lab.mouseArmed ? "Move your mouse now" : "Have an external mouse?"}
        if active && guide.done {return "Checking output"}
        if active {return guide.instruction}
        if !started {return "Start when you’re ready"}
        return lab.message
    }
    private var text:String {
        if setup {return "The test is paused. Accessibility lets the lab keep the pointer still during a slide. Approve only if you’re comfortable."}
        if waiting {return "Lift all fingers. Let \(lab.targetName) take focus. Keep reading this window without clicking it."}
        if field.phase == .sleep {return "Capture is off. Choose Sleep from the Apple menu, then wake and unlock this Mac. Return here. Locking the screen alone won’t count."}
        if field.phase == .wake {return "Click Resume to test a fresh trackpad connection with one final down and up pair in Finder."}
        if active && field.phase == .ordinary {return "Point around naturally, cross the right edge and scroll with two fingers. Lift between movements. Avoid clicks and intentional edge slides."}
        if active && field.phase == .mouse {
            return lab.mouseArmed ? "Keep your fingertip still and move the separate mouse with your other hand. If the hold expires, lift and try again." : "Hold one finger still halfway up the right strip. When prompted, move a separate mouse. No mouse? Choose Skip mouse."
        }
        if active && guide.done {return "Lift your fingers while the lab checks the starting volume."}
        if active {return guide.hint}
        if !started {return "Click Start. Finder, Safari and TextEdit will take turns in front. Follow this window. No typing or switching apps needed."}
        if lab.saveFailure {return "Please share the counts below. The results could not be saved."}
        if lab.message=="Test not started" {return "No test ran. Click Start when you’re ready."}
        if lab.message.hasSuffix("could not take focus") {return "Close any open dialog and try again from a regular desktop. Only verified steps count."}
        if lab.message.contains("restore unverified") {return "Please check the volume manually. The lab stopped to avoid overriding a changed output."}
        if !lab.previousSummary.isEmpty {return lab.previousSummary+"\nWake run below. Results saved locally."}
        return "Results saved on this Mac. You can return to the chat."
    }
    @ViewBuilder private var details:some View {
        if setup {
            VStack(alignment:.leading,spacing:12) {
                if lab.message=="Access needed" {
                    Text("1   Open System Settings from the macOS prompt. Go to Privacy & Security → Device Control and Data Access or Accessibility.")
                    Text("2   Enable FLOW Trackpad Lab. If it already looks enabled, remove only the old FLOW entry with −, then add this app with +.")
                    Button("Show this app in Finder") {NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])}
                    Text("3   Return here. The lab retries for two minutes. If needed, click Retry or reopen the lab and click Start.")
                    Button("Retry"){lab.start()}
                } else {
                    Text("This device or session does not support the filter. No pointer movement will be blocked.")
                }
                Text("The lab only filters identified built-in trackpad movement during the prompted edge hold and slide. It never blocks clicks or keyboard input.")
                    .foregroundStyle(.secondary)
                Button("Test without stabilization"){lab.start(allowMeasurementOnly:true)}
            }.fixedSize(horizontal:false,vertical:true)
        } else if extra {
            VStack(alignment:.leading,spacing:14) {
                if lab.sleepingTest {
                    Label("Trackpad capture and pointer filter stopped",systemImage:"pause.circle")
                    Text("Audio  ·  \(lab.audioStatus)")
                    Text("\(field.falseSlides) unintended slides  ·  Mouse  \(field.mouseOutcome)")
                    Text("Your results are saved. If you can’t put the Mac to sleep now, you can finish without this check.").foregroundStyle(.secondary)
                    HStack {
                        if field.woke {Button("Resume"){lab.resumeAfterWake()}.buttonStyle(.borderedProminent).controlSize(.large)}
                        Button("Skip sleep check"){lab.skipSleep()}
                    }
                } else if field.phase == .ordinary {
                    Text("Keep moving until all three goals are met.").font(.headline)
                    ProgressView(value:min(20,field.ordinarySeconds),total:20)
                    Text("\(min(20,Int(field.ordinarySeconds))) / 20 seconds    ·    \(min(5,field.touches)) / 5 touches    ·    \(min(1,field.multiTouches)) / 1 multi-touch")
                    Text("The pointer moves freely. Volume stays unchanged. The lab counts unintended slide detections.").foregroundStyle(.secondary)
                } else {
                    HStack(spacing:22) {
                        Pad(lab:lab).frame(width:290,height:182)
                        VStack(alignment:.leading,spacing:12) {
                            Text("No clicks while moving. The pointer should move freely with the mouse.")
                            Button("Skip mouse"){lab.finishMouse()}.controlSize(.large)
                        }.frame(width:180)
                    }
                }
            }.frame(maxWidth:.infinity,alignment:.leading)
        } else {
            HStack(spacing:18) {
                Pad(lab:lab).frame(width:316,height:195)
                VStack(alignment:.leading,spacing:10) {
                    if active {
                        Label(lab.focusVerified ? "\(lab.targetName) verified":"Waiting for \(lab.targetName)",systemImage:"macwindow")
                            .fontWeight(.medium)
                        Text(lab.pointer.available ? "Filtered moves  \(lab.pointer.filtered)" : "Pointer moves freely")
                        Text("Audio  ·  \(lab.audioStatus)")
                        Divider()
                        Text("White target = start\nBlue dot = your finger").foregroundStyle(.secondary)
                        if guide.positive && guide.stage == .move {
                            ProgressView(value:guide.travelFraction)
                            Text("Slide slowly until full")
                        } else if guide.task == .cross && guide.stage == .move {
                            ProgressView(value:lab.crossProgress)
                            Text("Keep going until full")
                        } else {Text("Lift after each slide. No clicks needed.")}
                    } else if !started {
                        Text("Guided run · 3–5 min").font(.headline)
                        Text("Six slides, two controls and normal use. Mouse and sleep checks are optional.")
                        Divider()
                        Text("Touch the real pad at the white target. Hold lightly. Slide only when you see an arrow.")
                            .foregroundStyle(.secondary)
                    } else {
                        Text("\(guide.correct) of \(guide.results.count) steps matched").font(.headline)
                        Text("Background   \(guide.backgroundSteps) / \(guide.tasks.count)")
                        Text("Retries   \(guide.retries)")
                        Text("Volume checks   \(lab.verifiedWrites)")
                        if field.enoughInput {Text("Unintended slides   \(field.falseSlides)")}
                        Text("Max drift   \(Int(lab.drift.rounded())) pt")
                        Text("Filtered moves   \(lab.pointer.filtered)")
                        Text("Audio  ·  \(lab.audioStatus)")
                    }
                }.frame(width:190,alignment:.leading).fixedSize(horizontal:false,vertical:true)
            }
        }
    }
    var body:some View {
        VStack(alignment:.leading,spacing:16) {
            HStack {
                Text("Trackpad Lab").font(.title2.bold())
                Spacer()
                if setup {
                    Button("Cancel"){lab.cancelAccess()}
                } else if active {
                    Text(extra ? "\(field.foregroundName)  ·  \(lab.remaining)s" : "Step \(guide.index) of \(guide.tasks.count)    ·    \(lab.remaining)s")
                        .monospacedDigit().foregroundStyle(.secondary)
                    Button("Stop"){lab.stop("Test stopped")}.controlSize(.large)
                } else if !lab.sleepingTest {
                    Button(started ? "Start again":"Start") {
                        started=true;lab.start()
                    }.controlSize(.large).buttonStyle(.borderedProminent)
                }
            }
            ProgressView(value:Double(guide.results.count),total:Double(guide.tasks.count))
            HStack(spacing:20) {
                Image(systemName:symbol)
                    .font(.system(size:44,weight:.medium)).foregroundStyle(active || setup ? tint:Color.accentColor)
                    .frame(width:58).accessibilityHidden(true)
                VStack(alignment:.leading,spacing:6) {
                    Text(title).font(.system(size:24,weight:.semibold)).lineLimit(2)
                    Text(text).font(.system(size:14)).fixedSize(horizontal:false,vertical:true)
                }
            }.frame(minHeight:94,alignment:.leading)
            details.frame(minHeight:208)
            Divider()
            HStack(spacing:15) {
                Text("Volume follows your finger up to 4 points below the starting level, then returns. No unmuting. Pointer control may need approval. Only summaries stay on this Mac.")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                Spacer()
                if !active && !setup && !lab.sleepingTest {
                    Button("Everyday test"){lab.everyday=true}.buttonStyle(.link)
                    Button("Manual lab"){lab.guided=false}.buttonStyle(.link)
                }
            }
        }.padding(24).frame(width:576)
    }
}
