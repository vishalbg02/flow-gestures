import Foundation

// Run via Scripts/check-app-routes.sh, optionally passing settings.json. This
// links only FlowCore. No GUI, contact helper, output device or action driver.
private struct Sample {
    let frame:Frame
    let button:Bool
}
private struct Trace {
    let name:String
    let samples:[Sample]

    static func load(_ path:String) throws -> [Trace] {
        let text = try String(contentsOfFile:path,encoding:.utf8)
        var traces = [Trace](), names = Set<String>(), name = "", samples = [Sample]()
        for line in text.split(separator:"\n") {
            if line.first == "@" {
                try require(name.isEmpty && samples.isEmpty,"Unfinished trace")
                name = String(line.dropFirst())
                try require(!name.isEmpty && names.insert(name).inserted,"Duplicate trace")
            } else if line == "." {
                try require(!samples.isEmpty && !name.isEmpty,"Empty trace")
                traces.append(Trace(name:name,samples:samples))
                name = ""
                samples = []
            } else {
                let parts = line.split(separator:" ")
                guard parts.count == 7, ["0","1"].contains(parts.last),
                      let frame = Frame(line:"F 1 " + parts.prefix(6).joined(separator:" ") + " 0")
                else { throw Failure("Invalid trace sample") }
                samples.append(Sample(frame:frame,button:parts[6] == "1"))
            }
        }
        try require(name.isEmpty && samples.isEmpty,"Truncated trace")
        return traces
    }

    // The composed fixture starts on the right. Preserve time, contact identity,
    // extra fingers, and the recorded bend. Rotate only these synthetic controls.
    func projected(_ edge:Trigger) -> [Frame] {
        samples.map { sample in
            let f = sample.frame
            let x:Double, y:Double
            switch edge {
            case .right: (x,y) = (f.x,f.y)
            case .left: (x,y) = (1-f.x,f.y)
            case .top: (x,y) = (f.y,f.x)
            case .bottom: (x,y) = (f.y,1-f.x)
            default: preconditionFailure()
            }
            return Frame(f.time,x,y,count:f.count,id:f.id)
        }
    }
}

private struct Failure:Error {
    let message:String
    init(_ message:String) { self.message = message }
}
private func require(_ ok:Bool,_ message:@autoclosure () -> String) throws {
    if !ok { throw Failure(message()) }
}

/// Keyboard states are synthetic. Sampled buttons and contacts remain unchanged.
private enum Condition {
    case none, fresh(Key), held(Key), precision, mixed
    static let all:[Self] = [.none] + Key.allCases.map(Self.fresh) + Key.allCases.map(Self.held) + [.precision,.mixed]

    var press:Press {
        switch self {
        case .none: return .clear
        case .fresh(let k),.held(let k): return .one(k)
        case .precision: return .precision
        case .mixed: return .mixed
        }
    }

    var label:String {
        switch self {
        case .none: return "no key"
        case .fresh(let k): return "simulated fresh " + k.rawValue
        case .held(let k): return "simulated held " + k.rawValue
        case .precision: return "simulated Shift + Option"
        case .mixed: return "simulated conflicting keys"
        }
    }
}

private struct Results {
    var records = 0, proposals = 0, previewFrames = 0, expectedTaps = 0
    var bottomActions = 0, bottomPreviews = 0
    var sources = [String:Int]()
    var intended = 0, negative = 0, interruptions = 0, contextChanges = 0
    var positive = 0, reversed = 0, reversals = 0, slanted = 0

