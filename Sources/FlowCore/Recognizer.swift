import Foundation

package struct Frame {
    package let time: Double
    package let count: Int
    package let id: Int
    package let x: Double
    package let y: Double
    package let area: Double
    package private(set) var approaching = false
    // The helper can report a release with a specific finger or an empty
    // contact list. Only the former has an identity we can compare.
    package private(set) var releasedID: Int?
    package init(_ time: Double, _ x: Double, _ y: Double, count: Int = 1, id: Int = 1, area: Double = 0) {
        self.time = time; self.x = x; self.y = y; self.count = count; self.id = id; self.area = area
    }

    package init?(line: String) {
        let a = line.split(separator:" ")
        guard a.count == 9, a[0] == "F", let time = Double(a[2]), time.isFinite,
              let n = Int(a[3]), let id = Int(a[4]), let phase = Int(a[5]),
              let x = Double(a[6]), let y = Double(a[7]), let area = Double(a[8]),
              x.isFinite, y.isFinite, area.isFinite, n >= 0, (0...7).contains(phase) else { return nil }
        self.init(time,x,y,count:n == 1 && phase != 3 && phase != 4 ? 0 : n,id:id,area:area)
        approaching = n == 1 && (phase == 1 || phase == 2)
        if n == 1 && count == 0 && !approaching { releasedID = id }
    }
}

package struct Activation {
    private var clear = false
    private var down: Double?
    package private(set) var held = false
    package init() {}
    package mutating func sample(clear: Bool, selected: Bool, time: Double) {
        if !selected { down = nil }
        else if !held && self.clear { down = time }
        self.clear = clear
        held = selected
    }
    package func recent(_ time: Double) -> Bool {
        guard let down else { return false }
        return held && (0...0.5).contains(time - down)
    }
}

package struct Detection: Equatable {
    package let trigger: Trigger
    package let delta: Double
    package let fresh: Bool
    package let first: Bool
}

