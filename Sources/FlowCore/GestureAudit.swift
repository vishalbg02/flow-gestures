import Foundation

/// Every trial gets a fresh router. A proposal is observed on lift and discarded.
/// This is a check of user rules, not a device capability probe.
package struct GestureAudit:Identifiable {
    package struct Row:Identifiable {
        package let id:Trigger
        package let action:Action
        package let rule:String
        package let intended, matched, ordinary:Int
        package let collisions:[String]
        package let misses:[String]
        package var needsReview:Bool { !collisions.isEmpty || !misses.isEmpty || (action.needsDetail && intended == 0) }
    }
    package let id:String
    package let name:String
    package let rows:[Row]
    package var intended:Int { rows.reduce(0){ $0+$1.intended } }
    package var matched:Int { rows.reduce(0){ $0+$1.matched } }
    package var ordinary:Int { rows.reduce(0){ $0+$1.ordinary } }
    package var collisions:Int { rows.reduce(0){ $0+$1.collisions.count } }

    package init(_ profile:Profile, config:Config, pinned:String? = nil) {
        id = profile.id
        name = profile.name
        rows = (Studio.edges + Studio.taps(config,app:profile.id,pinned:pinned)).map { edge in
            let route = LiveRoute(edge,config:config,app:profile.id,pinned:pinned,soundEnabled:true)
            let action = route.match.action
            let rule = route.match.reason + (action == .off ? "" : " · " + route.instruction)
            guard route.supported else {
                return Row(id:edge,action:action,rule:rule,intended:0,matched:0,ordinary:0,collisions:[],misses:[])
            }
            if edge.doubleTap {
                let outcomes = TapCase.allCases.map { test in
                    Self.replayTap(test,route:route,config:config,app:profile.id,pinned:pinned)
                }
                let conflicts = zip(TapCase.allCases,outcomes).dropFirst().compactMap { trial, hit in hit ? trial.rawValue : nil }
                return Row(id:edge,action:action,rule:rule,intended:1,matched:outcomes[0] ? 1:0,
                           ordinary:outcomes.count-1,collisions:conflicts,misses:outcomes[0] ? [] : ["Double tap"])
            }
            let trials = Rehearsal.Attempt.allCases.map { Rehearsal($0,edge:edge,config:config,app:profile.id,pin:pinned) }
            let recent = Rehearsal(.held,edge:edge,config:config,app:profile.id,pin:pinned,recentPoint:true)
            let misses = trials.filter { $0.deliberate && $0.action != action }.map(\.id)
            let conflicts = trials.filter(\.unexpected).map(\.id) + (recent.unexpected ? ["Point just after a key press"]:[])
            return Row(id:edge,action:action,rule:rule,intended:2,matched:2-misses.count,ordinary:6,collisions:conflicts,misses:misses)
        }
    }

    /// A proposal is a draft. Rehearse the exact replacement before offering it.
    package static func turnDraft(_ config:Config, app:String, edge:Trigger, centerBottom:Bool = false) -> Config? {
        guard Studio.edges.contains(edge), let before = ActivationReview.evaluate(config,edge:edge,app:app),
              !before.conflicts.isEmpty, !before.tuning.usesTurn,
              config.profiles.contains(where:{ $0.id == app }) else { return nil }
        let mode = edge == .bottom && centerBottom ? Tuning.bottomCenter(from:before.tuning) :
            Tuning(key:edge.vertical ? nil:before.tuning.bottomTapKey ?? before.tuning.key ?? .option,
                          fresh:!edge.vertical,gain:before.tuning.gain,inward:true)
        var draft = config
        draft.update(edge,app:app,tuning:mode)
        guard draft.error == nil, let after = ActivationReview.evaluate(draft,edge:edge,app:app),
              after.intended == 2, after.conflicts.isEmpty else { return nil }
        return draft
    }

    package struct Proposal {
        package let draft:Config
        package let changed:[Trigger]
        package let matches, conflicts:Int
    }

    /// Change Default only. Existing overrides, exclusions and assignments
    /// survive. Verify every inherited rule again, including the bottom tap.
    package static func compareDefaults(_ config:Config, reports:[Self], selecting edges:Set<Trigger>? = nil, centerBottom:Bool = false) -> Proposal? {
        guard reports.map(\.id) == config.profiles.map(\.id), let first = reports.first,
              first.id == "*", first.collisions > 0 else { return nil }
        var candidate = config
        var changed = [Trigger]()
        for row in first.rows where !row.collisions.isEmpty && (edges?.contains(row.id) ?? true) {
            if let next = turnDraft(candidate,app:"*",edge:row.id,centerBottom:centerBottom) {
                candidate = next
                changed.append(row.id)
            }
        }
        guard !changed.isEmpty, edges == nil || Set(changed) == edges else { return nil }
        var matches = 0, conflicts = 0
        for (profile,prior) in zip(candidate.profiles,reports) {
            let updated = Self(profile,config:candidate)
            for (a,b) in zip(prior.rows,updated.rows) {
                guard a.action == b.action, a.intended == b.intended, b.matched >= a.matched,
                      Set(b.collisions).isSubset(of:Set(a.collisions)) else { return nil }
            }
            matches += updated.matched
            conflicts += updated.collisions
        }
        guard conflicts < reports.map(\.collisions).reduce(0,+) else { return nil }
        return Proposal(draft:candidate,changed:changed,matches:matches,conflicts:conflicts)
    }

    private enum TapCase:String,CaseIterable {
        case twice, single = "Single tap", late = "Slow pair", click = "Click", multiple = "Second finger", drift = "Moving tap"
    }
    private static func replayTap(_ trial:TapCase,route:LiveRoute,config:Config,app:String,pinned:String?) -> Bool {
        var router = LiveRouter()
        let key = route.tuning.key.map(Press.one) ?? .clear
        router.sample(.clear,at:0,button:false)
        router.sample(key,at:0.95,button:false)
        let inset = config.width*0.35
        let x = route.trigger.isCorner || route.trigger.tapEdge?.vertical == true ? (route.trigger.onRight ? 1-inset:inset) : 0.5
        let y = route.trigger == .center || route.trigger.tapEdge?.vertical == true ? 0.5:route.trigger.onTop ? 1-inset : inset
        var hits = [Trigger]()
        for time in trial == .single ? [1.0] : [1.0,trial == .late ? 1.6 : 1.18] {
            let frames = [Frame(time,x,y),Frame(time+0.03,x-(trial == .drift ? 0.04:0),y,count:trial == .multiple ? 2:1),
                          Frame(time+0.06,0,0,count:0)]
            for f in frames {
                if router.receive(f,config:config,app:app,pinned:pinned,current:key,
                                  button:trial == .click && f.count > 0,soundEnabled:true) != nil,
                   let trigger = router.matched { hits.append(trigger) }
            }
        }
        return trial == .twice ? hits == [route.trigger] : !hits.isEmpty
    }
}
