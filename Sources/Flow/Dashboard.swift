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
            .background { FlowSurface() }
    }
}
struct DraftBox: Identifiable { let id = 1; var value: Config }
struct Heading: View {
    let title: String
    let subtitle: String
    init(_ title: String,_ subtitle: String) { self.title = title; self.subtitle = subtitle }
    var body: some View {
        VStack(alignment:.leading,spacing:5) {
            Text(title).font(.system(size:23,weight:.semibold)).tracking(-0.45).accessibilityAddTraits(.isHeader)
            Text(subtitle).font(.system(size:14)).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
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
    @Environment(\.appearsActive) private var active

    var body: some View {
        let session = m.pickerID
        VStack(alignment:.leading,spacing:12) {
            HStack(spacing:10) {
                Image(nsImage:Brand.logo).resizable().scaledToFit().frame(width:30).accessibilityHidden(true)
                Text("Quick Tools").font(.title2.bold())
                Spacer()
                FlowStrands().frame(width:94,height:34)
            }
            Text(m.context + "   ·   " + (m.picker?.reason ?? "Inactive")).foregroundStyle(.secondary)
                .lineLimit(2)
            if let review = m.toolReview {
                ToolReviewPanel(review:review)
            } else if let session, let tools = m.picker?.tools {
                PickerChoices(session:session,tools:tools).id(session)
            }
        }.padding(22).frame(width:390)
        .background {
            if let session, let point = m.pickerPoint {
                PickerPlacement(session:session,point:point).allowsHitTesting(false).accessibilityHidden(true)
            }
        }
        .onChange(of:m.pickerID,initial:true) { _,id in
            if id == nil { dismiss(id:"picker") }
        }
        .onChange(of:active) { _,focused in
            if !focused, let session { m.cancelPicker(session) }
        }
        .onDisappear { if let session { m.cancelPicker(session) } }
    }
}

private struct PickerRowStyle:ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    @State private var hover = false
    let selected:Bool
    let still:Bool
    func makeBody(configuration:Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius:11,style:.continuous)
        configuration.label.padding(.horizontal,5).frame(minHeight:43)
            .background(shape.fill(selected ? Color.flow.opacity(0.16) : Color.primary.opacity(hover && enabled ? 0.09:0.04)))
            .overlay(shape.strokeBorder(selected ? Color.flow:.clear,lineWidth:1.5))
            .opacity(enabled ? (configuration.isPressed ? 0.65:1):0.54)
            .onHover { hover = $0 }
            .animation(still ? nil:.easeOut(duration:0.12),value:hover)
    }
}

private struct PickerChoices: View {
    @EnvironmentObject private var m: Workspace
    @Environment(\.accessibilityReduceMotion) private var reduced
    let session: UUID
    let tools: [Tool]
    @State private var selection = FlowPadSelection()
    @FocusState private var keyFocus: Bool

    private func select(_ input:FlowPadSelection.Input, targets:[URL?]) {
        guard m.pickerID == session, m.toolReview == nil else { return }
        keyFocus = true
        selection.apply(input,available:targets.map { $0 != nil })
    }

    private func pad(_ targets:[URL?]) -> some View {
        VStack(spacing:7) {
            HStack {
                Label("Flow Pad",systemImage:"hand.draw").fontWeight(.semibold)
                Spacer()
                Text("Drag, scroll or use ↑ ↓").font(.callout)
            }
            HStack(spacing:0) {
                ForEach(tools.indices,id:\.self) { i in
                    let selected = selection.index == i
                    Text("\(i+1)").font(.body.bold().monospacedDigit())
                        .frame(maxWidth:.infinity,minHeight:28)
                        .foregroundStyle(selected ? Color.white:Color.primary)
                        .background(selected ? Color(rgb:0x0660cc):Color.primary.opacity(0.08),in:RoundedRectangle(cornerRadius:7))
                        .opacity(targets[i] == nil ? 0.32:1)
                        .padding(.horizontal,2)
                }
            }
            .accessibilityHidden(true)
        }
        .overlay { FlowPadSurface { select($0,targets:targets) }.accessibilityHidden(true) }
        .padding(12).foregroundStyle(.white).environment(\.colorScheme,.dark)
        .background(LinearGradient(colors:[Color(rgb:0x112540),Color(rgb:0x10416b)],
                                   startPoint:.leading,endPoint:.trailing),in:RoundedRectangle(cornerRadius:14))
    }

    var body: some View {
        let targets = tools.map { m.target($0) }
        let empty = targets.allSatisfy { $0 == nil }
        VStack(alignment:.leading,spacing:10) {
            if empty {
                Text("No tools are available. Choose Edit under Quick Tools in Controls to replace them.")
                    .foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            } else {
                pad(targets)
            }
            ForEach(Array(tools.enumerated()),id:\.element.id) { index,tool in
                let url = targets[index]
                let review = tool.shortcutName != nil || tool.url != nil
                let selected = selection.index == index
                Button { m.choosePicker(tool,session:session) } label: {
                    HStack {
                        Text("\(index+1)").font(.callout.bold().monospacedDigit()).foregroundStyle(.secondary)
                        ToolIcon(item:tool,size:28)
                        VStack(alignment:.leading,spacing:2) {
                            Text(tool.title).lineLimit(1)
                            Text(ToolSelection.destination(tool,resolved:url)).font(.caption)
                                .foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                        }
                        Spacer()
                        Image(systemName:url == nil ? "exclamationmark.circle" : review ? "chevron.right" : "arrow.up.right")
                    }.padding(6).contentShape(Rectangle())
                }.buttonStyle(PickerRowStyle(selected:selected,still:m.reduce || reduced))
                .disabled(url == nil).help(tool.target)
                .accessibilityLabel("\(index+1), " + tool.title)
                .accessibilityValue(ToolSelection.destination(tool,resolved:url))
                .accessibilityAddTraits(selected ? .isSelected : [])

            }
            HStack {
                Button("Cancel") { m.cancelPicker(session) }.keyboardShortcut(.cancelAction)
                Spacer()
                if !empty {
                    if let index = selection.confirmedIndex {
                        let tool = tools[index]
                        Text(tool.url != nil || tool.shortcutName != nil ? "Return to review" : "Return to open")
                            .fontWeight(.semibold)
                    } else {
                        Text("Press 1–\(tools.count) to select").foregroundStyle(.secondary)
                    }
                }
            }
        }.focusable().focused($keyFocus).focusEffectDisabled()
        .onAppear { keyFocus = true }
        .animation(m.reduce || reduced ? nil:.easeOut(duration:0.15),value:selection.index)
        .onKeyPress(phases:.down) { press in
            if let input = FlowPadSelection.key(press.key,modifiers:press.modifiers) {
                select(input,targets:targets)
                return .handled
            }
            guard press.key == .return, press.modifiers.isDisjoint(with:[.control,.shift,.option,.command]) else { return .ignored }
            if let index = selection.confirmedIndex { m.choosePicker(tools[index],session:session) }
            return .handled
        }
    }
}
