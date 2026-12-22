import Foundation
@main enum PointerTest {
    static func main() {
        var leading=LeadingMotion()
        precondition(leading.accept(dx:0,dy:0))
        precondition(leading.accept(dx:0,dy:1))
        precondition(!leading.accept(dx:3,dy:1) && !leading.accept(dx:0,dy:5))
        leading=LeadingMotion()
        precondition(!leading.accept(dx:1,dy:1) && leading.accept(dx:3,dy:6))
        print("PASS early vertical delta, zero delta guard, horizontal escape")
        var gate=MotionLease()
        func holds(_ t:Double,_ e:Double,match:Bool=true,button:Bool=false,focus:Bool=true)->Bool{
            gate.allows(time:t,eventTime:e,match:match,buttons:button,focused:focus)
        }
        precondition(!holds(1,1));gate.arm(time:1)
        precondition(holds(1.01,1.005))
        precondition(!holds(1.01,0.999) && !holds(1.08,1.08))
        precondition(!holds(1.01,1,match:false) && !holds(1.01,1,button:true) && !holds(1.01,1,focus:false))
        gate.clear();precondition(!holds(1.01,1.01))
        for i in 0...410 {gate.arm(time:1+Double(i)/100)}
        precondition(!holds(5.1,5.1))
        print("PASS movement lease, stale and queued samples, second device, buttons, focus, release and hard limit")
        print("Built-in ID lookup:",MotionSource() != nil ? "available":"unavailable")
    }
}
