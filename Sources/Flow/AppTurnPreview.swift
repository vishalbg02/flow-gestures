import SwiftUI
import FlowCore

struct AppTurnPreview: View {
    @EnvironmentObject private var m: Workspace
    @Environment(\.accessibilityReduceMotion) private var reduced
    let edge: Trigger
    @Binding var visible: Bool
    @State private var up = true

    var body: some View {
        let rows = TurnPreview.simulate(m.config,edge:edge,up:up,pinned:m.pinned,paused:m.paused)
        HStack {
            Button("Back to practice",systemImage:"chevron.left") { visible = false }.buttonStyle(.quietSmall)
            Spacer()
            Label("Preview only",systemImage:"checkmark.shield").foregroundStyle(.soft)
        }
        VStack(alignment:.leading,spacing:8) {
            Text("What each app would do").font(Ink.title(23))
            Text("Try a sample turn on the \(edge.rawValue.lowercased()). Nothing opens or changes.").foregroundStyle(.soft)
        }
        CutTabs("Turn direction",[(true,"Turn up ↑"),(false,"Turn down ↓")],selection:$up)
        if let pinned = m.config.profiles.first(where:{ $0.id == m.pinned }) {
            Label("\(pinned.name) is pinned. Excluded apps still stay off.",systemImage:"pin.fill")
        }
        Card {
            ForEach(rows) { row in
                if row.id != rows.first?.id { PaperLine() }
                HStack(spacing:14) {
                    icon(row)
                    VStack(alignment:.leading,spacing:4) {
                        Text(row.name).font(.headline)
                        Text(row.note).foregroundStyle(.soft).font(.callout)
                    }.frame(maxWidth:.infinity,alignment:.leading)
                    VStack(alignment:.trailing,spacing:4) {
                        Text(title(row)).font(.headline).foregroundStyle(row.proposal == nil ? PaperInk.soft:.ink)
                        Text(detail(row)).foregroundStyle(.soft).font(.callout)
                            .multilineTextAlignment(.trailing).fixedSize(horizontal:false,vertical:true)
                    }.frame(maxWidth:.infinity,alignment:.trailing)
                }.padding(.vertical,5)
            }
        }.animation(reduced || m.reduce ? nil : .easeInOut(duration:0.18),value:up)
        Text("This simulates your saved rules with sound and media available. Live gestures stay off. Quick Tools always waits for a choice.")
            .font(.callout).foregroundStyle(.soft).fixedSize(horizontal:false,vertical:true)
    }
    @ViewBuilder private func icon(_ row:TurnPreview) -> some View {
        if row.id != "*", let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier:row.id) {
            Image(nsImage:NSWorkspace.shared.icon(forFile:url.path)).resizable().frame(width:36,height:36)
        } else {
            Image(systemName:row.id == "*" ? "square.3.layers.3d":"app")
                .font(.title2).foregroundStyle(.ink).frame(width:36,height:36)
                .background(.primary.opacity(0.07),in:Cut(radius:8))
        }
    }
    private func title(_ row:TurnPreview) -> String {
        switch row.proposal {
        case .brightness(let d): return d > 0 ? "Brighter" : "Dimmer"
        case .volume(let d): return d > 0 ? "Volume up" : "Volume down"
        case .tools: return "Quick Tools"
        case .media(let command): return command.title
        case .mute: return "Mute"
        case let effect?: return effect.title
        case nil: return "No action"
        }
    }
    private func detail(_ row:TurnPreview) -> String {
        switch row.proposal {
        case .tools(let rule): return rule.tools.map(\.title).joined(separator:"  ·  ")
        case .volume: return "Requires Sound"
        case .brightness: return "Display brightness"
        case .media: return "System player"
        case .keys, .window, .desktop: return "Needs permission in System Settings"
        case .shortcut: return "Asks before its first run"
        default: return ""
        }
    }
}
