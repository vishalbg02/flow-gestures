import Foundation

struct Sample {
    let seq: Int, time: Double, count: Int, id: Int, phase: Int, x: Double, y: Double
    let area:Double?
    var down: Bool { count == 1 && (phase == 3 || phase == 4) }
    init?(_ line: String) {
        let a = line.split(separator:" ")
        guard (a.count == 8 || a.count == 9), a[0] == "F", let n = Int(a[1]), let t = Double(a[2]), t.isFinite,
              let c = Int(a[3]), (0...32).contains(c), let i = Int(a[4]),
              let p = Int(a[5]), (0...7).contains(p),
              let x = Double(a[6]), let y = Double(a[7]),
              (-0.05...1.05).contains(x), (-0.05...1.05).contains(y) else { return nil }
        if a.count==9 {
            guard let size=Double(a[8]),size.isFinite,size>=0 else {return nil}
            area=size>0 ? size:nil
        } else {area=nil}
        seq=n; time=t; count=c; id=i; phase=p; self.x=x; self.y=y
    }
}

/// Direction comes only from physical contact samples, never from the prompt.
/// Work relative to the end of the hold, ignoring settling before the cue.
struct VerticalIntent {
    static let onset=0.006, ratio=2.5, commit=0.065
    private var anchor:Sample?
    private var recent:Sample?
    private(set) var vertical=false
    private(set) var rejected=false
    private(set) var displacement=0.0
    mutating func begin(_ sample:Sample) {
        self=VerticalIntent();anchor=sample;recent=sample
    }
    mutating func observe(_ sample:Sample) {
        guard !rejected,let start=anchor,let segment=recent else {return}
        displacement=sample.y-start.y
        let dx=abs(sample.x-start.x),dy=abs(displacement)
        let localX=abs(sample.x-segment.x),localY=abs(sample.y-segment.y)
        // Once a sideways exit is clear, don't re-arm until a fresh contact.
        if (!vertical && dx>=0.005 && dy<1.5*dx) ||
            (vertical && localX>=0.010 && localX>localY) {
            rejected=true;vertical=false;return
        }
        if dy>=Self.onset && dy>=Self.ratio*dx {vertical=true}
        if localY>=0.012 {recent=sample}
    }
    func recognizes(_ sample:Sample,minimum:Double=Self.commit)->Bool {
        guard vertical,let start=anchor else {return false}
        return abs(displacement)>=minimum && abs(displacement)>=Self.ratio*abs(sample.x-start.x)
    }
}

struct Edge {
    enum State: String {
        case idle = "Ready for a slide"
        case candidate = "Right edge detected"
        case sliding = "Sliding"
        case ignored = "Outside start zone"
        case cancelled = "Lift to reset"
    }
    private(set) var state = State.idle
    private var start: Sample?
    private var previous: Sample?
    private var base = 0.5
    private var afterLift=false
    var width = 0.05
    var requireHold=false
    var holdMS=150
    var entryWidth:Double?
    var minimumTravel=VerticalIntent.commit
    var directionAware=false
    private(set) var intent=VerticalIntent()
    var canStabilize:Bool {held && armed && intent.vertical && !intent.rejected}
    private(set) var held=false
    private(set) var rushed=0
    private(set) var meter = 0.5
    private(set) var starts = 0, up = 0, down = 0, cancelled = 0
    var slides: Int { up + down }
    var armed: Bool { state == .candidate || state == .sliding }

    private(set) var feedback = "Waiting for one finger"
    private(set) var multiStops=0, zoneStops=0, shortStops=0
    mutating func prepareForGuide() {
        state = .idle
        intent=VerticalIntent()
        start=nil;previous=nil;held=false;afterLift=true
    }
    mutating func cancel(_ reason:String = "Gap in contact frames") {
        if armed { cancelled += 1 }
        feedback=reason
        state = .cancelled
        start = nil
    }
    mutating func receive(_ f: Sample, blocked: Bool = false) {
        defer { previous=f }
        if f.count > 1 {
            if armed { multiStops+=1 }
            cancel("Multiple contacts • lift all fingers");return
        }
        if !f.down {
            if f.count == 0 || f.phase >= 5 || f.phase == 0 {
                if state == .candidate {shortStops+=1;feedback="Too short • slide farther vertically"}
                if state == .sliding {feedback="Slide complete"}
                state = .idle
                start = nil
            } else if armed { cancel() }
            return
        }
        if blocked { cancel("Click, drag or focus change");return }
        if let old = previous, (f.seq != old.seq+1 || f.time < old.time ||
                                (armed && f.time - old.time > 0.10)) { cancel(); return }
        if state == .idle {
            // Ignore touches already in flight at capture startup.
            guard f.phase == 3 || previous != nil || afterLift else { cancel(); return }
            guard f.x >= 1-(entryWidth ?? width) && (0.10...0.90).contains(f.y) else {
                feedback = f.x < 1-(entryWidth ?? width) ? "Start closer to the right side" : "Start away from the corners"
                state = .ignored;return
            }
            intent=VerticalIntent()
            held = !requireHold
            if held && directionAware {intent.begin(f)}
            feedback = held ? "Keep sliding vertically" : "Hold still for \(holdMS) ms"
            start=f; starts += 1; base=meter; state = .candidate
            return
        }
        guard armed, let origin=start else { return }
        guard f.id == origin.id else {cancel("Contact changed");return}
        // After a held slide is recognized the finger may arc across the strip
        // while lifting. Keep the strict entry checks, but track the same ID across
        // the strip with a small exit margin. Exiting that margin still cancels.
        let tracking = requireHold && state == .sliding
        guard f.x >= 1-width-(tracking ? 0.04 : 0.025),
              tracking || abs(f.x-origin.x) < 0.045 else {
            zoneStops+=1;cancel("Finger left the edge strip"); return
        }
        if directionAware && held {
            intent.observe(f)
            if intent.rejected {cancel("Sideways movement • cursor released");return}
        }
        let dy=directionAware && held ? intent.displacement:f.y-origin.y
        if state == .candidate {
            if !held {
                if abs(dy)>0.025 || abs(f.x-origin.x)>0.02 {
                    rushed+=1;cancel("Moved before the hold • try again");return
                }
                guard f.time-origin.time >= Double(holdMS)/1000 else {return}
                intent.begin(f)
                held=true;feedback="Ready • slide up or down"
                return
            }
            if directionAware {
                guard intent.recognizes(f,minimum:minimumTravel) else {return}
            } else {
                guard abs(dy) >= 0.035, abs(dy) >= 1.5*abs(f.x-origin.x),
                      f.time-origin.time >= 0.024 else {return}
            }
            state = .sliding
            feedback = dy>0 ? "Upward slide" : "Downward slide"
            if dy > 0 { up+=1 } else { down+=1 }
        }
        meter=max(0,min(1,base+dy*1.4))
    }
}
