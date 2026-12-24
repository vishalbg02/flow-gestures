import SwiftUI
import ServiceManagement
import Security
import UniformTypeIdentifiers

/// Path-based hints only. Update trust always comes from LocalUpdateCheck.
struct SourceMaintenance {
    let homebrew:Bool

    init(bundle:URL) {
        let path = bundle.resolvingSymlinksInPath().pathComponents
        homebrew = bundle.isFileURL && path.count >= 5 &&
            path.suffix(5).prefix(2).elementsEqual(["Cellar","flow-macos-source"]) &&
            path.suffix(2).elementsEqual(["libexec","FLOW.app"])
    }

    var update:String {
        if homebrew {
            return "Quit FLOW, then run brew upgrade flow-macos-source in Terminal. Reopen with flow-macos and review your gestures."
        }
        return "For a source build, review the new code and rebuild it with Scripts/build.sh. Quit FLOW before replacing the app. Keep your previous copy until the new one works."
    }

    var remove:String {
        let step = homebrew ? "run brew uninstall flow-macos-source in Terminal" : "move the app to Trash"
        return "Export your profiles first. Turn off Open at login, quit FLOW and " + step + ". Settings and practice reports stay on this Mac."
    }
}

struct PreferenceRow<Control:View>:View {
    let title:String
    var detail:String = ""
    @ViewBuilder var control:() -> Control

    var body:some View {
        HStack(spacing:18) {
            VStack(alignment:.leading,spacing:4) {
                Text(title).fontWeight(.medium)
                if !detail.isEmpty {
                    Text(detail).font(.callout).foregroundStyle(.secondary)
                }
            }.fixedSize(horizontal:false,vertical:true)
                .frame(maxWidth:.infinity,alignment:.leading)
                .accessibilityElement(children:.combine)
            control().fixedSize(horizontal:true,vertical:false)
        }.frame(minHeight:27)
    }
}

struct PreferenceSwitch:View {
    let title:String
    var detail:String = ""
    @Binding var value:Bool
    var disabled = false

    var body:some View {
        PreferenceRow(title:title,detail:detail) {
            Toggle(title,isOn:$value).labelsHidden().toggleStyle(.switch)
                .accessibilityLabel(title).accessibilityHint(detail)
                .help(detail.isEmpty ? title : detail)
                .disabled(disabled)
        }
    }
}

struct MaintenanceView: View {
    @EnvironmentObject var m: Workspace
    @Environment(\.scenePhase) private var phase
    @Environment(\.openWindow) private var openWindow
    @AppStorage("theme.mode") private var theme = FlowTheme.system.rawValue
    @AppStorage("menuOnly") private var menuOnly = false
    @State private var login = SMAppService.mainApp.status
    @State private var loginError = ""

