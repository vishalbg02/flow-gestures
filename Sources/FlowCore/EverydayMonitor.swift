/// Only aggregates cross the recording boundary. Dictionary keys are the
/// physical zone at touchdown and the matched trigger on release, respectively.
package struct EverydayCounts: Codable, Equatable {
    package fileprivate(set) var episodes = 0
    package fileprivate(set) var multi = 0
    package fileprivate(set) var activeMinutes = 0
    package fileprivate(set) var starts: [String:Int] = [:]
    package fileprivate(set) var proposals: [String:Int] = [:]
    package fileprivate(set) var previews = 0
    package var matches: Int { proposals.values.reduce(0,+) }
    package init() {}
}

/// Shadow the automatic profile with simulated sound support. A proposal
/// increments one counter. No device, pointer, feedback or action driver exists here.
package struct EverydayMonitor {
    package private(set) var counts = EverydayCounts()
    private let config: Config
    private let excluded: Set<String>
    private var router = LiveRouter()
    private var minutes = Set<Int>()
    private var contactApp: String?
    private var skipUntilLift = false
    private var multiple = false
    private var previewed = false

    package init(config:Config) {
        self.config = config
        excluded = Set(config.profiles.filter(\.excluded).map(\.id))
    }

    package mutating func sample(_ key:Press, at time:Double, button:Bool) {
        router.sample(key,at:time,button:button)
    }

    /// The transport waits for lift across interruptions, so the next
    /// delivered contact is new. Discard pending tap pairs and modifier age.
    package mutating func interrupt() {
        contactApp = nil
        skipUntilLift = false
        router = LiveRouter()
    }

    package mutating func receive(_ frame:Frame, app:String, key:Press, button:Bool, elapsed:Double) {
        guard !frame.approaching else { return }
        if skipUntilLift || app.isEmpty || app == "com.apple.loginwindow" || excluded.contains(app)
            || (contactApp != nil && contactApp != app) {
            interrupt()
            skipUntilLift = frame.count > 0
            return
        }
        if frame.count > 0 {
            if contactApp == nil {
                contactApp = app
                multiple = false
                previewed = false
                counts.episodes += 1
                if frame.count == 1, let zone = Recognizer().zone(frame,config) {
                    counts.starts[zone.rawValue,default:0] += 1
                }
            }
            if frame.count > 1 && !multiple {
                multiple = true
                counts.multi += 1
            }
            if elapsed >= 0, let minute = Int(exactly:(elapsed/60).rounded(.down)) {
                minutes.insert(minute)
                counts.activeMinutes = minutes.count
            }
        } else {
            guard contactApp != nil else { return }
            contactApp = nil
        }
        let proposed = router.receive(frame,config:config,app:app,current:key,button:button,soundEnabled:true) != nil
        if !previewed && router.preview != nil {
            previewed = true
            counts.previews += 1
        }
        if proposed, frame.count == 0, let trigger = router.matched {
            counts.proposals[trigger.rawValue,default:0] += 1
        }
    }
}
