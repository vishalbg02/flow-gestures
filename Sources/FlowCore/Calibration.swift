/// Suggest a sensitivity from a few practice slides. This only holds travel
/// distances in memory. It never reads a level and never applies itself.
package struct Calibration: Equatable {
    /// One comfortable slide should cover half the range: two reach either
    /// end, and a small slide still leaves room for fine changes.
    package static let target = 0.5
    static let few = 3, most = 5
    /// Three slides that differ by more than this need two more to settle on a middle.
    static let spread = 1.6

    package let edge: Trigger
    package let action: Action
    /// The profile whose movement is in effect, which can be Default.
    package let owner: String
    private let app: String
    private let mode: Tuning
    private let original: Tuning?
    private var travels = [Double]()

    package init?(_ edge: Trigger, config: Config, app: String, pinned: String? = nil) {
        let route = LiveRoute(edge,config:config,app:app,pinned:pinned,soundEnabled:true)
        guard Studio.edges.contains(edge), route.supported, route.match.action.isLevel else { return nil }
        self.edge = edge
        action = route.match.action
        mode = route.tuning
        let used = pinned ?? app
        self.app = used
        let own = config.profiles.first { $0.id == used && $0.tuning?[edge] != nil }
        owner = own?.id ?? "*"
        original = (own ?? config.profiles[0]).tuning?[edge]
    }

    package var gain: Double { mode.gain }
    package var count: Int { travels.count }
    package var needed: Int {
        let first = travels.prefix(Self.few)
        guard first.count == Self.few, let low = first.min(), let high = first.max() else { return Self.few }
        return high <= low * Self.spread ? Self.few : Self.most
    }
    package var complete: Bool { count >= needed }

    /// Only finished slides belong here. Reject anything the recognizer would call too short.
    @discardableResult package mutating func add(_ travel: Double) -> Bool {
        guard !complete, travel.isFinite, abs(travel) <= 1, mode.reachedSlide(travel,edge) else { return false }
        travels.append(abs(travel))
        return true
    }

    /// The median ignores one unusually long or short slide.
    package var middle: Double? { complete ? travels.sorted()[count/2] : nil }

    /// Rounded to 5%, inside the range that saved settings accept.
    package var suggestion: Double? {
        middle.map { min(2,max(0.5,(Self.target * 0.75 / $0 * 20).rounded()/20)) }
    }
    package var changes: Bool { suggestion.map { abs($0-gain) >= 0.05 - 1e-9 } ?? false }

    /// The share of the full range that the middle slide covers.
    package func reach(_ gain: Double) -> Double {
        middle.map { min(1,LiveRoute.scaledChange($0,gain:gain)) } ?? 0
    }

    /// Nil if the action or movement changed after the slides were measured.
    package func applied(to config: Config) -> Config? {
        guard let suggestion, changes, current(config) == original,
              config.tuning(for:edge,app:owner) == mode, config.resolve(edge,app:app).action == action else { return nil }
        var tuned = mode
        tuned.gain = suggestion
        var next = config
        next.update(edge,app:owner,tuning:tuned)
        return next == config ? nil : next
    }

    /// Put back this one movement and keep every other edit since.
    package func undone(in config: Config) -> Config? {
        guard let suggestion, let index = config.profiles.firstIndex(where:{ $0.id == owner }) else { return nil }
        var tuned = mode
        tuned.gain = suggestion
        guard current(config) == tuned else { return nil }
        var next = config
        next.profiles[index].tuning?[edge] = original
        if next.profiles[index].tuning?.isEmpty == true { next.profiles[index].tuning = nil }
        return next
    }

    private func current(_ config: Config) -> Tuning? {
        config.profiles.first { $0.id == owner }?.tuning?[edge]
    }
}