    var body: some View {
        Card {
            Text("Appearance").font(.system(size:16,weight:.semibold)).accessibilityAddTraits(.isHeader)
            HStack(spacing:14) {
                ForEach(FlowTheme.allCases,id:\.self) { choice in
                    let current = (FlowTheme(rawValue:theme) ?? .system) == choice
                    Button { SetupCoordinator.apply(choice,to:m) } label: {
                        AppearanceChoice(choice:choice,selected:current)
                    }.buttonStyle(.plain)
                        .accessibilityLabel(choice.rawValue + " appearance")
                        .help(choice == .system ? "Follow your Mac’s appearance." : "Keep FLOW in " + choice.rawValue.lowercased() + " mode.")
                        .accessibilityAddTraits(current ? .isSelected:[])
                }
            }
            Divider()
            PreferenceSwitch(title:"Reduce motion",detail:"Use fewer animations. FLOW also follows Reduce Motion in macOS.",value:$m.reduce)
        }
        Card {
            Text("Startup").font(.system(size:16,weight:.semibold)).accessibilityAddTraits(.isHeader)
            PreferenceSwitch(title:"Menu bar only",detail:"Hide the Dock icon and open FLOW from the menu bar. Quit stops gestures even in this mode.",value:Binding(
                get:{ menuOnly },set:setMenuOnly
            ))
            Divider()
            if login == .notFound {
                PreferenceRow(title:"Open at login",detail:"Add FLOW to Login Items in System Settings.") {
                    Button("Login Items…") { SMAppService.openSystemSettingsLoginItems() }
                        .help("Open System Settings to add FLOW to your Login Items.")
                }
            } else {
                PreferenceSwitch(title:"Open at login",detail:"Start FLOW automatically when you sign in to your Mac.",value:Binding(
                    get:{ login == .enabled || login == .requiresApproval },set:setLogin
                ))
                if login == .requiresApproval {
                    PreferenceRow(title:"Allow FLOW in Login Items to finish setup.") {
                        Button("Login Items…") { SMAppService.openSystemSettingsLoginItems() }
                            .help("Open System Settings to allow FLOW to start when you sign in.")
                    }
                }
            }
            if !loginError.isEmpty {
                Text(loginError).foregroundStyle(.orange).fixedSize(horizontal:false,vertical:true)
            }
        }.onChange(of:phase) { _,_ in login = SMAppService.mainApp.status }
        Card {
            PreferenceRow(title:"Help & Feedback",detail:"Read quick answers, report a problem or suggest a feature.") {
                Button("Open help",systemImage:"questionmark.circle") { m.openSupport(using:openWindow) }
                    .disabled(!m.canOpenSupport)
                    .help("Open FLOW’s offline guide and GitHub feedback links.")
            }
        }
        if let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String {
            HStack(spacing:7) {
                Image(nsImage:Brand.icon).resizable().scaledToFit().frame(width:22,height:22).accessibilityHidden(true)
                Text("FLOW \(version)").font(.callout).foregroundStyle(.secondary)
            }.frame(maxWidth:.infinity,alignment:.leading).padding(.horizontal,4)
        }
    }

    private func setMenuOnly(_ enabled: Bool) {
        let policy: NSApplication.ActivationPolicy = enabled ? .accessory : .regular
        guard NSApp.activationPolicy() == policy || NSApp.setActivationPolicy(policy) || NSApp.activationPolicy() == policy else {
            m.issue = "Unable to change Dock visibility. Try restarting FLOW."
            return
        }
        menuOnly = enabled
        NSApp.activate()
    }

    private func setLogin(_ enabled: Bool) {
        let service = SMAppService.mainApp
        loginError = ""
        defer { login = service.status }
        do {
            if enabled {
                if service.status == .notRegistered { try service.register() }
            } else if service.status == .enabled || service.status == .requiresApproval {
                try service.unregister()
            }
        } catch {
            loginError = "Could not change Open at login. \(error.localizedDescription)"
        }
    }
}

enum LocalUpdateCheck {
    struct Identity {
        let identifier: String
        let build: String
        let team: String?
    }

    enum Outcome: Equatable {
        case invalid, missingFile, wrongApp, noPublisher, differentPublisher, badVersion, current, older, newer(String)
        case unconfirmed, verified(String)

        var message: String {
            switch self {
            case .missingFile: return "The selected app is missing or inaccessible. Reconnect its drive or choose the file again."
            case .invalid: return "Could not verify the file or signature. Keep your installed copy."
            case .wrongApp: return "The selected app does not match FLOW."
            case .noPublisher: return "This installation has no Developer ID publisher to match. Update unverified."
            case .differentPublisher: return "Publisher mismatch. Keep your installed copy."
            case .badVersion: return "Could not compare these build numbers."
            case .current: return "Same build and publisher as this copy."
            case .older: return "This is an older build. Keep your installed copy."
            case .newer(let build): return "Build \(build) is newer. Notarization has not been checked."
            case .unconfirmed: return "macOS could not confirm trust and notarization locally. Keep your installed copy and ask the publisher for an app with a stapled notarization ticket."
            case .verified(let build): return "Build \(build) passed local Developer ID and notarization checks. Nothing was installed."
            }
        }
    }

    static func version(_ string: String) -> [Int]? {
        let fields = string.split(separator:".",omittingEmptySubsequences:false)
        guard (1...3).contains(fields.count) else { return nil }
        var values = [0,0,0]
        for (index,field) in fields.enumerated() {
            guard field.utf8.allSatisfy({ (48...57).contains($0) }), let number = Int(field) else { return nil }
            values[index] = number
        }
        return values
    }

