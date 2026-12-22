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
        let alternate = Workspace.opensAudit || CommandLine.arguments.contains("--guided-test") || CommandLine.arguments.contains("--compare")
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
        if !m.paused { LocalUpdateCheck.checkOnLaunch(m) }
    }
}

struct SetupView: View {
    @EnvironmentObject var m: Workspace
    @Environment(\.accessibilityReduceMotion) private var systemReduce
    @State private var tools = true
    @State private var step = 0
    @State private var tried = false
    @State private var checked:Config?
    @State private var recommendation:SetupTurns?
    private var turns:SetupTurns? {
        guard let recommendation, recommendation.source == m.config, m.pinned == nil,
              !recommendation.examples.isEmpty else { return nil }
        return recommendation
    }
    @State private var unavailable = false
    private var still: Bool { systemReduce || m.reduce }
    private var candidate: Match { m.config.resolve(.shortcut,app:"*") }

    var body: some View {
        VStack(alignment:.leading,spacing:18) {
            HStack {
                Text("SETUP   \(step+1) / 3").font(.caption.bold()).tracking(1).foregroundStyle(.secondary)
                ProgressView(value:Double(step+1),total:3).frame(width:92)
                Spacer()
                Button("Skip setup") { finish(.controls) }.buttonStyle(.link)
            }
            Group {
                switch step {
                case 0: welcome
                case 1: choose
                default: practice
                }
            }.id(step).transition(still ? .identity:.opacity.combined(with:.offset(y:6)))
            if step > 0 {
                HStack {
                    Button("Back") { step -= 1; tried = false; unavailable = false }
                    Spacer()
                    if step == 1 {
                        Button("Try a preview") { step = 2 }.buttonStyle(PrimaryButton())
                    } else {
                        Button("Finish") { finish(.controls) }
                        if tools {
                            if m.config.shortcut || unavailable || candidate.action != .tools {
                                Button("See Quick Tools") { finish(.tools) }.buttonStyle(PrimaryButton())
                            } else {
                                Button("Enable ⌃⌥Space") { enableShortcut() }
                                    .buttonStyle(PrimaryButton()).disabled(!tried || m.paused)
                            }
                        } else {
                            Button(turns?.proposal == nil ? "Open gesture check" : "Review turns") {
                                let plan = turns
                                finish(.audit)
                                if let plan, let proposal = plan.proposal {
                                    m.reviewAuditDraft(proposal,from:plan.source)
                                }
                            }.buttonStyle(PrimaryButton()).disabled(checked != m.config || (turns != nil && !tried))
                        }
                    }
                }
            }
        }.animation(still ? nil:.smooth(duration:0.23),value:step)
        .onChange(of:tools) { _,_ in tried = false }
        .task(id:tools ? nil : m.config) {
            guard !tools else { return }
            let source = m.config
            checked = nil
            recommendation = nil
            tried = false
            let worker = Task.detached(priority:.userInitiated) { SetupTurns.check(source) }
            let result = await withTaskCancellationHandler { await worker.value } onCancel: { worker.cancel() }
            guard !Task.isCancelled, source == m.config else { return }
            recommendation = result
            checked = source
        }
    }

    private var welcome: some View {
        VStack(alignment:.leading,spacing:18) {
            ZStack(alignment:.leading) {
                LinearGradient(colors:[Color(rgb:0x111d35),Color(rgb:0x143957)],startPoint:.topLeading,endPoint:.bottomTrailing)
                HStack {
                    Spacer(minLength:244)
                    Ribbon(edge:.right,action:.volume,value:0.62,impulse:0,active:false,still:still)
                        .environment(\.colorScheme,.dark).frame(maxWidth:338)
                }.padding(.leading,18)
                VStack(alignment:.leading,spacing:12) {
                    Image(nsImage:Brand.icon).resizable().frame(width:62,height:62)
                    Text("Make your Mac flow.").font(.system(size:24,weight:.bold))
                }.padding(22).foregroundStyle(.white)
            }.frame(height:178).clipShape(RoundedRectangle(cornerRadius:20))
            Text("Try a turn at the edge of your trackpad, or explore Quick Tools. Nothing runs during the preview.")
                .font(.title3).fixedSize(horizontal:false,vertical:true)
            HStack(spacing:15) {
                Button("Try trackpad edges") { tools = false; step = 1 }.buttonStyle(PrimaryButton())
                Button("Try Quick Tools") { tools = true; step = 1 }.buttonStyle(.link)
                Button("Set up manually") { finish(.settings) }.buttonStyle(.link)
            }
        }
    }

