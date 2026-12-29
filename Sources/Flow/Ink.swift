import SwiftUI

/// FLOW looks like its mark made from cut paper: flat pieces of solid color,
/// one hard fold and a slanted cut. No gradients, glows, glass or blur. The
/// ribbon changes color only where one piece ends and the next begins.
enum Ink {
    // Solid pieces taken from the stops in Design/Brand/FLOW.svg.
    static let fold = Color(rgb:0x090995)
    static let indigo = Color(rgb:0x211bfb)
    static let blue = Color(rgb:0x004dff)
    static let azure = Color(rgb:0x0091ff)
    static let cyan = Color(rgb:0x00d9f5)
    // Brightness and keyboard light use the same cut in warm paper.
    static let rust = Color(rgb:0x9a2c00)
    static let ember = Color(rgb:0xf0490f)
    static let amber = Color(rgb:0xff9417)
    static let sun = Color(rgb:0xffd23d)

    static let ribbon = [indigo,blue,azure,cyan]
    static let warm = [rust,ember,amber,sun]
    static func pieces(_ warm:Bool) -> [Color] { warm ? Self.warm : ribbon }
    /// Solid fill behind white text.
    static let action = Color(rgb:0x1b3df5)

    // Warm paper and neutral graphite, so the blue ribbon is the only blue.
    static func canvas(_ scheme:ColorScheme) -> Color { Color(rgb:scheme == .dark ? 0x161614:0xf3f0e8) }
    static func card(_ scheme:ColorScheme) -> Color { Color(rgb:scheme == .dark ? 0x20201d:0xfdfcf8) }
    /// A step above a card, for wells, chips and floating panels.
    static func raised(_ scheme:ColorScheme) -> Color { Color(rgb:scheme == .dark ? 0x2d2d29:0xe8e4d8) }
    /// Dark in both modes, for boards that carry white text.
    static let slab = Color(rgb:0x2a2a26)
    static func line(_ scheme:ColorScheme) -> Color { Color(rgb:scheme == .dark ? 0x3a3a35:0xd9d4c5) }
    /// Text and symbols in the accent color. Passes 4.5:1 on cards in both modes.
    static func accent(_ scheme:ColorScheme) -> Color { Color(rgb:scheme == .dark ? 0x7fb2ff:0x1b3df5) }

    /// Wide and heavy like the wordmark. For titles and large numbers only.
    static func title(_ size:CGFloat) -> Font { .system(size:size,weight:.heavy).width(.expanded) }

    // One rhythm: quick to answer, soft to settle. Callers pass nil for Reduce Motion.
    static let quick = Animation.easeOut(duration:0.14)
    static let glide = Animation.spring(response:0.36,dampingFraction:0.84)
    static let level = Animation.interactiveSpring(response:0.22,dampingFraction:0.88)

    /// The slope of the ribbon's tips in the mark: sideways per unit of height.
    static let slant = 0.5
}

/// A block with the mark's slanted right end. Used for selection, buttons and
/// tags. The left corners stay soft, the cut stays sharp.
struct Cut:InsettableShape {
    var radius:CGFloat = 9
    var inset:CGFloat = 0
    func inset(by amount:CGFloat) -> Self { var next = self; next.inset += amount; return next }
    func path(in frame:CGRect) -> Path {
        let rect = frame.insetBy(dx:inset,dy:inset)
        guard rect.width > 0, rect.height > 0 else { return Path() }
        let r = min(radius,rect.height/2), cut = min(rect.height*Ink.slant*0.55,rect.width*0.3), soft = min(3,cut)
        var path = Path()
        path.move(to:CGPoint(x:rect.minX+r,y:rect.minY))
        path.addArc(tangent1End:CGPoint(x:rect.maxX,y:rect.minY),tangent2End:CGPoint(x:rect.maxX-cut,y:rect.maxY),radius:soft)
        path.addArc(tangent1End:CGPoint(x:rect.maxX-cut,y:rect.maxY),tangent2End:CGPoint(x:rect.minX,y:rect.maxY),radius:r)
        path.addArc(tangent1End:CGPoint(x:rect.minX,y:rect.maxY),tangent2End:CGPoint(x:rect.minX,y:rect.minY),radius:r)
        path.addArc(tangent1End:CGPoint(x:rect.minX,y:rect.minY),tangent2End:CGPoint(x:rect.maxX,y:rect.minY),radius:r)
        path.closeSubpath()
        return path
    }
}