    // Preserve all recorded contacts, timestamps, buttons, releases and EOF.
    // No lift is inserted at a partial EOF. Held modifiers predate the trace.
    mutating func replay(_ trace:Trace,config:Config,app:String,condition:Condition) throws {
        var router = LiveRouter(), down = false
        let key = condition.press
        let continuous:Bool
        if case .held = condition, let first = trace.samples.first {
            continuous = true
            router.sample(.clear,at:first.frame.time-1.01,button:false)
            router.sample(key,at:first.frame.time-1,button:false)
        } else { continuous = false }
        records += 1
        // Edgy includes a deliberate top-right double tap. With its exact
        // modifier held, the new default must recognize it once on final lift.
        let corner = LiveRoute(.corner,config:config,app:app,pinned:nil,soundEnabled:true)
        let expectsCorner = trace.name == "garavitgabriel/edgy/double-tap-top-right.json"
            && continuous && !corner.tuning.fresh && corner.tuning.key.map(Press.one) == key
            && corner.supported
        var recognizedCorner = false
        for sample in trace.samples {
            let f = sample.frame
            if !f.approaching {
                if !continuous && !down && f.count > 0 {
                    router.sample(.clear,at:f.time-0.002,button:false)
                    router.sample(key,at:f.time-0.001,button:false)
                }
                down = f.count > 0
            }
            let effect = router.receive(f,config:config,app:app,current:key,button:sample.button,soundEnabled:true)
            if router.preview != nil {
                previewFrames += 1
                if router.zone == .bottom { bottomPreviews += 1 }
                sources["\(trace.name) • \(condition.label) • \(router.zone?.rawValue ?? "unknown") • preview frames",default:0] += 1
            }
            if let effect {
                try require(f.count == 0,"Public proposal before release")
                if expectsCorner {
                    try require(!recognizedCorner && router.matched == .corner &&
                                f.time == trace.samples.last?.frame.time &&
                                effect == corner.effect(delta:0,config:config),"Incorrect recorded double tap")
                    recognizedCorner = true
                    expectedTaps += 1
                    continue
                }
                proposals += 1
                if router.matched == .bottom || router.matched == .media { bottomActions += 1 }
                sources["\(trace.name) • \(condition.label) • \(router.matched?.rawValue ?? "unknown") • proposals",default:0] += 1
            }
        }
        try require(recognizedCorner == expectsCorner,"Missed recorded double tap with held key")
    }

    mutating func control(_ path:[Frame],trace:Trace,edge:Trigger,config:Config,app:String,
                          changeTo:String?,profile:Int) throws {
        var router = LiveRouter()
        let tuning = config.tuning(for:edge,app:app)
        let key = tuning.key.map(Press.one) ?? .clear
        let rule = config.resolve(edge,app:app)
        let extra = trace.name.hasSuffix("-extra")
        let up = trace.name.contains("-up-")
        let direction = up != (edge.vertical && config.flip)
        let active = tuning.usesTurn && rule.action != .off && rule.action != .zoom
        // Detect both full-length legs from the fixture coordinates, independent of router state.
        let xs = path.filter { $0.count == 1 }.map(\.x)
        let origin = xs.first ?? 0
        let reversal = tuning.centerTurn && (xs.max() ?? origin) - origin >= 0.18 && origin - (xs.min() ?? origin) >= 0.18
        let expected = active && !extra && changeTo == nil && !reversal
        let label = "profile \(profile) \(edge.rawValue) \(trace.name)"
        router.sample(.clear,at:-0.02,button:false)
        router.sample(key,at:-0.01,button:false)
        var observed:LiveEffect?
        for (i,f) in path.enumerated() {
            let target = i >= path.count-2 ? (changeTo ?? app) : app
            let result = router.receive(f,config:config,app:target,current:key,soundEnabled:true)
            if result != nil {
                try require(i == path.count-1 && f.count == 0 && observed == nil,"Early or duplicate proposal at " + label)
                observed = result
            }
        }
        // A turn that barely leaves the edge is also a slightly slanted slide.
        // Straight top and bottom slides accept about 5.5 mm, like the sides.
        // Such a match still needs its key, the right edge and the right direction.
        if observed != nil, !active, !tuning.usesTurn, !edge.vertical, tuning.key != nil, !extra, changeTo == nil {
            let first = path.first { $0.count == 1 }
            let slant = path.filter { $0.count == 1 }.map { abs($0.y-(first?.y ?? 0)) }.max() ?? 1
            try require(slant <= 0.072 && router.matched == edge && (router.travel > 0) == direction,
                        "Unexpected slanted slide at " + label + " • \(slant)")
            slanted += 1
            return
        }
        if !expected {
            try require(observed == nil,"Unexpected proposal at " + label)
            if !active { negative += 1 }
            else if extra { interruptions += 1 }
            else if changeTo != nil { contextChanges += 1 }
            else { reversals += 1 }
            return
        }
        try require(router.matched == edge && (router.travel > 0) == direction,"Wrong trigger or direction at " + label + " • " + router.reason + " • " + String(router.travel))
        switch (rule.action,observed) {
        case (.volume,.volume(let amount)),(.brightness,.brightness(let amount)):
            try require(amount.isFinite && (amount > 0) == direction && amount != 0,"Wrong level direction at " + label)
        case (.tracks,.media(let command)):
            try require(command == (direction != config.reverse ? .next:.previous),"Wrong track direction at " + label)
        case (.tools,.tools(let match)):
            try require(match == rule && !match.tools.isEmpty,"Wrong picker at " + label)
        default: throw Failure("Wrong or missing effect at " + label)
        }
        intended += 1
        if up { positive += 1 } else { reversed += 1 }
    }
}

