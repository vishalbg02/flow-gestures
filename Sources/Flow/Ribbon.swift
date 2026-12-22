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
    static let menu: NSImage = {
        let im = asset("FLOW")
        im.size = NSSize(width:18,height:18); im.isTemplate = false
        return im
    }()
    static let logo = asset("FLOW")
    static let icon = asset("FLOW-Icon")
    static let wordmark = asset("FLOW-Wordmark")
}

struct Wordmark: View {
    var body: some View {
        HStack(spacing:5) {
            Image(nsImage:Brand.logo).resizable().scaledToFit().frame(width:39)
            Image(nsImage:Brand.wordmark).renderingMode(.template).resizable().scaledToFit()
                .frame(width:145,height:39).frame(width:103,alignment:.trailing).clipped()
        }.accessibilityElement(children:.ignore).accessibilityLabel("FLOW")
    }
}

extension Action {
    var tint: Color {
        switch self {
        case .brightness: .orange
        case .tools: .purple
        case .tracks: .mint
        case .off: .gray
        default: Color(red:0.1,green:0.56,blue:1)
        }
    }
}

struct Ribbon: View {
    let edge: Trigger
    let action: Action
    let value: Double
    let impulse: Double
    let active: Bool
    let still: Bool
    @Environment(\.colorScheme) private var scheme
    @Environment(\.scenePhase) private var scene
    @State private var settled = false
    @State private var offset = 0.0
    @State private var since = ProcessInfo.processInfo.systemUptime
    var body: some View {
        TimelineView(.animation(minimumInterval:active ? 1/60 : 1/30,
                                paused:still || settled || action == .off || scene != .active)) { time in
            Canvas(opaque:false, rendersAsynchronously:false) { ctx,size in
                let t = still ? 0 : offset + (settled ? 0 : max(0,ProcessInfo.processInfo.systemUptime-since)*0.95)
                draw(&ctx, size, t)
            }
        }.opacity(action == .off ? 0.18 : 1)
        .task(id:"\(active)-\(edge.id)-\(action.rawValue)-\(still)-\(scene == .active)") {
            if settled { since = ProcessInfo.processInfo.systemUptime }
            settled = false
            if active && !still && scene == .active { return }
            if !still && scene == .active {
                do { try await Task.sleep(for:.seconds(3.6)) } catch { return }
            }
            guard !Task.isCancelled else { return }
            offset += max(0,ProcessInfo.processInfo.systemUptime-since)*0.95
            settled = true
        }
    }

    private func draw(_ c: inout GraphicsContext, _ s: CGSize, _ phase: Double) {
        let w = Double(s.width), h = Double(s.height), p = value
        guard w > 0, h > 0 else { return }
        let vertical = edge.vertical
        if edge == .left { c.translateBy(x:w,y:0); c.scaleBy(x:-1,y:1) }
        if edge == .top { c.translateBy(x:0,y:h); c.scaleBy(x:1,y:-1) }
        let start = CGPoint(x:vertical ? w*0.026 : w*(0.84-0.63*p), y:h*(vertical ? 0.87:0.14))
        let end = CGPoint(x:vertical ? w*0.974:w*(0.067+0.866*p),y:h*(vertical ? 0.929-0.858*p:0.94))
        let tint = action.tint
        let glow = Gradient(stops:[.init(color:tint.opacity(scheme == .dark ? 0.38:0.21),location:0),
                                   .init(color:tint.opacity(0.07),location:0.4),.init(color:.clear,location:1)])
        c.fill(Path(CGRect(origin:.zero,size:s)),with:.radialGradient(glow,center:end,startRadius:0,endRadius:w*0.37))
        let blue = Color(red:0.08,green:0.33,blue:1)
        let aqua = Color(red:0,green:0.88,blue:1)
        let colors: [Color] = action == .brightness
            ? [.yellow,.orange,Color(red:1,green:0.43,blue:0),.orange,.yellow]
            : [scheme == .dark ? aqua : .blue,blue,action == .tools ? .purple:.blue,tint,scheme == .dark ? aqua:.cyan]
        let ink = GraphicsContext.Shading.linearGradient(Gradient(colors:colors),startPoint:.zero,endPoint:CGPoint(x:w,y:h*0.2))
        c.blendMode = scheme == .dark ? .plusLighter:.normal
        let u = sin(phase)*0.035, osc = cos(phase*1.45)*0.06, shift = still ? 0 : impulse*0.53
        for i in 0...23 {
            let k = Double(i)/23, v = k-0.5
            var path = Path()
            path.move(to:start)
            if vertical {
                let mid = h*(0.71-0.20*p+v*0.075+u+shift*0.25)
                let tx = w*(0.202+v*0.012), ty = h*(0.29+0.255*v+u-0.10*p)
                path.addCurve(to:CGPoint(x:w*0.50,y:mid),
                              control1:CGPoint(x:w*(0.18-0.05*v),y:h*(0.53+0.52*v+osc)),
                              control2:CGPoint(x:w*0.50-tx,y:mid-ty))
                path.addCurve(to:end,control1:CGPoint(x:w*0.50+tx,y:mid+ty),
                              control2:CGPoint(x:w*(0.725-0.14*v),y:h*(0.55-0.46*p-0.49*v+osc+shift)))
            } else {
                path.addCurve(to:CGPoint(x:w*0.48,y:h*0.51),
                              control1:CGPoint(x:start.x+w*(v*0.6+u),y:h*0.31),
                              control2:CGPoint(x:w*(0.44+0.24*v),y:h*(0.39+osc)))
                path.addCurve(to:end,control1:CGPoint(x:w*(0.61+v*0.12+shift),y:h*0.71),
                              control2:CGPoint(x:end.x-w*(0.04+v*0.53),y:h*0.58))
            }
            c.opacity = 0.44+0.28*pow(cos(.pi*k),2)
            c.stroke(path,with:ink,lineWidth:i == 0 || i == 23 ? 1.12:0.72)
            if i == 0 || i == 11 || i == 23 {
                c.opacity = scheme == .dark ? 0.13 : 0.07
                c.stroke(path,with:ink,lineWidth:4)
                c.opacity = 0.04
                c.stroke(path,with:ink,lineWidth:13)
            }
        }
    }
}
