import Foundation
import CoreGraphics

/// AppKit coordinates. A sample must arrive from inside the same display
/// with the modifier already held. No stored pointer trail.
public struct ScreenEdgeDwell {
    public enum Side:String, CaseIterable { case either = "Both", left = "Left", right = "Right" }
    public enum Segment:String, CaseIterable {
        case upper = "Upper", middle = "Middle third", lower = "Lower"
        // AppKit Y increases upward. Leave a tenth of each end free even
        // for the upper and lower ranges, keeping hot corners out of reach.
        var range:ClosedRange<CGFloat> {
            switch self {
            case .upper: 0.60...0.90
            case .middle: (1.0/3.0)...(2.0/3.0)
            case .lower: 0.10...0.40
            }
        }
    }
    public struct Delay:RawRepresentable, Hashable, CaseIterable {
        public let rawValue:Int
        public static let range = 150...1500
        public init?(rawValue:Int) {
            guard Self.range.contains(rawValue), rawValue.isMultiple(of:50) else { return nil }
            self.rawValue = rawValue
        }
        public static let quick = Delay(rawValue:450)!
        public static let standard = Delay(rawValue:650)!
        public static let deliberate = Delay(rawValue:1000)!
        public static let long = Delay(rawValue:1500)!
        public static let allCases = range.compactMap(Delay.init(rawValue:))
    }

    /// Percentages from the top as seen by the user. Preserve clear space at both corners.
    public struct Zone:Equatable {
        public let start:Int
        public let end:Int
        public init?(start:Int, end:Int) {
            guard (10...80).contains(start), (start+10...90).contains(end) else { return nil }
            self.start = start
            self.end = end
        }
        var range:ClosedRange<CGFloat> { CGFloat(100-end)/100...CGFloat(100-start)/100 }
    }
    public struct Settings: Equatable {
        public var displayID:UInt32?
        public var side:Side = .either
        public var segment:Segment = .middle
        public var custom:Zone?
        public var delay:Delay = .standard
        public var cooldownMS = 500
        var valid:Bool { (0...3000).contains(cooldownMS) && cooldownMS.isMultiple(of:50) }
        var area:ClosedRange<CGFloat> { custom?.range ?? segment.range }
        public init() {}
    }
    public struct Display: Equatable {
        public let id:UInt32?
        public let frame: CGRect
        public let visible: CGRect
        public init(frame: CGRect, visible: CGRect, id:UInt32? = nil) {
            self.id = id
            self.frame = frame
            self.visible = visible
        }
    }

    private static func validLayout(_ displays:[Display]) -> Bool {
        displays.allSatisfy { screen in
            let rect = screen.frame
            return rect.width > 0 && rect.height > 0 && rect.minX.isFinite && rect.maxX.isFinite
                && rect.minY.isFinite && rect.maxY.isFinite
                && displays.filter { $0.frame == rect || (screen.id != nil && $0.id == screen.id) }.count == 1
        }
    }

    /// Apply the same geometry rules in the settings preview and while polling.
    /// A staggered neighbour may cover only part of the chosen segment.
    public static func availableSides(in displays:[Display], settings:Settings) -> Set<Side> {
        guard settings.valid, validLayout(displays) else { return [] }
        return Set([Side.left,.right].filter { side in
            displays.contains { !spans(on:$0,side:side,displays:displays,settings:settings).isEmpty }
        })
    }

    /// Exact usable intervals in AppKit screen coordinates, shared by the diagram and detector.
    public static func spans(on screen:Display,side:Side,displays:[Display],
                              settings:Settings) -> [ClosedRange<CGFloat>] {
        let frame = screen.frame, visible = screen.visible
        let left = side == .left
        guard settings.valid, side != .either, frame.height.isFinite,
              validLayout(displays), displays.contains(screen),
              settings.side == .either || settings.side == side,
              settings.displayID == nil || settings.displayID == screen.id,
              visible.width > 16, frame.width >= 32, frame.height > 0,
              left ? visible.minX == frame.minX : visible.maxX == frame.maxX else { return [] }
        let area = settings.area
        let low = max(visible.minY,frame.minY + frame.height * area.lowerBound)
        let high = min(visible.maxY.nextDown,frame.minY + frame.height * area.upperBound)
        guard low <= high else { return [] }

        // Check the actual boundary, including either endpoint of a shared
        // border. Overlapping or mirrored screens also cover that border.
        let x = left ? frame.minX : frame.maxX
        var spans = [low...high]
        for other in displays where other.frame.minX <= x && other.frame.maxX >= x {
            if other == screen { continue }
            let bottom = other.frame.minY, top = other.frame.maxY
            spans = spans.flatMap { span -> [ClosedRange<CGFloat>] in
                guard bottom <= span.upperBound, top >= span.lowerBound else { return [span] }
                var parts = [ClosedRange<CGFloat>]()
                if bottom > span.lowerBound { parts.append(span.lowerBound...bottom.nextDown) }
                if top < span.upperBound { parts.append(top.nextUp...span.upperBound) }
                return parts
            }
        }
        return spans
    }

    private var layout: [Display] = []
    private var selection:Settings?
    private var origin: Display?
    private var anchor: CGPoint?
    private var last: TimeInterval?
    private var since: TimeInterval = 0
    private var nextDwell: TimeInterval?
    public init() {}

    /// A release, focus change or menu interruption must not erase an active cooldown.
    public mutating func cancel() {
        let cooldown = nextDwell
        self = Self()
        nextDwell = cooldown
    }

    public mutating func step(at time: TimeInterval, point: CGPoint, displays: [Display],
                              modifier: Bool, dragging: Bool, scrolling: Bool, blocked: Bool,
                              settings: Settings = Settings()) -> Bool {
        // Never carry a pending dwell across a changed selection, new display
        // geometry or an ID reused by a different monitor.
        if selection != settings || layout != displays || last.map({time < $0 || time - $0 > 0.20}) == true {
            cancel()
        }
        guard settings.valid, modifier, !dragging, !scrolling, !blocked, time.isFinite,
              let screen = displays.first(where:{ $0.frame.contains(point) }),
              displays.filter({ $0.frame.contains(point) }).count == 1,
              settings.displayID == nil || (settings.displayID == screen.id && displays.filter({$0.id == screen.id}).count == 1),
              screen.frame.height.isFinite, screen.frame.height > 0,
              screen.visible.contains(point) else {
            cancel()
            return false
        }
        layout = displays
        selection = settings
        last = time
        let frame = screen.frame
        let left = point.x - frame.minX
        let right = frame.maxX - point.x
        let distance = min(left,right)
        if distance >= 16 {
            origin = screen
            anchor = nil
            return false
        }
        guard origin == screen else { cancel(); return false }
        // Include the outermost four points on each side. CGRect excludes maxX.
        guard left < 4 || right <= 4 else { anchor = nil; return false }

        let side:Side = left < right ? .left : .right
        guard Self.spans(on:screen,side:side,displays:displays,settings:settings)
            .contains(where:{ $0.contains(point.y) }) else { cancel(); return false }

        if let nextDwell, time < nextDwell { anchor = nil; return false }
        guard let anchor, abs(point.x-anchor.x) <= 4, abs(point.y-anchor.y) <= 5 else {
            anchor = point
            since = time
            return false
        }
        guard time - since >= Double(settings.delay.rawValue)/1000 else { return false }
        self = Self()
        nextDwell = time + Double(settings.cooldownMS)/1000
        return true
    }
}
