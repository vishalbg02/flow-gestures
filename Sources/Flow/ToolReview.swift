import SwiftUI
import FlowCore

/// A review belongs to one selection. An old button cannot approve a later request.
struct ToolReview: Equatable {
    let id = UUID()
    let item: Tool
    let destination: URL
    let origin: String
    /// Asked for by a gesture. Approving once lets that gesture run it again.
    var direct = false

    var isShortcut: Bool { item.shortcutName != nil }
    var detail: String { item.shortcutName ?? destination.absoluteString }
    var action: String { isShortcut ? "Run Shortcut" : "Open link" }
}

enum ToolSelection {
    static func next(_ current:Int?, forward:Bool, available:[Bool]) -> Int? {
        guard !available.isEmpty else { return nil }
        let n = available.count
        let start = current.flatMap { available.indices.contains($0) ? $0 : nil } ?? (forward ? n-1 : 0)
        for offset in 1...n {
            let index = (start + n + (forward ? offset : -offset)) % n
            if available[index] { return index }
        }
        return nil
    }

    static func destination(_ item:Tool, resolved:URL?) -> String {
        guard let resolved else { return item.valid ? "App unavailable" : "Invalid destination" }
        if item.shortcutName != nil { return "Review Apple Shortcut" }
        if item.url != nil { return resolved.host ?? resolved.absoluteString }
        return resolved.lastPathComponent
    }
}

struct ToolReviewPanel: View {
    @EnvironmentObject var m: Workspace
    let review: ToolReview

    var body: some View {
        HStack(spacing:11) {
            InkIcon(symbol:review.isShortcut ? "square.stack.3d.up.fill":"globe",size:36)
            VStack(alignment:.leading,spacing:2) {
                Text(review.isShortcut ? "Review Apple Shortcut" : "Review link").font(.system(size:15,weight:.bold))
                if !review.isShortcut {
                    Text(review.item.title).font(.callout).foregroundStyle(Color.soft).fixedSize(horizontal:false,vertical:true)
                }
            }
        }.accessibilityElement(children:.combine)
        ReviewWell(text:review.detail)
        Text(review.isShortcut
             ? "This can run actions on your Mac. Continue only if you reviewed this shortcut in the Shortcuts app."
             : "Check the full address above before opening it in your browser.")
            .font(.callout).foregroundStyle(Color.soft).fixedSize(horizontal:false,vertical:true)
        HStack(spacing:8) {
            Button("Back") { m.toolReview = nil }.buttonStyle(.quiet)
            Spacer()
            Button("Cancel") { m.picker = nil }.buttonStyle(.quiet).keyboardShortcut(.cancelAction)
            Button(review.action + "  ⌘↩") { m.confirmTool(review) }
                .buttonStyle(PrimaryButton()).keyboardShortcut(.return,modifiers:.command)
                .accessibilityLabel(review.action)
        }
    }
}
