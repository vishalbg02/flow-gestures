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

struct SetupTurnPreview: View {
    @EnvironmentObject private var m: Workspace
    @Environment(\.accessibilityReduceMotion) private var systemReduce
    @Environment(\.colorScheme) private var scheme
    @State private var selected = Trigger.right
    @State private var forward = true
    @State private var replay = 0
    @State private var hovered: Trigger?

    // The welcome tour always illustrates the built-in gestures. Returning to
    // Learn FLOW must never require a profile change, input access or a device.
    private let config: Config
    init(config: Config = .factory) { self.config = config }

    private var still: Bool { systemReduce || m.reduce }
    private var dark: Bool { scheme == .dark }
    private var accent: Color { Color(rgb: dark ? 0x8bcaff : 0x1553b8) }
    private var detail: Color { Color(rgb: dark ? 0xb6c4d8 : 0x505f76) }

    var body: some View {
        let route = LiveRoute(selected, config: config, app: "*", pinned: nil, soundEnabled: true)
        HStack(spacing: 24) {
            VStack(alignment: .leading, spacing: 3) {
                ForEach(Studio.edges) { edge in
                    lesson(edge)
                }
            }
            .frame(minWidth: 165, idealWidth: 218, maxWidth: 245)
            .layoutPriority(1)
            VStack(spacing: 17) {
                WelcomeTrackpad(config: config, edge: selected, action: route.match.action, forward: forward)
                    .id(replay)
                    .frame(maxWidth: 290)
                    .aspectRatio(1.62, contentMode: .fit)
                    .frame(maxHeight: 178)
                    .accessibilityHidden(true)
                Text(Self.instruction(route, forward: forward))
                    .font(.system(size: 14, weight: .medium))
                    .multilineTextAlignment(.center)
                    .lineLimit(3, reservesSpace: true)
                    .frame(maxWidth: 368)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel(selected.rawValue + ". " + Self.instruction(route, forward: forward))
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func lesson(_ edge: Trigger) -> some View {
        let action = config.resolve(edge, app: "*").action
        let title = action == .tracks ? "Music" : action.rawValue
        let active = selected == edge
        let shape = RoundedRectangle(cornerRadius: 13, style: .continuous)
        return Button {
            if active { forward.toggle() }
            else { selected = edge; forward = true }
            replay += 1
        } label: {
            HStack(spacing: 13) {
                Image(systemName: action.icon)
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(active ? accent : detail)
                    .frame(width: 26)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.system(size: 15, weight: .semibold))
                    Text(edge.rawValue).font(.system(size: 13)).foregroundStyle(detail)
                }
                Spacer(minLength: 0)
                if active {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(accent)
                }
            }
            .padding(.horizontal, 14)
            .frame(height: 59)
            .background(shape.fill(active ? accent.opacity(dark ? 0.15 : 0.09) :
                                    Color.primary.opacity(hovered == edge ? 0.045 : 0)))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title + ", " + edge.rawValue.lowercased())
        .accessibilityAddTraits(active ? .isSelected : [])
        .accessibilityHint(active ? "Show the other direction" : "Show this gesture")
        .help(active ? "Show the other direction" : "Show the gesture for \(title)")
        .onHover { over in
            if over { hovered = edge }
            else if hovered == edge { hovered = nil }
        }
        .animation(still ? nil : .easeOut(duration: 0.16), value: active)
        .animation(still ? nil : .easeOut(duration: 0.12), value: hovered == edge)
    }

    static func instruction(_ route: LiveRoute, forward: Bool) -> String {
        let edge = route.trigger
        let key = route.tuning.key.map { "Hold \($0.rawValue), then touch" } ?? "Touch"
        let start = edge.vertical ? "the \(edge.rawValue.lowercased())" : "the middle of the \(edge.rawValue.lowercased())"
        let turn = edge.vertical ? (forward ? "up" : "down") : (forward ? "right" : "left")
        return "\(key) \(start). Move \(route.inwardDirection) about 1 cm, slide \(turn), then lift."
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
    @EnvironmentObject private var m: Workspace
    @Environment(\.accessibilityReduceMotion) private var systemReduce
    @Environment(\.colorScheme) private var scheme
    @Environment(\.scenePhase) private var phase
    @State private var step = 40
    private var still: Bool { systemReduce || m.reduce || phase != .active }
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
            motion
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
                .position(point)
        }
    }
}
