import Foundation

/// Pair pointing and sliding at the same requested distances in both directions.
struct ProbePrompt {
    let task:Stress.Task
    let style:String
    let sign:Int
    let length:Int
    init(_ task:Stress.Task,_ style:String="control",_ sign:Int=0,_ length:Int=0) {
        self.task=task;self.style=style;self.sign=sign;self.length=length
    }
    var direction:String {sign>0 ? "up":sign<0 ? "down":"none"}
    var distance:String {length==1 ? "1 cm":"2–3 cm"}
    var metadata:[String:Any] {
        ["style":style,"requestedDirection":direction,"length":length==0 ? "none":length==1 ? "short":"long"]
    }
    var title:String {
        let action=task == .nudge ? "Point":style=="quick" || style=="instant" ? "Flick":"Slide"
        return "\(action) \(direction.uppercased()) · \(distance)"
    }
    var hint:String {
        switch style {
        case "point":return "Use the right edge to move the cursor normally. Start at the ring, move \(direction) \(distance), then lift. No click."
        case "pause":return "Rest lightly at the ring for a moment, then move the cursor \(direction) \(distance). Lift without clicking."
        case "slide":return "Make an edge gesture. Rest briefly at the ring, slide \(direction) \(distance) along the strip and lift. The cursor moves freely."
        case "instant":return "Start moving as your fingertip lands on the ring. Flick \(direction) without pausing, then lift. No cue."
        default:return "Touch the ring, pause for just a split second, then flick \(direction) and lift. Aim for 80–150 ms before moving. No cue."
        }
    }
    static let schedule:[ProbePrompt] = {
        var items=[ProbePrompt(.rest),ProbePrompt(.tap),ProbePrompt(.sideways),
                   ProbePrompt(.drag),ProbePrompt(.scroll),ProbePrompt(.palm)]
        for mode in ["point","pause"] {
            for (sign,length) in [(1,1),(-1,2),(1,2),(-1,1)] {
                let point=ProbePrompt(.nudge,mode,sign,length)
                let slide=ProbePrompt(sign==1 ? .up:.down,"slide",sign,length)
                items += mode=="point" ? [point,slide]:[slide,point]
            }
        }
        for i in 0..<8 {
            let up=i%2==0
            items.append(ProbePrompt(up ? .up:.down,i<2 ? "instant":"quick",up ? 1:-1,2))
        }
        return items
    }()
    static let tasks=schedule.map{$0.task}
}

/// Same samples and block flags. Vary entry only, keep the 12% tracking corridor.
struct ProbeGrid {
    static let widths=[4,8,12]
    static let travels=[65,120,200] // thousandths of physical height
    static let baseline="12-65-150"
    struct Candidate {
        let key:String
        var edge=Edge()
        var recognized:Int?
        init(_ width:Int,_ travel:Int,_ ms:Int) {
            key="\(width)-\(travel)-\(ms)"
            edge.width=0.12;edge.entryWidth=Double(width)/100
            edge.requireHold=true;edge.directionAware=true;edge.holdMS=ms
            edge.minimumTravel=Double(travel)/1000
            edge.prepareForGuide()
        }
    }
    private var candidates=[Candidate]()
    private var band=0
    private(set) var onset:Int?
    mutating func begin(_ start:Sample) {
        band=Self.widths.first{start.x>=1-Double($0)/100} ?? 0
        onset=nil
        candidates.removeAll(keepingCapacity:true)
        for width in Self.widths {
            for travel in Self.travels {
                for ms in Stress.holds {candidates.append(Candidate(width,travel,ms))}
            }
        }
    }
    mutating func consume(_ f:Sample,from start:Sample,blocked:Bool) {
        let elapsed=Int((f.time-start.time)*1000)
        if onset==nil && f.down && abs(f.y-start.y)>0.025 {onset=elapsed}
        for i in candidates.indices {
            candidates[i].edge.receive(f,blocked:blocked)
            if candidates[i].recognized==nil && candidates[i].edge.slides>0 {
                candidates[i].recognized=elapsed
            }
        }
    }
    func save(into row:inout [String:Any]) {
        row["startBandPercent"]=band
        if let onset=onset {row["onsetMS"]=onset}
        var scores=[String:String](),times=[String:Int]()
        for c in candidates {
            scores[c.key]=c.edge.up>0 ? "up":c.edge.down>0 ? "down":"none"
            if let t=c.recognized {times[c.key]=t}
        }
        row["grid"]=scores;row["timesMS"]=times
    }
}