    private var choose: some View {
        VStack(alignment:.leading,spacing:15) {
            Heading("Choose your first control","You can change this later in Settings.")
            Picker("Control",selection:$tools) {
                Text("Quick Tools").tag(true)
                Text("Trackpad edges").tag(false)
            }.pickerStyle(.segmented).labelsHidden()
            Card {
                if tools {
                    Label("Control + Option + Space",systemImage:"command").font(.headline)
                    Text("Use this optional shortcut from another app to open its tools. Select a tool to launch it. The FLOW menu also opens the picker without a shortcut.")
                    Text("If another app already owns the combination, FLOW reports that during registration.")
                        .foregroundStyle(.secondary)
                } else {
                    Label("Built-in trackpad",systemImage:"hand.draw").font(.headline)
                    Text("The preview uses a picture of the trackpad. Physical gestures require the bundled helper and a private macOS framework. They start only when you enable them in Controls.")
                    Text("Helper • " + (FileManager.default.isExecutableFile(atPath:Bundle.main.bundlePath+"/Contents/Helpers/ContactSource") ? "Installed, hardware unchecked" : "Unavailable in this build"))
                    Text("Built-in brightness • " + (m.light == nil ? "Unavailable":"Available"))
                }
                Text("Setup requests no Accessibility or Input Monitoring permission.")
                    .font(.callout).foregroundStyle(.secondary)
            }
        }
    }

    private var practice: some View {
        VStack(alignment:.leading,spacing:14) {
            Heading("Try it here",tools ? "Choose a sample tool. Nothing opens." : "Watch the path and try a direction. No trackpad input or system changes.")
            if tools {
                Card {
                    if candidate.action == .tools {
                        ForEach(candidate.tools) { item in
                            Button {
                                tried = true
                            } label: {
                                HStack { ToolIcon(item:item,size:25); Text(item.title); Spacer(); Text("Preview") }
                                    .contentShape(Rectangle())
                            }.buttonStyle(.plain)
                        }
                        if tried { Label("Selection rehearsed",systemImage:"checkmark.circle.fill").foregroundStyle(.green) }
                        if unavailable { Text("⌃⌥Space is unavailable. Use the menu bar or review the shortcut in Settings.").foregroundStyle(.orange) }
                    } else {
                        Text("The Default profile has Quick Tools disabled. Edit the profile to reassign it.")
                    }
                }
            } else if checked != m.config {
                ProgressView("Checking your edge rules…")
            } else if let turns {
                SetupTurnPreview(plan:turns,tried:$tried)
            } else {
                Text("Open Gesture check to see which rules are active and review each app. Your settings stay unchanged.")
                    .fixedSize(horizontal:false,vertical:true)
            }
            Text("Closing the window leaves the ribbon icon in your menu bar. Choose Pause FLOW there to stop gestures and release the shortcut.")
                .foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
        }
    }

    private func finish(_ destination: Page) {
        UserDefaults.standard.set(true,forKey:SetupCoordinator.completedKey)
        m.page = destination
    }
    private func enableShortcut() {
        var value = m.config
        value.shortcut = true
        m.commit(value)
        guard m.config.shortcut else { return }
        guard m.shortcutStatus == "Registered" else {
            unavailable = true
            return
        }
        finish(.tools)
    }
}
