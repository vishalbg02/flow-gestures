import SwiftUI

/// Shared native surfaces for the main window and sheets.
struct FlowSurface: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    var radius:CGFloat = 17
    private var dark:Bool { scheme == .dark }
    var body:some View {
        let outline = RoundedRectangle(cornerRadius:radius,style:.continuous)
        outline.fill(Color(rgb:dark ? 0x181f2b:0xffffff))
            .overlay(outline.strokeBorder(contrast == .increased ? Color.primary.opacity(0.5) :
                (dark ? .white.opacity(0.085) : Color(rgb:0x123363).opacity(0.11)),lineWidth:1))
            .shadow(color:Color(rgb:0x091e45).opacity(dark ? 0.09:0.045),radius:6,y:3)
    }
}

/// Strands follow the two rising cuts of the mark. One static draw, with no
/// timer or hit area, so an idle sidebar does not keep the GPU awake.
struct FlowStrands: View {
    @Environment(\.colorScheme) private var scheme
    var body:some View {
        Canvas { context,size in
            let w = size.width, h = size.height
            guard w > 0, h >= 48 else { return }
            let ink = Gradient(colors:[Color(rgb:0x414cfb),Color(rgb:0x1478ff),Color(rgb:0x12d6f7)])
            let paint = GraphicsContext.Shading.linearGradient(ink,startPoint:CGPoint(x:0,y:h*0.85),endPoint:CGPoint(x:w,y:h*0.14))
            for n in 0..<24 {
                let t = CGFloat(n)/23
                var strand = Path()
                strand.move(to:CGPoint(x:-0.06*w,y:(0.98-0.3*t)*h))
                strand.addCurve(to:CGPoint(x:1.07*w,y:(0.08+0.44*t)*h),
                                control1:CGPoint(x:0.34*w,y:(0.10+0.85*t)*h),
                                control2:CGPoint(x:0.68*w,y:(0.92-1.04*t)*h))
                context.opacity = (0.22+0.48*t*t) * (scheme == .dark ? 1:0.84)
                context.stroke(strand,with:paint,lineWidth:n == 23 ? 1.2:0.65)
            }
        }.clipped().accessibilityHidden(true).allowsHitTesting(false)
    }
}

struct FlowIconButton: ButtonStyle {
    @State private var hover = false
    @Environment(\.accessibilityReduceMotion) private var reduced
    func makeBody(configuration:Configuration) -> some View {
        configuration.label.frame(width:32,height:32).contentShape(Rectangle())
            .foregroundStyle(Color.primary.opacity(hover ? 1:0.8))
            .background(.primary.opacity(configuration.isPressed ? 0.13:hover ? 0.07:0),
                        in:RoundedRectangle(cornerRadius:9,style:.continuous))
            .onHover { hover = $0 }
            .animation(reduced ? nil:.easeOut(duration:0.14),value:hover)
    }
}
