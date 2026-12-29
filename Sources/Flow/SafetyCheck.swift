import SwiftUI
import FlowCore

struct SafetyCheck: View {
    @EnvironmentObject var m: Workspace
    var body: some View {
        let rows = ActivationReview.compare(m.config,edge:m.edge,app:m.selected)
        if let current = rows.first {
            Card {
                Label("Automatic comparison",systemImage:"checkmark.shield").font(.title3.bold())
                Text("\(m.profile.name) • \(m.edge.rawValue) • Simulated slides and six pointing or contact examples. No system actions.").font(.callout).foregroundStyle(.soft).fixedSize(horizontal:false,vertical:true)
                ForEach(rows) { row in
                    PaperLine()
                    HStack(alignment:.center,spacing:12) {
                        VStack(alignment:.leading,spacing:5) {
                            Text(row.tuning.caption + (row.current ? "  •  Current" : "")).font(.headline)
                            Text("\(row.intended)/2 slides · \(row.conflicts.count)/6 unintended matches")
                                .font(.callout).monospacedDigit()
                            if !row.conflicts.isEmpty {
                                Text(row.conflicts.joined(separator:" · ")).font(.callout).foregroundStyle(.soft).fixedSize(horizontal:false,vertical:true)
                            }
                        }
                        Spacer()
                        if row.current {
                            Image(systemName:row.conflicts.isEmpty ? "checkmark.circle" : "exclamationmark.triangle.fill")
                                .foregroundStyle(row.conflicts.isEmpty ? PaperInk.ink : .warning)
                        } else {
                            Button("Review") {
                                var candidate = m.config
                                candidate.update(m.edge,app:m.selected,tuning:row.tuning)
                                m.editorTab = 3; m.draft = candidate
                            }.buttonStyle(.quietSmall).disabled(row.intended != 2)
                            .accessibilityLabel("Review " + row.tuning.caption)
                        }
                    }
                }
                PaperLine()
                if m.edge.vertical {
                    Text("For an inward turn, move about 1–2 cm toward the center, then slide up or down without lifting. Straight pointing skips the turn.").fixedSize(horizontal:false,vertical:true)
                }
                if !m.edge.vertical {
                    Text(m.edge == .bottom ? "Center turn uses no key. Start at the very bottom center, move up slightly and slide across a fifth of the pad. For a keyed turn, hold the indicated key and move up about 1–2 cm first." : "Hold the indicated key before touching the middle of the edge. Move down about 1–2 cm, then slide left or right without lifting.")
                        .fixedSize(horizontal:false,vertical:true)
                }
                Text("Each method gets its own intended motion. The extra control tests pointing just after a key press. Review opens a draft. Your settings stay unchanged until you save.").foregroundStyle(.soft).font(.callout).fixedSize(horizontal:false,vertical:true)
                DisclosureGroup("Why? • Current method") {
                    ForEach(current.trials) { result in
                        reason(result.id,result)
                    }
                    reason("Point with a fresh key",current.recentPoint)
                }
            }
        }
    }
    private func reason(_ title:String,_ row:Rehearsal) -> some View {
        HStack {
            Text(title).frame(width:145,alignment:.leading)
            Text(row.explanation).foregroundStyle(.soft).fixedSize(horizontal:false,vertical:true)
            Spacer()
            Text(row.action?.rawValue ?? "Blocked")
        }.font(.callout).padding(.vertical,4)
    }
}
