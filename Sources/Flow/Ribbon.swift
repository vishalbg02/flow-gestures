import SwiftUI
import FlowCore

enum Brand {
    static func asset(_ name: String) -> NSImage {
        let url = Bundle.main.url(forResource:name,withExtension:"png")
        #if DEBUG
        if url == nil {
            let root = URL(fileURLWithPath:#filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            if let local = NSImage(contentsOf:root.appending(path:"Design/Brand/"+name+".png")) { return local }
        }
        #endif
        guard let url, let image = NSImage(contentsOf:url) else { return NSImage(size:NSSize(width:18,height:18)) }
        return image
    }
    static let logo = asset("FLOW")
    static let icon = asset("FLOW-Icon")
    static let wordmark = asset("FLOW-Wordmark")
}

struct Wordmark: View {
    var onFold = false
    var body: some View {
        HStack(spacing:7) {
            FlowMark(onFold:onFold).frame(width:36,height:31)
            Image(nsImage:Brand.wordmark).renderingMode(.template).resizable().scaledToFit()
                .frame(width:145,height:39).frame(width:103,alignment:.trailing).clipped()
        }.accessibilityElement(children:.ignore).accessibilityLabel("FLOW")
    }
}

extension Action {
    /// Brightness, keyboard and screen warmth are gold. Everything else is ribbon blue.
    var warm: Bool { [.brightness,.keylight,.warmth].contains(self) }
    var tint: Color { self == .off ? .gray : warm ? Ink.ember : Ink.blue }
}

extension Ink {
    /// Supporting text. The system secondary color is under 4.5:1 on tinted sheets.
    static let soft = Color.primary.opacity(0.68)
    /// The mark while gestures are off or paused.
    static func idle(_ scheme:ColorScheme) -> Color { Color(rgb:scheme == .dark ? 0x7a81b5:0x868fc0) }
}

/// The folded ribbon of the mark, pulled wide so it runs across a surface.
/// Every color is one flat piece that ends on the slant.
struct PaperRibbon: View, Animatable {
    var lift = 0.0
    var reveal = 1.0
    var warm = false
    /// One paper color for a ribbon that is switched off or in the background.
    var plain: Color?
    var animatableData: AnimatablePair<Double,Double> {
        get { AnimatablePair(lift,reveal) }
        set { lift = newValue.first; reveal = newValue.second }
    }
    private static let crest = FlowMark.outline("M125 580L165 426C222 191 407 135 626 151C758 159 844 150 998 85L928 226C917 249 861 277 829 289C713 338 641 302 510 321C300 351 171 429 125 580Z",scale:1,x:0,y:0)
    private static let back = FlowMark.outline("M55 850L167 423Q288 286 544 316C420 332 356 394 320 484Q251 520 147 849Z",scale:1,x:0,y:0)
    private static let tail = FlowMark.outline("M65 895C125 774 187 602 320 484C510 327 620 447 842 358L781 482C766 506 677 550 584 544C431 536 342 589 302 695L264 820C248 875 204 913 143 913H108Q78 913 65 895Z",scale:1,x:0,y:0)

    var body: some View {
        // Room above and below, so a lifted tip keeps its point.
        GeometryReader { geo in
            Canvas { context,whole in draw(&context,CGSize(width:whole.width,height:whole.height/2)) }
                .frame(width:geo.size.width,height:geo.size.height*2).offset(y:-geo.size.height/2)
        }.accessibilityHidden(true).allowsHitTesting(false)
    }

