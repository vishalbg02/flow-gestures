import SwiftUI
import FlowCore

/// A review belongs to one selection. An old button cannot approve a later request.
struct ToolReview: Equatable {
    let id = UUID()
    let item: Tool
    let destination: URL
    let origin: String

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
        Label(review.isShortcut ? "Review Apple Shortcut" : "Review link",
              systemImage:review.isShortcut ? "square.stack.3d.up.fill":"globe").font(.headline)
        if !review.isShortcut {
            Text(review.item.title).font(.headline).fixedSize(horizontal:false,vertical:true)
        }
        ScrollView {
            Text(verbatim:review.detail).textSelection(.enabled)
                .fixedSize(horizontal:false,vertical:true)
                .frame(maxWidth:.infinity,alignment:.leading).padding(12)
        }.frame(height:115)
            .background(Color.flow.opacity(0.09),in:RoundedRectangle(cornerRadius:12))
        Text(review.isShortcut
             ? "This can run actions on your Mac. Continue only if you reviewed this shortcut in the Shortcuts app."
             : "Check the full address above before opening it in your browser.")
            .foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
        HStack {
            Button("Back") { m.toolReview = nil }
            Spacer()
            Button("Cancel") { m.picker = nil }.keyboardShortcut(.cancelAction)
            Button(review.action + "  ⌘↩") { m.confirmTool(review) }
                .buttonStyle(.borderedProminent).keyboardShortcut(.return,modifiers:.command)
                .accessibilityLabel(review.action)
        }
    }
}
