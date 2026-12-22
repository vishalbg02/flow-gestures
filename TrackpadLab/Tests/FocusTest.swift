import AppKit
@main enum FocusTest {
    static func main() {
        precondition(!FocusCheck.confirmed(labActive:true,target:10,current:10,own:11))
        precondition(!FocusCheck.confirmed(labActive:false,target:nil,current:nil,own:11))
        precondition(!FocusCheck.confirmed(labActive:false,target:10,current:12,own:11))
        precondition(!FocusCheck.confirmed(labActive:false,target:11,current:11,own:11))
        precondition(FocusCheck.confirmed(labActive:false,target:10,current:10,own:11))
        print("PASS target mismatch, no target, foreground, self PID and verified background")
        guard CommandLine.arguments.contains("--live") else {return}
        let app=NSApplication.shared
        app.setActivationPolicy(.regular)
        let window=NSWindow(contentRect:NSRect(x:0,y:0,width:240,height:50), styleMask:[.titled],backing:.buffered,defer:false)
        window.title="FLOW • Checking Finder focus"
        window.center();window.level = .floating
        DispatchQueue.main.async {
            window.makeKeyAndOrderFront(nil)
            app.activate()
            DispatchQueue.main.asyncAfter(deadline:.now()+0.7) {
                let started=app.isActive
                let finder=FocusCheck.finder
                let requested=FocusCheck.transfer(to:finder)
                DispatchQueue.main.asyncAfter(deadline:.now()+0.8) {
                    print("test app active before transfer:",started,"requested:",requested,"Finder verified:",FocusCheck.verified(finder))
                    exit(started && FocusCheck.verified(finder) ? 0:1)
                }
            }
        }
        app.run()
    }
}
