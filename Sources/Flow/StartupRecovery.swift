import SwiftUI
import FlowCore

/// Local startup state stays separate from portable profiles and their one-step backup.
struct StartupJournal {
    enum State: String { case ready, starting, paused, interrupted }
    let file: URL

    func read() -> State {
        guard FileManager.default.fileExists(atPath:file.path) else { return .ready }
        guard let bytes = try? Data(contentsOf:file), bytes.count <= 32,
              let value = String(data:bytes,encoding:.utf8) else { return .interrupted }
        return State(rawValue:value) ?? .interrupted
    }

    func write(_ state:State) throws {
        try FileManager.default.createDirectory(at:file.deletingLastPathComponent(),withIntermediateDirectories:true)
        try Data(state.rawValue.utf8).write(to:file,options:.atomic)
    }

    func begin() throws -> State {
        let state = read()
        if state == .starting || state == .interrupted {
            // Never auto-retry the same settings on the recovery path.
            return .interrupted
        }
        try write(.starting)
        return state
    }
}

struct PausedRecoveryView: View {
    @EnvironmentObject var m: Workspace
    @State private var confirmRestore = false

    var body: some View {
        VStack(spacing:16) {
            Image(systemName:"pause.circle.fill").font(.system(size:44)).foregroundStyle(Color.flow)
            Text(m.needsRecovery ? "FLOW started paused" : "FLOW is paused").font(.title.bold())
            Text(m.needsRecovery
                 ? "Startup was interrupted or your settings couldn’t load. Try your saved settings or restore the previous copy."
                 : "Pause stays on after a restart. Resuming keeps live gestures and sound off.")
                .multilineTextAlignment(.center).foregroundStyle(.secondary)
                .fixedSize(horizontal:false,vertical:true)
            if !m.recoveryNote.isEmpty {
                Text(m.recoveryNote).multilineTextAlignment(.center)
                    .fixedSize(horizontal:false,vertical:true)
            }
            if confirmRestore {
                Text("Replace saved settings with the previous copy? FLOW will stay paused.")
                    .multilineTextAlignment(.center).fixedSize(horizontal:false,vertical:true)
                HStack {
                    Button("Cancel") { confirmRestore = false }
                    Button("Restore and stay paused") {
                        confirmRestore = false
                        m.restoreWhilePaused()
                    }.buttonStyle(PrimaryButton())
                }
            } else {
                Button(m.needsRecovery ? "Try saved settings" : "Resume FLOW") { m.togglePause() }
                    .buttonStyle(PrimaryButton())
                if m.canUndo {
                    Button("Restore previous settings") { confirmRestore = true }
                        .buttonStyle(.link).disabled(m.draft != nil)
                }
                if m.needsRecovery {
                    Button("Use defaults for this session") { m.resumeWithDefaults() }.buttonStyle(.link)
                }
            }
        }.frame(maxWidth:450).padding(24).frame(maxWidth:.infinity,maxHeight:.infinity)
    }
}
