import SwiftUI
import FlowCore

struct EverydayMenu:View {
    @ObservedObject var session:EverydaySession
    var body:some View {
        HStack {
            Label(session.running ? session.remaining + " left" : (session.report == nil ? "Open FLOW for the test" : "Results ready in FLOW"),systemImage:"timer")
                .font(.headline).monospacedDigit()
            Spacer()
            if session.running { Button("Stop test") { session.stop() }.buttonStyle(.quietSmall) }
        }.padding(.vertical,10)
    }
}

struct EverydayView:View {
    @ObservedObject var session:EverydaySession
    @EnvironmentObject private var m:Workspace
    @Environment(\.dismiss) private var dismiss

    var body:some View {
        VStack(alignment:.leading,spacing:16) {
            HStack {
                Text("Everyday use").font(Ink.title(20)).accessibilityAddTraits(.isHeader)
                Spacer()
                Label("Actions off",systemImage:"lock.shield").foregroundStyle(.soft)
            }
            if let report = session.report {
                EverydayResultView(report:report)
                Text(session.message).font(.callout).foregroundStyle(.soft)
            } else {
                VStack(alignment:.leading,spacing:12) {
                    Text(session.running ? "Time remaining" : "30-minute trackpad check")
                        .font(.headline).foregroundStyle(.ink)
                    if session.running {
                        Text(session.remaining).font(Ink.title(38)).monospacedDigit()
                        ProgressView(value:Double(session.seconds),total:Double(EverydayRun.duration)).tint(Ink.action)
                    } else {
                        Text("Use your Mac as usual.").font(Ink.title(22))
                    }
                    Text(session.running ? (session.connected ? "Switch to another app now. Only everyday trackpad use in other apps counts." : "Connecting to the trackpad…") :
                        "FLOW will check whether normal movements would trigger your saved gestures.")
                        .fixedSize(horizontal:false,vertical:true)
                }.padding(20).frame(maxWidth:.infinity,alignment:.leading)
                    .background(FlowSurface(radius:16))
                if session.running {
                    HStack(spacing:24) {
                        metric("Touches",session.counts.episodes)
                        metric("Active minutes",session.counts.activeMinutes)
                        metric("Possible triggers",session.counts.matches)
                    }
                }
                VStack(alignment:.leading,spacing:12) {
                    instruction("1.circle",session.running ? "Keep working in other apps. You can minimize FLOW." : "Click Start, then switch to another app.")
                    instruction("2.circle","Point, scroll, click and drag normally. Skip deliberate edge gestures.")
                    instruction("3.circle","Leave FLOW open. It stops automatically after 30 minutes. Come back here for your results.")
                }
                Text("No sound, display, media, pointer or tool actions. Only counts, timing and rule labels are saved locally. No app names, keystrokes or touch paths.")
                    .font(.callout).foregroundStyle(.soft).fixedSize(horizontal:false,vertical:true)
                if !session.running && !m.canStartEveryday {
                    Text("Close this panel and resume FLOW in Controls before starting.").foregroundStyle(.warning)
                }
            }
            PaperLine()
            HStack(spacing:14) {
                if session.running {
                    Text("Stop early to save partial counts.").font(.callout).foregroundStyle(.soft)
                    Spacer()
                    Button("Stop and save") { session.stop() }.buttonStyle(.quiet)
                } else {
                    Button("Close") { dismiss() }.buttonStyle(.quiet).keyboardShortcut(.cancelAction)
                    Spacer()
                    if session.report != nil {
                        Button("New test") { session.reset() }.buttonStyle(.quiet)
                    } else {
                        Button("Start",systemImage:"play.fill") { session.start(m) }
                            .buttonStyle(PrimaryButton()).disabled(!m.canStartEveryday)
                    }
                }
            }
        }
        .padding(24).frame(width:540).background(FlowCanvas())
        .interactiveDismissDisabled(session.running)
        .onDisappear { session.stop(.closed) }
    }

    private func metric(_ name:String,_ value:Int) -> some View {
        VStack(alignment:.leading) {
            Text(name).font(.callout).foregroundStyle(.soft)
            Text("\(value)").font(.title2.bold()).monospacedDigit()
        }
    }
    private func instruction(_ icon:String,_ text:String) -> some View {
        HStack(alignment:.top,spacing:10) {
            Image(systemName:icon).foregroundStyle(.ink).font(.title3)
            Text(text).fixedSize(horizontal:false,vertical:true)
        }
    }
}

struct EverydayResultView:View {
    let report:EverydayReport
    var body:some View {
        VStack(alignment:.leading,spacing:10) {
            Text(report.complete ? "Test complete" : "Test stopped").font(.title.bold())
            Text(report.summary).fixedSize(horizontal:false,vertical:true)
            let counts = report.counts
            let minutes = counts.activeMinutes == 1 ? "1 active minute" : "\(counts.activeMinutes) active minutes"
            Text("\(report.seconds / 60) min \(report.seconds % 60) s  ·  \(minutes)  ·  \(report.touchLabel)")
                .font(.callout).foregroundStyle(.soft)
            Text(report.coverage).font(.callout).fixedSize(horizontal:false,vertical:true)
            HStack { Text("Gesture"); Spacer(); Text("Starts").frame(width:68); Text("Matches").frame(width:68) }
                .font(.callout.bold())
            ForEach(Studio.edges + Studio.allTaps.filter { !Trigger.optional.contains($0) || counts.proposals[$0.rawValue] != nil }) { trigger in
                HStack {
                    Text(trigger.rawValue)
                    Spacer()
                    Text(trigger == .media ? "Shared" : String(counts.starts[trigger.rawValue,default:0])).frame(width:68)
                    Text(String(counts.proposals[trigger.rawValue,default:0])).frame(width:68)
                }.monospacedDigit()
            }
            let multi = counts.multi == 1 ? "1 multi-touch movement" : "\(counts.multi) multi-touch movements"
            let previews = counts.previews == 1 ? "1 level preview" : "\(counts.previews) level previews"
            Text("\(multi) · \(previews). Bottom taps share bottom starts. No actions ran.")
                .font(.callout).foregroundStyle(.soft).fixedSize(horizontal:false,vertical:true)
        }
    }
}
