import SwiftUI

struct EverydayView:View {
    @ObservedObject var lab:Session
    @State private var started=false
    private var result:Everyday {lab.normal}
    private var finished:Bool {started && !lab.running}
    private var time:String {
        let seconds=started ? lab.remaining:Everyday.duration
        return String(format:"%02d:%02d",seconds/60,seconds%60)
    }
    private var title:String {
        if lab.running {return lab.isSettling ? "Lift your fingers briefly":"Use your Mac normally"}
        if !started {return "Everyday trackpad test"}
        if lab.saveFailure {return "Report couldn’t be saved"}
        if !lab.everydayComplete {return "Test ended early"}
        if result.edge.slides>0 {return "Possible accidental slides"}
        return result.coverage ? "No slides detected":"Limited trackpad activity"
    }
    private var description:String {
        if finished {
            if lab.saveFailure {return "Capture is off. The numbers below may be all that’s available."}
            if !lab.everydayComplete {return lab.message+" · Capture is off. Partial results are saved."}
            return "Capture is off. Results were saved on this Mac. You can return to the chat."
        }
        if lab.running {
            return "Switch to your work or minimize this window. FLOW will finish automatically in the background. Return here after ten minutes."
        }
        return "Click Start once, then go back to your work. FLOW checks whether everyday movements look like right-edge slides."
    }
    private func stat(_ label:String,_ count:Int) -> some View {
        VStack(alignment:.leading,spacing:4) {
            Text(String(started ? count:0)).font(.system(size:24,weight:.semibold,design:.rounded)).monospacedDigit()
            Text(label).font(.callout).foregroundStyle(.secondary)
        }.frame(maxWidth:.infinity,alignment:.leading)
    }
    private func row(_ icon:String,_ text:String) -> some View {
        HStack(alignment:.top,spacing:12) {
            Image(systemName:icon).foregroundStyle(.blue).frame(width:20)
            Text(text).fixedSize(horizontal:false,vertical:true)
        }
    }
    var body:some View {
        VStack(alignment:.leading,spacing:18) {
            HStack {
                Label("FLOW   /   Trackpad Lab",systemImage:"hand.draw").font(.headline)
                Spacer()
                Text(time).font(.system(size:18,weight:.medium,design:.monospaced))
                if lab.running {
                    Button("Stop"){lab.stop("Stopped by you")}.controlSize(.large)
                } else {
                    Button(started ? "Start again":"Start") {started=true;lab.start()}
                        .controlSize(.large).buttonStyle(.borderedProminent).disabled(!lab.canStart)
                }
            }
            ProgressView(value:started ? lab.elapsed:0,total:Double(Everyday.duration))
            VStack(alignment:.leading,spacing:6) {
                Text(title).font(.system(size:25,weight:.semibold))
                Text(description).font(.system(size:14)).fixedSize(horizontal:false,vertical:true)
            }.frame(minHeight:78,alignment:.leading)
            VStack(alignment:.leading,spacing:13) {
                if finished {
                    row("checkmark.circle","\(result.backgroundEpisodes) touches started in the background. \(result.activeMinutes) of 10 minutes included trackpad contact.")
                    row("arrow.up.arrow.down","\(result.holds) holds reached the threshold. \(result.edge.up) upward and \(result.edge.down) downward slides would have triggered.")
                    row("info.circle",result.coverage ? "This is a sample of normal use. Intent cannot be verified automatically." : "Coverage is limited. The test looks for 100 touches, 50 in the background, 10 multi-finger touches, activity in 6 minutes and a natural edge start.")
                } else {
                    row("cursorarrow","Point, click, select text, drag and scroll with two fingers. Switch between your usual apps.")
                    row("hand.raised","Avoid deliberate edge slides. Use the built-in trackpad naturally throughout the ten minutes.")
                    row("moon","Keep the Mac awake and unlocked. Stop or close the window at any time to save a partial report.")
                }
            }.frame(minHeight:120,alignment:.leading)
            HStack {
                stat("Touches",result.episodes)
                stat("Multi-finger",result.multi)
                stat("Edge starts",result.edge.starts)
                stat("Possible slides",result.edge.slides)
            }.padding(14).background(Color.secondary.opacity(0.08),in:RoundedRectangle(cornerRadius:12))
            Divider()
            HStack(spacing:16) {
                Text("Observation only. No volume or pointer control. Contacts across the pad are processed in memory. Only local totals are saved. No keystrokes, app names or raw touches.")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                if !lab.running {
                    Button("Edge stress") {lab.stressMode=true}
                        .buttonStyle(.link).disabled(!lab.canStart)
                    Button("Guided slides") {lab.guided=true;lab.everyday=false}
                        .buttonStyle(.link).disabled(!lab.canStart)
                }
            }
        }.padding(25).frame(width:570)
    }
}
