import Foundation

/// macOS renamed the permission for controlling other apps twice in version 27.
/// The old name now belongs to a list for assistive apps only.
package struct AccessPane: Equatable {
    package let name: String
    /// What to do after clicking Allow, in order.
    package let steps: [String]
    package var path: String { "System Settings › Privacy & Security › " + name }
    package var short: String { steps.joined(separator:" ") }

    package init(major: Int, minor: Int) {
        if (major,minor) >= (27,3) {
            name = "System & App Protection Override"
            steps = ["Click + and choose FLOW under Recently Requested.",
                     "Choose Override System Protections. Choosing single apps is not enough.",
                     "Click OK on each item, then Allow System & App Protection Override."]
        } else {
            name = major >= 27 ? "Device Control and Data Access":"Accessibility"
            steps = ["Turn FLOW on in the list."]
        }
    }
    package static let current: AccessPane = {
        let v = ProcessInfo.processInfo.operatingSystemVersion
        return AccessPane(major:v.majorVersion,minor:v.minorVersion)
    }()
}
