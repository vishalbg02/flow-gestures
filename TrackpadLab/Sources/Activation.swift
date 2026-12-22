import Foundation

/// Each recognizer receives the same physical sequence without prompt labels.
struct ActivationDetector {
    static let methods=["single","tap","hold"]
    static let limits:[String:Int]=["singleMS":150,"holdMS":500,"tapMinMS":25,"tapMaxMS":250,
        "gapMinMS":35,"gapMaxMS":500,"tapMovePermille":35,"nearXPermille":60,"nearYPermille":100]
    private static func rule(_ key:String)->Double {Double(limits[key]!)/1000}
    private var first:Sample?, recentTap:(Sample,Double)?
    private var edges=[Edge]()
    private var clean=false, maxMotion=0.0
    private(set) var scores=["single":"none","tap":"none","hold":"none"]
    private(set) var times=[String:Int]()
    private(set) var tapEligible=false, linked=false
    private(set) var gapMS:Int?
    private(set) var holdReady=false
    private(set) var holdAtMS:Int?
    private var epoch:Double?
    mutating func begin(_ f:Sample) {
        if epoch==nil {epoch=f.time}
        first=f;clean=true;maxMotion=0;holdReady=false
        linked=false
        if let (tap,end)=recentTap {
            let dt=f.time-end
            gapMS=Int(dt*1000)
            linked=dt>=Self.rule("gapMinMS") && dt<=Self.rule("gapMaxMS") &&
                abs(f.x-tap.x)<=Self.rule("nearXPermille") && abs(f.y-tap.y)<=Self.rule("nearYPermille")
        }
        recentTap=nil
        edges=Self.methods.map { name in
            var e=Edge()
            e.width=0.12;e.directionAware=true;e.requireHold=name != "tap"
            e.holdMS=Self.limits[name+"MS"] ?? 0
            e.prepareForGuide()
            return e
        }
    }
    mutating func receive(_ f:Sample,blocked:Bool,released:Bool) {
        guard let start=first,let t=epoch else {return}
        if blocked || f.count>1 || (f.down && f.id != start.id) {clean=false}
        if f.down {maxMotion=max(maxMotion,hypot(f.x-start.x,f.y-start.y))}
        for (i,name) in Self.methods.enumerated() {
            if name=="tap" && !linked {continue}
            edges[i].receive(f,blocked:!clean)
            if edges[i].slides>0 && scores[name]=="none" {
                scores[name]=edges[i].up>0 ? "up":"down"
                times[name]=Int((f.time-t)*1000)
            }
        }
        holdReady=edges[2].armed && edges[2].held && clean
        if holdReady && holdAtMS==nil {holdAtMS=Int((f.time-t)*1000)}
        if released {
            let age=f.time-start.time
            if clean && age>=Self.rule("tapMinMS") && age<=Self.rule("tapMaxMS") &&
                maxMotion<=Self.rule("tapMovePermille") && start.x>=0.88 && (0.1...0.9).contains(start.y) {
                recentTap=(start,f.time)
                if start.time==t {tapEligible=true}
            }
            first=nil
        }
    }
}

struct ActivationPrompt {
    let action:String, sign:Int, pace:String
    init(_ action:String,_ sign:Int=0,_ pace:String="ordinary") {
        self.action=action;self.sign=sign;self.pace=pace
    }
    var positive:Bool {ActivationDetector.methods.contains(action)}
    var pair:Bool {["tap","double","tapPoint","tapLeft"].contains(action)}
    var needsCenter:Bool {pair || ["touch","drag","scroll"].contains(action)}
    var direction:String {sign==1 ? "up":sign == -1 ? "down":"none"}
    var distance:String {pace=="short" ? "1 cm":"2–3 cm"}
    static let plan:[ActivationPrompt] = {
        var p=["rest","touch","left","drag","scroll","palm","double","tapLeft"].map{ActivationPrompt($0)}
        for type in ["point","pause","tapPoint"] {for sign in [1,-1] {p.append(ActivationPrompt(type,sign))}}
        for (i,speed) in ["short","long","fast"].enumerated() {
            for j in 0..<3 {
                let method=ActivationDetector.methods[(i+j)%3]
                for sign in [1,-1] {p.append(ActivationPrompt(method,sign,speed))}
            }
        }
        return p
    }()
}

