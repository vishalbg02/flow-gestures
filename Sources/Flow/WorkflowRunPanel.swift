import SwiftUI
import FlowCore

struct WorkflowRunPanel: View {
    @EnvironmentObject private var m: Workspace
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @State private var run: WorkflowRun

    init(_ run:WorkflowRun) { _run = State(initialValue:run) }

    private var context: WorkflowRun.Context {
        .init(app:m.front,config:m.config,pinned:m.pinned,
              allowed:NSApp.isActive && !m.live && m.acceptsBackgroundGestures && !m.needsRecovery)
    }

    var body: some View {
        VStack(alignment:.leading,spacing:15) {
            HStack {
                Text("Run Quick Tools").font(.title2.bold())
                Spacer()
                Button(run.current == nil ? "Done":"Stop") { run.stop(); dismiss() }
                    .keyboardShortcut(.cancelAction)
            }
            Text("Choose and approve each tool. Stopping leaves any apps you’ve opened in place.")
                .foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            if let step = run.current {
                header(step)
                if run.paused {
                    Label("Paused. Resume when you’re ready to choose the next tool.",systemImage:"pause.circle")
                    Button("Resume") { run.resume() }.buttonStyle(.borderedProminent)
                } else if let pending = run.pending {
                    approval(pending)
                } else {
                    choices
                }
            } else {
                Label("Run complete",systemImage:"checkmark.circle.fill").font(.title3.bold())
                Text("\(run.sent) requests sent   ·   \(run.index-run.sent) skipped")
            }
            Spacer(minLength:0)
        }
        .padding(22).frame(width:535,height:500)
        .onChange(of:phase) { _,value in if value != .active { run.pause() } }
        .onChange(of:m.picker) { _,value in if value != nil { run.pause() } }
        .onDisappear { run.stop() }
    }

    private func header(_ step:WorkflowStep) -> some View {
        let profile = run.config.profiles.first { $0.id == step.app }
        let pinned = run.config.profiles.first { $0.id == run.pinned }
        return VStack(alignment:.leading,spacing:8) {
            HStack {
                Text(profile?.name ?? step.app).font(.headline).lineLimit(1)
                Spacer()
                Text("\(run.index+1) of \(run.steps.count)").monospacedDigit()
            }
            Text(step.trigger.rawValue + (pinned.map { "   ·   Pinned to " + $0.name } ?? ""))
                .foregroundStyle(.cyan).lineLimit(2)
            if let review = run.pending {
                Text("Review for   ·   " + review.origin).lineLimit(1).truncationMode(.middle)
            } else {
                Text("Current app   ·   " + m.frontName).lineLimit(1)
            }
        }.padding(15).foregroundStyle(.white)
            .background(LinearGradient(colors:[Color(rgb:0x0b182d),Color(rgb:0x123959)],
                                       startPoint:.topLeading,endPoint:.bottomTrailing),in:RoundedRectangle(cornerRadius:16))
    }

    @ViewBuilder private var choices: some View {
        if let problem = run.block(context) {
            Label(problem,systemImage:"info.circle").fixedSize(horizontal:false,vertical:true)
        } else {
            if let issue = run.issue {
                Label(issue,systemImage:"exclamationmark.triangle").foregroundStyle(.orange)
            }
            let tools = run.tools(context)
            if tools.isEmpty { Text("No tools in this profile. Skip to continue.") }
            ScrollView {
                VStack(spacing:8) {
                    ForEach(tools) { item in
                        let url = m.target(item)
                        Button { run.select(item,context:context,resolve:m.target) } label: {
                            HStack {
                                VStack(alignment:.leading,spacing:3) {
                                    Text(item.title).lineLimit(1)
                                    Text(ToolSelection.destination(item,resolved:url))
                                        .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                }
                                Spacer()
                                Text("Review")
                                Image(systemName:"chevron.right")
                            }.padding(6).contentShape(Rectangle())
                        }.disabled(url == nil)
                    }
                }
            }
        }
        HStack {
            Button("Pause") { run.pause() }
            Spacer()
            Button("Skip step") { run.skip() }.help("Continue without opening a tool for this step.")
        }
    }

    @ViewBuilder private func approval(_ review:ToolReview) -> some View {
        let app = review.destination.isFileURL
        Text(review.isShortcut ? "Review Apple Shortcut" : review.item.title).font(.headline).lineLimit(2)
        ScrollView {
            Text(verbatim:app ? review.destination.path : review.detail)
                .textSelection(.enabled).fixedSize(horizontal:false,vertical:true)
                .frame(maxWidth:.infinity,alignment:.leading).padding(12)
        }.frame(height:105).background(Color.flow.opacity(0.09),in:RoundedRectangle(cornerRadius:12))
        Text(review.isShortcut ? "This can run actions on your Mac. Check the shortcut in Shortcuts before approving." :
                "Check the full destination before opening.").foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
        HStack {
            Button("Back") { run.back() }.help("Return to the step without opening this destination.")
            Spacer()
            Button(app ? "Open app":review.action) {
                run.confirm(review,context:context,resolve:m.target,open:m.openDestination)
            }.buttonStyle(.borderedProminent)
        }
    }
}
