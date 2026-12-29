import Foundation

/// Keep one router alive across alternating slides, late faults and recovery.
/// No device handles, clocks, OS state or action dispatch enter this check.
package struct SequenceAudit {
    package struct Issue: Equatable {
        package let profile:String
        package let edge:Trigger
        package let detail:String
    }
    package private(set) var expected = 0
    package private(set) var matched = 0
    package private(set) var interruptions = 0
    package private(set) var blocked = 0
    package private(set) var issues:[Issue] = []
    package init() {}

    private enum Fault:String,CaseIterable {
        case finger = "Second finger", drag = "Click", palm = "Wider contact"
        case pause = "Input gap", focus = "App switch", key = "Modifier change"
    }

    private var router = LiveRouter()
    private var time = 1.0
    private var finger = 0

    package mutating func check(_ profile:Profile,config:Config,pinned:String? = nil, including edges:Set<Trigger>? = nil) {
        for edge in Studio.edges where edges?.contains(edge) ?? true {
            let route = LiveRoute(edge,config:config,app:profile.id,pinned:pinned,soundEnabled:true)
            guard route.supported else { continue }
            let movement:Movement = route.tuning.usesTurn ? .turn : .straight
            var misses = [String]()
            for (index,fault) in Fault.allCases.enumerated() {
                let speed = [0.20,0.50,1.0][index/2]
                let positive = index.isMultiple(of:2)
                let path = movement.frames(edge:edge,up:positive,config:config)
                let interrupt = play(path,route:route,app:profile.id,config:config,pin:pinned,duration:speed,fault:fault)
                interruptions += 1
                if interrupt { blocked += 1 } else { misses.append(fault.rawValue + " produced an action") }
                let success = play(path,route:route,app:profile.id,config:config,pin:pinned,duration:speed,fault:nil)
                expected += 1
                if success { matched += 1 }
                else {
                    let direction = edge.vertical ? (positive ? "Up":"Down") : (positive ? "Right":"Left")
                    misses.append("\(direction) after \(fault.rawValue.lowercased())")
                }
            }
            if !misses.isEmpty {
                issues.append(Issue(profile:profile.name,edge:edge,detail:misses.joined(separator:" · ")))
            }
        }
    }

    private mutating func play(_ path:[Frame],route:LiveRoute,app:String,config:Config,pin:String?,
                               duration:Double,fault:Fault?) -> Bool {
        guard let start = path.first, let end = path.last else { return false }
        finger += 1
        let key = route.tuning.key.map(Press.one) ?? .clear
        router.sample(.clear,at:time-0.05,button:false)
        router.sample(key,at:time-0.02,button:false)
        var early = false
        let hold = Double(route.tuning.holdMS ?? 0)/1000
        for step in 0..<Int(ceil(hold / 0.02)) {
            let frame = Frame(time+Double(step)*0.02,start.x,start.y,id:finger,area:57)
            if router.receive(frame,config:config,app:app,pinned:pin,current:key,soundEnabled:true) != nil { early = true }
        }
        // Movement supplies normalized geometry. Vary duration separately.
        time += hold
        let interval = duration/Double(path.count-1)
        let interruption = path.count-5
        for (index,point) in path.enumerated() {
            let late = index == interruption
            if late && fault == .pause { time += 0.15 }
            let area:Double = fault == .palm && (index == interruption || index == interruption+1) ? 380 : 57
            let frame = Frame(time+Double(index)*interval,point.x,point.y,
                              count:late && fault == .finger ? 2:1,id:finger,area:area)
            let current = late && fault == .key ? (key == .clear ? Press.one(.option):.clear) : key
            let target = late && fault == .focus ? app + ".switch" : app
            if router.receive(frame,config:config,app:target,pinned:pin,current:current,
                              button:late && fault == .drag,soundEnabled:true) != nil { early = true }
        }
        time += duration + interval
        let hit = router.receive(Frame(time,0,0,count:0),config:config,app:app,pinned:pin,current:key,soundEnabled:true)
        time += 0.08
        guard !early, router.preview == nil else { return false }
        if fault != nil { return hit == nil }
        let forward = route.trigger.vertical ? end.y > start.y : end.x > start.x
        let increase = forward != (route.trigger.vertical && config.flip)
        guard router.matched == route.trigger, (router.travel > 0) == increase else { return false }
        switch (route.match.action,hit) {
        case (.brightness,.brightness(let amount)),(.volume,.volume(let amount)):
            return amount.isFinite && amount != 0 && (amount > 0) == increase
        case (let action,.dial(let dial,let amount)):
            return action == dial && amount.isFinite && amount != 0 && (amount > 0) == increase
        case (.tools,.tools(let match)): return match == route.match
        case (.tracks,.media(let command)): return command == (increase != config.reverse ? .next:.previous)
        case (_,let effect?): return effect == route.effect(delta:increase ? 1:-1,config:config)
        default: return false
        }
    }
}
