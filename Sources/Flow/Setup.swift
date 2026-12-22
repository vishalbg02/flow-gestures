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
    @State private var tools = false
    @State private var step = 0
    @AccessibilityFocusState(for:.voiceOver) private var focusedStep: Int?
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
    private var pageTitle: String { step == 0 ? "Choose" : step == 1 ? "Preview" : "Next steps" }
    private var details: String {
        if tools {
            if candidate.action != .tools { return "Quick Tools is off in Default. Open Profiles, edit Default and choose Quick Tools for its shortcut." }
            return "Choose Open Controls first. Then click the blue ribbon in the menu bar and select Quick Tools. Pick an item to open it."
        }
        return "In Controls, choose Review rules, then Enable gestures. Switch to another app to use your trackpad."
    }

    var body: some View {
        VStack(alignment:.leading,spacing:18) {
            HStack {
                Text("\(pageTitle)   \(step+1) / 3").font(.caption.bold()).tracking(1).foregroundStyle(.secondary)
                    .accessibilityLabel("Step \(step+1) of 3, \(pageTitle)")
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityFocused($focusedStep,equals:step)
                ProgressView(value:Double(step+1),total:3).frame(width:92).accessibilityHidden(true)
                Spacer()
                if step < 2 { Button("Skip setup") { finish(.controls) }.buttonStyle(.link) }
            }
            Group {
                switch step {
                case 0: welcome
                case 1: practice
                default: nextSteps
                }
            }.id(step).transition(still ? .identity:.opacity.combined(with:.offset(y:6)))
            if step > 0 {
                HStack {
                    Button("Back") { step = max(0,step - 1); if step == 0 { tried = false }; unavailable = false }
                    Spacer()
                    if step == 1 {
                        Button("Next") { step = 2 }.buttonStyle(PrimaryButton())
                            .disabled(tools ? (!tried && candidate.action == .tools) : checked != m.config || (turns != nil && !tried))
                    } else {
                        Button("Open Controls") { finish(.controls) }
                        if tools {
                            if candidate.action != .tools {
                                Button("Open Profiles") { m.selected = "*"; finish(.profiles) }.buttonStyle(PrimaryButton())
                            } else if m.voiceOverEnabled || m.config.shortcut || unavailable {
                                Button("See Quick Tools") { finish(.tools) }.buttonStyle(PrimaryButton())
                            } else {
                                Button("Enable ⌃⌥Space") { enableShortcut() }
                                    .accessibilityLabel("Enable Control Option Space for Quick Tools")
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
        .onChange(of:step) { _,next in focusedStep = next }
        .onChange(of:tools) { _,_ in tried = false }
        .task(id:tools || step == 0 ? nil : m.config) {
            guard !tools, step > 0 else { return }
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
                .accessibilityElement(children:.ignore).accessibilityLabel("Make your Mac flow.")
            Text("What would you like to try?").font(.title2.bold())
            VStack(spacing:10) {
                lesson("Trackpad edges","See how to change volume or brightness with one finger.",icon:"hand.draw",isTools:false)
                lesson("Quick Tools","Open your favorite apps from the menu bar.",icon:"square.grid.2x2",isTools:true)
            }
            Label("The preview runs on screen. Nothing changes on your Mac.",systemImage:"lock.shield")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
        }
    }

    private func lesson(_ title:String,_ detail:String,icon:String,isTools:Bool) -> some View {
        Button {
            tools = isTools
            tried = false
            step = 1
        } label: {
            HStack(spacing:14) {
                Image(systemName:icon).font(.title2)
                    .foregroundStyle(isTools ? Color.purple : Color.flow)
                    .frame(width:42,height:42)
                    .background((isTools ? Color.purple : Color.flow).opacity(0.13),in:RoundedRectangle(cornerRadius:12))
                VStack(alignment:.leading,spacing:4) {
                    Text(title).font(.headline)
                    Text(detail).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                }
                Spacer()
                Image(systemName:"chevron.right").foregroundStyle(.secondary)
            }.padding(14).background(.primary.opacity(0.04),in:RoundedRectangle(cornerRadius:16))
                .overlay(RoundedRectangle(cornerRadius:16).stroke(.primary.opacity(0.09)))
                .contentShape(Rectangle())
        }.buttonStyle(.plain)
    }

    private var nextSteps: some View {
        VStack(alignment:.leading,spacing:15) {
            Heading("You’re ready to explore", "Choose what to enable. You can come back to Learn FLOW at any time.")
            Card {
                Label(tools ? "Open your tools" : "Turn gestures on when ready",systemImage:tools ? "square.grid.2x2":"hand.draw")
                    .font(.headline)
                Text(details).fixedSize(horizontal:false,vertical:true)
                if tools {
                    if candidate.action == .tools {
                        if m.voiceOverEnabled {
                            Text(QuickToolsShortcutState.voiceOverHelp)
                                .fixedSize(horizontal:false,vertical:true)
                        } else if unavailable {
                            Text("Shortcut unavailable here. It stays off. You can use the menu in an app where Quick Tools is enabled.").foregroundStyle(.orange)
                        } else {
                            Text("Control + Option + Space is optional. It opens the picker without launching a tool.")
                        }
                    }
                } else {
                    if turns?.proposal != nil {
                        Text("Review turns to see the suggested changes before saving. Your custom app rules stay in place.")
                    }
                    Text("To use volume and mute, enable Sound before starting gestures.")
                    DisclosureGroup("Hardware and privacy") {
                        VStack(alignment:.leading,spacing:6) {
                            Text("Physical gestures use a helper and a private macOS framework. Setup requests no Accessibility or Input Monitoring permission.")
                            Text(FileManager.default.isExecutableFile(atPath:Bundle.main.bundlePath+"/Contents/Helpers/ContactSource") ? "Trackpad helper installed. Hardware unchecked." : "Trackpad helper unavailable in this build.")
                            Text(m.light == nil ? "Built-in brightness unavailable." : "Built-in brightness available.")
                        }.foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                    }
                }
            }
            Card {
                HStack {
                    Image(nsImage:Brand.logo).resizable().scaledToFit().frame(width:28,height:28).accessibilityHidden(true)
                    Text("Find FLOW at the top of your screen").font(.headline)
                }
                Text("Click the blue ribbon in the menu bar. Choose Pause to stop gestures and shortcuts, or Learn to return here.")
                    .fixedSize(horizontal:false,vertical:true)
            }
        }
    }

    private var practice: some View {
        VStack(alignment:.leading,spacing:14) {
            Heading(tools ? "Choose a tool" : "Watch a gesture", tools ? "Click a tool to preview your selection. Nothing opens." : "Click a direction below. You only need to watch the picture. No gesture or key press is required.")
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
                        if tried { Label("Preview complete. Click Next to see where to find your tools.",systemImage:"checkmark.circle.fill").foregroundStyle(.green) }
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

        }
    }

    private func finish(_ destination: Page) {
        UserDefaults.standard.set(true,forKey:SetupCoordinator.completedKey)
        m.page = destination
    }
    private func enableShortcut() {
        guard m.enableSetupShortcut() else {
            unavailable = true
            return
        }
        finish(.tools)
    }
}
