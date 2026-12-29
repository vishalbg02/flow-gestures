import SwiftUI
import FlowCore

struct WorkflowPreviewPanel: View {
    @State private var clock: WorkflowPreviewClock
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    let profiles: [Profile]

    init(clock:WorkflowPreviewClock,profiles:[Profile]) {
        _clock = State(initialValue:clock)
        self.profiles = profiles
    }

    private func name(_ event: WorkflowPreviewClock.Event) -> String {
        profiles.first { $0.id == event.result.step.app }?.name ?? event.result.step.app
    }
    private var title: String {
        switch clock.phase {
        case .ready: "Ready to preview"
        case .playing: "Playing preview"
        case .paused: "Paused"
        case .finished: "Preview complete"
        case .cancelled: "Preview stopped"
        }
    }

    var body: some View {
        VStack(alignment:.leading,spacing:14) {
            HStack {
                Text("Workflow timing").font(Ink.title(20)).accessibilityAddTraits(.isHeader)
                Spacer()
                Button("Close") { clock.cancel(); dismiss() }.buttonStyle(.quiet).keyboardShortcut(.cancelAction)
            }
            Text("Preview only. Play follows the delays. Step skips the wait and shows one result. No system actions run.")
                .fixedSize(horizontal:false,vertical:true).foregroundStyle(.soft)
            VStack(alignment:.leading,spacing:10) {
                HStack {
                    Text(title).font(.headline)
                    Spacer()
                    Text("\(clock.elapsed) / \(clock.duration) s   ·   \(clock.history.count) of \(clock.count)").monospacedDigit()
                }
                if let event = clock.next {
                    Text("Next   ·   \(name(event))   ·   \(event.result.step.trigger.rawValue)   ·   in \(event.time-clock.elapsed) s")
                        .lineLimit(2).fontWeight(.medium)
                } else {
                    Text("Close to return to your steps or reset to try again.").fontWeight(.medium)
                }
            }.padding(16).padding(.trailing,26).foregroundStyle(.white)
                .background(Ink.action,in:Cut(radius:12))
            HStack {
                Picker("Rounds",selection:Binding(get:{ clock.rounds },set:{ clock.setRounds($0) })) {
                    ForEach(1...WorkflowPreviewClock.repeatLimit,id:\.self) { Text("\($0)").tag($0) }
                }.fixedSize().paperMenu().disabled(clock.phase != .ready)
                Spacer()
                if clock.phase == .cancelled || clock.phase == .finished {
                    Button("Reset") { clock.reset() }.buttonStyle(.quiet)
                } else {
                    if clock.phase != .ready { Button("Stop") { clock.cancel() }.buttonStyle(.quiet) }
                    if clock.phase == .playing {
                        Button("Pause") { clock.pause() }.buttonStyle(PrimaryButton())
                    } else {
                        Button("Step") { clock.step() }.buttonStyle(.quiet)
                        Button(clock.phase == .paused ? "Resume":"Play preview") { clock.play() }
                            .buttonStyle(PrimaryButton())
                    }
                }
            }
            PaperLine()
            Text("Preview history").font(Ink.title(14))
            if clock.history.isEmpty {
                Text("Results appear here, newest first. Closing this preview clears the history.")
                    .foregroundStyle(.soft).fixedSize(horizontal:false,vertical:true)
                Spacer()
            } else {
                ScrollView {
                    LazyVStack(alignment:.leading,spacing:10) {
                        ForEach(clock.history.reversed()) { event in
                            row(event)
                            PaperLine()
                        }
                    }
                }
            }
        }
        .padding(22).frame(width:535,height:484).background(FlowCanvas())
        .task(id:clock.timerID) {
            guard let token = clock.timerID else { return }
            while !Task.isCancelled && token == clock.timerID {
                do { try await Task.sleep(for:.seconds(1)) } catch { return }
                guard !Task.isCancelled else { return }
                clock.tick(token)
            }
        }
        .onChange(of:phase) { _,next in if next != .active { clock.pause() } }
        .onDisappear { clock.cancel() }
    }

    private func row(_ event:WorkflowPreviewClock.Event) -> some View {
        let result = event.result
        return VStack(alignment:.leading,spacing:5) {
            HStack {
                Text("Round \(event.round)   ·   Step \(event.number)   ·   \(event.time) s")
                    .monospacedDigit().foregroundStyle(.soft)
                Spacer()
                Text(event.status).font(.callout.bold()).foregroundStyle(event.status == "Preview" ? PaperInk.ink:.warning)
            }
            Label(name(event)+"  ·  "+result.step.trigger.rawValue+"  →  "+result.match.title,
                  systemImage:result.match.action.icon).font(.headline)
            Text(result.match.reason).foregroundStyle(.soft)
            if let skipped = result.skipped { Text(skipped).foregroundStyle(.soft) }
            ForEach(result.warnings.indices,id:\.self) { i in
                Label(result.warnings[i],systemImage:"info.circle").foregroundStyle(.soft)
            }
        }.fixedSize(horizontal:false,vertical:true)
    }
}
