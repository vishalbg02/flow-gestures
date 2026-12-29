import Foundation
import ServiceManagement

/// Opens FLOW at login. macOS keeps the window closed for a login launch, so
/// only the menu bar item appears. The user can always overrule this in
/// System Settings, and FLOW never turns it back on after that.
@MainActor struct LoginItem {
    static let wantedKey = "login.wanted"
    static let stampKey = "login.registered"
    var status:() -> SMAppService.Status = { SMAppService.mainApp.status }
    var register:() throws -> Void = { try SMAppService.mainApp.register() }
    var unregister:() throws -> Void = { try SMAppService.mainApp.unregister() }
    var bundle = Bundle.main.bundleURL
    var build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? ""
    var preferences:UserDefaults = .standard

    var on:Bool { [.enabled,.requiresApproval].contains(status()) }
    /// Only an installed copy may add itself. A build folder can disappear.
    var installed:Bool {
        let path = bundle.resolvingSymlinksInPath().path
        return bundle.pathExtension == "app" && (path.hasPrefix("/Applications/") ||
            path.hasPrefix(NSHomeDirectory() + "/Applications/") || SourceMaintenance(bundle:bundle).homebrew)
    }
    /// Ask once, when gestures are first turned on.
    var undecided:Bool { installed && !on && preferences.object(forKey:Self.wantedKey) == nil }
    /// One registration belongs to one build in one place.
    private var stamp:String { bundle.resolvingSymlinksInPath().path + "#" + build }

    func set(_ enabled:Bool) throws {
        if enabled {
            // An app that was never registered can report notFound as well.
            if status() == .notRegistered || status() == .notFound { try register() }
            preferences.set(true,forKey:Self.wantedKey)
            preferences.set(stamp,forKey:Self.stampKey)
        } else {
            preferences.set(false,forKey:Self.wantedKey)
            if on { try unregister() }
        }
    }

    /// A new build or a moved app can lose its registration. Repair it once
    /// for each build. The same build missing again means the user removed it.
    func repair() {
        guard installed, preferences.bool(forKey:Self.wantedKey), preferences.string(forKey:Self.stampKey) != stamp else { return }
        if !on { try? register() }
        preferences.set(stamp,forKey:Self.stampKey)
    }
}
