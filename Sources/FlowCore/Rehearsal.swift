import Foundation

/// Deterministic examples use a new router per stroke. No system state is queried.
package struct Rehearsal: Identifiable {
    package enum Attempt: String, CaseIterable {
        case forward = "Slide up or right", backward = "Slide down or left", point = "Point without a key"
        case held = "Point with a held key", scroll = "Two-finger scroll", palm = "Wider palm contact", drag = "Click and drag"
    }
    package let attempt: Attempt
    package var id: String { attempt.rawValue }
    package let action: Action?
    package let explanation: String
    package let previewResult: String?
    package var deliberate: Bool { attempt == .forward || attempt == .backward }
    package var unexpected: Bool { !deliberate && action != nil }
    package init(_ test: Attempt, edge: Trigger, config: Config, app: String, pin: String? = nil, recentPoint: Bool = false) {
        attempt = test
        let route = LiveRoute(edge,config:config,app:app,pinned:pin,soundEnabled:true)
        let mode = route.tuning
        let key = test == .point ? Press.clear : test == .held ? .one(mode.key ?? .option) : (mode.key.map(Press.one) ?? .clear)
        var router = LiveRouter()
        router.sample(.clear,at:0,button:false)
        router.sample(key,at:test == .held && !recentPoint ? 0.1 : 0.92,button:false)
        let up = test != .backward
        let inset = mode.centerTurn ? min(0.038,config.width * 0.31) : config.width * 0.31
        let low = max(config.start,config.excludeCorners == true ? config.width+0.001 : inset+0.001)
        let high = min(config.end,edge == .right || config.excludeCorners == true ? 1-config.width-0.001 : 1-inset-0.001)
        let y0 = min(high,max(low,up ? 0.38 : 0.62))
        let delay = Double(mode.holdMS ?? 0)/1000
        let turn = mode.usesTurn && (test == .forward || test == .backward)
        let count = Int((delay+0.7)*50)+1
        for index in 0...count {
            let t = Double(index)/50
            let phase = min(1,max(0,(t-delay)/0.7))
            let offset = turn ? 0.08 * min(1,phase/0.30) : 0
            let travel = (up ? 0.24 : -0.24) * (turn ? max(0,(phase-0.30)/0.70) : phase)
            let x = edge.vertical ? (edge == .right ? 1-inset-offset : inset+offset) : 0.5+travel
            let y = edge.vertical ? max(0,min(1,y0+travel)) : (edge == .top ? 1-inset-offset : inset+offset)
            let frame = Frame(1+t,x,y,count:test == .scroll ? 2:1,area:test == .palm && index > 14 ? 32:9)
            _ = router.receive(frame,config:config,app:app,pinned:pin,current:key,button:test == .drag,soundEnabled:true)
        }
        let result = router.receive(Frame(1+Double(count+1)/50,0,0,count:0),config:config,app:app,pinned:pin,current:key,soundEnabled:true)
        action = result == nil ? nil : router.matched.map { config.resolve($0,app:app,pinned:pin).action }
        switch result {
        case .brightness(let delta): previewResult = delta > 0 ? "Brightness increases" : "Brightness decreases"
        case .volume(let delta): previewResult = delta > 0 ? "Volume increases" : "Volume decreases"
        case .media(let command): previewResult = command.title
        case .tools: previewResult = "Quick Tools appears"
        case .mute: previewResult = "Mute toggles"
        case nil: previewResult = nil
        }
        if let result {
            switch result {
            case .media(let cmd): explanation = route.match.reason + " • " + cmd.title
            case .tools(let group): explanation = route.match.reason + " • " + group.tools.map(\.title).joined(separator:", ")
            default: explanation = route.match.reason + (router.travel > 0 ? " • Increase" : " • Decrease")
            }
        } else if !route.supported {
            explanation = route.match.action == .zoom ? "Zoom is preview only." : route.match.reason + " • Disabled"
        } else { explanation = router.reason }
    }
}
