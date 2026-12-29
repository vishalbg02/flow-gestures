import SwiftUI
import FlowCore

/// The interactive trackpad: a paper slab with a level along the chosen edge.
struct GlassPad: View {
    let edge: Trigger
    let action: Action
    let value: Double
    let label: String
    var active = false
    var impulse = 0.0
    var contact: CGPoint?
    var showMeter = true
    var onSelect: ((Trigger)->Void)?
    var onAdjust: ((Bool)->Void)?
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var systemReduce
    @EnvironmentObject private var m: Workspace
    @Environment(\.isEnabled) private var enabled
    @State private var hovered: Trigger?
    var still: Bool { m.reduce || systemReduce }
    var dark: Bool { scheme == .dark }

    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width, height = geo.size.height
            let outer = RoundedRectangle(cornerRadius:min(18,width*0.07),style:.continuous)
            ZStack {
                PadSlab(radius:min(18,width*0.07))
                Ribbon(edge:edge,action:action,value:value,impulse:impulse,active:active,still:still || m.paused)
                    .clipShape(outer).padding(1)
                ForEach(Studio.edges) { side in
                    accessibleRail(side, size:geo.size)
                }
                if let point = contact {
                    Circle().fill(.white).overlay(Circle().strokeBorder(Color(rgb:0x0c0d2b),lineWidth:3)).frame(width:18,height:18)
                        .position(x:point.x*width,y:point.y*height).allowsHitTesting(false)
                }
            }.contentShape(outer)
            .overlay {
                if showMeter {
                    let outside = width >= 335 && label.count < 9
                    let sign: CGFloat = edge == .left ? -1:1
                    let shift = edge.vertical ? sign * (width/2 + (outside ? 63:-75)) : 0
                    readout.offset(x:shift,y:edge.vertical ? (0.5-value)*height*0.84:0)
                        .allowsHitTesting(false)
                        .accessibilityHidden(onSelect != nil)
                }
            }
            .onContinuousHover { phase in
                if case .active(let p) = phase, onSelect != nil {
                    let side = Studio.select(x:p.x/width,y:p.y/height,current:edge)
                    if hovered != side { hovered = side }
                } else { hovered = nil }
            }
        }
    }
    private var readout: some View {
        HStack(spacing:7) {
            Image(systemName:action.icon).font(.system(size:16,weight:.bold))
                .foregroundStyle(action.warm ? (dark ? Ink.amber:Ink.ember):Ink.accent(scheme))
            Text(label).font(.system(size:15,weight:.bold)).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.85).truncationMode(.tail)
        }
        .padding(.leading,11).padding(.trailing,17).frame(minWidth:84,maxWidth:label.count >= 9 ? (edge.vertical ? 136:170):98,minHeight:41)
        .background(Ink.card(scheme),in:Cut())
        .overlay(Cut().strokeBorder(Ink.line(scheme),lineWidth:1))
        .accessibilityLabel(action.rawValue + " " + label)
    }

    @ViewBuilder private func accessibleRail(_ side: Trigger, size: CGSize) -> some View {
        let shape = rail(side,size:size).accessibilityElement(children:.ignore)
        if side == edge, let onAdjust, enabled {
            shape.accessibilityLabel(side.rawValue + ", simulated " + action.rawValue)
                .accessibilityValue(label)
                .accessibilityAddTraits(.isSelected)
                .accessibilityAdjustableAction { direction in
                    switch direction {
                    case .increment: onAdjust(true)
                    case .decrement: onAdjust(false)
                    @unknown default: break
                    }
                }
                .help("Adjust the preview. Your Mac settings stay the same.")
        } else if let onSelect, enabled, side != edge {
            shape.accessibilityLabel("Select " + side.rawValue.lowercased())
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { onSelect(side) }
        } else if side == edge, onSelect != nil {
            shape.accessibilityLabel(side.rawValue)
                .accessibilityAddTraits(.isSelected)
                .accessibilityValue(label)
        } else {
            shape.accessibilityHidden(true)
        }
    }

    private func rail(_ side: Trigger, size: CGSize) -> some View {
        let isOn = side == edge
        let vertical = side.vertical
        let length = vertical ? size.height*0.84 : size.width*0.86
        let wide: CGFloat = isOn ? 8 : (hovered == side ? 6:4)
        let color = action.warm ? Ink.amber:dark ? Ink.azure:Ink.action
        let x = side == .right ? 0.968 : side == .left ? 0.032 : 0.5
        let y = side == .top ? 0.056 : side == .bottom ? 0.944 : 0.5
        let ink = Color(rgb:dark ? 0xffffff:0x0c0d2b)
        return ZStack {
            RoundedRectangle(cornerRadius:2).fill(isOn || hovered == side ? Color(rgb:dark ? 0x5a61a0:0x8a93c4):Color(rgb:dark ? 0x353a6c:0xbfc8ec))
                .frame(width:vertical ? wide:length,height:vertical ? length:wide)
            if isOn {
                RoundedRectangle(cornerRadius:2).fill(color)
                    .frame(width:vertical ? wide:length*value,height:vertical ? length*value:wide)
                    .offset(x:vertical ? 0:length*(value-1)/2,y:vertical ? length*(1-value)/2:0)
                RoundedRectangle(cornerRadius:3).fill(.white).overlay(RoundedRectangle(cornerRadius:3).strokeBorder(ink,lineWidth:2))
                    .frame(width:vertical ? 18:10,height:vertical ? 10:18)
                    .scaleEffect(active && !still ? 1.2:1).animation(still ? nil:Ink.quick,value:active)
                    .offset(x:vertical ? 0:length*(value-0.5),y:vertical ? length*(0.5-value):0)
            }
        }
        .opacity(isOn && action == .off ? 0.32:1)
        .frame(width:vertical ? 32:length,height:vertical ? length:32)
        .position(x:size.width*x,y:size.height*y)
        .animation(still ? nil:.easeOut(duration:0.18),value:hovered)
    }
}

extension Color {
    init(rgb: Int) {
        self.init(red:Double((rgb >> 16) & 255)/255,green:Double((rgb >> 8) & 255)/255,blue:Double(rgb & 255)/255)
    }
}