struct ActivationTrial {
    enum Stage {case wait,position,place,acting,again,lift,done}
    private(set) var stage=Stage.wait
    private(set) var index=0, retries=0, misplaced=0, skips=0, stale=0, gaps=0, frames=0
    private(set) var records=[[String:Any]]()
    private(set) var point:Sample?
    private(set) var note="Lift all fingers and wait for the ring."
    private(set) var detector=ActivationDetector()
    private var palm=PalmGuard()
    private var origin:Sample?, last:Double?, deadline=0.0, firstMS:Int?
    private var occupied=false, multi=false, pressed=false, dragged=false, scrolled=false
    private var age=0.0, dx=0.0, dy=0.0
    private var motionMS:Int?
    var done:Bool {index>=ActivationPrompt.plan.count}
    var prompt:ActivationPrompt {ActivationPrompt.plan[min(index,ActivationPrompt.plan.count-1)]}
    var second:Bool {firstMS != nil}
    var needsTap:Bool {prompt.pair && !second}
    var ready:Bool {stage == .acting && detector.holdReady}
    var observed:[[String:Any]] {records.filter{$0["outcome"] as? String=="observed"}}
    func tally(_ method:String,positive:Bool)->(Int,Int) {
        let rows=observed.filter{positive ? $0["task"] as? String==method : $0["positive"] as? Bool==false}
        let n=rows.filter { r in
            let score=(r["scores"] as? [String:String])?[method]
            return positive ? score==r["requestedDirection"] as? String : score != "none"
        }.count
        return (n,rows.count)
    }
    var summary:[String:Any] {
        ["steps":index,"planned":ActivationPrompt.plan.count,"attempts":records,"retries":retries,
         "misplaced":misplaced,"skippedOrUnconfirmed":skips,"frames":frames,"contactGaps":gaps,
         "staleFrames":stale,"rules":ActivationDetector.limits,"slideTravel":VerticalIntent.commit]
    }
    mutating func localEvent(drag:Bool=false,scroll:Bool=false,button:Bool=false) {
        guard origin != nil else {return}
        dragged = dragged || drag;scrolled = scrolled || scroll;pressed = pressed || button || drag
    }
    private mutating func clearStroke() {
        origin=nil;last=nil;dx=0;dy=0;age=0;motionMS=nil
        multi=false;pressed=false;dragged=false;scrolled=false
    }
    private mutating func reset(_ t:Double,_ message:String) {
        clearStroke();firstMS=nil;point=nil;detector=ActivationDetector()
        note=message;stage=done ? .done:.wait;deadline=t+1.1
    }
    private mutating func record(_ outcome:String,_ reason:String="") {
        var row:[String:Any]=["step":index+1,"task":prompt.action,"pace":prompt.pace,
            "requestedDirection":prompt.direction,"positive":prompt.positive,"outcome":outcome,
            "reason":reason,"scores":detector.scores,"timesMS":detector.times,
            "tapEligible":detector.tapEligible,"linked":detector.linked,
            "durationMS":Int(age*1000),"verticalPercent":Int(dy*100),"horizontalPercent":Int(dx*100),
            "multiple":multi,"pressed":pressed,"dragEvent":dragged,"scrollEvent":scrolled,"palmVeto":palm.veto]
        if let value=firstMS {row["firstTapMS"]=value}
        if let value=detector.gapMS {row["gapMS"]=value}
        if let value=detector.holdAtMS {row["holdAtMS"]=value}
        if let value=motionMS {row["motionMS"]=value}
        records.append(row)
    }
    mutating func interrupt(_ t:Double,_ reason:String,old:Bool=false) {
        guard !done else {return}
        if old {stale+=1}
        if origin != nil || second {record("retry",reason);retries+=1}
        reset(t,reason)
    }
    mutating func skip(_ t:Double) {
        guard !done else {return}
        interrupt(t,"Interrupted")
        record("skipped");skips+=1;index+=1;reset(t,"Skipped. Lift for the next action.")
    }
    mutating func tick(_ t:Double,active:Bool,inside:Bool) {
        guard !done else {return}
        if !active {
            if stage != .wait {interrupt(t,"Return to the lab and lift all fingers.")}
            return
        }
        if stage == .again && t>deadline {interrupt(t,"The second touch was late. Try the whole pair again.");return}
        if stage == .place && prompt.needsCenter && !inside && !occupied {stage = .position}
        if stage == .position && inside && !occupied {reset(t,"Pointer ready. Lift and wait for the ring.");deadline=t+0.45}
        if stage == .wait && t>=deadline && !occupied {stage=prompt.needsCenter && !inside ? .position:.place}
    }
    mutating func consume(_ f:Sample,active:Bool,inside:Bool,button:Bool) {
        guard !done else {return}
        frames+=1
        let t=f.time
        let released=f.count==0 || (f.count==1 && (f.phase==0 || f.phase>=5))
        if released {occupied=false;point=nil}
        if f.down || f.count>1 {occupied=true;point=f.down ? f:nil}
        if !active {
            if stage != .wait {interrupt(t,"Return to the lab and lift all fingers.")}
            return
        }
        if stage == .wait || stage == .position {
            if occupied {deadline=max(deadline,t+0.45)}
            return
        }
        if stage == .place || stage == .again {
            guard f.down || f.count>1 else {return}
            if stage == .again && t>deadline {interrupt(t,"Try both touches closer together.");return}
            if prompt.needsCenter && !inside {
                if second {interrupt(t,"Keep the pointer over the diagram for both touches.")}
                else {stage = .position}
                return
            }
            guard f.down,f.x>=0.88,(0.1...0.9).contains(f.y) else {
                if !second {misplaced+=1;retries+=1}
                interrupt(t,"Start with one finger near the middle of the right edge.")
                return
            }
            clearStroke();origin=f;stage = .acting;palm.begin();detector.begin(f)
        }
        guard let start=origin else {return}
        if let prev=last,t-prev>0.1 || t<prev {gaps+=1;interrupt(t,"Signal gap. Lift and repeat.");return}
        if f.down && !multi && start.id != f.id {interrupt(t,"Contact changed. Lift and repeat.");return}
        last=t;age=t-start.time
        pressed = pressed || button;multi = multi || f.count>1
        palm.receive(f,age:age,button:pressed)
        detector.receive(f,blocked:pressed || dragged || scrolled || palm.veto,released:released)
        if f.down && !multi {
            dx=max(dx,abs(f.x-start.x))
            if abs(f.y-start.y)>abs(dy) {dy=f.y-start.y}
            if motionMS==nil && abs(dy)>0.025 {motionMS=Int(age*1000)}
        }
        if !released {
            if !needsTap && qualifies && !["touch","double"].contains(prompt.action) {stage = .lift}
            return
        }
        if needsTap {
            guard age<=0.55 && dx<0.05 && abs(dy)<0.05 && !multi && !dragged && !scrolled else {
                interrupt(t,"Tap lightly and lift first. Then touch again for the second action.");return
            }
            firstMS=Int(age*1000);clearStroke();stage = .again;deadline=t+1.25;return
        }
        if qualifies {
            record("observed");index+=1;reset(t,"Saved. Wait for the next action.")
        } else if prompt.action=="palm" && age>=0.8 && !multi {
            record("unconfirmed");skips+=1;index+=1;reset(t,"No extra contact detected. Saved as unclear.")
        } else {
            interrupt(t,prompt.sign != 0 ? "Move farther \(prompt.direction) with one light finger. Repeat the full action." : "Try again. Follow the whole prompt, then lift.")
        }
    }
    private var qualifies:Bool {
        switch prompt.action {
        case "rest":return age>=1 && dx<0.08 && abs(dy)<0.08 && !pressed && !multi
        case "touch","double":return age<=0.45 && dx<0.05 && abs(dy)<0.05 && !multi
        case "left","tapLeft":return dx>=0.13 && dx>abs(dy) && !pressed && !multi
        case "drag":return dragged && dx>=0.06 && !multi
        case "scroll":return scrolled && multi
        case "palm":return multi && age>=0.55
        default:
            let travel=Double(prompt.sign)*dy
            return travel >= (prompt.pace=="short" ? 0.09:0.16) && travel>dx && !multi && !pressed && !scrolled
        }
    }
}
