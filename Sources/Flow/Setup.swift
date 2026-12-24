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
    @Environment(\.colorScheme) private var scheme
    @State private var hoveredLesson: Bool?
    @State private var previewedTool: String?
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
    private var dark:Bool { scheme == .dark }
    private var accent:Color { Color(rgb:dark ? 0x74cfff : 0x1756c4) }
    private var detailColor:Color { Color(rgb:dark ? 0xb0bed1 : 0x53627a) }
    private var candidate: Match { m.config.resolve(.shortcut,app:"*") }
    private var pageTitle: String { step == 0 ? "Choose" : step == 1 ? "Preview" : "Next steps" }
    private var details: String {
        if tools {
            if candidate.action != .tools { return "Quick Tools is off in Default. Open Profiles, edit Default and choose Quick Tools for its shortcut." }
            return "Click the blue ribbon in the menu bar, choose Quick Tools, then select an item to open it."
        }
        return "Open Controls and choose Review rules. Check the preview, then choose Enable gestures. Switch to another app to try them."
    }

    var body: some View {
        VStack(alignment:.leading,spacing:18) {
            HStack(spacing:12) {
                HStack(spacing:4) {
                    ForEach(0..<3) { index in
                        Capsule().fill(index <= step ? accent : Color.secondary.opacity(0.23))
                            .frame(width:24,height:4)
                    }
                }.accessibilityHidden(true)
                Text("\(step+1) of 3  ·  \(pageTitle)")
                    .font(.callout.weight(.semibold)).foregroundStyle(detailColor)
                    .accessibilityLabel("Step \(step+1) of 3, \(pageTitle)")
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityFocused($focusedStep,equals:step)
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
                                Button("Enable \(m.shortcutChord.label)") { enableShortcut() }
                                    .accessibilityLabel("Enable \(m.shortcutChord.spoken) for Quick Tools")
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
        VStack(alignment:.leading,spacing:16) {
            banner
            Text("What would you like to try?").font(.system(size:19,weight:.semibold))
                .accessibilityAddTraits(.isHeader)
            HStack(spacing:14) {
                lesson("Trackpad edges","Adjust volume or brightness with one finger.",icon:"hand.draw",isTools:false)
                lesson("Quick Tools","Open your favorite apps from the menu bar.",icon:"square.grid.2x2",isTools:true)
            }
            Label("Previews won’t open apps or change your settings.",systemImage:"lock.shield")
                .font(.callout).foregroundStyle(detailColor).fixedSize(horizontal:false,vertical:true)
        }
    }

    private var banner: some View {
        let shape = RoundedRectangle(cornerRadius:22,style:.continuous)
        let colors = dark ? [0x111d38,0x102958,0x0b3f6b] : [0xf3f8ff,0xe3eeff,0xd8eeff]
        return shape.fill(LinearGradient(colors:colors.map { Color(rgb:$0) },
                                         startPoint:.topLeading,endPoint:.bottomTrailing))
            .aspectRatio(3.4,contentMode:.fit)
            .overlay {
                GeometryReader { geo in
                    let wide = geo.size.width > 660
                    ZStack(alignment:.leading) {
                        Ribbon(edge:.right,action:.volume,value:0.78,impulse:0,active:false,still:still)
                            .frame(width:geo.size.width * 0.69,height:geo.size.height * 1.32)
                            .offset(x:geo.size.width * 0.36,y:geo.size.height * 0.065)
                        VStack(alignment:.leading,spacing:wide ? 13:9) {
                            HStack(spacing:7) {
                                Image(nsImage:Brand.icon).resizable().frame(width:24,height:24)
                                Text("Welcome to FLOW").font(.callout.weight(.semibold)).foregroundStyle(accent)
                            }
                            VStack(alignment:.leading,spacing:-4) {
                                Text("Make your")
                                HStack(spacing:9) {
                                    Text("Mac")
                                    Text("flow.").foregroundStyle(LinearGradient(
                                        colors:dark ? [Color(rgb:0x78aaff),Color(rgb:0x46e3ff)] :
                                                      [Color(rgb:0x2451de),Color(rgb:0x007ca3)],
                                        startPoint:.leading,endPoint:.trailing))
                                }
                            }
                            .font(.system(size:wide ? 47:37,weight:.bold)).tracking(-1.2)
                            .foregroundStyle(dark ? .white:Color(rgb:0x102142))
                        }.padding(.leading,wide ? 34:24)
                    }.frame(width:geo.size.width,height:geo.size.height,alignment:.leading)
                }
            }
            .clipShape(shape)
            .overlay(shape.strokeBorder(accent.opacity(0.15)))
            .accessibilityElement(children:.ignore).accessibilityLabel("Welcome to FLOW. Make your Mac flow.")
    }

    private func lesson(_ title:String,_ detail:String,icon:String,isTools:Bool) -> some View {
        let hovered = hoveredLesson == isTools
        let shape = RoundedRectangle(cornerRadius:18,style:.continuous)
        let tint = isTools ? Color(rgb:dark ? 0x69dcec:0x00768b) : accent
        return Button {
            tools = isTools
            hoveredLesson = nil
            previewedTool = nil
            tried = false
            step = 1
        } label: {
            VStack(alignment:.leading,spacing:10) {
                HStack {
                    Image(systemName:icon).font(.system(size:19,weight:.medium)).foregroundStyle(tint)
                        .frame(width:38,height:38).background(tint.opacity(0.12),in:RoundedRectangle(cornerRadius:11))
                    Spacer()
                    Image(systemName:"arrow.right").font(.system(size:15,weight:.semibold))
                        .foregroundStyle(hovered ? tint : .secondary)
                        .offset(x:hovered && !still ? 2:0)
                }.accessibilityHidden(true)
                VStack(alignment:.leading,spacing:5) {
                    Text(title).font(.system(size:16,weight:.semibold))
                    Text(detail).foregroundStyle(detailColor).fixedSize(horizontal:false,vertical:true)
                        .lineLimit(2,reservesSpace:true)
                }
            }
            .padding(17).frame(maxWidth:.infinity,alignment:.leading)
            .background(FlowSurface(radius:18))
            .overlay(shape.fill(tint.opacity(hovered ? 0.065:0)))
            .overlay(shape.strokeBorder(tint.opacity(hovered ? 0.7:0)))
            .contentShape(shape)
        }.buttonStyle(.plain)
            .onHover { over in
                if over { hoveredLesson = isTools }
                else if hovered { hoveredLesson = nil }
            }
            .animation(still ? nil:.smooth(duration:0.18),value:hovered)
    }

    private var nextSteps: some View {
        VStack(alignment:.leading,spacing:15) {
            Heading("Ready when you are", "Choose what to enable. Return to Learn FLOW for another preview.")
            Card {
                Label(tools ? "Open Quick Tools" : "Enable gestures",systemImage:tools ? "square.grid.2x2":"hand.draw")
                    .font(.headline).foregroundStyle(accent)
                Text(details).fixedSize(horizontal:false,vertical:true)
                if tools {
                    if candidate.action == .tools {
                        if m.voiceOverEnabled {
                            Text(QuickToolsShortcutState.voiceOverHelp)
                                .fixedSize(horizontal:false,vertical:true)
                        } else if unavailable {
                            Text("Shortcut unavailable here. It stays off. You can use the menu in an app where Quick Tools is enabled.").foregroundStyle(.orange)
                        } else {
                            Text("\(m.shortcutChord.spoken) is optional. It opens the picker without launching a tool.")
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
            if tools {
                Heading("Preview Quick Tools",candidate.action == .tools ?
                    "Click any item to select it. Nothing will open." : "Choose Next to see how to enable Quick Tools.")
                Card {
                    if candidate.action == .tools {
                        ForEach(candidate.tools) { item in
                            let selected = previewedTool == item.id
                            Button {
                                previewedTool = item.id
                                tried = true
                            } label: {
                                HStack(spacing:12) {
                                    ToolIcon(item:item,size:28).accessibilityHidden(true)
                                    Text(item.title).font(.headline)
                                    Spacer()
                                    Label(selected ? "Selected" : "Preview",systemImage:selected ? "checkmark.circle.fill":"play.circle")
                                        .foregroundStyle(accent)
                                }
                                .padding(9)
                                .background(accent.opacity(selected ? 0.10:0.035),in:RoundedRectangle(cornerRadius:12))
                                .contentShape(Rectangle())
                            }.buttonStyle(.plain)
                                .animation(still ? nil:.easeOut(duration:0.16),value:selected)
                        }
                        if tried {
                            Text("Choose Next to find Quick Tools in the menu bar.").foregroundStyle(.secondary)
                        }
                    } else {
                        Text("The Default profile has Quick Tools disabled. Edit the profile to reassign it.")
                    }
                }
            } else if checked != m.config {
                ProgressView("Checking your edge rules…")
            } else if let turns {
                Heading("Watch a gesture","Click a direction and follow the dot. No gesture or key press needed.")
                SetupTurnPreview(plan:turns,tried:$tried)
            } else {
                Heading("Review your gestures", "Your current rules need a closer look.")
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
