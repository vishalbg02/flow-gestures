import Foundation

/// The requested action is labeled independently of the Edge detector's answer.
/// Keep every in-zone attempt, including retries, in the audit record.
struct Stress {
    enum Task:String,CaseIterable {
        case tap,rest,sideways,drag,scroll,palm,up,down,nudge
        var positive:Bool { self == .up || self == .down }
        var needsPad:Bool { self == .nudge || self == .tap || self == .drag || self == .scroll }
    }
    enum Stage {case wait,position,place,acting,lift,done}
    static let tasks=Task.allCases.filter{$0 != .nudge}.flatMap {Array(repeating:$0,count:$0.positive ? 1:3)}
    static let speedTasks:[Task]=[.rest,.rest,.palm,.palm,.palm,.sideways,.sideways,.sideways,.drag,.drag]+Array(repeating:[Task.up,.down],count:9).flatMap{$0}
    let speeds:Bool
    let fastOnly:Bool
    static let fastTasks:[Task]=[.up,.down,.up,.down,.up,.down]
    let probe:Bool
    private var grid=ProbeGrid()
    var prompt:ProbePrompt {ProbePrompt.schedule[min(index,ProbePrompt.schedule.count-1)]}
    var probeMove:Bool {probe && prompt.sign != 0}
    var probeFlick:Bool {probe && (prompt.style=="instant" || prompt.style=="quick")}
    let comparison:Bool
    static let holds=[80,120,150]
    static let blocks:[Task]=[.rest,.tap,.sideways,.drag,.scroll,.palm,.nudge,.up,.down,.up,.down]
    static let holdTasks=blocks.flatMap {Array(repeating:$0,count:holds.count)}
    // Rotate which hold drives the pointer. Keep the same assignment on retry.
    var assignedMS:Int {comparison ? Self.holds[(index/3+index%3)%3]:150}
    var quick:Bool {comparison && index>=Self.holdTasks.count-6}
    private var parallel=[Edge]()
    private func assignment()->[String:Any] {
        if probe {return prompt.metadata}
        return comparison ? ["holdMS":assignedMS,"style":task.positive ? (quick ? "natural":"cued"):"ordinary"]:[:]
    }
    var plan:[Task] {probe ? ProbePrompt.tasks:comparison ? Self.holdTasks:fastOnly ? Self.fastTasks:speeds ? Self.speedTasks:Self.tasks}
    var paceName:String {
        guard speeds && task.positive else {return "control"}
        if probe {return prompt.style}
        if comparison {return quick ? "natural":"cued"}
        if fastOnly {return "fast"}
        return ["slow","medium","fast"][min(2,(index-10)/6)]
    }
    private var pace=Pace(), palm=PalmGuard()
    private var firstExtra:Double?, firstVeto:Double?
    private(set) var stage=Stage.wait
    private(set) var index=0, retries=0, misplaced=0, stale=0, gaps=0, frames=0
    private(set) var note="Let go of the trackpad. Wait for a prompt."
    private(set) var point:Sample?
    private(set) var records=[[String:Any]]()
    private(set) var negatives=0, detections=0, controls=0, skips=0
    private(set) var edge=Edge()
    private var origin:Sample?, last:Double?, deadline=0.0
    private var occupied=false, held=false, multi=false, dragged=false, scrolled=false, pressed=false
    private var distance=0.0, vertical=0.0, duration=0.0
    private var hit="none"
    private var reference=Edge(), referenceHit="none"
    private var verticalAt:Double?, recognizedAt:Double?, clickAt:Double?
    private var beforeFilterPeak=0.0, releasedSideways=false
    struct Motion {
        var cursor=CGPoint(x:0,y:0)
        var filtered=0, nonzero=0, early=0
        var dx=0.0,dy=0.0
    }
    private var initial=Motion(), motion=Motion(), peak=0.0
    private var travelStart:Double?, cursorStart:Double?, holdAt:Double?
    var mayGuardOnset:Bool {
        !probe && speeds && origin != nil && (stage == .acting || stage == .lift) &&
        edge.held && edge.armed && !edge.intent.rejected && !palm.veto &&
        !pressed && !multi && !scrolled && !dragged
    }
    var canStabilize:Bool {
        !probe && origin != nil && (stage == .acting || stage == .lift) && edge.canStabilize && !palm.veto &&
        !pressed && !multi && !scrolled && !dragged
    }
    var done:Bool {index==plan.count}
    var task:Task {plan[min(index,plan.count-1)]}
    var negativeHits:Int {records.filter{($0["positive"] as? Bool)==false && ($0["direction"] as? String) != "none"}.count}
    var label:String {
        if probe {
            if probeFlick {return "Rapid starts"}
            if probeMove {return task.positive ? "Edge gesture":"Ordinary pointing"}
            return "Everyday check"
        }
        if comparison {
            let action=task.positive ? (quick ? "Natural flick":"Cued slide"):(task == .nudge ? "Pointer move":task.rawValue.capitalized)
            return "\(action)   ·   \(index%3+1) of 3"
        }
        if fastOnly {return "Quick flick   ·   Pair \(min(3,index/2+1)) of 3"}
        if speeds {
            if task.positive {return "\(paceName.capitalized)   ·   Pair \(((index-10)/2)%3+1) of 3"}
            return "\(task.rawValue.capitalized)   ·   \(plan.prefix(index+1).filter{$0==task}.count) of \(plan.filter{$0==task}.count)"
        }
        return task.positive ? "Detection check" : "\(task.rawValue.capitalized)   ·   \(index%3+1) of 3"
    }
    init(directionAware:Bool=true,speeds:Bool=false,fastOnly:Bool=false,comparison:Bool=false,probe:Bool=false) {
        self.probe=probe
        self.comparison=comparison && !probe
        self.fastOnly=fastOnly;self.speeds=speeds || fastOnly || comparison || probe
        edge.width=0.12;edge.requireHold=true
        reference=edge
        edge.directionAware=directionAware || probe
    }