    private func draw(_ context:inout GraphicsContext,_ size:CGSize) {
        guard size.width > 0, size.height > 0 else { return }
        context.translateBy(x:0,y:size.height/2)
        let sx = size.width/944, sy = size.height/828
        // The free end rises or falls while the folded stem stays put.
        let map = CGAffineTransform(a:sx,b:-lift*size.height/944,c:0,d:sy,tx:-54*sx,ty:-85*sy+lift*size.height*0.06)
        func beyond(_ at:Double) -> Path {
            Path { path in
                path.move(to:CGPoint(x:at+150,y:-200)); path.addLine(to:CGPoint(x:1300,y:-200))
                path.addLine(to:CGPoint(x:1300,y:680)); path.addLine(to:CGPoint(x:at-290,y:680)); path.closeSubpath()
            }.applying(map)
        }
        if reveal < 1 {
            let edge = size.width*(reveal*1.35), lean = size.height*Ink.slant
            context.clip(to:Path { path in
                path.move(to:CGPoint(x:-size.width,y:-size.height)); path.addLine(to:CGPoint(x:edge+lean,y:-size.height))
                path.addLine(to:CGPoint(x:edge-lean,y:size.height*2)); path.addLine(to:CGPoint(x:-size.width,y:size.height*2)); path.closeSubpath()
            })
        }
        func pieces(_ source:Path,_ colors:[Color],_ cuts:[Double]) {
            // One clip for the whole shape. Stacked copies would leave a dark rim.
            context.drawLayer { layer in
                layer.clip(to:source.applying(map))
                layer.fill(Path(CGRect(x:-size.width,y:-size.height,width:size.width*3,height:size.height*3)),with:.color(colors[0]))
                for (cut,color) in zip(cuts,colors.dropFirst()) { layer.fill(beyond(cut),with:.color(color)) }
            }
        }
        if let plain {
            for part in [Self.back,Self.tail,Self.crest] { context.fill(part.applying(map),with:.color(plain)) }
            return
        }
        context.fill(Self.back.applying(map),with:.color(warm ? Ink.ember:Ink.fold))
        pieces(Self.tail,warm ? [Ink.amber,Color(rgb:0xffcf55),Ink.sun]:[Ink.indigo,Ink.azure,Ink.cyan],[606,760])
        pieces(Self.crest,warm ? [Ink.amber,Ink.sun]:[Ink.blue,Ink.azure,Ink.cyan],warm ? [700]:[600,860])
    }
}

/// A plain slab of paper. The lower sheet shows as one hard step.
struct PadSlab: View {
    var radius:CGFloat = 16
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    var body: some View {
        let outline = RoundedRectangle(cornerRadius:radius,style:.continuous)
        outline.fill(Color(rgb:scheme == .dark ? 0x353a6c:0xb3bde6)).offset(y:4)
            .overlay(outline.fill(Color(rgb:scheme == .dark ? 0x1d2047:0xe9ecfb)))
            .overlay(outline.strokeBorder(contrast == .increased ? Color.primary.opacity(0.6):Color(rgb:scheme == .dark ? 0x353a6c:0xb3bde6),lineWidth:1))
    }
}

/// The ribbon inside a trackpad. It unrolls once toward the chosen edge, then
/// only moves with the level, so an idle pad draws nothing.
struct Ribbon: View {
    let edge: Trigger
    let action: Action
    let value: Double
    let impulse: Double
    let active: Bool
    let still: Bool
    var quiet = false
    @Environment(\.colorScheme) private var scheme
    @State private var reveal = 0.0
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            let low = edge == .top || edge.onTop
            PaperRibbon(lift:(value-0.5)*0.36+(still ? 0:impulse*0.12),reveal:still ? 1:reveal,warm:action.warm,
                        plain:action == .off || quiet ? Ink.line(scheme):nil)
                .frame(width:w*0.80,height:h*0.98)
                .offset(x:w*0.02,y:h*(low ? 0.24:0.15))
        }
        .scaleEffect(x:edge == .left ? -1:1)
        .clipped()
        .animation(still ? nil:Ink.level,value:value).animation(still ? nil:Ink.glide,value:impulse)
        .onAppear { withAnimation(still ? nil:.easeOut(duration:0.55)) { reveal = 1 } }
    }
}
