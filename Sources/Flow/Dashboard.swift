import SwiftUI
import FlowCore

extension Color {
    static let flow = Color(red:0.15,green:0.52,blue:0.98)
    static let panel = Color(nsColor:.controlBackgroundColor)
}
struct Card<Content:View>: View {
    @ViewBuilder var content: () -> Content
    var body: some View {
        VStack(alignment:.leading,spacing:13,content:content)
            .padding(18).frame(maxWidth:.infinity,alignment:.leading)
            .background(.primary.opacity(0.035),in:RoundedRectangle(cornerRadius:16))
            .overlay(RoundedRectangle(cornerRadius:16).stroke(Color.primary.opacity(0.09)))
    }
}
struct DraftBox: Identifiable { let id = 1; var value: Config }
struct Heading: View {
    let title: String
    let subtitle: String
    init(_ title: String,_ subtitle: String) { self.title = title; self.subtitle = subtitle }
    var body: some View {
        VStack(alignment:.leading,spacing:5) {
            Text(title).font(.system(size:26,weight:.bold))
            Text(subtitle).font(.body).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
        }
    }
}

struct ProfilePicker: View {
    @EnvironmentObject var m: Workspace
    var body: some View {
        Picker("Preview profile",selection:$m.selected) {
            ForEach(m.config.profiles) { Text($0.name).tag($0.id) }
        }.labelsHidden().frame(maxWidth:176)
    }
}

struct PickerPanel: View {
    @EnvironmentObject var m: Workspace
    @Environment(\.dismissWindow) var dismiss
    @State private var selection: Int?
    @FocusState private var keyFocus: Bool
    private var tools: [Tool] { m.picker?.tools ?? [] }

    private func move(_ forward:Bool) {
        selection = ToolSelection.next(selection,forward:forward,available:tools.map { m.target($0) != nil })
    }
    private func choose() {
        if let selection, tools.indices.contains(selection) { m.open(tools[selection]) }
    }

    var body: some View {
        VStack(alignment:.leading,spacing:14) {
            HStack(spacing:10) {
                Image(nsImage:Brand.logo).resizable().scaledToFit().frame(width:30)
                Text("Quick Tools").font(.title2.bold())
            }
            Text(m.context + "   ·   " + (m.picker?.reason ?? "Inactive")).foregroundStyle(.secondary)
                .lineLimit(2)
            if let review = m.toolReview {
                ToolReviewPanel(review:review)
            } else {
                choices
            }
        }.padding(22).frame(width:390)
        .animation(m.reduce || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? nil:.easeOut(duration:0.16),value:selection)
        .onChange(of:m.picker) { _,value in
            selection = nil
            if value == nil { dismiss(id:"picker") }
        }
        .onDisappear { m.picker = nil }
    }

    private var choices: some View {
        let targets = tools.map { m.target($0) }
        let available = targets.indices.filter { targets[$0] != nil }
        return VStack(alignment:.leading,spacing:12) {
            if available.isEmpty {
                Text("No tools are available. Choose Edit under Quick Tools in Controls to replace them.")
                    .foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            } else {
                HStack {
                    Image(systemName:"hand.draw")
                    Text("Slide across this pad or use ↑ ↓, then press Return.")
                        .font(.callout).fixedSize(horizontal:false,vertical:true)
                }
                .frame(maxWidth:.infinity,minHeight:55).padding(.horizontal,10)
                .background(Color.flow.opacity(0.13),in:RoundedRectangle(cornerRadius:14))
                .gesture(DragGesture(minimumDistance:14).onChanged { value in
                    keyFocus = true
                    let slot = min(available.count-1,max(0,Int(value.location.x/346 * CGFloat(available.count))))
                    selection = available[slot]
                })
            }
            ForEach(Array(tools.enumerated()),id:\.element.id) { index,tool in
                let url = targets[index]
                let review = tool.shortcutName != nil || tool.url != nil
                Button { m.open(tool) } label: {
                    HStack {
                        ToolIcon(item:tool,size:28)
                        VStack(alignment:.leading,spacing:2) {
                            Text(tool.title).lineLimit(1)
                            Text(ToolSelection.destination(tool,resolved:url)).font(.caption)
                                .foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                        }
                        Spacer()
                        Image(systemName:url == nil ? "exclamationmark.circle" : review ? "chevron.right" : "arrow.up.right")
                    }.padding(6).contentShape(Rectangle())
                }.controlSize(.large).disabled(url == nil).help(tool.target)
                .overlay(RoundedRectangle(cornerRadius:11).stroke(Color.flow,lineWidth:selection == index ? 2:0).allowsHitTesting(false))
            }
            Button("Cancel") { m.picker = nil }.keyboardShortcut(.cancelAction)
        }.focusable().focused($keyFocus).focusEffectDisabled()
        .onAppear { selection = nil; keyFocus = true }
        .onKeyPress(keys:[.upArrow,.leftArrow]) { _ in move(false); return .handled }
        .onKeyPress(keys:[.downArrow,.rightArrow]) { _ in move(true); return .handled }
        .onKeyPress(keys:[.return],phases:.down) { _ in choose(); return .handled }
    }
}