    mutating func tick(_ t:Double, active:Bool, inside:Bool) {
        guard !done else {return}
        if !active {
            if stage != .wait || origin != nil {interrupt("Return to the lab and lift your hand.",time:t)}
            return
        }
        if stage == .place && task.needsPad && !inside && !occupied {stage = .position}
        if stage == .position {
            if inside && !occupied {reset("Pointer ready. Keep your fingers off for a moment.",t,delay:0.45)}
            return
        }
        if stage == .wait && !occupied && t>=deadline {
            stage = task.needsPad && !inside ? .position:.place
        }
    }

    mutating func localEvent(drag:Bool=false,scroll:Bool=false,button:Bool=false) {
        guard origin != nil else {return}
        dragged = dragged || drag
        scrolled = scrolled || scroll
        pressed = pressed || button || drag
    }
    private mutating func reset(_ reason:String,_ t:Double,delay:Double=1.05) {
        stage = done ? .done:.wait;note=reason;origin=nil;point=nil;last=nil
        deadline=t+delay
    }
    private mutating func record(_ outcome:String) {
        var entry:[String:Any]=["step":index+1,"task":task.rawValue,"positive":task.positive,
                        "outcome":outcome,"direction":hit,"held":held,
                        "multiple":multi,"pressed":pressed,"dragEvent":dragged,"scrollEvent":scrolled,
                        "durationMS":Int(duration*1000),"horizontalPercent":Int(distance*100),
                        "verticalPercent":Int(vertical*100)]
        if speeds {
            entry["requestedPace"]=paceName
            entry["measuredPace"]=pace.measured
            if let ms=pace.elapsedMS {entry["travelMS"]=ms}
            entry["earlyNonzeroMoves"]=motion.early-initial.early
            entry["sizeAvailable"]=palm.hasSize
            entry["sizeCalibrated"]=palm.calibrated
            entry["palmVeto"]=palm.veto
            if let at=firstExtra {entry["extraContactMS"]=Int(at*1000)}
            if let at=firstVeto {entry["vetoMS"]=Int(at*1000)}
        }
        entry["filteredMoves"]=motion.filtered-initial.filtered
        entry["nonzeroMoves"]=motion.nonzero-initial.nonzero
        entry["filteredAbsX"]=motion.dx-initial.dx
        entry["filteredAbsY"]=motion.dy-initial.dy
        entry["cursorPeakPoints"]=peak
        entry["preFilterPeakPoints"]=beforeFilterPeak
        entry["referenceDirection"]=referenceHit
        entry["sidewaysRejected"]=releasedSideways
        if let at=verticalAt {entry["verticalIntentMS"]=Int(at*1000)}
        if let at=recognizedAt {entry["recognizedMS"]=Int(at*1000)}
        if let at=clickAt {entry["buttonSeenMS"]=Int(at*1000)}
        if let at=holdAt {entry["holdAtMS"]=Int(at*1000)}
        if let at=travelStart {entry["fingerMotionMS"]=Int(at*1000)}
        if let at=cursorStart {entry["cursorMotionMS"]=Int(at*1000)}
        if probe {
            entry.merge(assignment()) {_,new in new}
            grid.save(into:&entry)
        }
        if comparison {
            entry.merge(assignment()) {_,new in new}
            var scores=[String:[String:Any]]()
            for detector in parallel {
                scores[String(detector.holdMS)]=[
                    "direction":detector.up>0 ? "up":detector.down>0 ? "down":"none",
                    "held":detector.held,"rushed":detector.rushed>0]
            }
            entry["scores"]=scores
        }
        records.append(entry)
    }
    mutating func interrupt(_ reason:String,time:Double,old:Bool=false) {
        guard !done else {return}
        if old {stale+=1}
        if origin != nil {record("interrupted");retries+=1}
        reset(reason,time)
    }
    mutating func skip(_ t:Double) {
        guard !done else {return}
        if origin != nil {record("interrupted");retries+=1}
        records.append(["step":index+1,"task":task.rawValue,"positive":task.positive,
                        "outcome":"skipped","direction":"none"].merging(assignment()){_,new in new})
        skips+=1;index+=1;reset("Skipped. Lift before the next prompt.",t)
    }
    mutating func consume(_ f:Sample,active:Bool,inside:Bool,button:Bool,snapshot:Motion=Motion()) {
        guard !done else {return}
        frames+=1
        let t=f.time
        motion=snapshot
        let released=f.count==0 || (f.count==1 && (f.phase==0 || f.phase>=5))
        if released {occupied=false;point=nil}
        if f.down || f.count>1 {occupied=true;point=f.down ? f:nil}
        if !active {
            if origin != nil {interrupt("Focus changed. Try again.",time:t)}
            return
        }
        if stage == .wait || stage == .position {
            if occupied {deadline=max(deadline,t+0.50)}
            return
        }
        if stage == .place {
            guard f.down || f.count>1 else {return}
            if task.needsPad && !inside {stage = .position;return}
            guard f.down,f.x>=1-edge.width,(0.10...0.90).contains(f.y) else {
                misplaced+=1;retries+=1
                reset(f.count>1 ? "Begin with ONE finger. Add the other contact later." : "Missed the strip. Start halfway up, closer to the right edge.",t)
                return
            }
            if probe {grid.begin(f)}
            edge.holdMS=assignedMS
            edge.prepareForGuide();reference.prepareForGuide()
            if comparison {
                // Independent detectors only receive samples. No pointer or audio access.
                parallel=Self.holds.map { ms in
                    var detector=Edge()
                    detector.width=edge.width;detector.requireHold=true
                    detector.directionAware=edge.directionAware;detector.holdMS=ms
                    detector.prepareForGuide()
                    return detector
                }
            }
            palm.begin();pace=Pace();firstExtra=nil;firstVeto=nil
            referenceHit="none";verticalAt=nil;recognizedAt=nil;clickAt=nil
            beforeFilterPeak=0;releasedSideways=false
            initial=snapshot;peak=0;travelStart=nil;cursorStart=nil;holdAt=nil
            origin=f;held=false;multi=false;dragged=false;scrolled=false;pressed=false
            duration=0;distance=0;vertical=0;hit="none";stage = .acting
        }
        guard let start=origin else {return}
        if let previous=last,t-previous>0.10 || t<previous {
            gaps+=1;interrupt("Signal gap. Lift and repeat.",time:t);return
        }
        last=t
        if f.down && !multi && f.id != start.id {interrupt("Contact changed. Lift and repeat.",time:t);return}
        let before=edge.slides, up=edge.up
        let prior=reference.slides, priorUp=reference.up
        reference.receive(f,blocked:button || pressed)
        if reference.slides>prior {referenceHit=reference.up>priorUp ? "up":"down"}
        if speeds {
            palm.receive(f,age:t-start.time,button:button || pressed)
            if f.count>1 && firstExtra==nil {firstExtra=t-start.time}
            if palm.veto && firstVeto==nil {firstVeto=t-start.time}
            if f.down && task.positive {
                pace.sample(time:t-start.time,travel:(task == .up ? 1 : -1)*(f.y-start.y))
            }
        }
        let blocked=button || pressed || scrolled || dragged || palm.veto
        edge.receive(f,blocked:blocked)
        if probe {grid.consume(f,from:start,blocked:blocked)}
        for i in parallel.indices {parallel[i].receive(f,blocked:blocked)}
        if edge.intent.rejected {releasedSideways=true}
        held = held || (edge.held && edge.armed)
        if edge.slides>before {hit=edge.up>up ? "up":"down"}
        pressed = pressed || button
        multi = multi || f.count>1
        duration=max(0,t-start.time)
        if pressed && clickAt==nil {clickAt=duration}
        if hit != "none" && recognizedAt==nil {recognizedAt=duration}
        if held && holdAt==nil {holdAt=duration}
        peak=max(peak,hypot(motion.cursor.x-initial.cursor.x,motion.cursor.y-initial.cursor.y))
        if verticalAt==nil {
            beforeFilterPeak=peak
            if (canStabilize || (probe && edge.canStabilize)) && f.down {verticalAt=duration}
        }
        if peak>=2 && cursorStart==nil {cursorStart=duration}
        if f.down && !multi {
            if travelStart==nil && hypot(f.x-start.x,f.y-start.y)>=0.01 {travelStart=duration}
            distance=max(distance,abs(f.x-start.x))
            if abs(f.y-start.y)>abs(vertical) {vertical=f.y-start.y}
        }
        if qualifies && task != .tap {stage = .lift}
        if released {
            if qualifies {
                record("observed")
                if task.positive {if task.rawValue==hit {controls+=1}}
                else {negatives+=1;if hit != "none" {detections+=1}}
                let feedback=probeFlick ? "Start delay · \(grid.onset ?? 0) ms. Lift all fingers." : "Saved. Wait for the next prompt."
                index+=1;reset(feedback,t,delay:probe && index>22 ? 1.6:1.05)
            } else if task == .palm && duration>=0.8 && !multi {
                record("unconfirmed");skips+=1;index+=1
                reset("No second contact detected. Saved as unconfirmed.",t,delay:1.5)
            } else {
                record("retry");retries+=1;reset(retryHint,t,delay:1.4)
            }
        }
    }
    private var qualifies:Bool {
        if probeMove {
            let travel=Double(prompt.sign)*vertical
            return travel >= (prompt.length==1 ? 0.08:0.21) && travel>distance && !multi && !pressed && !scrolled
        }
        switch task {
        case .tap:return duration<=0.35 && distance<0.05 && abs(vertical)<0.05 && !multi
        case .rest:return duration>=1 && distance<0.08 && abs(vertical)<0.08 && !multi && !pressed
        case .nudge:return vertical>=0.10 && vertical>distance && !multi && !pressed
        case .sideways:return (!(comparison || probe) || held) && distance>=0.13 && distance>abs(vertical) && !multi && !pressed
        case .drag:return dragged && distance>=0.06 && !multi && (!speeds || held)
        case .scroll:return multi && scrolled
        case .palm:return multi && duration>=0.55
        case .up,.down:return (task == .up ? vertical : -vertical) >= (speeds ? 0.16:0.10) && !multi && !pressed
        }
    }
    private var retryHint:String {
        if probeMove {return "Use one light finger. Move \(prompt.direction) \(prompt.distance) along the edge and lift."}
        switch task {
        case .tap:return "Touch lightly and lift immediately. No hold."
        case .rest:return "Rest gently without clicking until the lift prompt."
        case .nudge:return "Move one finger straight up about 1 cm as soon as you touch the edge."
        case .sideways:return (comparison || probe) && !held ? "Wait for the left arrow before moving." : "Move farther left, staying level."
        case .drag:return speeds && !held ? "Clicked too early. Rest lightly and wait for the left arrow first." : "Press down until it clicks. Keep pressing as you move left."
        case .scroll:return "Start with one finger. Add another and scroll both together."
        case .palm:return "Hold your fingertip still while resting the side of your palm."
        default:return quick ? "Flick about 2 cm in the indicated direction, then lift." : "Wait for the arrow. Slide vertically a little farther."
        }
    }
    var title:String {
        switch stage {
        case .wait:return "Lift all fingers"
        case .position:return "Move the pointer to the center"
        case .done:return "Test complete"
        case .lift:return "Lift your hand now"
        case .place,.acting:
            if probeMove {return prompt.title}
            switch task {
            case .tap:return "Tap the right edge once"
            case .rest:return "Rest one finger on the edge"
            case .nudge:return "Move the pointer up immediately"
            case .sideways:return (comparison || probe) && !held ? "Wait for the left arrow":"Slide left from the edge"
            case .drag:
                if speeds && !held {return pressed ? "Lift and retry":"Rest first · don’t press yet"}
                return "Click and drag left"
            case .scroll:return stage == .place ? "Start with one finger":"Add a finger and scroll"
            case .palm:return stage == .place ? "Start with one finger":"Rest your palm beside it"
            case .up,.down:
                if quick {return "Flick \(task.rawValue.uppercased()) at your own pace"}
                if !comparison && speeds && stage == .acting && edge.state == .cancelled {return "Lift and try again"}
                return (held || (comparison && stage == .acting && edge.state == .cancelled)) ? "Slide \(task.rawValue.uppercased()) now":"Hold still for the arrow"
            }
        }
    }
    var hint:String {
        switch stage {
        case .wait:return note
        case .position:return "Use the middle of the trackpad to move the on-screen pointer over the middle of the diagram. Then lift. No click."
        case .lift:return "Release any pressure and lift every finger. The next step starts automatically."
        case .done:return "Capture is off. The report is saved on this Mac."
        case .place,.acting:
            if probeMove {return prompt.hint}
            let start="Start at the white ring on the physical right edge. "
            switch task {
            case .tap:return start+"Touch lightly and lift right away. No hard press."
            case .rest:return start+"Stay still for one second without pressing. Wait for Lift."
            case .nudge:return start+"Without pausing, move one finger straight up about 1–2 cm as if pointing. Lift even if the pointer stays still."
            case .sideways:return start+"Move about 3 cm toward the center without pressing."
            case .drag:
                if speeds && !held {return pressed ? "Release. Rest gently until the left arrow appears before pressing." : start+"Keep still. Wait for the left arrow before you click."}
                return start+"Press until it clicks, keep pressing and drag left about 2 cm. Release and lift."
            case .scroll:return stage == .place ? start+"Keep one fingertip down until the prompt changes." : "Put a second finger just to the left. Slide both up together, then lift."
            case .palm:return stage == .place ? start+"Keep one fingertip down until the prompt changes." : "Keep your finger still. Rest the side of your palm on the pad for one second, then lift both. Some palms are ignored."
            case .up,.down:
                if quick {return start+"Pause briefly as you naturally would, then flick \(task.rawValue) 2–3 cm and lift. No cue to wait for."}
                if comparison && (held || (stage == .acting && edge.state == .cancelled)) {return "Slide \(task.rawValue) about 2 cm along the strip, then lift. Keep going even if the pointer moves."}
                if speeds && edge.state == .cancelled && stage == .acting {return "Use one light fingertip. Stay in the strip and wait for the arrow."}
                if fastOnly && held {return "One quick flick straight along the strip, then lift. Think of flicking a page. Only go as fast as feels comfortable."}
                if speeds && held {
                    switch paceName {
                    case "slow":return "Glide 2 cm very slowly as you count one, two. Lift as soon as the prompt changes."
                    case "medium":return "Move about 2 cm in half a second at an easy pace. Stay in the strip, then lift."
                    default:return "Flick straight along the edge as quickly as comfortable. Cover 2–3 cm in one flick and lift right away."
                    }
                }
                if fastOnly {return start+"Rest until the arrow appears. Get ready for one quick flick."}
                if speeds {return start+"Wait for the arrow. Move once in its direction and lift without reversing."}
                return held ? "Slide vertically about 1 cm and lift. Watch whether the pointer stays still." : start+"Hold lightly without pressing."
            }
        }
    }
}
