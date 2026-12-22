import AppKit

struct FocusCheck {
    static func confirmed(labActive:Bool, target:pid_t?, current:pid_t?, own:pid_t) -> Bool {
        guard let target=target, target>0, target != own else {return false}
        return !labActive && current==target
    }

    static func request(_ name:String, completion:@escaping (NSRunningApplication?)->Void) {
        let identifiers=["Finder":"com.apple.finder","Safari":"com.apple.Safari","TextEdit":"com.apple.TextEdit"]
        guard let id=identifiers[name] else {completion(nil);return}
        if let target=NSRunningApplication.runningApplications(withBundleIdentifier:id).first {
            completion(target)
        } else if let url=NSWorkspace.shared.urlForApplication(withBundleIdentifier:id) {
            let config=NSWorkspace.OpenConfiguration()
            config.activates=true
            NSWorkspace.shared.openApplication(at:url,configuration:config) { app,_ in
                DispatchQueue.main.async {completion(app?.bundleIdentifier == id ? app:nil)}
            }
        } else {completion(nil)}
    }

    static var finder:NSRunningApplication? {
        NSRunningApplication.runningApplications(withBundleIdentifier:"com.apple.finder").first
    }
    @discardableResult static func transfer(to target:NSRunningApplication?) -> Bool {
        guard let target=target,!target.isTerminated else {return false}
        NSApp.yieldActivation(to:target)
        return target.activate(from:.current,options:[])
    }
    static func verified(_ target:NSRunningApplication?) -> Bool {
        guard let target=target,!target.isTerminated else {return false}
        return confirmed(labActive:NSApp.isActive,target:target.processIdentifier,
                         current:NSWorkspace.shared.frontmostApplication?.processIdentifier,
                         own:ProcessInfo.processInfo.processIdentifier)
    }
}