    static func compare(_ installed: Identity, _ candidate: Identity) -> Outcome {
        guard candidate.identifier == installed.identifier else { return .wrongApp }
        guard let expected = installed.team else { return .noPublisher }
        guard expected == candidate.team else { return .differentPublisher }
        guard let old = version(installed.build), let new = version(candidate.build) else { return .badVersion }
        if new == old { return .current }
        return new.lexicographicallyPrecedes(old) ? .older : .newer(candidate.build)
    }

    static func isLocal(_ url: URL) -> Bool {
        guard url.isFileURL, url.host == nil || url.host == "", url.pathExtension == "app",
              url.standardizedFileURL.path == url.resolvingSymlinksInPath().path,
              let flags = try? url.resourceValues(forKeys:[.volumeIsLocalKey,.isUbiquitousItemKey,.isDirectoryKey])
        else { return false }
        return flags.volumeIsLocal == true && flags.isUbiquitousItem != true && flags.isDirectory == true
    }

    // Verify the actual code, including nested helpers. A team string in a plist
    // or a matching display name alone must never qualify an update.
    private struct Inspection {
        let identity: Identity
        let confirm: () -> Bool
    }

    static let checkFlags = SecCSFlags(rawValue:kSecCSCheckAllArchitectures | kSecCSCheckNestedCode | kSecCSStrictValidate | kSecCSRestrictSymlinks).union(.noNetworkAccess)

    static func notarizedRequirement(_ publisher: String) -> SecRequirement? {
        var requirement: SecRequirement?
        let policy = publisher + " and notarized"
        guard SecRequirementCreateWithString(policy as CFString,SecCSFlags(rawValue:0),&requirement) == errSecSuccess else { return nil }
        return requirement
    }

    private static func inspect(_ url: URL) -> Inspection? {
        var staticCode: SecStaticCode?
        let none = SecCSFlags(rawValue:0)
        let flags = checkFlags
        guard SecStaticCodeCreateWithPath(url as CFURL,none,&staticCode) == errSecSuccess, let code = staticCode,
              SecStaticCodeCheckValidity(code,flags,nil) == errSecSuccess else { return nil }

        var info: CFDictionary?
        guard SecCodeCopySigningInformation(code,SecCSFlags(rawValue:kSecCSSigningInformation),&info) == errSecSuccess,
              let details = info as? [String:Any],
              let plist = details[kSecCodeInfoPList as String] as? [String:Any],
              let identifier = plist["CFBundleIdentifier"] as? String,
              identifier == details[kSecCodeInfoIdentifier as String] as? String,
              let build = plist["CFBundleVersion"] as? String else { return nil }
        let unsignedPublisher = Inspection(identity:Identity(identifier:identifier,build:build,team:nil),confirm:{ false })
        let team = details[kSecCodeInfoTeamIdentifier as String] as? String
        var requirement: SecRequirement?
        let developerID = "anchor apple generic and certificate 1[field.1.2.840.113635.100.6.2.6] exists and certificate leaf[field.1.2.840.113635.100.6.1.13] exists"
        guard let team, team.count == 10, team.utf8.allSatisfy({ (48...57).contains($0) || (65...90).contains($0) }) else {
            return unsignedPublisher
        }
        let publisher = developerID + " and certificate leaf[subject.OU] = \"\(team)\""
        guard SecRequirementCreateWithString(publisher as CFString,none,&requirement) == errSecSuccess,
              let requirement, SecStaticCodeCheckValidity(code,flags,requirement) == errSecSuccess else {
            return unsignedPublisher
        }
        // Retain the inspected static code for the final requirement. Never open
        // a second file by path to decide trust for the first one's metadata.
        return Inspection(identity:Identity(identifier:identifier,build:build,team:team)) {
            guard let policy = notarizedRequirement(publisher) else { return false }
            return SecStaticCodeCheckValidity(code,flags.union(.checkTrustedAnchors),policy) == errSecSuccess
        }
    }

