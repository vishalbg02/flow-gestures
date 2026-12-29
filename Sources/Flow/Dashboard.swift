import SwiftUI
import FlowCore

extension Color {
    static let flow = Color(rgb:0x1b3df5)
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
            Text(subtitle).font(.system(size:14)).foregroundStyle(Color.soft).fixedSize(horizontal:false,vertical:true)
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
        VStack(alignment:.leading,spacing:14) {
            HStack(spacing:12) {
                FlowMark().frame(width:34,height:30)
                VStack(alignment:.leading,spacing:3) {
                    Text("Quick Tools").font(Ink.title(19)).accessibilityAddTraits(.isHeader)
                    Text(m.context + "   ·   " + (m.picker?.reason ?? "Inactive")).font(.callout).foregroundStyle(Color.soft)
                        .lineLimit(2)
                }
            }
            if let review = m.toolReview {
                ToolReviewPanel(review:review)
            } else if let session, let tools = m.picker?.tools {
                PickerChoices(session:session,tools:tools).id(session)
            }
        }.padding(20).frame(width:390).background(FlowCanvas().ignoresSafeArea())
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

private struct PickerChoices: View {
    @EnvironmentObject private var m: Workspace
    @Environment(\.accessibilityReduceMotion) private var reduced
    let session: UUID
    let tools: [Tool]
    @State private var selection = FlowPadSelection()
    @FocusState private var keyFocus: Bool
    @Namespace private var space
    @Environment(\.colorScheme) private var scheme

    private func select(_ input:FlowPadSelection.Input, targets:[URL?]) {
        guard m.pickerID == session, m.toolReview == nil else { return }
        keyFocus = true
        selection.apply(input,available:targets.map { $0 != nil })
    }

    private func pad(_ targets:[URL?]) -> some View {
        VStack(spacing:9) {
            HStack {
                Label("Flow Pad",systemImage:"hand.draw.fill").font(.system(size:13,weight:.bold))
                Spacer()
                Text("Drag, scroll or use ↑ ↓").font(.callout).foregroundStyle(Color.soft)
            }
            // The numbers lie on one strip. The solid piece slides along it.
            HStack(spacing:0) {
                ForEach(tools.indices,id:\.self) { i in
                    let selected = selection.index == i
                    Text("\(i+1)").font(.system(size:15,weight:.heavy).monospacedDigit())
                        .frame(maxWidth:.infinity,minHeight:34)
                        .foregroundStyle(selected ? Color.white:Color.primary)
                        .background { if selected { Cut(radius:8).fill(Ink.action).matchedGeometryEffect(id:"slot",in:space) } }
                        .opacity(targets[i] == nil ? 0.32:1)
                }
            }.padding(3).background(Ink.card(scheme),in:Cut(radius:11)).accessibilityHidden(true)
        }
        .overlay { FlowPadSurface { select($0,targets:targets) }.accessibilityHidden(true) }
        .padding(12).background(Ink.raised(scheme),in:RoundedRectangle(cornerRadius:14,style:.continuous))
    }

    var body: some View {
        let targets = tools.map { m.target($0) }
        let empty = targets.allSatisfy { $0 == nil }
        VStack(alignment:.leading,spacing:10) {
            if empty {
                Text("No tools are available. Choose Edit under Quick Tools in Controls to replace them.")
                    .foregroundStyle(Color.soft).fixedSize(horizontal:false,vertical:true)
            } else {
                pad(targets)
            }
            VStack(spacing:2) {
                ForEach(Array(tools.enumerated()),id:\.element.id) { index,tool in
                    let url = targets[index]
                    let review = tool.shortcutName != nil || tool.url != nil
                    let selected = selection.index == index
                    Button { m.choosePicker(tool,session:session) } label: {
                        HStack(spacing:11) {
                            KeyCap("\(index+1)",selected:selected)
                            ToolIcon(item:tool,size:28)
                            VStack(alignment:.leading,spacing:2) {
                                Text(tool.title).font(.system(size:14,weight:.semibold)).lineLimit(1)
                                Text(ToolSelection.destination(tool,resolved:url)).font(.caption)
                                    .opacity(selected ? 0.9:0.72).lineLimit(1).truncationMode(.middle)
                            }
                            Spacer(minLength:4)
                            Image(systemName:url == nil ? "exclamationmark.circle" : review ? "chevron.right" : "arrow.up.right")
                                .font(.system(size:12,weight:.bold)).opacity(selected ? 1:0.72)
                        }.frame(minHeight:46).contentShape(Rectangle())
                    }.buttonStyle(PaperRow(selected:selected,still:m.reduce || reduced))
                    .disabled(url == nil).help(tool.target)
                    .accessibilityLabel("\(index+1), " + tool.title)
                    .accessibilityValue(ToolSelection.destination(tool,resolved:url))
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }.padding(5).background(FlowSurface(radius:14))
            HStack {
                Button("Cancel") { m.cancelPicker(session) }.buttonStyle(.quiet).keyboardShortcut(.cancelAction)
                Spacer()
                if !empty {
                    if let index = selection.confirmedIndex {
                        let tool = tools[index]
                        Text(tool.url != nil || tool.shortcutName != nil ? "Return to review" : "Return to open")
                            .fontWeight(.semibold)
                    } else {
                        Text("Press 1–\(tools.count) to select").foregroundStyle(Color.soft)
                    }
                }
            }
        }.focusable().focused($keyFocus).focusEffectDisabled()
        .onAppear { keyFocus = true }
        .animation(m.reduce || reduced ? nil:Ink.glide,value:selection.index)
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
