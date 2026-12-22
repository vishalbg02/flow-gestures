import Foundation

// Test adapter only. Never link Flow, AppKit, audio, pointer or launch services.
private struct Recorded: Decodable {
    struct Finger: Decodable {
        let x,y: Double
        let id,state: Int
    }
    let timestamp: Double
    let touches: [Finger]

    func frame(_ seq:Int) throws -> Frame {
        let finger = touches.count == 1 ? touches.first : nil
        // The public data's size field isn't FLOW's contact ellipse area.
        let line = "F \(seq) \(timestamp + 1) \(touches.count) \(finger?.id ?? 0) \(finger?.state ?? 0) \(finger?.x ?? 0) \(finger?.y ?? 0) 0"
        guard let decoded = Frame(line:line) else { throw Failure.invalid }
        return decoded
    }
}

private enum Failure: Error { case invalid, unexpectedResult }

@main enum VerifyRecordings {
    // Construct a new contact from a prefix of a recorded horizontal swipe and
    // the relative movements of a separate recorded vertical slide. Preserve
    // sample spacing within each segment, transform the sign for downward tests.
    static func composed(_ swipe:[Frame],_ slide:[Frame],depth:Double,up:Bool,speed:Double) throws -> [Frame] {
        let side = swipe.filter { $0.count == 1 }
        let vertical = slide.filter { $0.count == 1 }
        guard let start = side.first, let base = vertical.first,
              let knee = side.firstIndex(where:{abs($0.x-start.x) >= depth}) else { throw Failure.invalid }
        let anchor = side[knee]
        var path = side[...knee].map { Frame(($0.time-start.time)/speed,$0.x,$0.y) }
        for point in vertical.dropFirst() {
            let dy = point.y-base.y
            if dy > 0.30 { break }
            let dx = (point.x-base.x) * (start.x > 0.5 ? 1 : -1)
            let t = anchor.time-start.time+point.time-base.time
            path.append(Frame(t/speed,anchor.x+dx,anchor.y+(up ? dy : -dy)))
        }
        guard let last = path.last else { throw Failure.invalid }
        path.append(Frame(last.time+0.008/speed,0,0,count:0))
        return path
    }

    static func checkTurns(_ paths:[String:[Frame]], config:Config) throws {
        guard let slide = paths["edgeslide.right"] else { throw Failure.invalid }
        var valid = 0, misses = 0, faults = 0, leaks = 0
        for edge in [Trigger.right,.left] {
            guard let swipe = paths[edge == .right ? "edgeswipe.right":"edgeswipe.left"] else { throw Failure.invalid }
            for depth in [0.06,0.08,0.10,0.12] {
                for up in [true,false] {
                    for speed in [0.4,1.0,2.5] {
                        let trace = try composed(swipe,slide,depth:depth,up:up,speed:speed)
                        for fault in 0...4 {
                            var r = LiveRouter()
                            var hits = 0, ok = true
                            for (i,f) in trace.enumerated() {
                                let disturb = i == trace.count-2
                                var frame = f
                                if disturb && fault == 1 { frame = Frame(f.time,f.x,f.y,count:2) }
                                if disturb && fault == 2 { frame = Frame(f.time,f.x,f.y,id:99) }
                                if disturb && fault == 3 { r.interrupt() }
                                if let effect = r.receive(frame,config:config,app:"*",current:.clear,
                                                          button:disturb && fault == 4,soundEnabled:true) {
                                    hits += 1
                                    guard f.count == 0, r.matched == edge else { throw Failure.unexpectedResult }
                                    switch (edge,effect) {
                                    case (.left,.brightness(let change)),(.right,.volume(let change)):
                                        ok = ok && (change > 0) == up
                                    default: ok = false
                                    }
                                }
                            }
                            if fault == 0 {
                                valid += 1
                                if hits != 1 || !ok { misses += 1; print("MISS",edge.rawValue,depth,up,speed,r.reason) }
                            } else {
                                faults += 1
                                if hits != 0 { leaks += 1 }
                            }
                        }
                    }
                }
            }
        }
        print("Composed synthetic turns:",valid-misses,"of",valid,"correct.",leaks,"leaks in",faults,"interruptions.")
        guard misses == 0, leaks == 0 else { throw Failure.unexpectedResult }
    }

