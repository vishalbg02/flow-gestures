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
    var turn = true
    var practising = false
    var point: CGPoint?
    @EnvironmentObject private var m: Workspace
    @Environment(\.accessibilityReduceMotion) private var systemReduce
    @Environment(\.colorScheme) private var scheme
    @Environment(\.scenePhase) private var phase
    @State private var step = 40
    private var still: Bool { practising || systemReduce || m.reduce || phase != .active }
    private var dark: Bool { scheme == .dark }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        let base = dark ? [0x263343, 0x131f2d] : [0xffffff, 0xe3ebf6]
        let rim = dark ? [0x94a3b9, 0x536174, 0x344356] : [0xffffff, 0xb4c2d6, 0x95a8c3]
        ZStack {
            shape.fill(LinearGradient(colors: base.map { Color(rgb: $0) }, startPoint: .topLeading, endPoint: .bottomTrailing))
                .shadow(color: .black.opacity(dark ? 0.35 : 0.13), radius: 9, y: 6)
            Ribbon(edge: edge, action: action, value: 0.50, impulse: 0, active: false, still: still)
                .padding(2).opacity(0.65).clipShape(shape)
                .mask(LinearGradient(colors: [.white, .white, .clear], startPoint: .center, endPoint: endPoint))
            shape.strokeBorder(LinearGradient(colors: rim.map { Color(rgb: $0) },
                                               startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1.5)
            shape.inset(by: 2).stroke(.primary.opacity(0.11), lineWidth: 0.75)
            if edge.doubleTap {
                GeometryReader { geo in
                    let x = edge == .corner ? 0.94 : 0.5
                    let y = edge == .corner ? 0.08 : 0.93
                    let radius = !still && (step % 20 < 7) ? 30.0 : 22.0
                    ZStack {
                        Circle().stroke(Color.accentColor,lineWidth:2).frame(width:radius,height:radius)
                        Circle().fill(Color.accentColor).frame(width:9,height:9)
                    }
                    .position(x:x*geo.size.width,y:y*geo.size.height)
                }
            } else { motion }
            if let point {
                GeometryReader { geo in
                    Circle().fill(Color(rgb:0x00a987))
                        .overlay(Circle().stroke(.white,lineWidth:2))
                        .shadow(color:.black.opacity(0.24),radius:4)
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
                    let delay = index == 0 ? 420 : index == 12 ? 230 : index == 40 ? 650 : 31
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
        default: return .bottom
        }
    }

    private var motion: some View {
        // This is an instruction diagram. It never creates contact frames.
        let inset = min(0.09,max(0.025,config.width/2))
        let x = edge == .left ? inset : edge == .right ? 1-inset : 0.5
        let y = edge == .top ? inset : edge == .bottom ? 1-inset : 1-(config.start+config.end)/2
        let direction:Double = forward ? 1 : -1
        let dx = edge.vertical ? (edge == .right ? -0.085 : 0.085) : 0
        let dy = edge.vertical ? 0 : (edge == .top ? 0.10 : -0.10)
        let tint = Color(rgb: dark ? 0x7bddff : 0x115acc)
        let arrow = edge.vertical ? (forward ? "up" : "down") : (forward ? "right" : "left")
        return GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            let start = CGPoint(x:x*w, y:y*h)
            let bend = turn ? CGPoint(x:(x+dx)*w,y:(y+dy)*h) : start
            let end = CGPoint(x:edge.vertical ? bend.x : (x+direction*0.29)*w,
                              y:edge.vertical ? min(0.86,max(0.14,y-direction*0.29))*h : bend.y)
            let firstLeg = turn && step < 12
            let amount = CGFloat(firstLeg ? step : turn ? step-12 : step) / (firstLeg ? 12 : turn ? 28 : 40)
            let a = firstLeg ? start : bend
            let b = firstLeg ? bend : end
            let point = CGPoint(x:a.x+(b.x-a.x)*amount,y:a.y+(b.y-a.y)*amount)
            Capsule().fill(tint.opacity(0.8))
                .frame(width: edge.vertical ? 3 : w * 0.60, height: edge.vertical ? h * 0.65 : 3)
                .position(x: edge == .right ? w - 2 : edge == .left ? 2 : w / 2,
                          y: edge == .top ? 2 : edge == .bottom ? h - 2 : h / 2)
            Path { line in
                line.move(to: start)
                line.addLine(to: edge.vertical ? CGPoint(x: end.x, y: start.y) : CGPoint(x: start.x, y: end.y))
                line.addLine(to: end)
            }
            .stroke(tint, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
            Circle().fill(dark ? .black : .white)
                .overlay(Circle().stroke(tint, lineWidth: 2)).frame(width: 8, height: 8)
                .position(start)
            Image(systemName: "chevron." + arrow).font(.system(size: 14, weight: .bold))
                .foregroundStyle(tint)
                .position(x: end.x + (edge.vertical ? 0 : forward ? 13 : -13),
                          y: end.y + (edge.vertical ? (forward ? -13 : 13) : 0))
            Circle().fill(Color(rgb: 0x1869fa))
                .overlay(Circle().stroke(.white, lineWidth: 2))
                .shadow(color: .blue.opacity(0.6), radius: 5)
                .frame(width: 13, height: 13)
                .position(point).opacity(practising ? 0 : 1)
        }
    }
}
