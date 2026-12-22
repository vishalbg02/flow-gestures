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
        var range:ClosedRange<Double> {
            switch self {
            case .upper: 0.60...0.90
            case .middle: (1.0/3.0)...(2.0/3.0)
            case .lower: 0.10...0.40
            }
        }
    }
    public enum Delay:Int, CaseIterable {
        case quick = 450, standard = 650, deliberate = 1000, long = 1500
    }
    public struct Settings: Equatable {
        public var displayID:UInt32?
        public var side:Side = .either
        public var segment:Segment = .middle
        public var delay:Delay = .standard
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

    private var layout: [Display] = []
    private var selection:Settings?
    private var origin: Display?
    private var anchor: CGPoint?
    private var last: TimeInterval?
    private var since: TimeInterval = 0
    public init() {}

    public mutating func step(at time: TimeInterval, point: CGPoint, displays: [Display],
                              modifier: Bool, dragging: Bool, scrolling: Bool, blocked: Bool,
                              settings: Settings = Settings()) -> Bool {
        // Never carry a pending dwell across a changed selection, new display
        // geometry or an ID reused by a different monitor.
        if selection != settings || layout != displays || last.map({time < $0 || time - $0 > 0.20}) == true {
            self = Self()
        }
        guard modifier, !dragging, !scrolling, !blocked, time.isFinite,
              let screen = displays.first(where:{ $0.frame.contains(point) }),
              displays.filter({ $0.frame.contains(point) }).count == 1,
              settings.displayID == nil || (settings.displayID == screen.id && displays.filter({$0.id == screen.id}).count == 1),
              screen.frame.height.isFinite, screen.frame.height > 0,
              screen.visible.contains(point) else {
            self = Self()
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
        guard origin == screen else { self = Self(); return false }
        guard distance <= 3 else { anchor = nil; return false }

        // Reject any shared segment at the pointer, including staggered displays.
        let outside = CGPoint(x:left < right ? frame.minX - 1 : frame.maxX + 1,y:point.y)
        let fraction = (point.y - frame.minY)/frame.height
        guard settings.segment.range.contains(fraction),
              settings.side == .either || settings.side == (left < right ? .left:.right),
              !displays.contains(where:{ $0.frame.contains(outside) }),
              left < right ? screen.visible.minX == frame.minX : screen.visible.maxX == frame.maxX
        else { self = Self(); return false }

        guard let anchor, abs(point.x-anchor.x) <= 4, abs(point.y-anchor.y) <= 5 else {
            anchor = point
            since = time
            return false
        }
        guard time - since >= Double(settings.delay.rawValue)/1000 else { return false }
        self = Self()
        return true
    }
}
