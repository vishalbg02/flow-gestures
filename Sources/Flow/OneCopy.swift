import AppKit

/// Two copies of FLOW would show two menu bar icons and answer every gesture
/// twice. The copy opened last stays, so opening an update replaces the old one.
struct OneCopy {
    struct Copy: Equatable {
        let pid: pid_t
        let opened: Date?
    }

    /// Copies opened before this one. The order is strict, so two copies that
    /// start together can never close each other.
    static func older(than own: Copy, among copies: [Copy]) -> [pid_t] {
        copies.filter { copy in
            guard copy.pid != own.pid else { return false }
            // A copy without a date is still starting, for either side of the comparison.
            let a = copy.opened ?? .distantFuture, b = own.opened ?? .distantFuture
            return a == b ? copy.pid < own.pid : a < b
        }.map(\.pid)
    }

    /// The older copy quits normally and saves its state first. Checks that
    /// start FLOW with a flag leave the user's copy alone.
    @MainActor static func replaceOlder(arguments: [String] = CommandLine.arguments) {
        guard let bundle = Bundle.main.bundleIdentifier, Bundle.main.bundleURL.pathExtension == "app",
              !arguments.dropFirst().contains(where:{ $0.hasPrefix("--") }) else { return }
        let running = NSRunningApplication.runningApplications(withBundleIdentifier:bundle)
        let me = NSRunningApplication.current
        let old = older(than:Copy(pid:me.processIdentifier,opened:me.launchDate),
                        among:running.map { Copy(pid:$0.processIdentifier,opened:$0.launchDate) })
        for app in running where old.contains(app.processIdentifier) { app.terminate() }
    }
}
