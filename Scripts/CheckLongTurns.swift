import Foundation

/// Model the same physical stroke along either axis of a 121.94 × 74.08 mm pad.
/// Run with Scripts/check-turn-curves.sh. No device input or action dispatch.
@main enum CheckLongTurns {
    static let config = Config.personal

    struct Stroke {
        let edge: Trigger
        let sign, depth, length, radius, jitter: Double
        let samples: Int

        func matches() -> Bool {
            let side = edge.vertical
            let key: Press = side ? .clear : .one(.option)
            let bend = radius * min(depth, length * 0.7)
            let arc = Double.pi / 2 * bend
            let distance = depth + length - 2 * bend + arc
            var router = LiveRouter()
            for i in 0...samples {
                let step = Double(i)
                let d = step / Double(samples) * distance
                let angle = min(Double.pi / 2, max(0, (d - depth + bend) / max(0.001, bend)))
                let inward = min(depth - bend, d) + bend * sin(angle)
                let along = bend * (1 - cos(angle)) + max(0, d - (depth - bend + arc))
                let across = 0.035 + inward / (side ? 121.94 : 74.08) + jitter * sin(step)
                let y = 0.5 + sign * along / (side ? 74.08 : 121.94) + jitter * cos(step)
                let x = edge == .right || edge == .top ? 1 - across : across
                let frame = Frame(11 + step * 0.008, side ? x : y, side ? y : x)
                let result = router.receive(frame, config:config, app:"*", current:key, soundEnabled:true)
                precondition(result == nil, "Unexpected action before lift in \(self)")
            }
            let lift = Frame(11 + Double(samples + 1) * 0.008, 0, 0, count:0)
            guard router.receive(lift, config:config, app:"*", current:key, soundEnabled:true) != nil else {
                return false
            }
            precondition(router.matched == edge && router.travel * sign > 0, "Wrong action in \(self)")
            return true
        }
    }

    static func main() {
        var total = 0, misses = 0
        for edge in [Trigger.left, .right, .top, .bottom] {
            let before = misses
            for depth in [10.0, 12.5, 15, 17.5, 20] {
                for sign in [-1.0, 1.0] {
                    for radius in [0.0, 0.25, 0.5, 0.75, 1.0] {
                        for length in [20.0, 25, 30] {
                            for samples in [10, 14, 20, 32, 80] {
                                for jitter in [0.0, 0.0015] {
                                    let stroke = Stroke(edge:edge, sign:sign, depth:depth, length:length,
                                                        radius:radius, jitter:jitter, samples:samples)
                                    total += 1
                                    if !stroke.matches() {
                                        // Keep known ambiguous full-radius side arcs visible.
                                        // Every stroke with a distinct lead must work.
                                        precondition(edge.vertical && radius == 1, "Missed \(stroke)")
                                        misses += 1
                                    }
                                }
                            }
                        }
                    }
                }
            }
            print("\(edge) missed \(misses - before) of 1500 long turns")
            precondition(misses - before <= 23, "Side arc regression")
        }
        print("Long turns matched \(total - misses) of \(total)")
        precondition(total == 6000)
    }
}
