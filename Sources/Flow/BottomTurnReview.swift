import SwiftUI
import FlowCore

extension Workspace {
    var canTryAuditDraft:Bool {
        page == .audit && !showingEveryday && pinned == nil && !paused && !live && !needsRecovery &&
            !runtime.running && !runtime.capturing && picker == nil && draft == nil
    }

    /// Use the exact comparison shown to the user. Opening review must never apply it.
    @discardableResult
    func reviewAuditDraft(_ proposal:GestureAudit.Proposal,from source:Config) -> Bool {
        guard canTryAuditDraft, config == source, proposal.draft.error == nil,
              let first = proposal.changed.first else { return false }
        selected = "*"
        edge = first
        editorTab = 3
        draft = proposal.draft
        return true
    }
}

struct BottomTurnReview:View {
    let proposal:GestureAudit.Proposal
    let current:Config
    let practice:() -> Void
    let review:() -> Void

    var body:some View {
        let mode = proposal.draft.tuning(for:.bottom,app:"*")
        Card {
            HStack {
                Label("Bottom edge only",systemImage:"arrow.turn.up.right").font(.headline)
                Spacer()
                Text("Experimental").foregroundStyle(.secondary).font(.callout)
            }
            Text("Start at the bottom center. Move up slightly, then slide right or left without a key.")
                .fixedSize(horizontal:false,vertical:true)
            if let key = mode.bottomTapKey, current.resolve(.media,app:"*").action != .off {
                Text(mode.tapMode.fresh ? "For a bottom double tap, press and hold \(key.rawValue) just before touching." : "Hold \(key.rawValue) through both taps.")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            }
            HStack(spacing:14) {
                Button("Try without a key",systemImage:"hand.draw",action:practice).buttonStyle(PrimaryButton())
                Button("Review bottom edge only",action:review).controlSize(.large)
            }
            Text("Practice sends no actions. Review shows which apps would change before you save.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
        }
    }
}
