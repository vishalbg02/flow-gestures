import Foundation

// Offline benchmark. The only dependencies are FlowCore and the monotonic clock.
// Timed regions contain a single call to the actual router. All frames, app IDs
// and modifier states are synthetic. No helper, GUI, device or action adapter.
private struct Times {
    var samples: [UInt64] = []

    func report(_ label: String, count: Int) {
        precondition(samples.count == count && count >= 1000)
        let sorted = samples.sorted()
        func at(_ percent: Int) -> UInt64 {
            sorted[(count * percent + 99) / 100 - 1]
        }
        print("\(label) n=\(count) p50=\(at(50)) p95=\(at(95)) max=\(at(100)) ns")
        if at(95) >= 5_000_000 { print("Review p95 at or above the proposed 5 ms target.") }
    }
}

@main private enum CheckLatency {
    static func main() {
        print("Synthetic LiveRouter timings in nanoseconds. No device or UI timing.")
        for count in [5,100] {
            var config = Config()
            while config.profiles.count < count {
                let i = config.profiles.count
                config.profiles.append(Profile("example.app\(i)","Fixture \(i)",config.profiles[0].tools))
            }
            // Force the lookup to reach the last profile even in the small set.
            let app = config.profiles[count-1].id
            for edge in Studio.edges {
                config.update(edge,app:app,action:config.profiles[0].bindings[edge],
                              tuning:Tuning(key:edge.vertical ? nil : .option,
                                            fresh:!edge.vertical,gain:1,inward:true))
            }
            precondition(config.error == nil)
            var down = Times(), lift = Times(), cancel = Times()
            for round in -16..<500 {
                for edge in Studio.edges {
                    let key: Press = edge.vertical ? .clear : .one(.option)
                    for direction in [-1.0,1.0] {
                        func point(_ t: Double,_ inset: Double,_ travel: Double) -> Frame {
                            let along = 0.5 + direction * travel
                            let across = edge == .right || edge == .top ? 1-inset : inset
                            return edge.vertical ? Frame(t,across,along) : Frame(t,along,across)
                        }
                        let start = point(1,0.04,0)
                        let bend = point(1.03,0.12,0)
                        let slide = point(1.06,0.12,0.22)
                        let up = Frame(1.09,0,0,count:0)
                        let extra = Frame(1.08,slide.x,slide.y,count:2)
                        for interrupted in [false,true] {
                            var router = LiveRouter()
                            router.sample(.clear,at:0,button:false)
                            router.sample(key,at:0.9,button:false)
                            let first = clock_gettime_nsec_np(CLOCK_UPTIME_RAW)
                            let initial = router.receive(start,config:config,app:app,current:key,soundEnabled:true)
                            let elapsed = clock_gettime_nsec_np(CLOCK_UPTIME_RAW) - first
                            precondition(initial == nil && router.zone == edge)
                            if round >= 0 { down.samples.append(elapsed) }
                            for frame in [bend,slide] {
                                let value = router.receive(frame,config:config,app:app,current:key,soundEnabled:true)
                                precondition(value == nil && !router.cancelled)
                            }
                            let decisive = interrupted ? extra : up
                            let before = clock_gettime_nsec_np(CLOCK_UPTIME_RAW)
                            let result = router.receive(decisive,config:config,app:app,current:key,soundEnabled:true)
                            let latency = clock_gettime_nsec_np(CLOCK_UPTIME_RAW) - before
                            if interrupted {
                                precondition(result == nil && router.cancelled && router.preview == nil)
                                if round >= 0 { cancel.samples.append(latency) }
                            } else {
                                precondition(router.matched == edge && router.travel * direction > 0)
                                switch (edge,result) {
                                case (.right,.volume), (.left,.brightness), (.top,.tools): break
                                case (.bottom,.media(let command)):
                                    precondition(command == (direction > 0 ? .next : .previous))
                                default: preconditionFailure("Unexpected simulated action")
                                }
                                if round >= 0 { lift.samples.append(latency) }
                            }
                            let trailing = router.receive(up,config:config,app:app,current:key,soundEnabled:true)
                            precondition(trailing == nil && router.matched == nil)
                        }
                    }
                }
            }
            print("\(count) profiles, four edges, both directions")
            down.report("Contact",count:8000)
            lift.report("Lift",count:4000)
            cancel.report("Second finger",count:4000)
        }
    }
}
