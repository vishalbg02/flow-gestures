/// A draft profile's physical assignments, independent of live permissions,
/// sound controls, or the currently frontmost application.
package struct PhysicalZones {
    package struct Start: Equatable {
        package let owner: Trigger
        package let slide: Bool
        package let tap: Trigger?
    }

    private let config: Config
    private let routes: [Trigger:LiveRoute]
    private let detector = Recognizer()

    package init(_ config: Config, app: String) {
        self.config = config
        routes = Dictionary(uniqueKeysWithValues: Trigger.allCases.map {
            ($0,LiveRoute($0,config:config,app:app,pinned:nil))
        })
    }

    package func action(_ edge: Trigger) -> Action { routes[edge]?.match.action ?? .off }
    package func mode(_ edge: Trigger) -> Tuning { routes[edge]!.tuning }

    package func start(x: Double, y: Double) -> Start? {
        let frame = Frame(0,x,y)
        guard let owner = detector.zone(frame,config) else { return nil }
        let tap: Trigger? = switch owner {
        case .bottom where action(.media) != .off: .media
        case .corner where action(.corner) != .off: .corner
        default: nil
        }
        let tuning = mode(owner)
        let slide = !owner.doubleTap && action(owner) != .off
            && (!tuning.usesTurn || Recognizer.insideTurn(frame,edge:owner))
            && (!tuning.isEasy || Recognizer.insideEasy(frame,edge:owner))
            && (!tuning.centerTurn || Recognizer.insideCenterTurn(frame,edge:owner))
        return Start(owner:owner,slide:slide,tap:tap)
    }

    /// At the outer edge the side is nearest. Excluded corners and the
    /// reserved top-right square remove whole rows, even for a disabled tap.
    /// These are geometric limits, not a point test for the boundary itself.
    package func sideLimits(_ edge: Trigger) -> ClosedRange<Double>? {
        guard edge.vertical, action(edge) != .off else { return nil }
        let exclude = config.excludeCorners == true
        let low = max(config.start,exclude ? config.width : 0)
        let high = min(config.end,exclude || edge == .right ? 1-config.width : 1)
        return low < high ? low...high : nil
    }

    /// Only the initial touch is constrained to the side segment. The slide
    /// may leave it. For turns this assumes a level approach to the pivot.
    package func twoWayLimits(_ edge: Trigger) -> ClosedRange<Double>? {
        guard let band = sideLimits(edge) else { return nil }
        let travel = mode(edge).minimumSlide
        let low = max(band.lowerBound,travel)
        let high = min(band.upperBound,1-travel)
        return low < high ? low...high : nil
    }
}
