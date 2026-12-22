import SwiftUI
import FlowCore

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
            let outer = RoundedRectangle(cornerRadius:width*0.082,style:.continuous)
            let shade = dark ? [Color(rgb:0x303b4c),Color(rgb:0x111925),Color(rgb:0x151d29)]
                             : [Color(rgb:0xfcfdff),Color(rgb:0xe4ebf7),Color(rgb:0xf7faff)]
            ZStack {
                outer.fill(LinearGradient(colors:shade,startPoint:.topLeading,endPoint:.bottomTrailing))
                    .shadow(color:.black.opacity(dark ? 0.38:0.16),radius:13,y:10)
                    .shadow(color:.black.opacity(0.18),radius:3,y:3)
                Ribbon(edge:edge,action:action,value:value,impulse:impulse,active:active,still:still || m.paused)
                    .padding(3).clipShape(outer)
                outer.strokeBorder(LinearGradient(colors:rim,startPoint:.topLeading,endPoint:.bottomTrailing),lineWidth:3.2)
                    .overlay(outer.inset(by:3).stroke(Color.primary.opacity(0.20),lineWidth:0.8))
                ForEach(Studio.edges) { side in
                    accessibleRail(side, size:geo.size)
                }
                if let point = contact {
                    Circle().fill(Color.white).frame(width:13,height:13)
                        .shadow(color:.cyan,radius:8).overlay(Circle().stroke(Color.cyan,lineWidth:1))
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
    private var rim: [Color] {
        (dark ? [0x596979,0xc0d0dd,0x2d384a,0x697e94,0x9db1be,0x455566,0x8594a6] :
            [0xb3c2d8,0xffffff,0x8e9fb8,0xdde5f1,0xffffff,0xb4c0d0]).map { Color(rgb:$0) }
    }
    private var readout: some View {
        HStack(spacing:7) {
            Image(systemName:action.icon).font(.system(size:17,weight:.medium))
                .foregroundStyle(dark ? action.tint : Color.blue)
            Text(label).font(.system(size:15,weight:.semibold)).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.85).truncationMode(.tail)
        }
        .padding(.horizontal,11).frame(minWidth:84,maxWidth:label.count >= 9 ? (edge.vertical ? 136:170):98,minHeight:41)
        .background(dark ? Color(rgb:0x1d2430):.white,in:RoundedRectangle(cornerRadius:12))
        .overlay(RoundedRectangle(cornerRadius:12).stroke(.primary.opacity(0.14)))
        .shadow(color:.black.opacity(0.15),radius:6,y:3)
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
        let color = action.tint
        let x = side == .right ? 0.968 : side == .left ? 0.032 : 0.5
        let y = side == .top ? 0.056 : side == .bottom ? 0.944 : 0.5
        return ZStack {
            Capsule().fill(isOn ? color.opacity(0.21) : hovered == side ? Color.blue.opacity(0.58):Color.primary.opacity(0.13))
                .frame(width:vertical ? wide:length,height:vertical ? length:wide)
            if isOn {
                if vertical {
                    VStack(spacing:0) {
                        ForEach(0..<22,id:\.self) { i in
                            if i > 0 { Spacer(minLength:0) }
                            Rectangle().fill(.secondary.opacity(0.7)).frame(width:4,height:0.75)
                        }
                    }.frame(height:length).offset(x:edge == .left ? 13:-13)
                }
                Capsule().fill(LinearGradient(colors:[action == .brightness ? .orange : .indigo,color,action == .brightness ? .yellow:.cyan],
                                              startPoint:vertical ? .bottom:.leading,endPoint:vertical ? .top:.trailing))
                    .frame(width:vertical ? wide:length*value,height:vertical ? length*value:wide)
                    .offset(x:vertical ? 0:length*(value-1)/2,y:vertical ? length*(1-value)/2:0)
                    .shadow(color:color.opacity(0.55),radius:6)
                Circle().fill(.white).frame(width:15,height:15)
                    .overlay(Circle().stroke(.white.opacity(active ? 0.65:0)).scaleEffect(active ? 1.8:1)
                        .animation(still ? nil:.easeOut(duration:0.2),value:active))
                    .shadow(color:color,radius:5).shadow(color:color,radius:12)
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
