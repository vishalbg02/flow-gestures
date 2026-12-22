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

struct MaintenanceView: View {
    var updates = false
    @EnvironmentObject var m: Workspace
    @Environment(\.scenePhase) private var phase
    @AppStorage("theme.mode") private var theme = FlowTheme.system.rawValue
    @AppStorage("menuOnly") private var menuOnly = false
    @AppStorage("update.path") private var path = ""
    @AppStorage("update.checkOnLaunch") private var automatic = false
    @AppStorage("update.lastTrustResult") private var report = ""
    private let maintenance = SourceMaintenance(bundle:Bundle.main.bundleURL)
    @State private var checking = false
    @State private var login = SMAppService.mainApp.status
    @State private var loginError = ""

    var body: some View {
        if updates { updateOptions } else { general }
    }
    private var general: some View {
        Card {
            Label("Appearance",systemImage:"circle.lefthalf.filled").font(.headline)
            HStack(spacing:12) {
                ForEach(FlowTheme.allCases,id:\.self) { choice in
                    let current = (FlowTheme(rawValue:theme) ?? .system) == choice
                    Button { SetupCoordinator.apply(choice,to:m) } label: {
                        AppearanceChoice(choice:choice,selected:current)
                    }.buttonStyle(.plain)
                        .accessibilityLabel(choice.rawValue + " appearance")
                        .accessibilityAddTraits(current ? .isSelected:[])
                }
            }
            Toggle("Reduce motion",isOn:$m.reduce)
                .help("FLOW also respects the macOS Reduce Motion setting.")
            Divider()
            Toggle("Menu bar only",isOn:Binding(get:{menuOnly},set:setMenuOnly))
            Text("Hide the Dock icon and window at startup. Reopen FLOW from the menu bar.")
                .foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            Toggle("Open at login",isOn:Binding(
                get:{ login == .enabled || login == .requiresApproval },set:setLogin
            )).disabled(login == .notFound)
            if login == .requiresApproval {
                Text("Approve FLOW in General › Login Items & Extensions to finish.")
                Button("Open Login Items…") { SMAppService.openSystemSettingsLoginItems() }
            } else if login == .notFound {
                Text("To start this copy automatically, add FLOW in Login Items.").foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                Button("Open Login Items…") { SMAppService.openSystemSettingsLoginItems() }
            }
            if !loginError.isEmpty { Text(loginError).foregroundStyle(.orange) }
            Divider()
            Button("Run guided setup") {
                if m.live { m.endLive("Stopped for setup") }
                m.page = .setup
            }
        }
        .onChange(of:phase) { _,_ in login = SMAppService.mainApp.status }
    }
    private var updateOptions: some View {
        Card {
            HStack {
                Label(maintenance.homebrew ? "Homebrew updates" : "Updating FLOW",systemImage:"shippingbox").font(.headline)
                Spacer()
                let info = Bundle.main.infoDictionary
                Text((info?["CFBundleShortVersionString"] as? String ?? "Local") +
                     " · Build " + (info?["CFBundleVersion"] as? String ?? "unknown"))
                    .foregroundStyle(.secondary)
            }
            Text(maintenance.update).textSelection(.enabled).fixedSize(horizontal:false,vertical:true)
            SourceUpdatesView(updates:m.sourceUpdates)
            Text("After an upgrade, check permissions before enabling live gestures.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            Divider()
            Label("Check a prebuilt app",systemImage:"checkmark.shield").font(.headline)
            Text("This optional check requires a matching Developer ID and local notarization evidence. Locally compiled builds cannot pass it. FLOW never downloads, opens or installs the selected app.")
                .fixedSize(horizontal:false,vertical:true)
            HStack {
                Button("Check an app…") { chooseApp() }.disabled(checking)
                if checking { ProgressView().controlSize(.small) }
                if !path.isEmpty {
                    Button("Check again") { check(path) }.disabled(checking)
                    Button("Forget file") {
                        automatic = false
                        path = ""
                        report = ""
                    }.disabled(checking)
                }
            }
            if !path.isEmpty {
                Text(path).lineLimit(1).truncationMode(.middle).help(path).foregroundStyle(.secondary)
                Toggle("Check this local path when FLOW starts",isOn:$automatic)
                Text("Results apply to the file at check time. Offline checks cannot confirm recent revocations.").font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            }
            if !report.isEmpty { Text(report).fixedSize(horizontal:false,vertical:true).textSelection(.enabled) }
            Divider()
            DisclosureGroup("Uninstalling FLOW") {
                Text(maintenance.remove).textSelection(.enabled)
                    .fixedSize(horizontal:false,vertical:true)
                Button("Reveal profile file") { NSWorkspace.shared.activateFileViewerSelecting([m.store.file]) }
                    .disabled(!FileManager.default.fileExists(atPath:m.store.file.path))
            }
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

    private func chooseApp() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.applicationBundle]
        panel.prompt = "Check"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard LocalUpdateCheck.isLocal(url) else {
            m.issue = "Choose a local app on this Mac, outside cloud storage."
            return
        }
        if url.path != path { automatic = false }
        path = url.path
        check(url.path)
    }

    private func check(_ path: String) {
        report = ""
        checking = true
        Task {
            await LocalUpdateCheck.run(path)
            checking = false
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
    var body:some View {
        VStack(spacing:7) {
            ZStack {
                if choice == .system {
                    HStack(spacing:0) { Color(rgb:0xe2ecfd); Color(rgb:0x101c31) }
                } else { Color(rgb:choice == .light ? 0xe2ecfd:0x101c31) }
                FlowStrands().frame(height:65)
                HStack(spacing:4) {
                    ForEach(0..<3) { _ in Circle().fill(Color(rgb:choice == .dark ? 0x8196b9:0x8396b6)).frame(width:5,height:5) }
                }.padding(10).frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.topLeading)
            }.frame(height:70).clipShape(RoundedRectangle(cornerRadius:10,style:.continuous))
                .padding(3).overlay(RoundedRectangle(cornerRadius:13,style:.continuous)
                    .strokeBorder(selected ? Color.flow:Color.primary.opacity(0.09),lineWidth:selected ? 2:1))
            HStack(spacing:5) {
                if selected { Image(systemName:"checkmark.circle.fill").foregroundStyle(Color.flow) }
                Text(choice.rawValue).fontWeight(selected ? .semibold:.regular)
            }.frame(height:17)
        }.contentShape(Rectangle())
    }
}