/// A bar with the ribbon's rising wave and slanted end. `value` moves only the
/// tip, so a filled shape over a full one makes a level. Animatable.
struct RibbonBar:Shape {
    var value:Double = 1
    /// How far the bar rises along its length, as a share of its height.
    var swell:Double = 0.16
    var animatableData:Double {
        get { value }
        set { value = newValue }
    }
    func path(in rect:CGRect) -> Path {
        let share = min(1,max(0,value))
        guard rect.width > 0, rect.height > 0, share > 0 else { return Path() }
        let rise = rect.height*swell, thick = rect.height-2*rise
        let cut = min(thick*0.46,rect.width*0.2)
        let tip = rect.minX + max(cut*1.2,rect.width*share)
        // One gentle S over the full width, so a changing level never bends it.
        func top(_ x:Double) -> Double {
            let t = (x-rect.minX)/rect.width
            return rect.minY + rise - rise*sin((t-0.12)*2 * .pi)*0.9
        }
        var path = Path()
        let round = thick*0.42, steps = 32
        let from = rect.minX+round, to = max(from,tip)
        path.move(to:CGPoint(x:from,y:top(from)))
        for i in 1...steps {
            let x = from+(to-from)*Double(i)/Double(steps)
            path.addLine(to:CGPoint(x:x,y:top(x)))
        }
        let low = max(from,tip-cut)
        path.addLine(to:CGPoint(x:low,y:top(low)+thick))
        for i in (0..<steps).reversed() {
            let x = from+(low-from)*Double(i)/Double(steps)
            path.addLine(to:CGPoint(x:x,y:top(x)+thick))
        }
        path.addCurve(to:CGPoint(x:from,y:top(from)),
                      control1:CGPoint(x:rect.minX-round*0.33,y:top(from)+thick),
                      control2:CGPoint(x:rect.minX-round*0.33,y:top(from)))
        path.closeSubpath()
        return path
    }
}

/// The level itself: flat pieces laid end to end, each cut on the slant.
struct RibbonLevel:View {
    var value:Double
    var warm = false
    var still = false
    @Environment(\.colorScheme) private var scheme
    var body:some View {
        let colors = Ink.pieces(warm)
        ZStack {
            RibbonBar().fill(Ink.raised(scheme))
            // Longest first. Every shorter piece ends in its own cut on top of it.
            ForEach(Array(colors.enumerated()).reversed(),id:\.offset) { index,color in
                RibbonBar(value:min(value,Double(index+1)/Double(colors.count))).fill(color)
            }
        }.animation(still ? nil:Ink.level,value:value).accessibilityHidden(true)
    }
}

/// The page behind every window. One flat sheet.
struct FlowCanvas:View {
    @Environment(\.colorScheme) private var scheme
    var body:some View { Ink.canvas(scheme).accessibilityHidden(true).allowsHitTesting(false) }
}

/// A symbol on a flat tile with the corner folded over, like the ribbon.
struct InkIcon:View {
    let symbol:String
    var warm = false
    var size:CGFloat = 34
    var body:some View {
        Image(systemName:symbol).font(.system(size:size*0.44,weight:.bold)).foregroundStyle(warm ? Color(rgb:0x2a1400):.white)
            .frame(width:size,height:size)
            .background {
                ZStack(alignment:.bottomLeading) {
                    warm ? Ink.amber:Ink.action
                    Path { path in
                        path.move(to:CGPoint(x:0,y:size*0.62)); path.addLine(to:CGPoint(x:size*0.38,y:size)); path.addLine(to:CGPoint(x:0,y:size))
                    }.fill(warm ? Ink.ember:Ink.fold)
                }
            }.clipShape(RoundedRectangle(cornerRadius:size*0.26,style:.continuous))
            .accessibilityHidden(true)
    }
}
