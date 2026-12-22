import Foundation

@main enum EverydayTest {
    static func main() {
        var data=Everyday(),t=0.0,seq=0
        func frame(_ x:Double=0.5,_ y:Double=0.5,count:Int=1,phase:Int=4,button:Bool=false,pid:Int32=41) {
            seq+=1;t+=0.02
            let sample=Sample("F \(seq) \(t) \(count) 1 \(phase) \(x) \(y)")!
            data.observe(sample,elapsed:t,foreground:pid,background:true,button:button)
        }
        func lift(){frame(count:0,phase:0)}
        func hold(){frame(0.93,phase:3);for _ in 0...8 {frame(0.93)}}
        lift()
        frame(0.4,phase:3);frame(0.94);frame(0.95,0.7);lift()
        frame(count:2);frame(count:2);frame();frame(count:2);lift()
        precondition(data.episodes==2 && data.multi==1 && data.crossings==1)
        hold();frame(0.94,0.68,button:true);lift()
        hold();frame(0.94,0.65,pid:45);lift()
        hold();data.interrupt(staleFrame:true);frame(0.94,0.35);lift()
        hold();t+=0.15;frame(0.94,0.65);lift()
        precondition(data.edge.slides==0 && data.stale==1 && data.buttons==1 && data.focusChanges==1)
        print("PASS crossings, one episode through multi-touch transitions, button, focus, stale frame and gap")
        hold();frame(0.94,0.58);frame(0.94,0.3);lift()
        hold();frame(0.94,0.4);lift()
        precondition(data.edge.up==1 && data.edge.down==1 && data.holds==6 && data.backgroundSlides==2)
        print("PASS would-be activations counted once per stroke in both directions")
        data=Everyday()
        for minute in 0...5 {
            t=Double(minute*60)
            for _ in 0..<20 {frame(phase:3);frame();lift()}
            for _ in 0..<2 {frame(count:2);lift()}
        }
        precondition(data.enoughUse && !data.coverage && data.activeMinutes==6)
        frame(0.94,phase:3);lift()
        precondition(data.coverage && data.edge.slides==0 && data.episodes==133)
        t=600;hold();frame(0.94,0.63);lift()
        precondition(data.episodes==133 && data.edge.slides==0)
        precondition(JSONSerialization.isValidJSONObject(data.counts))
        print("PASS idle and no-edge samples stay limited, representative coverage and cutoff")
    }
}
