import SwiftUI
import FlowCore

/// A setup suggestion uses the same cross-profile simulations as Gesture check.
/// Skip the shortcut to review if even one custom rule still needs attention.
struct SetupTurns {
    let source:Config
    let proposal:GestureAudit.Proposal?
    let ordinary:Int
    let before:Int
    let intended:Int
    var preview:Config { proposal?.draft ?? source }

    static func check(_ source:Config) -> Self? {
        guard source.error == nil else { return nil }
        var reports = [GestureAudit]()
        for profile in source.profiles {
            guard !Task.isCancelled else { return nil }
            reports.append(GestureAudit(profile,config:source))
        }
        let before = reports.reduce(0) { $0 + $1.collisions }
        let intended = reports.reduce(0) { $0 + $1.intended }
        let proposal = GestureAudit.compareDefaults(source,reports:reports)
        let draft = proposal?.draft ?? source
        guard intended > 0, (proposal?.conflicts ?? before) == 0,
              (proposal?.matches ?? reports.reduce(0) { $0 + $1.matched }) == intended else { return nil }
        var sequence = SequenceAudit()
        for profile in draft.profiles {
            guard !Task.isCancelled else { return nil }
            sequence.check(profile,config:draft)
        }
        guard sequence.issues.isEmpty, sequence.interruptions == sequence.blocked,
              sequence.matched == sequence.expected, sequence.expected > 0 else { return nil }
        return Self(source:source,proposal:proposal,ordinary:reports.reduce(0) { $0 + $1.ordinary },
                    before:before,intended:intended)
    }

    var examples:[Trigger] {
        Studio.edges.filter {
            let route = LiveRoute($0,config:preview,app:"*",pinned:nil,soundEnabled:true)
            return route.supported && route.tuning.usesTurn
        }
    }

    func simulate(_ edge:Trigger,forward:Bool) -> Rehearsal? {
        guard examples.contains(edge) else { return nil }
        return Rehearsal(forward ? .forward:.backward,edge:edge,config:preview,app:"*")
    }
}

/// Draw the same path as the recognizer's example. The highlighted edge,
/// starting ring and moving point deliberately show only one contact.
struct WelcomeTrackpad: View {
    let config: Config
    let edge: Trigger
    let action: Action
    let forward: Bool
    let tuning: Tuning
    var practising = false
    var point: CGPoint?
    @EnvironmentObject private var m: Workspace
    @Environment(\.accessibilityReduceMotion) private var systemReduce
    @Environment(\.colorScheme) private var scheme
    @Environment(\.scenePhase) private var phase
    @State private var step = 40
    private var still: Bool { practising || systemReduce || m.reduce || phase != .active }
    private var dark: Bool { scheme == .dark }
    private var ink: Color { Color(rgb: dark ? 0x78ddff : 0x0d55c8) }
    private var surface: Color { Color(rgb: dark ? 0x122239 : 0xffffff) }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        let base = dark ? [0x253952, 0x0e1b31] : [0xffffff, 0xe8effb]
        let rim = dark ? [0x94a3b9, 0x536174, 0x344356] : [0xffffff, 0xb4c2d6, 0x95a8c3]
        ZStack {
            shape.fill(LinearGradient(colors: base.map { Color(rgb: $0) }, startPoint: .topLeading, endPoint: .bottomTrailing))
                .shadow(color: Color(rgb:0x071934).opacity(dark ? 0.36 : 0.12), radius: 7, y: 4)
            Ribbon(edge: edge, action: action, value: 0.50, impulse: 0, active: false, still: still)
                .padding(2).opacity(practising ? 0.15 : 0.42).clipShape(shape)
                .mask(LinearGradient(colors: [.white, .clear, .clear], startPoint: .center, endPoint: endPoint))
            shape.strokeBorder(LinearGradient(colors: rim.map { Color(rgb: $0) },
                                               startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1.5)
            shape.inset(by: 2).stroke(.primary.opacity(0.11), lineWidth: 0.75)
            if edge.doubleTap { taps } else { motion }
            if let point {
                GeometryReader { geo in
                    Circle().fill(Color(rgb:0x00836a))
                        .overlay(Circle().stroke(.white,lineWidth:2))
                        .overlay(Circle().stroke(Color(rgb:0x00a987).opacity(0.36),lineWidth:4).scaleEffect(1.5))
                        .shadow(color:.black.opacity(0.21),radius:4)
                        .frame(width:16,height:16)
                        .position(x:point.x*geo.size.width,y:point.y*geo.size.height)
                }
            }
        }
        .task(id: still) {
            step = 40
            guard !still else { return }
            for _ in 0..<2 {
                for index in 0...40 {
                    guard !Task.isCancelled else { return }
                    step = index
                    // The two tap pulses must fit inside the recognizer’s 450 ms window.
                    let delay = edge.doubleTap ? 25 : (index == 0 ? 420 : index == 12 ? 230 : index == 40 ? 650 : 31)
                    do { try await Task.sleep(for: .milliseconds(delay)) } catch { return }
                }
            }
        }
    }