@main private enum AppRoutes {
    static func main() {
        do { try run() }
        catch let error as Failure { print("FAIL \(error.message)"); exit(1) }
        catch { print("FAIL Could not read cached inputs or profile file."); exit(1) }
    }

    static func run() throws {
        let args = CommandLine.arguments
        try require((3...4).contains(args.count),"Expected zero arguments or a local settings file")
        let corpus = try Trace.load(args[1])
        let controls = try Trace.load(args[2])
        try require(corpus.count == 656 && corpus.reduce(0){$0 + $1.samples.count} == 132280,"Public corpus changed")
        try require(controls.count == 192 && controls.filter{$0.name.hasSuffix("-extra")}.count == 96,"Missing controls")
        var original = Config()
        let file = args.count == 4 ? URL(fileURLWithPath:args[3]) : nil
        let oldBytes = try file.map { try Data(contentsOf:$0) }
        if let file { original = try Storage.load(file) }
        else { original.update(.right,app:"*",tuning:Tuning(key:nil,fresh:false,gain:1,inward:true)) }
        let reports = original.profiles.map { GestureAudit($0,config:original) }
        let suggestion = GestureAudit.compareDefaults(original,reports:reports)
        if file == nil {
            try require(suggestion?.changed.count == 3 && Condition.all.count == 13,"Reference draft or modifier coverage changed")
        }
        print("Input: \(file == nil ? "five-profile reference" : "read-only settings") • \(reports.count) profiles • simulated sound available")
        var cases = [("Current",original)]
        let all = suggestion?.changed ?? []
        // Only non-empty proper subsets. An adopted configuration has no suggestion.
        for bits in 0..<(1 << all.count) where bits > 0 && bits < (1 << all.count)-1 {
            let selected = all.indices.filter { bits & (1 << $0) != 0 }.map { all[$0] }
            guard let partial = GestureAudit.compareDefaults(original,reports:reports,selecting:Set(selected)),
                  partial.changed == selected else { throw Failure("Selected edges were not isolated") }
            let title = selected.map(\.rawValue).joined(separator:" + ")
            cases.append((title,partial.draft))
            if selected.contains(.bottom) {
                guard let centered = GestureAudit.compareDefaults(original,reports:reports,selecting:Set(selected),centerBottom:true),
                      centered.changed == selected, centered.draft.tuning(for:.bottom,app:"*").centerTurn else {
                    throw Failure("Cannot isolate the selected center turn")
                }
                for edge in Studio.edges where !selected.contains(edge) {
                    for profile in original.profiles {
                        try require(original.tuning(for:edge,app:profile.id) == centered.draft.tuning(for:edge,app:profile.id),"Unselected edge tuning changed")
                    }
                }
                cases.append((title + " (center turn)",centered.draft))
            }
        }
        if all.contains(.bottom) {
            guard let center = GestureAudit.compareDefaults(original,reports:reports,centerBottom:true),
                  center.draft.tuning(for:.bottom,app:"*").centerTurn else { throw Failure("Center turn unavailable") }
            cases.append(("Center turn",center.draft))
        }
        if let suggestion { cases.append(("Unsaved draft",suggestion.draft)) }
        else { print("No suggested changes. Checking the saved rules directly.") }
        if file == nil { cases.append(("First launch",.personal)) }
        for (title,config) in cases {
            let firstLaunch = title == "First launch"
            var totals = Results()
            var sequence = SequenceAudit()
            for (index,p) in config.profiles.enumerated() {
                sequence.check(p,config:config)
                let next = config.profiles[(index+1)%config.profiles.count].id
                for trace in corpus {
                    for condition in Condition.all {
                        try totals.replay(trace,config:config,app:p.id,condition:condition)
                    }
                }
                for edge in Studio.edges {
                    try require(original.resolve(edge,app:p.id) == config.resolve(edge,app:p.id),"Draft changed action or tools")
                    for trace in controls {
                        let frames = trace.projected(edge)
                        try require(frames.last?.count == 0 && (frames.contains{$0.count > 1} == trace.name.hasSuffix("-extra")),"Invalid control")
                        try totals.control(frames,trace:trace,edge:edge,config:config,app:p.id,changeTo:nil,profile:index)
                        if trace.name.hasSuffix("-clean") && next != p.id && config.tuning(for:edge,app:p.id).usesTurn {
                            try totals.control(frames,trace:trace,edge:edge,config:config,app:p.id,changeTo:next,profile:index)
                        }
                    }
                }
            }
            print("\(title) • repeated slides: \(sequence.blocked)/\(sequence.interruptions) interruptions blocked, \(sequence.matched)/\(sequence.expected) follow-up matches")
            try require(sequence.blocked == sequence.interruptions,"Unexpected interrupted action in " + title)
            if firstLaunch {
                try require(sequence.expected == 24 && sequence.interruptions == 24 && sequence.matched == 24,
                            "First launch sequence coverage changed")
                try require(totals.expectedTaps == 1 && totals.proposals == 0 && totals.previewFrames == 0,
                            "Expected only the recorded top-right double tap on first launch")
            } else if file == nil {
                try require(sequence.expected == 120 && sequence.interruptions == 120 && sequence.matched == 120,
                            "Repeated slide reference coverage changed in " + title)
            }
            try require(totals.records == corpus.count * config.profiles.count * Condition.all.count,"Incomplete modifier coverage")
            print("\(title) • public traces × profiles × \(Condition.all.count) key conditions: \(totals.records) replays, \(totals.expectedTaps) expected double taps, \(totals.proposals) unexpected proposals, \(totals.previewFrames) preview frames")
            for source in totals.sources.keys.sorted() {
                print("  \(source): \(totals.sources[source,default:0])")
            }
            print("\(title) • transformed controls: \(totals.intended) correct on lift (\(totals.positive) up/right, \(totals.reversed) down/left), \(totals.interruptions) extra contacts blocked, \(totals.contextChanges) app changes blocked, \(totals.negative) unassigned turn paths blocked")
            if totals.slanted > 0 { print("  Slanted straight slides accepted: \(totals.slanted)") }
            if totals.reversals > 0 { print("  Full reversals blocked: \(totals.reversals)") }
            let enabled = config.profiles.reduce(0) { count, profile in
                count + Studio.edges.filter { edge in
                    let route = LiveRoute(edge,config:config,app:profile.id,pinned:nil,soundEnabled:true)
                    return route.supported && route.tuning.usesTurn
                }.count
            }
            let expected = enabled * 96
            try require(totals.positive == totals.reversed && totals.interruptions == expected &&
                        totals.intended + totals.reversals == expected &&
                        totals.contextChanges == (config.profiles.count > 1 ? expected : 0),"Incomplete turn coverage")
            if file == nil { try require(expected > 0 && expected == Studio.edges.filter {
                config.tuning(for:$0,app:"*").usesTurn
            }.count * 96 * config.profiles.count,"Reference route coverage changed") }
            if config.tuning(for:.bottom,app:"*").centerTurn {
                print("  Bottom only: \(totals.bottomActions) proposals, \(totals.bottomPreviews) preview frames")
                try require(totals.bottomActions == 0 && totals.bottomPreviews == 0,"Bottom center collision")
                if file == nil { try require(totals.reversals == 240,"Expected 240 full bottom reversals") }
            }
            if title == "Unsaved draft" || title == "Center turn" || (suggestion == nil && expected > 0 && reports.allSatisfy({ $0.collisions == 0 })) {
                try require(totals.proposals == 0 && totals.previewFrames == 0,"Collision on public data. Review the profile overrides.")
            }
        }
        if let file {
            let newBytes = try Data(contentsOf:file)
            try require(newBytes == oldBytes,"Settings changed during run")
            print("Verified settings bytes unchanged")
        }
    }
}
