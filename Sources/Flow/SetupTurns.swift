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
    @State private var began: Date?
    private var still: Bool { practising || systemReduce || m.reduce || phase != .active }
    private var ink: Color { Color(rgb:scheme == .dark ? 0xfdfcf8:0x161614) }
    private var paper: Color { Color(rgb:scheme == .dark ? 0x2a2a26:0xf3f0e8) }
    private var accent: Color { action.warm ? Ink.ember:scheme == .dark ? Ink.azure:Ink.action }

    var body: some View {
        ZStack {
            PadSlab()
            Ribbon(edge:edge,action:action,value:0.5,impulse:0,active:false,still:systemReduce || m.reduce,quiet:practising)
                .clipShape(RoundedRectangle(cornerRadius:15,style:.continuous)).padding(1)
            // Two passes at display rate, then the clock stops.
            TimelineView(.animation(paused:began == nil)) { time in
                let step = began.map { Self.step(time.date.timeIntervalSince($0),taps:edge.doubleTap,turn:tuning.usesTurn) } ?? 40
                if edge.doubleTap { taps(step) } else { motion(step) }
            }
            if let point {
                GeometryReader { geo in
                    Circle().fill(Color(rgb:0x00836a)).overlay(Circle().strokeBorder(.white,lineWidth:2.5))
                        .frame(width:20,height:20)
                        .position(x:point.x*geo.size.width,y:point.y*geo.size.height)
                }
            }
        }
        .task(id: still) {
            began = nil
            guard !still else { return }
            began = Date()
            do { try await Task.sleep(for:.seconds(2*Self.pass(taps:edge.doubleTap,turn:tuning.usesTurn))) } catch { return }
            began = nil
        }
    }

    /// The two tap pulses must fit inside the recognizer’s 450 ms window.
    static func pass(taps:Bool,turn:Bool) -> Double { taps ? 1 : turn ? 2.54 : 2.31 }
    /// Position 0...40 along the example: rest, move in, pause at the bend, slide, rest.
    static func step(_ elapsed:Double,taps:Bool,turn:Bool) -> Double {
        let pass = pass(taps:taps,turn:turn)
        guard elapsed.isFinite, elapsed < pass*2 else { return 40 }
        let t = max(0,elapsed).truncatingRemainder(dividingBy:pass)
        if taps { return t*40 }
        let moving = max(0,t-0.42), bend = 12*0.031
        if !turn || moving <= bend { return min(40,moving/0.031) }
        return min(40,12+max(0,moving-bend-0.23)/0.031)
    }

    private func taps(_ step:Double) -> some View {
        GeometryReader { geo in
            let inset = min(config.width * 0.65, 0.08)
            let x = (edge == .corner ? 1-inset : 0.5) * geo.size.width
            let y = (edge == .corner ? inset : 1-inset) * geo.size.height
            let beat = step >= 14 ? step-14 : step-5
            let pulse = !still && beat >= 0 && beat < 9 ? beat/9 : 1
            Text("×2")
                .font(.system(size:13,weight:.heavy)).foregroundStyle(ink)
                .padding(.horizontal,5).background(paper,in:RoundedRectangle(cornerRadius:4))
                .position(x:x-34,y:edge == .corner ? max(y,14) : min(y,geo.size.height-14))
            Circle().fill(paper).frame(width:26,height:26).position(x:x,y:y)
            Circle().stroke(ink.opacity(1-pulse),lineWidth:2.5)
                .frame(width:14+pulse*17,height:14+pulse*17).position(x:x,y:y)
            origin.position(x:x,y:y)
        }
    }

    private var origin: some View {
        Circle().fill(accent).overlay(Circle().strokeBorder(ink,lineWidth:2.5)).frame(width:16,height:16)
    }

    private func motion(_ step:Double) -> some View {
        // This is an instruction diagram. It never creates contact frames.
        let turn = tuning.usesTurn
        let inset = min(tuning.centerTurn || tuning.isEasy ? 0.04 : 0.09,max(0.025,config.width/2))
        let x = edge == .left ? inset : edge == .right ? 1-inset : 0.5
        let y = edge == .top ? inset : edge == .bottom ? 1-inset : 1-(config.start+config.end)/2
        // Leave room for a full stroke even when the side zone is near a corner.
        let positive = edge.vertical && (y < 0.38 || y > 0.62) ? y > 0.5 : forward
        let direction:Double = positive ? 1 : -1
        // Show similar inward distances on the wide and short axes of the pad.
        let dx = edge.vertical ? (edge == .right ? -0.12 : 0.12) : 0
        let dy = edge.vertical ? 0 : (edge == .top ? 0.19 : tuning.centerTurn ? -0.10 : -0.19)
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
            let head = arrow(at:end,vertical:edge.vertical,direction:direction)
            Rectangle().fill(accent)
                .frame(width:edge.vertical ? 5 : w*0.52,height:edge.vertical ? h*min(0.52,config.end-config.start) : 5)
                .position(x:edge == .right ? w-2.5 : edge == .left ? 2.5 : w/2,
                          y:edge == .top ? 2.5 : edge == .bottom ? h-2.5 : start.y)
            // A paper margin keeps the path readable where it crosses the ribbon.
            track.stroke(paper,style:StrokeStyle(lineWidth:11,lineCap:.round,lineJoin:.round))
            head.stroke(paper,style:StrokeStyle(lineWidth:7,lineJoin:.round))
            track.stroke(ink.opacity(0.32),style:StrokeStyle(lineWidth:3.5,lineCap:.round,lineJoin:.round))
            trail.stroke(ink,style:StrokeStyle(lineWidth:3.5,lineCap:.round,lineJoin:.round))
            head.fill(ink)
            origin.position(start)
            if !still && step < 40 {
                Circle().fill(paper).overlay(Circle().strokeBorder(ink,lineWidth:3))
                    .frame(width:18,height:18).position(point)
            }
        }
    }

    private func arrow(at tip:CGPoint,vertical:Bool,direction:Double) -> Path {
        Path { path in
            let forward = vertical ? CGPoint(x:0,y:-direction):CGPoint(x:direction,y:0)
            path.move(to:CGPoint(x:tip.x+forward.x*9,y:tip.y+forward.y*9))
            path.addLine(to:CGPoint(x:tip.x-forward.x*4+forward.y*7,y:tip.y-forward.y*4+forward.x*7))
            path.addLine(to:CGPoint(x:tip.x-forward.x*4-forward.y*7,y:tip.y-forward.y*4-forward.x*7))
            path.closeSubpath()
        }
    }
}
