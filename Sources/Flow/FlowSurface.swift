import SwiftUI

/// A flat sheet without an outline. Its one sharp corner matches the buttons.
struct Sheet: InsettableShape {
    var radius:CGFloat = 16
    var inset:CGFloat = 0
    func inset(by amount:CGFloat) -> Self { var next = self; next.inset += amount; return next }
    func path(in rect:CGRect) -> Path {
        let r = max(0,radius-inset)
        return UnevenRoundedRectangle(topLeadingRadius:r,bottomLeadingRadius:r,bottomTrailingRadius:r,topTrailingRadius:min(3,r),style:.continuous)
            .path(in:rect.insetBy(dx:inset,dy:inset))
    }
}

/// Shared surface for the main window and sheets.
struct FlowSurface: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    var radius:CGFloat = 16
    var body:some View {
        let outline = Sheet(radius:radius)
        outline.fill(Ink.card(scheme))
            .overlay { if contrast == .increased { outline.strokeBorder(Color.primary.opacity(0.5),lineWidth:1) } }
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
            for n in 0..<24 {
                let t = CGFloat(n)/23
                var strand = Path()
                strand.move(to:CGPoint(x:-0.06*w,y:(0.98-0.3*t)*h))
                strand.addCurve(to:CGPoint(x:1.07*w,y:(0.08+0.44*t)*h),
                                control1:CGPoint(x:0.34*w,y:(0.10+0.85*t)*h),
                                control2:CGPoint(x:0.68*w,y:(0.92-1.04*t)*h))
                context.opacity = (0.22+0.48*t*t) * (scheme == .dark ? 1:0.84)
                context.stroke(strand,with:.color(Ink.ribbon[min(3,n/6)]),lineWidth:n == 23 ? 1.2:0.65)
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
