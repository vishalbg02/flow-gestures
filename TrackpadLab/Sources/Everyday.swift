import Foundation

/// Shadow the guarded right-edge detector. Never request a pointer or audio action.
/// Count an episode from first contact through full lift, even if the finger count changes.
struct Everyday {
    static let duration=600
    private(set) var edge=Edge()
    private(set) var frames=0, episodes=0, multi=0, buttons=0, crossings=0
    private(set) var holds=0, backgroundEpisodes=0, backgroundSlides=0
    private(set) var contactSeconds=0.0
    private(set) var stale=0, gaps=0, focusChanges=0
    private var occupied=false, countedMulti=false, pressed=false, outside=false
    private var previousTime:Double?
    private var firstProcess:Int32?
    private var minutes=Set<Int>()
    var activeMinutes:Int {minutes.count}
    var enoughUse:Bool {episodes>=100 && multi>=10 && activeMinutes>=6 && backgroundEpisodes>=50}
    var coverage:Bool {enoughUse && edge.starts>0}
    init() {
        edge.width=0.12;edge.requireHold=true
    }
    mutating func interrupt(staleFrame:Bool) {
        if staleFrame {stale+=1}
        if occupied {gaps+=1}
        previousTime=nil
        edge.cancel()
    }
    mutating func observe(_ f:Sample,elapsed:Double,foreground:Int32?,background:Bool,button:Bool) {
        guard elapsed>=0, elapsed<Double(Self.duration) else {return}
        frames+=1
        let present=f.down || f.count>1
        let lifted=f.count==0 || (f.count==1 && !f.down && (f.phase==0 || f.phase>=5))
        if present && !occupied {
            episodes+=1
            if background {backgroundEpisodes+=1}
            firstProcess=foreground
            occupied=true;countedMulti=false;pressed=false
            outside=f.down && f.x<1-edge.width
        }
        if present {
            minutes.insert(Int(elapsed)/60)
            if f.count>1 && !countedMulti {multi+=1;countedMulti=true}
            if button && !pressed {buttons+=1;pressed=true}
            if f.down && outside && f.x>=1-edge.width {crossings+=1;outside=false}
            if let previous=previousTime {
                let dt=f.time-previous
                if dt>=0 && dt<=0.1 {contactSeconds+=dt}
                else {interrupt(staleFrame:false)}
            }
            previousTime=f.time
        }
        let held=edge.armed && edge.held
        let before=edge.slides
        let changed=occupied && foreground != firstProcess
        if changed && edge.armed {focusChanges+=1}
        edge.receive(f,blocked:button || changed)
        if edge.held && edge.armed && !held {holds+=1}
        if edge.slides>before && background {backgroundSlides+=1}
        if lifted {occupied=false;previousTime=nil;firstProcess=nil}
    }
    var counts:[String:Any] {
        ["frames":frames,"episodes":episodes,"multipleContactEpisodes":multi,
         "backgroundEpisodes":backgroundEpisodes,"buttonEpisodes":buttons,
         "contactSeconds":contactSeconds,"minutesWithContact":activeMinutes,
         "enteredFromOutside":crossings,"edgeStarts":edge.starts,"holds":holds,
         "wouldActivate":edge.slides,"up":edge.up,"down":edge.down,
         "backgroundActivations":backgroundSlides,"staleFrames":stale,
         "contactGaps":gaps,"focusCancellations":focusChanges,
         "earlyMotion":edge.rushed,"multiStops":edge.multiStops,
         "zoneStops":edge.zoneStops,"shortStops":edge.shortStops,
         "coverageMet":coverage]
    }
}
