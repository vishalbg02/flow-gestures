import AppKit
import SwiftUI
import FlowCore

enum FlowTheme: String, CaseIterable {
    case system = "System", light = "Light", dark = "Dark"

    static func preference(_ stored: String?, legacyDark: Bool?) -> Self {
        if let stored, let theme = Self(rawValue:stored) { return theme }
        if let legacyDark { return legacyDark ? .dark:.light }
        return .system
    }

    func dark(system: Bool) -> Bool {
        self == .system ? system : self == .dark
    }
}

@MainActor enum SetupCoordinator {
    static let completedKey = "setup.finished"
    static let themeKey = "theme.mode"
    static let menuKey = "menuOnly"
    private static var appearance: NSKeyValueObservation?
    static var menuOnly: Bool { UserDefaults.standard.bool(forKey:menuKey) }

    static var theme: FlowTheme {
        let d = UserDefaults.standard
        return .preference(d.string(forKey:themeKey),legacyDark:d.object(forKey:"dark") as? Bool)
    }

    static func toggleTheme(_ m: Workspace) {
        apply(m.dark ? .light : .dark,to:m)
    }

    static func apply(_ choice: FlowTheme, to m: Workspace) {
        UserDefaults.standard.set(choice.rawValue,forKey:themeKey)
        let dark = choice.dark(system:NSApp.effectiveAppearance.bestMatch(from:[.aqua,.darkAqua]) == .darkAqua)
        if m.dark != dark { m.dark = dark }
    }

    static func needsSetup(finished: Bool, existing: Bool, diagnostics: Bool) -> Bool {
        !finished && !existing && !diagnostics
    }

    static func launch(_ m: Workspace) {
        // Interrupted starts skip optional initialization until the next clean launch.
        guard !m.needsRecovery else { return }
        let d = UserDefaults.standard
        let hasRules = FileManager.default.fileExists(atPath:m.store.file.path) || m.canUndo
        let alternate = Workspace.opensAudit || m.page == .test || m.page == .compare
        if needsSetup(finished:d.bool(forKey:completedKey),existing:hasRules,diagnostics:alternate) {
            m.page = .setup
        }
        let policy: NSApplication.ActivationPolicy = menuOnly ? .accessory : .regular
        if NSApp.activationPolicy() != policy && !NSApp.setActivationPolicy(policy) && NSApp.activationPolicy() != policy {
            d.set(false,forKey:menuKey)
            m.notice = "Could not change Dock visibility. Restart FLOW to retry."
        }
        apply(theme,to:m)
        appearance = NSApp.observe(\.effectiveAppearance,options:[.new]) { [weak m] _,_ in
            Task { @MainActor in
                if let m, theme == .system { apply(.system,to:m) }
            }
        }
    }
}

struct SetupView: View {
    @EnvironmentObject private var m: Workspace
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(alignment: .leading, spacing: 26) {
            HStack(spacing: 16) {
                Image(nsImage: Brand.icon)
                    .resizable().interpolation(.high)
                    .frame(width: 76, height: 76)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 5) {
                    Text("Welcome to FLOW")
                        .font(.system(size: 32, weight: .bold)).tracking(-0.7)
                        .accessibilityAddTraits(.isHeader)
                    Text("Choose an edge to see how to use it.")
                        .font(.system(size: 16)).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            SetupTurnPreview()
            Divider()
            HStack(spacing: 24) {
                HStack(spacing: 10) {
                    Image(nsImage: Brand.menu).accessibilityHidden(true)
                    Text("Turn on gestures in Controls. You can pause them anytime from the menu bar.")
                        .font(.callout)
                        .foregroundStyle(Color(rgb: scheme == .dark ? 0xb6c4d8 : 0x505f76))
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Button("Open Controls") {
                    UserDefaults.standard.set(true, forKey: SetupCoordinator.completedKey)
                    m.page = .controls
                }
                .buttonStyle(PrimaryButton())
                .keyboardShortcut(.defaultAction)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
