import Foundation

/// Keep the old seven prompts comparable with prior runs. The eighth example
/// reproduces the lab's pointing immediately after a new modifier press.
package struct ActivationReview: Identifiable {
    package let current: Bool
    package let tuning: Tuning
    package let trials: [Rehearsal]
    package let recentPoint: Rehearsal
    package var id: String { tuning.caption }
    package var intended: Int { trials.filter { $0.deliberate && $0.action != nil }.count }
    package var accidental: Int { trials.filter(\.unexpected).count }
    package var conflicts: [String] {
        trials.filter(\.unexpected).map(\.id) + (recentPoint.unexpected ? ["Point just after pressing a key"] : [])
    }
    package static func evaluate(_ config:Config,edge:Trigger,app:String) -> Self? {
        guard Studio.edges.contains(edge),
              LiveRoute(edge,config:config,app:app,pinned:nil,soundEnabled:true).supported else { return nil }
        return trialsFor(config,edge:edge,app:app,current:true)
    }

    private static func trialsFor(_ config:Config,edge:Trigger,app:String,current:Bool) -> Self {
        let results = Rehearsal.Attempt.allCases.map {
            Rehearsal($0,edge:edge,config:config,app:app)
        }
        let extra = Rehearsal(.held,edge:edge,config:config,app:app,recentPoint:true)
        return Self(current:current,tuning:config.tuning(for:edge,app:app),trials:results,recentPoint:extra)
    }

    package static func compare(_ config:Config,edge:Trigger,app:String) -> [Self] {
        guard Studio.edges.contains(edge), config.profiles.contains(where:{ $0.id == app }),
              LiveRoute(edge,config:config,app:app,pinned:nil,soundEnabled:true).supported else { return [] }
        let base = config.tuning(for:edge,app:app)
        var variants = [base]
        func add(_ candidate:Tuning) {
            let mode = candidate.resolved(for:edge)
            if !variants.contains(mode) { variants.append(mode) }
        }
        add(Tuning(key:nil,fresh:false,gain:base.gain))
        add(Tuning(key:.option,fresh:true,gain:base.gain))
        if edge.vertical {
            add(Tuning(key:nil,fresh:false,gain:base.gain,inward:true))
            var hold = Tuning(key:nil,fresh:false,gain:base.gain)
            hold.holdMS = 500
            add(hold)
        } else {
            add(Tuning(key:base.bottomTapKey ?? base.key ?? .option,fresh:true,gain:base.gain,inward:true))
            if edge == .bottom { add(.bottomCenter(from:base)) }
        }
        return variants.map { tuning in
            var draft = config
            draft.update(edge,app:app,tuning:tuning)
            return trialsFor(draft,edge:edge,app:app,current:tuning == base)
        }
    }
}

package struct MovementSummary: Codable {
    package let completed: Date
    package let edge: Trigger
    package let activation: String
    package let misses, unexpected: Int
    package let outcomes: [String]
    package init(completed:Date,edge:Trigger,tuning:Tuning,misses:Int,unexpected:Int,outcomes:[String]) {
        self.completed = completed
        self.edge = edge
        activation = tuning.caption
        self.misses = misses
        self.unexpected = unexpected
        self.outcomes = outcomes
    }
    package func encoded() throws -> Data {
        guard outcomes.count == 7, (0...2).contains(misses), (0...5).contains(unexpected) else {
            throw CocoaError(.fileWriteUnknown)
        }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys,.prettyPrinted]
        return try encoder.encode(self)
    }
}
