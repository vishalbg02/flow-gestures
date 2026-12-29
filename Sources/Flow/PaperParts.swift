import SwiftUI

extension Color {
    /// Supporting text. The system's secondary gray misses 4.5:1 on paper.
    static let soft = Color.primary.opacity(0.7)
}

/// A bare symbol that gains a paper square under the pointer.
struct PaperIconButton: ButtonStyle {
    var side: CGFloat = 30
    @Environment(\.isEnabled) private var enabled
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var hover = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.frame(width:side,height:side)
            .background(Ink.raised(scheme).opacity(configuration.isPressed || hover && enabled ? 1:0),in:RoundedRectangle(cornerRadius:8,style:.continuous))
            .overlay(RoundedRectangle(cornerRadius:8,style:.continuous).fill(.primary.opacity(configuration.isPressed ? 0.1:0)))
            .contentShape(Rectangle()).opacity(enabled ? 1:0.42)
            .onHover { hover = $0 }.animation(reduced ? nil:Ink.quick,value:hover)
    }
}

/// One line in a list. The chosen line is a solid piece with white text.
struct PaperRow: ButtonStyle {
    var selected = false
    var still = false
    @Environment(\.isEnabled) private var enabled
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var hover = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.padding(.leading,10).padding(.trailing,20)
            .foregroundStyle(selected ? Color.white:.primary)
            .background(selected ? Ink.action:Ink.raised(scheme).opacity(hover && enabled ? 1:0),in:Cut(radius:10))
            .overlay(Cut(radius:10).fill(.primary.opacity(configuration.isPressed ? 0.1:0)))
            .contentShape(Rectangle()).opacity(enabled ? 1:0.5)
            .onHover { hover = $0 }.animation(still || reduced ? nil:Ink.quick,value:hover)
    }
}

/// A key as it looks on the keyboard, flat.
struct KeyCap: View {
    let key: String
    var selected = false
    @Environment(\.colorScheme) private var scheme
    init(_ key: String,selected: Bool = false) { self.key = key; self.selected = selected }
    var body: some View {
        Text(key).font(.system(size:11.5,weight:.bold)).monospacedDigit().foregroundStyle(selected ? Ink.action:.primary)
            .padding(.horizontal,5).frame(minWidth:21,minHeight:21)
            .background(selected ? Color.white:Ink.raised(scheme),in:RoundedRectangle(cornerRadius:5,style:.continuous))
            .overlay(RoundedRectangle(cornerRadius:5,style:.continuous).strokeBorder(selected ? .clear:Ink.line(scheme)))
    }
}

/// The address or shortcut to check before anything opens.
struct ReviewWell: View {
    let text: String
    var height: CGFloat = 104
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        ScrollView {
            Text(verbatim:text).font(.system(size:13,weight:.medium,design:.monospaced)).textSelection(.enabled)
                .fixedSize(horizontal:false,vertical:true)
                .frame(maxWidth:.infinity,alignment:.leading).padding(13)
        }.frame(height:height).background(Ink.raised(scheme),in:RoundedRectangle(cornerRadius:12,style:.continuous))
    }
}

/// The level ribbon you can drag. A native slider sits on top, nearly clear, so
/// dragging, arrow keys and VoiceOver behave exactly as macOS expects.
struct RibbonSlider: View {
    let label: String
    let readout: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    var warm = false
    var muted = false
    var waiting = false
    var still = false
    let onEditingChanged: (Bool) -> Void
    @Environment(\.colorScheme) private var scheme
    @Environment(\.isEnabled) private var enabled
    @FocusState private var focused: Bool
    @State private var hover = false
    var body: some View {
        let share = min(1,max(0,value))
        PaperLevel(value:share,warm:warm,muted:muted,waiting:waiting,still:still)
            .overlay {
                GeometryReader { geo in
                    // A tab on the ribbon's tip shows where to take hold.
                    let height = geo.size.height, wide = hover ? 6.0:4.0, x = max(height*0.35,geo.size.width*share)
                    Path { path in
                        path.move(to:CGPoint(x:x-1,y:-2)); path.addLine(to:CGPoint(x:x+wide,y:-2))
                        path.addLine(to:CGPoint(x:x+wide-(height+4)*0.46,y:height+2)); path.addLine(to:CGPoint(x:x-1-(height+4)*0.46,y:height+2))
                        path.closeSubpath()
                    }.fill(.primary).opacity(enabled && !muted ? 1:0)
                        .animation(still ? nil:Ink.level,value:share)
                }.allowsHitTesting(false)
            }
            .overlay {
                Slider(value:$value,in:range,onEditingChanged:onEditingChanged).labelsHidden()
                    .focused($focused)
                    .accessibilityLabel(label).accessibilityValue(readout).opacity(0.02)
            }
            .padding(3)
            .overlay { if focused { RoundedRectangle(cornerRadius:8,style:.continuous).strokeBorder(Ink.accent(scheme),lineWidth:2) } }
            .opacity(enabled ? 1:0.5).onHover { hover = $0 }
    }
}
