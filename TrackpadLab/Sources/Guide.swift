import Foundation

// One prompted action at a time. Score only on lift. Clicks, a second
// finger, pre-cue touches and lost frames cannot complete a step.
struct Guide {
    enum Task: String { case up, down, center, cross }
    enum Stage {case reset, place, hold, move, lift, done}
    let tasks:[Task]
    let travel:Double
    private(set) var travelFraction=0.0
    private(set) var stage=Stage.reset
    private(set) var results=[String]()
    private(set) var retries=0, early=0, outside=0, interrupted=0
    private(set) var reason="Let go of the trackpad."
    private var origin:Sample?
    private var answer:String?
    private var actual:Task?
    private var deadline=0.0
    private var occupied=false
    private var inBackground=false
    private(set) var backgroundSteps=0
    var done:Bool {stage == .done}
    var index:Int {min(tasks.count,results.count+1)}
    var task:Task {tasks[index-1]}
    var positive:Bool {task == .up || task == .down}
    var correct:Int {results.filter{$0.hasSuffix("pass")}.count}
    var quiet:Bool {stage == .reset || done}
    var instruction:String {
        switch stage {
        case .reset:return "Lift all fingers"
        case .place:return positive ? "Hold still on the right edge" : "Touch the center"
        case .hold:return "Hold still"
        case .move:
            switch task {
            case .up:return "Slide UP now"
            case .down:return "Slide DOWN now"
            case .center:return "Slide up in the center"
            case .cross:return "Slide right to the edge"
            }
        case .lift:return "Lift your finger"
        case .done:return "Test complete"
        }
    }
    var hint:String {
        switch stage {
        case .reset:return reason
        case .place:return positive ? "Rest one finger about 1 cm inside the right edge, halfway up. Wait for the arrow." : "Place one fingertip in the middle of the pad. Keep it there until the arrow appears."
        case .hold:return "Keep the same finger resting on the pad. Do not press or click."
        case .move:
            if positive {return "Slide slowly for about two seconds. Fill the bar, then lift when asked."}
            return task == .cross ? "Keep sliding right until the blue dot reaches the strip. Do not lift yet." : "Slide gently about 1 cm. Keep the same finger down until asked to lift."
        case .lift:return "This step will finish when you lift. No click needed."
        case .done:return "Results saved on this Mac. You can return to the chat."
        }
    }
    var symbol:String {
        switch stage {
        case .done:return "checkmark.circle.fill"
        case .move:return task == .down ? "arrow.down.circle.fill" : task == .cross ? "arrow.right.circle.fill" : "arrow.up.circle.fill"
        case .place,.hold:return "hand.point.up.left.fill"
        default:return "hand.raised.fill"
        }
    }
    init(time:Double, live:Bool=false, recovery:Bool=false) {
        tasks=recovery ? [.down,.up] : [.down,.up,.down,.up,.down,.up,.center,.cross]
        travel=live ? 0.22 : 0.10
        deadline=time+2.0
    }
    mutating func tick(_ t:Double) {
        if stage == .reset && !occupied && t>=deadline { stage = .place }
    }
    mutating func interrupt(_ message:String, time:Double) {
        guard !done else {return}
        if stage != .reset { retries+=1;interrupted+=1 }
        reset(message,time:time)
    }
    private mutating func reset(_ message:String,time:Double) {
        travelFraction=0;stage = .reset;reason=message;origin=nil;answer=nil;actual=nil
        deadline=time+1.1
    }
    mutating func consume(_ f:Sample, edge:Edge, hit:Task?, blocked:Bool, background:Bool) {
        guard !done else {return}
        let wasOccupied=occupied
        occupied=f.down || f.count>1
        if !background {
            interrupt("Waiting for app focus. Lift your hand.",time:f.time);return
        }
        if blocked || f.count>1 {
            interrupt("Click, focus change or extra finger. We’ll repeat this step.",time:f.time);return
        }
        if stage == .reset {
            if wasOccupied || occupied {deadline=max(deadline,f.time+0.85)}
            return
        }
        if !f.down {
            guard f.count==0 || f.phase>=5 || f.phase==0 else {return}
            if stage == .lift,let observed=answer {
                let outcome=positive ? (actual==task ? "pass" : actual==nil ? "miss":"wrong direction") :
                    (actual==nil ? "pass":"false activation")
                results.append("\(task.rawValue) / \(observed) / \(outcome)")
                if inBackground {backgroundSteps+=1}
                reset("Step saved. Wait for the next instruction.",time:f.time)
                if results.count == tasks.count {stage = .done}
            } else if origin != nil {
                retries+=1;reset(task == .cross ? "Keep sliding from the center all the way into the right strip." : "Lifted early. We’ll repeat this step.",time:f.time)
            }
            return
        }
        if stage == .place {
            if positive {
                guard f.x>=1-edge.width && (travel > 0.1 ? 0.30...0.70 : 0.10...0.90).contains(f.y) else {
                    outside+=1;retries+=1
                    reset(f.x < 1-edge.width ? "Start closer to the right edge. Try again." : "Start halfway up, away from the corners.",time:f.time);return
                }
            } else if !(0.25...0.75).contains(f.x) || !(0.22...0.78).contains(f.y) {
                outside+=1;retries+=1;reset("Start in the middle of the pad.",time:f.time);return
            }
            origin=f;inBackground=background;stage = .hold
            return
        }
        guard let start=origin, f.id == start.id else {
            interrupt("The contact changed. Try again.",time:f.time);return
        }
        inBackground = inBackground && background
        if let hit=hit, actual==nil {actual=hit}
        if positive && edge.state == .cancelled && (stage == .move || stage == .lift) {
            interrupt("Your finger left the edge. Lift and repeat this step.",time:f.time);return
        }
        if stage == .hold {
            if (positive && edge.state != .candidate) || abs(f.y-start.y)>0.025 || abs(f.x-start.x)>0.02 {
                early+=1;retries+=1;reset("Movement before the arrow. Try holding still first.",time:f.time);return
            }
            if f.time-start.time>=0.15 && (!positive || edge.held) {stage = .move}
            return
        }
        guard stage == .move else {return}
        let dy=f.y-start.y
        if (task == .up || task == .center) && dy <= -0.10 || task == .down && dy >= 0.10 {
            retries+=1;reset("Other direction. Follow the arrow next time.",time:f.time);return
        }
        if positive {travelFraction=min(1,max(0,(task == .down ? -dy:dy)/travel))}
        if task == .cross ? f.x >= 1-edge.width : positive ? travelFraction>=1 : abs(dy)>=0.10 {
            answer=actual?.rawValue ?? "none";stage = .lift
        }
    }
}
