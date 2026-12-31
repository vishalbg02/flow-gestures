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
        let edge = detector.zone(frame,config,corners:[])
        let corner = detector.zone(frame,config,corners:Set(Trigger.spots.filter { action($0) != .off })).flatMap { $0.isSpot ? $0:nil }
        let middle = corner == nil ? Recognizer.middle(frame,config.width).flatMap { action($0) != .off ? $0:nil } : nil
        // Different keys let a slide and a double tap share the same corner.
        let owner: Trigger
        if let corner { owner = edge.map { shares(corner,with:$0) ? $0:corner } ?? corner }
        else if let edge { owner = edge }
        else if let middle { return Start(owner:middle.tapEdge!,slide:false,tap:middle) }
        else { return nil }
        let tap = corner ?? middle ?? (owner == .bottom && action(.media) != .off ? .media:nil)
        let tuning = mode(owner)
        let slide = !owner.doubleTap && action(owner) != .off
            && (!tuning.usesTurn || Recognizer.insideTurn(frame,edge:owner))
            && (!tuning.isEasy || Recognizer.insideEasy(frame,edge:owner))
            && (!tuning.centerTurn || Recognizer.insideCenterTurn(frame,edge:owner))
        return Start(owner:owner,slide:slide,tap:tap)
    }

    private func shares(_ corner: Trigger, with edge: Trigger) -> Bool {
        action(edge) != .off && (mode(corner).key != mode(edge).key || mode(edge).isEasy)
    }
    private func blocks(_ corner: Trigger, _ edge: Trigger) -> Bool { action(corner) != .off && !shares(corner,with:edge) }

    /// At the outer edge the side is nearest. Excluded corners, and corners
    /// whose double tap uses the same keys as the slide, remove whole rows.
    /// These are geometric limits, not a point test for the boundary itself.
    package func sideLimits(_ edge: Trigger) -> ClosedRange<Double>? {
        guard edge.vertical, action(edge) != .off else { return nil }
        let exclude = config.excludeCorners == true
        let low = max(config.start,exclude || blocks(edge == .right ? .bottomRight:.bottomLeft,edge) ? config.width : 0)
        let high = min(config.end,exclude || blocks(edge == .right ? .corner:.topLeft,edge) ? 1-config.width : 1)
        return low < high ? low...high : nil
    }

    /// Only the initial touch is constrained to the side segment. The slide
    /// may leave it. For turns this assumes a level approach to the pivot.
    package func twoWayLimits(_ edge: Trigger) -> ClosedRange<Double>? {
        guard let band = sideLimits(edge) else { return nil }
        let travel = mode(edge).minimumSlide(edge)
        let low = max(band.lowerBound,travel)
        let high = min(band.upperBound,1-travel)
        return low < high ? low...high : nil
    }
}