    // Optional local audit. Never save user rules or print any personal tool targets.
    static func checkSaved(_ config: Config, recordings:[[Frame]], paths:[String:[Frame]]) throws {
        guard let slide = paths["edgeslide.right"], let swipe = paths["edgeswipe.right"] else { throw Failure.invalid }
        var profiles = 0, blocked = 0, baseline = 0, enabled = 0, soundOff = 0, cancelled = 0
        for (index,profile) in config.profiles.enumerated() {
            let app = profile.id
            let route = LiveRoute(.right,config:config,app:app,pinned:nil,soundEnabled:true)
            guard route.supported, route.tuning.usesTurn else { continue }
            profiles += 1
            var direct = config
            direct.update(.right,app:app,tuning:Tuning(key:nil,fresh:false,gain:route.tuning.gain))
            for frames in recordings {
                for turn in [false,true] {
                    var router = LiveRouter()
                    for f in frames {
                        let hit = router.receive(f,config:turn ? config:direct,app:app,current:.clear,soundEnabled:true)
                        if hit != nil && router.matched == .right {
                            if turn { throw Failure.unexpectedResult }
                            baseline += 1
                        }
                        if turn && router.zone == .right && router.preview != nil { throw Failure.unexpectedResult }
                    }
                }
                blocked += 1
            }
            for depth in [0.06,0.08,0.10,0.12] {
                for up in [true,false] {
                    for speed in [0.4,1.0,2.5] {
                        let trace = try composed(swipe,slide,depth:depth,up:up,speed:speed)
                        for scenario in 0...2 {
                            let sound = scenario != 1, changedApp = scenario == 2
                            var router = LiveRouter()
                            var effects = [LiveEffect]()
                            for (i,f) in trace.enumerated() {
                                let context = changedApp && i >= trace.count-2 ? app + ".other" : app
                                if let proposal = router.receive(f,config:config,app:context,current:.clear,soundEnabled:sound) {
                                    guard f.count == 0, router.matched == .right else { throw Failure.unexpectedResult }
                                    effects.append(proposal)
                                }
                                if !sound && route.match.action == .volume && router.preview != nil { throw Failure.unexpectedResult }
                            }
                            if changedApp || (!sound && route.match.action == .volume) {
                                guard effects.isEmpty else { throw Failure.unexpectedResult }
                            } else {
                                guard effects.count == 1, let proposal = effects.first else {
                                    print("MISS profile",index+1,depth,up,speed,scenario)
                                    throw Failure.unexpectedResult
                                }
                                let increasing = up != config.flip
                                switch (route.match.action,proposal) {
                                case (.volume,.volume(let delta)),(.brightness,.brightness(let delta)):
                                    guard (delta > 0) == increasing else { throw Failure.unexpectedResult }
                                case (.tools,.tools(let resolved)):
                                    guard resolved == route.match else { throw Failure.unexpectedResult }
                                case (.tracks,.media(let command)):
                                    guard command == (increasing != config.reverse ? .next : .previous) else { throw Failure.unexpectedResult }
                                default: throw Failure.unexpectedResult
                                }
                            }
                            if changedApp { cancelled += 1 } else if sound { enabled += 1 } else { soundOff += 1 }
                        }
                    }
                }
            }
            print("PASS saved profile",index+1,route.match.action.rawValue)
        }
        guard profiles > 0 else { throw Failure.invalid }
        print("Saved right-edge rules:",profiles,"profiles,",blocked,"recording replays, 0 right matches or previews. Slide-only alternative:",baseline,"matches.")
        print("Saved right-edge synthetic turns:",enabled,"with simulated sound,",soundOff,"with sound disabled,",cancelled,"app switches blocked.")
    }

    static func main() {
        do { try verify() } catch { print("FAILED",error); exit(1) }
    }
    static func verify() throws {
        let folder = URL(fileURLWithPath:CommandLine.arguments[1])
        let names = try String(contentsOf:folder.appendingPathComponent("names"),encoding:.utf8)
            .split(separator:"\n").filter { $0.hasSuffix(".json") }
        guard names.count == 25 else { throw Failure.invalid }
        var c = Config()
        for edge in Studio.edges { c.update(edge,app:"*",tuning:Tuning(key:nil,fresh:false,gain:1)) }
        var inward = c
        for side in [Trigger.left,.right] {
            inward.update(side,app:"*",tuning:Tuning(key:nil,fresh:false,gain:1,inward:true))
        }
        // None of these 25 unmodified fixtures contains a labeled inward turn.
        var paths = [String:[Frame]]()
        var recordings = [[Frame]]()
        var turnHits = 0, turnPreviews = 0
        var positives = 0, negatives = 0, rejected = 0
        for name in names {
            let url = folder.appendingPathComponent(String(name))
            let samples = try JSONDecoder().decode([Recorded].self,from:Data(contentsOf:url))
            guard !samples.isEmpty, samples.last?.touches.isEmpty == true else { throw Failure.invalid }
            let frames = try samples.enumerated().map { try $0.element.frame($0.offset) }
            recordings.append(frames)
            if name.hasPrefix("edge"), let label = name.split(separator:"_").first { paths[String(label)] = frames }
            var turnRouter = LiveRouter()
            for frame in frames {
                let effect = turnRouter.receive(frame,config:inward,app:"*",current:.clear,soundEnabled:true)
                if effect != nil { turnHits += 1; print("UNEXPECTED turn action",name) }
                if turnRouter.preview != nil { turnPreviews += 1; print("UNEXPECTED turn preview",name) }
            }
            var router = LiveRouter()
            var hits = [LiveEffect]()
            for frame in frames {
                if let effect = router.receive(frame,config:c,app:"*",current:.clear,soundEnabled:true) {
                    guard frame.count == 0, !frame.approaching else { throw Failure.unexpectedResult }
                    hits.append(effect)
                }
            }
            let target = name.hasPrefix("edgeslide.right__")
            let passed: Bool
            if target {
                positives += 1
                if case .volume(let change) = hits.first { passed = hits.count == 1 && change > 0 }
                else { passed = false }
            } else {
                negatives += 1
                passed = hits.isEmpty
            }
            if !passed { rejected += 1 }
            print(passed ? "PASS" : "FAIL",name,frames.count,"frames",hits.count,"proposals")
        }
        print(positives,"right-edge upward recording,",negatives,"other recordings,",rejected,"mismatches")
        print("Inward turn on both sides:",names.count,"negative recordings,",turnHits,"actions,",turnPreviews,"preview frames")
        guard positives == 1, negatives == 24, rejected == 0, turnHits == 0, turnPreviews == 0 else { throw Failure.unexpectedResult }
        try checkTurns(paths,config:inward)
        if CommandLine.arguments.count == 3 {
            let file = URL(fileURLWithPath:CommandLine.arguments[2])
            try checkSaved(Storage.load(file),recordings:recordings,paths:paths)
        }
    }
}
