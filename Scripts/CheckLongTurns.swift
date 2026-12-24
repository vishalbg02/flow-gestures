import Foundation

/// Model the same physical stroke along either axis of a 121.94 × 74.08 mm pad.
/// Run with Scripts/check-turn-curves.sh. No device input or action dispatch.
@main enum CheckLongTurns {
    static let config = Config.personal

    struct Stroke {
        let edge: Trigger
        let sign, depth, length, radius, jitter, offset, phase: Double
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
                let across = offset + inward / (side ? 121.94 : 74.08) + jitter * sin(step + phase)
                let y = 0.5 + sign * along / (side ? 74.08 : 121.94) + jitter * cos(step + phase)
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
        check(depths:[10,12.5,15,17.5,20], lengths:[20,25,30], counts:[10,14,20,32,80],
              jitter:[0,0.0015], offset:0.035, phase:0, expected:6000)
        // Different initial position, sampling intervals and noise phase.
        check(depths:[10.5,12,14.5,16,19.5], lengths:[21,24.5,29], counts:[11,16,23,39,76],
              jitter:[0,0.001,0.0015,0.002], offset:0.045, phase:1.1, expected:12000)
    }

    static func check(depths:[Double], lengths:[Double], counts:[Int], jitter:[Double],
                      offset:Double, phase:Double, expected:Int) {
        var total = 0
        for edge in [Trigger.left, .right, .top, .bottom] {
            let before = total
            for depth in depths {
                for sign in [-1.0, 1.0] {
                    for radius in [0.0, 0.25, 0.5, 0.75, 1.0] {
                        for length in lengths {
                            for samples in counts {
                                for noise in jitter {
                                    let stroke = Stroke(edge:edge, sign:sign, depth:depth, length:length,
                                                        radius:radius, jitter:noise, offset:offset,
                                                        phase:phase, samples:samples)
                                    total += 1
                                    precondition(stroke.matches(), "Missed \(stroke)")
                                }
                            }
                        }
                    }
                }
            }
            precondition(total - before == expected / 4)
            print("\(edge) matched all \(total - before) long turns")
        }
        print("Long turns matched \(total) of \(expected)")
        precondition(total == expected)
    }
}
