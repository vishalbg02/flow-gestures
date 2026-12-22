import Foundation

/// The comparison uses the real recognizer on the same synthetic contact twice.
/// Only the motion requirement changes. No modifier, helper or action is involved.
package enum Movement: String, CaseIterable {
    case straight = "Straight"
    case turn = "Inward turn"
    case diagonal = "Diagonal"

    package var explanation: String {
        switch self {
        case .straight: "A straight slide and ordinary pointing can look identical."
        case .turn: "Move toward the center first. Without lifting, turn up or down."
        case .diagonal: "A diagonal crosses both axes at once. The turn rule needs two separate movements."
        }
    }

    package func frames(edge: Trigger, up: Bool, config: Config) -> [Frame] {
        let right = edge == .right
        let inset = min(config.width * 0.5, 0.038)
        let gap = config.excludeCorners == true ? config.width : inset
        let low = max(config.start, gap + 0.001)
        let high = min(config.end, right ? 1 - config.width - 0.001 : 1 - gap - 0.001)
        let y = high > low ? min(high, max(low, up ? 0.35 : 0.65)) : (config.start + config.end)/2
        let length = min(0.35, up ? 1-y : y)
        return (0...40).map { index in
            let t = Double(index) / 40
            let dx: Double, dy: Double
            switch self {
            case .straight: dx = 0; dy = t
            case .turn: dx = min(1,t/0.30); dy = max(0,(t-0.30)/0.70)
            case .diagonal: dx = t; dy = t
            }
            let x = inset + dx * 0.083
            if edge == .top || edge == .bottom {
                return Frame(t*0.8,0.5+(up ? 0.25:-0.25)*dy,edge == .top ? 1-x:x)
            }
            return Frame(t * 0.8, right ? 1-x : x, y + (up ? length : -length)*dy)
        }
    }

    package static func match(_ frames: [Frame], edge: Trigger, config: Config, turn: Bool) -> Detection? {
        guard edge.vertical, let last = frames.last else { return nil }
        // A recognized start is not yet a completed slide. Run the whole path,
        // including lift, through the same cancellation and distance checks as live input.
        var simulation = config
        simulation.update(edge,app:"*",tuning:Tuning(key:nil,fresh:false,gain:1,inward:turn))
        var router = LiveRouter()
        for frame in frames {
            _ = router.receive(frame,config:simulation,app:"*",current:.clear)
        }
        if last.count > 0 {
            _ = router.receive(Frame(last.time+0.008,0,0,count:0),config:simulation,app:"*",current:.clear)
        }
        guard router.matched == edge else { return nil }
        return Detection(trigger:edge,delta:router.travel,fresh:false,first:true)
    }
}