package struct Recognizer {
    private var turnAnchor: Frame?
    // A horizontal lead-in is evidence for a rounded bend, never a trigger.
    private var lead: Frame?
    private var turnColumn: Double?
    private var bendSampled = false
    private var confirmingBend = false
    private var peakApproach = 0.0
    private var retreated = false
    private(set) var turnMiss: TurnMiss?
    var turnReady: Bool { turnAnchor != nil && !blocked }
    var cancelled: Bool { blocked }
    private var verticalLeg = false
    private var origin: Frame?
    private var previous: Frame?
    private var edge: Trigger?
    private var blocked = false
    private var fresh = false
    private var fired = false
    var pendingTap: Trigger? { pending?.0 }
    private var pending: (Trigger,Frame,Bool)?
    private var maxTravel = 0.0
    package private(set) var message = "Lift your finger to begin."
    package init() {}

    package mutating func cancel(_ reason: String) {
        blocked = true; pending = nil; origin = nil; edge = nil; message = reason
    }

    // The editor uses the same start windows as the live detector. Tap pairs
    // are evaluated on lift, subject to the active route's tap policy.
    static func insideCenterTurn(_ start: Frame, edge: Trigger) -> Bool {
        edge == .bottom && (1.0/3...2.0/3).contains(start.x) && start.y <= 0.06
    }

    static func insideTurn(_ start: Frame, edge: Trigger) -> Bool {
        edge.vertical || (0.25...0.75).contains(start.x)
    }

    package func zone(_ f: Frame, _ c: Config) -> Trigger? {
        guard (0...1).contains(f.x), (0...1).contains(f.y) else { return nil }
        let w = c.width
        if f.x >= 1-w && f.y >= 1-w { return .corner }
        if c.excludeCorners == true && (f.x <= w || f.x >= 1-w) && (f.y <= w || f.y >= 1-w) { return nil }
        let distances: [(Trigger,Double)] = [(.left,f.x),(.right,1-f.x),(.top,1-f.y),(.bottom,f.y)]
        guard let closest = distances.min(by: { $0.1 < $1.1 }), closest.1 <= w else { return nil }
        if closest.0.vertical && (f.y < c.start || f.y > c.end) { return nil }
        return closest.0
    }

    // Only summaries leave this state machine. A contact can never re-arm after cancellation.
    package mutating func receive(_ f: Frame, config: Config, held: Bool, recent: Bool, button: Bool = false, turn: Bool = false, centerTurn: Bool = false, allowTap: Bool = true) -> Detection? {
        defer { previous = f }
        if let last = previous, last.count > 0 && !(0...0.10).contains(f.time - last.time) {
            cancel("Contact interrupted. Lift to retry.")
        }
        if f.count == 0 {
            if let start = origin, let released = f.releasedID, released != start.id { cancel("Finger changed at lift.") }
            defer { origin = nil; turnAnchor = nil; lead = nil; turnColumn = nil; bendSampled = false; confirmingBend = false; peakApproach = 0; retreated = false; turnMiss = nil; verticalLeg = false; edge = nil; blocked = false; fired = false; maxTravel = 0 }
            guard allowTap, !centerTurn, !blocked, held, !button, let start = origin, let edge, !fired,
                  f.time - start.time < 0.4, maxTravel < 0.03, edge == .corner || edge == .bottom
            else { if origin != nil { pending = nil }; return nil }
            let tap: Trigger = edge == .corner ? .corner : .media
            if let (prior,p,firstFresh) = pending, prior == tap,
               (0...0.45).contains(f.time - p.time), hypot(start.x-p.x,start.y-p.y)<0.08 {
                pending = nil
                return Detection(trigger:tap,delta:0,fresh:firstFresh,first:true)
            }
            pending = (tap,Frame(f.time,start.x,start.y),fresh)
            message = "Tap once more in the same spot."
            return nil
        }
        guard !blocked else { return nil }
        guard f.count == 1, !button else { cancel("Extra contact or click ignored."); return nil }
        guard held else { cancel("Press the selected key before touching the edge."); return nil }
        if origin == nil {
            guard let z = zone(f,config) else { cancel("Start inside a highlighted edge."); return nil }
            origin = f; fresh = recent; edge = z
            message = recent ? "Fresh key detected. Move now." : "Key already held. Move to compare."
        }
        guard let start = origin, let edge, f.id == start.id else { cancel("Finger changed."); return nil }
        let dx = f.x-start.x, dy = f.y-start.y
        maxTravel = max(maxTravel,hypot(dx,dy))
        if maxTravel >= 0.03 { pending = nil }
        guard edge != .corner else { return nil }
        if turn {
            // Confine keyless bottom input to the central third of a shallow strip.
            if centerTurn && !Self.insideCenterTurn(start,edge:edge) {
                turnMiss = .offEdge
                cancel("Start at the very bottom, near the center.")
                return nil
            }
            // ContactSource prints positions to six decimals. As with reachedSlide,
            // absorb subtraction roundoff without admitting a shallower sample.
            // Use the same boundary for the end of the lead and the start of a turn.
            let minimumInward = 0.055 - 1e-12
            // Coordinates are fractions of different axes. Allow roughly 2 cm
            // plus a little overshoot on a 12 x 7.4 cm pad. The keyless
            // bottom-center mode keeps its narrower accidental-touch guard.
            let limitInward = (centerTurn ? 0.20 : edge.vertical ? 0.19 : 0.30) + 1e-12
            // Defer stationary taps to the route's release checks.
            if !Self.insideTurn(start,edge:edge) {
                if maxTravel >= 0.03 { cancel("Start in the middle half of the top or bottom edge.") }
                return nil
            }
            // In local coordinates X is across the edge, Y is along it.
            let reverse = edge == .right || edge == .top
            let path = edge.vertical ? "up or down" : "left or right"
            let start = edge.vertical ? start : Frame(start.time,start.y,start.x,id:start.id)
            let f = edge.vertical ? f : Frame(f.time,f.y,f.x,id:f.id)
            let dy = f.y-start.y
            let inward = reverse ? start.x-f.x : f.x-start.x
            if confirmingBend {
                confirmingBend = false
                // Only the very next sample can confirm a borderline side bend.
                // Keep the column of the original bend and the original travel baseline.
                guard let previous, let lead, f.time > previous.time,
                      (previous.y-start.y)*(f.y-previous.y) > 0,
                      (0.010...0.045).contains(abs(f.y-previous.y)),
                      (reverse ? f.x <= previous.x : f.x >= previous.x),
                      abs(f.y-previous.y) >= 2 * abs(f.x-previous.x),
                      abs(f.y-lead.y) >= abs(f.x-lead.x) else {
                    turnMiss = .earlyTurn
                    cancel("Lift and try again. Move inward before sliding \(path).")
                    return nil
                }
                turnAnchor = Frame(previous.time,previous.x,lead.y,id:f.id)
                verticalLeg = true
                message = "Ready. Slide \(path)."
            }
            guard let pivot = turnAnchor else {
                // Do not combine a lead from one approach with a later attempt
                // after the finger returned toward the edge. Allow sensor jitter.
                if edge.vertical {
                    peakApproach = max(peakApproach,inward)
                    if peakApproach-inward > 0.006 { retreated = true }
                }
                // A curved approach may have crossed the vertical tolerance between
                // samples. Only bridge it after a predominantly horizontal start
                // and a change of heading. Never accept a vertical start or
                // lower the minimum inward distance needed to arm.
                // Preserve the early tangent, even at a low sample rate. The
                // allowance covers position noise at the beginning of the bend.
                if (0.025..<minimumInward).contains(inward), abs(dy) <= inward * 0.4 + 0.002 {
                    lead = f
                } else if edge.vertical, lead == nil, (0.025..<minimumInward).contains(inward),
                          let previous, previous.count == 1, previous.id == f.id {
                    // A short sampling gap can skip the 2.5% lead mark.
                    // Interpolate only between two measured inward samples.
                    // Keep the original depth, heading and bend tests below.
                    let prior = reverse ? start.x-previous.x : previous.x-start.x
                    let along = previous.y-start.y
                    if (0.0125..<0.025).contains(prior), inward-prior <= 0.025,
                       abs(along) <= prior * 0.4 + 0.002, along*dy >= 0,
                       abs(f.y-previous.y) <= 0.025 {
                        let fraction = (0.025-prior)/(inward-prior)
                        let y = previous.y + (f.y-previous.y)*fraction
                        if abs(y-start.y) <= 0.012 {
                            lead = Frame(f.time,start.x + (reverse ? -0.025:0.025),y,id:f.id)
                        }
                    }
                }
                // Two successive samples can straddle both limits. Require a
                // measured approach and interpolate the depth at the boundary.
                var crossedInTime = (0.04...0.065).contains(abs(dy))
                if edge.vertical, !crossedInTime, abs(dy) > 0.065, inward >= minimumInward,
                   let previous, previous.count == 1, previous.id == f.id {
                    let prior = reverse ? start.x-previous.x : previous.x-start.x
                    let along = previous.y-start.y
                    let step = abs(f.y-previous.y)
                    if (0.04..<minimumInward).contains(prior), (0.02..<0.065).contains(abs(along)),
                       along*dy > 0, step <= 0.045, inward-prior <= step {
                        let depth = prior + (inward-prior)*(0.065-abs(along))/step
                        crossedInTime = depth >= minimumInward
                    }
                }
                if crossedInTime, inward >= 0.046,
                   let lead, abs(f.x-lead.x) <= 0.038,
                   (lead.y-start.y)*dy >= -0.0002,
                   (reverse ? f.x <= lead.x : f.x >= lead.x) {
                    let shortfall = abs(f.x-lead.x) - abs(f.y-lead.y)
                    if shortfall <= 0 {
                        if inward >= minimumInward {
                            turnAnchor = Frame(f.time,f.x,lead.y,id:f.id)
                            verticalLeg = true
                            message = "Ready. Slide \(path)."
                        }
                        return nil
                    }
                    // Within the same 0.2% noise allowance as the lead, a sampled
                    // side approach can cross both depth and heading boundaries
                    // together. Defer arming until we see a distinct vertical step.
                    if edge.vertical, !retreated, shortfall <= 0.002, inward >= minimumInward, abs(dy) < 0.05,
                       let previous, (previous.y-start.y)*dy > 0,
                       (0.02..<0.04).contains(abs(previous.y-start.y)),
                       (0.04..<minimumInward).contains(abs(previous.x-start.x)),
                       abs(f.x-previous.x) <= 0.025 {
                        confirmingBend = true
                        message = "Keep sliding \(path)."
                        return nil
                    }
                }
                guard abs(dy) < 0.04, inward >= -0.018, inward <= limitInward else {
                    turnMiss = inward > limitInward ? .tooFar : (inward < -0.018 ? .drift : .earlyTurn)
                    cancel("Lift and try again. Move inward before sliding \(path).")
                    return nil
                }
                if inward >= minimumInward {
                    turnAnchor = f
                    message = "Ready. Slide \(path)."
                } else { message = "Move a little farther toward the center." }
                return nil
            }
            // Follow the horizontal approach to its furthest point. Once the finger
            // turns, freeze that point so a drifting or reversing path cannot re-arm.
            if !verticalLeg {
                let prior = reverse ? start.x - pivot.x : pivot.x - start.x
                // During a long rounded approach the finger can be moving
                // mainly inward well after it first crosses the arming depth.
                // Follow that approach only in the first few mm of the bend.
                // Keep the travel baseline so a short sideways flick cannot
                // gain distance from the extended inward leg.
                let advance = inward - prior
                let longLead = edge.vertical ? 0.077 : 0.10
                let bendLimit = edge.vertical ? 0.105 : 0.090
                if !centerTurn, inward >= longLead, inward <= limitInward,
                   advance > 0, abs(dy) < bendLimit,
                   !edge.vertical || prior >= 0.075 || abs(dy) <= 0.55 * inward,
                   abs(dy) <= inward * (edge.vertical ? 0.90 : 0.42),
                   let previous, previous.count == 1, previous.id == f.id {
                    let along = f.y - (edge.vertical ? previous.y : previous.x)
                    if abs(along) <= advance * (edge.vertical ? 3.2 : 1.4) + 0.002 {
                        turnAnchor = Frame(f.time,f.x,pivot.y,id:f.id)
                        return nil
                    }
                }
                if abs(f.y-pivot.y) >= 0.02 || abs(dy) >= 0.04 {
                    verticalLeg = true
                    // A sparse sample can cross the bend in both axes. Estimate
                    // where it crossed the first vertical limit, then freeze the
                    // corridor. Keep the original Y for level and travel.
                    if inward > prior, abs(f.y-pivot.y) > 0, inward-prior <= 0.035 {
                        let limit = f.y > pivot.y ? start.y+0.04 : start.y-0.04
                        let fraction = min(0.02,abs(limit-pivot.y)) / abs(f.y-pivot.y)
                        turnColumn = pivot.x + (f.x-pivot.x)*min(1,fraction)
                    }
                } else if inward > prior {
                    guard inward <= limitInward else { turnMiss = .tooFar; cancel("Moved too far inward. Lift and try a shorter turn."); return nil }
                    turnAnchor = f
                    return nil
                }
            }
            // A broad side bend can still be curving at 4% along the pad.
            // Sample the corridor once at 5% if the lead was predominantly
            // inward. Never follow later movement or move the travel origin.
            if edge.vertical, !bendSampled, abs(dy) >= 0.05 {
                bendSampled = true
                let column = turnColumn ?? pivot.x
                if let lead, let previous, previous.count == 1, previous.id == f.id,
                   abs(previous.y-start.y) < 0.05, abs(f.y-previous.y) <= 0.045,
                   (previous.y-start.y)*dy > 0, (lead.y-start.y)*dy >= -0.0002,
                   abs(f.y-lead.y) >= abs(f.x-lead.x) * 0.75 {
                    let t = (0.05-abs(previous.y-start.y))/abs(f.y-previous.y)
                    let x = previous.x + (f.x-previous.x)*t
                    let advance = reverse ? column-x : x-column
                    if advance > 0, advance <= 0.015, inward >= 0.075 {
                        turnColumn = x
                    }
                }
            }
            guard abs(f.x - (turnColumn ?? pivot.x)) <= 0.045, inward >= 0.03, inward <= limitInward else {
                turnMiss = inward > limitInward ? .tooFar : .drift
                cancel("Moved sideways. Lift to restart.")
                return nil
            }
            let travel = f.y - pivot.y
            guard fired || abs(travel) >= 0.065 else { return nil }
            defer { fired = true }
            return Detection(trigger:edge,delta:edge.vertical && config.flip ? -travel : travel,fresh:edge.vertical ? false:fresh,first:!fired)
        }
        let main = edge.vertical ? dy : dx, cross = edge.vertical ? dx : dy
        if abs(cross) > 0.045 && abs(cross)*2.5 > abs(main) {
            cancel("Sideways movement ignored."); return nil
        }
        guard (fired || abs(main) >= 0.065), abs(main) >= 2.5*abs(cross) else { return nil }
        defer { fired = true }
        return Detection(trigger:edge,delta:edge.vertical && config.flip ? -main : main,fresh:fresh,first:!fired)
    }
}

package struct Preview {
    package static func level(from start: Double, delta: Double, config: Config) -> Double {
        let steps = config.precise ? 64.0 : 16.0
        return (min(1,max(0,start+delta*config.sensitivity/0.75))*steps).rounded()/steps
    }
}