    static func verify(_ url: URL, installed: URL) -> Outcome {
        guard url.isFileURL, url.host == nil || url.host == "", url.pathExtension == "app" else { return .invalid }
        guard FileManager.default.fileExists(atPath:url.path) else { return .missingFile }
        guard isLocal(url), let current = inspect(installed), let candidate = inspect(url) else { return .invalid }
        return assess(current.identity,candidate.identity,confirm:candidate.confirm)
    }

    static func assess(_ installed: Identity, _ candidate: Identity, confirm: () -> Bool) -> Outcome {
        let result = compare(installed,candidate)
        guard case .newer(let build) = result else { return result }
        return confirm() ? .verified(build) : .unconfirmed
    }

    @MainActor static func checkOnLaunch(_ m: Workspace) {
        let settings = UserDefaults.standard
        guard settings.bool(forKey:"update.checkOnLaunch"), let path = settings.string(forKey:"update.path"), !path.isEmpty else { return }
        Task {
            if let result = await run(path,automatic:true), case .verified = result, m.notice.isEmpty { m.notice = result.message }
        }
    }

    // Recheck the same selection after verification in case the user forgot
    // the file or disabled launch checks while validation was in progress.
    static func canCheck(_ path: String, selected: String?, automatic: Bool, optedIn: Bool) -> Bool {
        !path.isEmpty && path == selected && (!automatic || optedIn)
    }

    @MainActor private static var mostRecent: UUID?

    @discardableResult @MainActor static func run(_ path: String, automatic: Bool = false) async -> Outcome? {
        let settings = UserDefaults.standard
        func selected() -> Bool {
            canCheck(path,selected:settings.string(forKey:"update.path"),automatic:automatic,
                     optedIn:settings.bool(forKey:"update.checkOnLaunch"))
        }
        guard selected() else { return nil }
        let request = UUID()
        mostRecent = request
        let installed = Bundle.main.bundleURL
        let outcome = await Task.detached(priority:.utility) {
            verify(URL(fileURLWithPath:path),installed:installed)
        }.value
        guard mostRecent == request, selected() else { return nil }
        settings.set(Date().formatted() + " • " + outcome.message,forKey:"update.lastTrustResult")
        return outcome
    }
}

private struct AppearanceChoice:View {
    let choice:FlowTheme
    let selected:Bool

    private func miniature(dark:Bool) -> some View {
        HStack(spacing:0) {
            VStack(alignment:.leading,spacing:7) {
                HStack(spacing:3) {
                    ForEach(0..<3) { _ in Circle().frame(width:4,height:4) }
                }.opacity(0.55).padding(.bottom,4)
                ForEach(0..<3) { row in
                    Capsule().fill(row == 0 ? Color.flow : Color.secondary.opacity(0.3))
                        .frame(width:row == 2 ? 17:24,height:4)
                }
                Spacer(minLength:0)
            }.padding(10).background(dark ? Color(rgb:0x1c293d):Color(rgb:0xdde7f7))
            ZStack {
                Color(rgb:dark ? 0x0e1625:0xf7faff)
                FlowStrands()
            }
        }.environment(\.colorScheme,dark ? .dark:.light)
    }

    var body:some View {
        VStack(spacing:7) {
            ZStack {
                miniature(dark:choice == .dark)
                if choice == .system {
                    miniature(dark:true).mask {
                        HStack(spacing:0) { Color.clear; Color.black }
                    }
                }
            }.frame(height:78)
                .clipShape(RoundedRectangle(cornerRadius:10,style:.continuous))
                .padding(3).overlay(RoundedRectangle(cornerRadius:13,style:.continuous)
                    .strokeBorder(selected ? Color.flow:Color.primary.opacity(0.09),lineWidth:selected ? 2:1))
            HStack(spacing:5) {
                if selected { Image(systemName:"checkmark.circle.fill").foregroundStyle(Color.flow) }
                Text(choice.rawValue).fontWeight(selected ? .semibold:.regular)
            }.frame(minHeight:17)
        }.contentShape(Rectangle())
    }
}