    private var endPoint: UnitPoint {
        switch edge {
        case .right: return .trailing
        case .left: return .leading
        case .top: return .top
        case .corner: return .topTrailing
        default: return .bottom
        }
    }

    private var taps: some View {
        GeometryReader { geo in
            let inset = min(config.width * 0.65, 0.08)
            let x = (edge == .corner ? 1-inset : 0.5) * geo.size.width
            let y = (edge == .corner ? inset : 1-inset) * geo.size.height
            let beat = step >= 14 ? step-14 : step-5
            let pulse = !still && (0..<9).contains(beat) ? Double(beat)/9 : 1
            Text("×2")
                .font(.system(size:13,weight:.bold,design:.rounded)).foregroundStyle(ink)
                .position(x:x-31,y:edge == .corner ? max(y,12) : min(y,geo.size.height-12))
            Circle().fill(ink.opacity(0.13)).frame(width:22,height:22).position(x:x,y:y)
            Circle().stroke(ink.opacity(1-pulse),lineWidth:2)
                .frame(width:14+pulse*17,height:14+pulse*17).position(x:x,y:y)
            origin.position(x:x,y:y)
        }
    }

    private var origin: some View {
        Circle().fill(ink)
            .overlay(Circle().stroke(surface,lineWidth:1.8))
            .frame(width:12,height:12)
            .shadow(color:ink.opacity(0.35),radius:3)
    }

    private var motion: some View {
        // This is an instruction diagram. It never creates contact frames.
        let turn = tuning.usesTurn
        let inset = min(tuning.centerTurn ? 0.04 : 0.09,max(0.025,config.width/2))
        let x = edge == .left ? inset : edge == .right ? 1-inset : 0.5
        let y = edge == .top ? inset : edge == .bottom ? 1-inset : 1-(config.start+config.end)/2
        // Leave room for a full stroke even when the side zone is near a corner.
        let positive = edge.vertical && (y < 0.38 || y > 0.62) ? y > 0.5 : forward
        let direction:Double = positive ? 1 : -1
        // Show similar inward distances on the wide and short axes of the pad.
        let dx = edge.vertical ? (edge == .right ? -0.12 : 0.12) : 0
        let dy = edge.vertical ? 0 : (edge == .top ? 0.19 : tuning.centerTurn ? -0.10 : -0.19)
        let arrow = edge.vertical ? (positive ? "up" : "down") : (positive ? "right" : "left")
        return GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            let start = CGPoint(x:x*w, y:y*h)
            let bend = turn ? CGPoint(x:(x+dx)*w,y:(y+dy)*h) : start
            let end = CGPoint(x:edge.vertical ? bend.x : (x+direction*0.29)*w,
                              y:edge.vertical ? min(0.86,max(0.14,y-direction*0.29))*h : bend.y)
            let firstLeg = turn && step < 12
            let fraction = CGFloat(firstLeg ? step : turn ? step-12 : step) / (firstLeg ? 12 : turn ? 28 : 40)
            let amount = fraction * fraction * (3 - 2 * fraction)
            let a = firstLeg ? start : bend
            let b = firstLeg ? bend : end
            let point = CGPoint(x:a.x+(b.x-a.x)*amount,y:a.y+(b.y-a.y)*amount)
            let track = Path { line in
                line.move(to:start)
                if turn { line.addLine(to:bend) }
                line.addLine(to:end)
            }
            let trail = Path { line in
                line.move(to:start)
                if turn && !firstLeg { line.addLine(to:bend) }
                line.addLine(to:point)
            }
            Capsule().fill(ink.opacity(0.80))
                .frame(width:edge.vertical ? 3 : w*0.52,height:edge.vertical ? h*min(0.52,config.end-config.start) : 3)
                .position(x:edge == .right ? w-2 : edge == .left ? 2 : w/2,
                          y:edge == .top ? 2 : edge == .bottom ? h-2 : start.y)
            track.stroke(ink.opacity(0.28),style:StrokeStyle(lineWidth:2.5,lineCap:.round,lineJoin:.round))
            trail.stroke(ink,style:StrokeStyle(lineWidth:2.8,lineCap:.round,lineJoin:.round))
            Circle().fill(ink.opacity(0.13)).frame(width:22,height:22).position(start)
            origin.position(start)
            Image(systemName:"chevron." + arrow).font(.system(size:13,weight:.bold))
                .foregroundStyle(ink).position(end)
            if !still && step < 40 {
                Circle().fill(surface)
                    .overlay(Circle().stroke(ink,lineWidth:2.4))
                    .shadow(color:ink.opacity(0.48),radius:4)
                    .frame(width:12,height:12).position(point)
            }
        }
    }
}
