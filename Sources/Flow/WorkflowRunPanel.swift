import SwiftUI
import FlowCore

struct WorkflowRunPanel: View {
    @EnvironmentObject private var m: Workspace
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var run: WorkflowRun

    init(_ run:WorkflowRun) { _run = State(initialValue:run) }

    private var context: WorkflowRun.Context {
        .init(app:m.front,config:m.config,pinned:m.pinned,
              allowed:NSApp.isActive && !m.live && m.acceptsBackgroundGestures && !m.needsRecovery)
    }

    var body: some View {
        VStack(alignment:.leading,spacing:14) {
            HStack(spacing:12) {
                FlowMark().frame(width:34,height:30)
                Text("Run Quick Tools").font(Ink.title(19)).accessibilityAddTraits(.isHeader)
                Spacer()
                Button(run.current == nil ? "Done":"Stop") { run.stop(); dismiss() }
                    .buttonStyle(.quiet).keyboardShortcut(.cancelAction)
            }
            Text("Choose and approve each tool. Stopping leaves any apps you’ve opened in place.")
                .foregroundStyle(Color.soft).fixedSize(horizontal:false,vertical:true)
            if let step = run.current {
                header(step)
                if run.paused {
                    Label("Paused. Resume when you’re ready to choose the next tool.",systemImage:"pause.circle")
                    Button("Resume") { run.resume() }.buttonStyle(PrimaryButton())
                } else if let pending = run.pending {
                    approval(pending)
                } else {
                    choices
                }
            } else {
                HStack(spacing:12) {
                    InkIcon(symbol:"checkmark",size:40)
                    VStack(alignment:.leading,spacing:3) {
                        Text("Run complete").font(.title3.bold())
                        Text("\(run.sent) requests sent   ·   \(run.index-run.sent) skipped").foregroundStyle(Color.soft)
                    }
                }.padding(15).frame(maxWidth:.infinity,alignment:.leading).background(FlowSurface())
            }
            Spacer(minLength:0)
        }
        .padding(20).frame(width:535,height:500).background(FlowCanvas())
        .onChange(of:phase) { _,value in if value != .active { run.pause() } }
        .onChange(of:m.picker) { _,value in if value != nil { run.pause() } }
        .onDisappear { run.stop() }
    }

    private func header(_ step:WorkflowStep) -> some View {
        let profile = run.config.profiles.first { $0.id == step.app }
        let pinned = run.config.profiles.first { $0.id == run.pinned }
        return VStack(alignment:.leading,spacing:7) {
            HStack {
                Text(profile?.name ?? step.app).font(.system(size:15,weight:.bold)).lineLimit(1)
                Spacer()
                Text("\(run.index+1) of \(run.steps.count)").font(.system(size:13,weight:.bold)).monospacedDigit()
            }
            Text(step.trigger.rawValue + (pinned.map { "   ·   Pinned to " + $0.name } ?? ""))
                .foregroundStyle(Ink.accent(scheme)).lineLimit(2)
            Group {
                if let review = run.pending {
                    Text("Review for   ·   " + review.origin).lineLimit(1).truncationMode(.middle)
                } else {
                    Text("Current app   ·   " + m.frontName).lineLimit(1)
                }
            }.foregroundStyle(Color.soft)
            RibbonLevel(value:Double(run.index+1)/Double(max(1,run.steps.count)),still:m.reduce || reduced).frame(height:14).padding(.top,3)
        }.padding(14).background(FlowSurface())
    }

    @ViewBuilder private var choices: some View {
        if let problem = run.block(context) {
            Label(problem,systemImage:"info.circle").fixedSize(horizontal:false,vertical:true)
        } else {
            if let issue = run.issue {
                Label(issue,systemImage:"exclamationmark.triangle.fill").fontWeight(.semibold)
            }
            let tools = run.tools(context)
            if tools.isEmpty { Text("No tools in this profile. Skip to continue.") }
            ScrollView {
                VStack(spacing:2) {
                    ForEach(tools) { item in
                        let url = m.target(item)
                        Button { run.select(item,context:context,resolve:m.target) } label: {
                            HStack(spacing:11) {
                                ToolIcon(item:item,size:28)
                                VStack(alignment:.leading,spacing:2) {
                                    Text(item.title).font(.system(size:14,weight:.semibold)).lineLimit(1)
                                    Text(ToolSelection.destination(item,resolved:url))
                                        .font(.caption).foregroundStyle(Color.soft).lineLimit(1)
                                }
                                Spacer()
                                Text("Review").font(.system(size:13,weight:.semibold)).foregroundStyle(Ink.accent(scheme))
                                Image(systemName:"chevron.right").font(.system(size:11,weight:.bold)).foregroundStyle(Ink.accent(scheme))
                            }.frame(minHeight:46).contentShape(Rectangle())
                        }.buttonStyle(PaperRow(still:m.reduce)).disabled(url == nil)
                    }
                }.padding(5).background { if !tools.isEmpty { FlowSurface() } }
            }
        }
        HStack {
            Button("Pause") { run.pause() }.buttonStyle(.quiet)
            Spacer()
            Button("Skip step") { run.skip() }.buttonStyle(.quiet).help("Continue without opening a tool for this step.")
        }
    }

    @ViewBuilder private func approval(_ review:ToolReview) -> some View {
        let app = review.destination.isFileURL
        Text(review.isShortcut ? "Review Apple Shortcut" : review.item.title).font(.system(size:15,weight:.bold)).lineLimit(2)
        ReviewWell(text:app ? review.destination.path : review.detail,height:96)
        Text(review.isShortcut ? "This can run actions on your Mac. Check the shortcut in Shortcuts before approving." :
                "Check the full destination before opening.").foregroundStyle(Color.soft).fixedSize(horizontal:false,vertical:true)
        HStack {
            Button("Back") { run.back() }.buttonStyle(.quiet).help("Return to the step without opening this destination.")
            Spacer()
            Button(app ? "Open app":review.action) {
                run.confirm(review,context:context,resolve:m.target,open:m.openDestination)
            }.buttonStyle(PrimaryButton())
        }
    }
}
