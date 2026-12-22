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
                Text("Workflow timing").font(.title2.bold())
                Spacer()
                Button("Close") { clock.cancel(); dismiss() }.keyboardShortcut(.cancelAction)
            }
            Text("Preview only. Play follows the delays. Step skips the wait and shows one result. No system actions run.")
                .fixedSize(horizontal:false,vertical:true).foregroundStyle(.secondary)
            VStack(alignment:.leading,spacing:10) {
                HStack {
                    Text(title).font(.headline)
                    Spacer()
                    Text("\(clock.elapsed) / \(clock.duration) s   ·   \(clock.history.count) of \(clock.count)").monospacedDigit()
                }
                if let event = clock.next {
                    Text("Next   ·   \(name(event))   ·   \(event.result.step.trigger.rawValue)   ·   in \(event.time-clock.elapsed) s")
                        .lineLimit(2).foregroundStyle(.cyan)
                } else {
                    Text("Close to return to your steps or reset to try again.").foregroundStyle(.cyan)
                }
            }.padding(16).foregroundStyle(.white)
                .background(LinearGradient(colors:[Color(rgb:0x0b182d),Color(rgb:0x123959)],
                                           startPoint:.topLeading,endPoint:.bottomTrailing),in:RoundedRectangle(cornerRadius:16))
            HStack {
                Picker("Rounds",selection:Binding(get:{ clock.rounds },set:{ clock.setRounds($0) })) {
                    ForEach(1...WorkflowPreviewClock.repeatLimit,id:\.self) { Text("\($0)").tag($0) }
                }.frame(width:126).disabled(clock.phase != .ready)
                Spacer()
                if clock.phase == .cancelled || clock.phase == .finished {
                    Button("Reset") { clock.reset() }
                } else {
                    if clock.phase != .ready { Button("Stop") { clock.cancel() } }
                    if clock.phase == .playing {
                        Button("Pause") { clock.pause() }.buttonStyle(.borderedProminent)
                    } else {
                        Button("Step") { clock.step() }
                        Button(clock.phase == .paused ? "Resume":"Play preview") { clock.play() }
                            .buttonStyle(.borderedProminent)
                    }
                }
            }.controlSize(.large)
            Divider()
            Text("Preview history").font(.headline)
            if clock.history.isEmpty {
                Text("Results appear here, newest first. Closing this preview clears the history.")
                    .foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                Spacer()
            } else {
                ScrollView {
                    LazyVStack(alignment:.leading,spacing:10) {
                        ForEach(clock.history.reversed()) { event in
                            row(event)
                            Divider()
                        }
                    }
                }
            }
        }
        .padding(22).frame(width:535,height:484)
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
                    .monospacedDigit().foregroundStyle(.secondary)
                Spacer()
                Text(event.status).font(.callout.bold()).foregroundStyle(event.status == "Preview" ? Color.flow:Color.orange)
            }
            Label(name(event)+"  ·  "+result.step.trigger.rawValue+"  →  "+result.match.action.rawValue,
                  systemImage:result.match.action.icon).font(.headline)
            Text(result.match.reason).foregroundStyle(.secondary)
            if let skipped = result.skipped { Text(skipped).foregroundStyle(.secondary) }
            ForEach(result.warnings.indices,id:\.self) { i in
                Label(result.warnings[i],systemImage:"info.circle").foregroundStyle(.secondary)
            }
        }.fixedSize(horizontal:false,vertical:true)
    }
}
