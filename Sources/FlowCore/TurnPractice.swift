import Foundation

/// Only aggregate counts are persisted. Neither gesture coordinates nor app IDs are stored.
package enum TurnMiss: String, CaseIterable {
    case offEdge, extraTouch, click, key, interrupted, earlyTurn, tooShort, tooFar, drift, wrongDirection, shortSlide
    case keyMissing, keyEarly, keyChanged

    package func tip(edge:Trigger, up:Bool) -> String {
        let across = edge.vertical ? (edge == .right ? "left":"right") : (edge == .top ? "down":"up")
        let direction = edge.vertical ? (up ? "up":"down") : (up ? "right":"left")
        switch self {
        case .offEdge: return "Start closer to the \(edge.rawValue.lowercased()), on the blue strip."
        case .extraTouch, .click: return "Use one finger. Touch lightly without clicking."
        case .key: return "Release all keys, then start again."
        case .keyMissing: return "Hold the key before touching the edge."
        case .keyEarly: return "Release the key. Press again when your finger is ready."
        case .keyChanged: return "Keep the same key down until after you lift."
        case .interrupted: return "Contact was interrupted. Lift and start again."
        case .earlyTurn: return "Slide \(across) first. Wait for the green dot before turning \(direction)."
        case .tooShort: return "Move a little farther \(across) until the dot turns green."
        case .tooFar: return "A shorter move \(across) will do. Turn \(direction) as soon as the dot turns green."
        case .drift: return "After the bend, slide straight \(direction)."
        case .wrongDirection: return "After moving \(across), slide \(direction) this time."
        case .shortSlide: return "Slide farther \(direction). Lift when you see the checkmark."
        }
    }
}

package struct TurnSummary: Codable, Equatable {
    package let completed: Date
    package let edge: String
    package let upAttempts, downAttempts: Int
    // Absent in 0.4.1. Do not infer a cause for those attempts.
    package let upRetries, downRetries: [String:Int]?

    package init(edge:Trigger, up:[String:Int], down:[String:Int]) {
        completed = Date()
        self.edge = edge.rawValue
        upRetries = up
        downRetries = down
        upAttempts = 1 + up.values.reduce(0,+)
        downAttempts = 1 + down.values.reduce(0,+)
    }

    package func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(self)
    }

    package static func read(_ data: Data) -> Self? {
        guard data.count <= 8192 else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let s = try? decoder.decode(Self.self,from:data),
              Trigger(rawValue:s.edge)?.vertical == true else { return nil }
        for (tries,counts) in [(s.upAttempts,s.upRetries),(s.downAttempts,s.downRetries)] {
            guard (1...1000000).contains(tries) else { return nil }
            guard let counts else { continue }
            guard counts.allSatisfy({ TurnMiss(rawValue:$0.key) != nil && (1..<tries).contains($0.value) }),
                  counts.values.reduce(0,+) == tries-1 else { return nil }
        }
        return s
    }
}

/// A single keyless example goes through each app's own live activation and routing.
/// No driver is called. Volume is evaluated as if a writable output were available.
package struct TurnPreview: Identifiable {
    package let id: String
    package let name: String
    package let match: Match
    package let activation: String
    package let proposal: LiveEffect?
    package let note: String

    package static func simulate(_ config:Config, edge:Trigger, up:Bool, pinned:String? = nil, paused:Bool = false) -> [Self] {
        guard edge.vertical else { return [] }
        let frames = Movement.turn.frames(edge:edge,up:up,config:config)
        let lift = Frame((frames.last?.time ?? 0)+0.008,0,0,count:0)
        return config.profiles.map { profile in
            let app = profile.id
            let rule = config.resolve(edge,app:app,pinned:pinned,paused:paused)
            let route = LiveRoute(edge,config:config,app:app,pinned:pinned,soundEnabled:true)
            var router = LiveRouter()
            var effect:LiveEffect?
            if !paused && route.supported {
                for f in frames {
                    _ = router.receive(f,config:config,app:app,pinned:pinned,current:.clear,soundEnabled:true)
                }
                let result = router.receive(lift,config:config,app:app,pinned:pinned,current:.clear,soundEnabled:true)
                if router.matched == edge { effect = result }
            }
            let note: String
            if rule.action == .off { note = rule.reason }
            else if !route.supported { note = "Choose what this gesture runs first" }
            else if effect == nil && !route.tuning.usesTurn { note = "Needs " + route.instruction }
            else if effect == nil { note = "This example misses the active zone or ends too soon." }
            else { note = rule.reason }
            return Self(id:app,name:profile.name,match:rule,activation:route.instruction,proposal:effect,note:note)
        }
    }
}
