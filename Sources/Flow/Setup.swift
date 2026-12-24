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
            m.isFirstLesson = true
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

/// A real contact lesson. Choosing a row only changes the illustration.
struct SetupView: View {
    @EnvironmentObject private var m: Workspace
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.colorScheme) private var scheme
    @State private var completed: Set<Trigger> = []
    @State private var hovered: Trigger?
    @State private var replay = 0
    @State private var requested: Trigger?
    private let edges: [Trigger] = [.right,.left,.top,.bottom,.corner,.media]
    private var accent: Color { Color(rgb:scheme == .dark ? 0x8acbff:0x1456c3) }
    private var success: Color { Color(rgb:scheme == .dark ? 0x7cead0:0x08735d) }
    private var selected: Trigger { m.lessonEdge }
    private var practising: Bool { m.lesson.running }
    private var done: Bool { m.lesson.phase == .success }
    private var still: Bool { reduced || m.reduce }

    private func route(_ edge: Trigger) -> LiveRoute {
        LiveRoute(edge,config:m.config,app:m.front,pinned:m.pinned,soundEnabled:true)
    }

    private func select(_ edge: Trigger) {
        requested = nil
        m.stopLesson()
        m.lesson = LessonFeedback()
        m.lessonEdge = edge
        replay += 1
    }

    private func finish(review: Bool) {
        requested = nil
        m.leavePractice(review:review,completed:!completed.isEmpty)
    }

    var body: some View {
        let item = route(selected)
        VStack(alignment:.leading,spacing:18) {
            HStack(spacing:14) {
                Image(nsImage:Brand.icon).resizable().interpolation(.high)
                    .frame(width:62,height:62).accessibilityHidden(true)
                VStack(alignment:.leading,spacing:4) {
                    Text(m.isFirstLesson ? "Welcome to FLOW" : "Learn FLOW").font(.system(size:29,weight:.bold)).tracking(-0.65)
                        .accessibilityAddTraits(.isHeader)
                    Text(completed.isEmpty ? "Choose a gesture to try on your built-in trackpad." :
                        "\(completed.count) of \(edges.count) gestures practiced")
                        .font(.system(size:15)).foregroundStyle(.secondary)
                }
                Spacer()
                if let guide = PageHelp.guide(for:.setup) {
                    PageHelpButton(guide:guide)
                }
                Button("Open Controls") { finish(review:false) }.controlSize(.large)
                    .help("Leave practice with gestures off")
            }
            HStack(spacing:22) {
                VStack(spacing:3) {
                    ForEach(edges) { edge in
                        if edge == .corner { Divider().padding(.vertical,4) }
                        choice(edge)
                    }
                }.frame(minWidth:196,idealWidth:220,maxWidth:244)
                Divider()
                VStack(spacing:12) {
                    HStack {
                        Text(item.trigger.rawValue).font(.title3.weight(.semibold))
                        Spacer()
                        if practising {
                            Button("Stop practice") { m.stopLesson() }
                                .help("Stop reading the trackpad and stay on this lesson.")
                        } else {
                            Button { select(selected) } label: { Label("Replay",systemImage:"arrow.clockwise") }
                                .buttonStyle(.link).disabled(still)
                                .help("Watch the movement again before you try it.")
                        }
                    }
                    WelcomeTrackpad(config:m.config,edge:selected,action:item.match.action,forward:true,
                                     turn:item.tuning.usesTurn,practising:practising || done,point:m.lesson.point)
                        .frame(maxWidth:320).aspectRatio(1.68,contentMode:.fit)
                        .frame(maxHeight:174).id(replay).accessibilityHidden(true)
                        .overlay(alignment:selected == .bottom || selected == .media ? .topLeading : .bottomLeading) {
                            if item.supported, let key = item.tuning.key, !item.tuning.fresh, !done {
                                keyCap(key)
                            }
                        }
                    Text(feedback(item))
                        .font(.system(size:15,weight:.medium)).lineSpacing(2)
                        .foregroundStyle(done ? success : Color.primary)
                        .multilineTextAlignment(.center).lineLimit(2...4).fixedSize(horizontal:false,vertical:true)
                        .accessibilityLabel(feedback(item))
                    actions(item)
                }.frame(maxWidth:.infinity)
            }
            .fixedSize(horizontal:false,vertical:true)
            .padding(20).background(FlowSurface(radius:20))
            .animation(still ? nil:.easeInOut(duration:0.19),value:selected)
            HStack(spacing:12) {
                VStack(alignment:.leading,spacing:4) {
                    Text("Practice leaves volume, brightness and playback unchanged.")
                    if !m.lastAction.isEmpty {
                        Text("Last live action · " + m.lastAction).lineLimit(2)
                    }
                }.font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                Spacer()
                Toggle("Haptics",isOn:Binding(get:{ m.config.haptics },set:{ enabled in
                    guard !practising, !m.live else { return }
                    var config = m.config
                    config.haptics = enabled
                    m.commit(config,quietly:true)
                })).toggleStyle(.switch).disabled(practising)
                    .help("Feel each turn, level change, first tap and successful finish on a supported trackpad.")
                Button("Turn on gestures…") { finish(review:true) }.controlSize(.large)
                    .help("Leave practice and review the controls before starting gestures.")
                    .disabled(practising)
            }
        }
        .background(DashboardWindow(mode:m.lessonWindow).allowsHitTesting(false))
        .task(id:requested) {
            guard let edge = requested else { return }
            // macOS can deliver a click before the window becomes key.
            // A request is scoped to this view and never bypasses focus checks.
            if !m.lessonFocused {
                m.lessonWindow.window?.makeKeyAndOrderFront(nil)
                NSApp.activate(ignoringOtherApps:true)
                for _ in 0..<25 {
                    if m.lessonFocused { break }
                    do { try await Task.sleep(for:.milliseconds(30)) } catch { return }
                }
            }
            guard !Task.isCancelled, requested == edge, selected == edge, m.page == .setup else { return }
            requested = nil
            m.startLesson()
        }
        .onDisappear { requested = nil; m.stopLesson() }
        .onChange(of:m.lesson.phase) { _,phase in
            if phase == .success { completed.insert(selected) }
        }
    }

    private func choice(_ edge: Trigger) -> some View {
        let active = selected == edge
        let binding = route(edge)
        let title = binding.match.action == .tracks ? "Change track" : binding.match.action.rawValue
        return Button {
            select(edge)
        } label: {
            HStack(spacing:11) {
                Image(systemName:binding.match.action.icon).font(.system(size:16,weight:.medium))
                    .frame(width:23).foregroundStyle(active ? accent:Color.secondary)
                VStack(alignment:.leading,spacing:2) {
                    Text(title).font(.system(size:14,weight:.semibold)).lineLimit(1).minimumScaleFactor(0.8)
                    Text(edge.rawValue).font(.system(size:12)).foregroundStyle(.secondary)
                        .lineLimit(1).minimumScaleFactor(0.82)
                }
                Spacer(minLength:2)
                if completed.contains(edge) { Image(systemName:"checkmark.circle.fill").foregroundStyle(success) }
                else if active { Image(systemName:"chevron.right").font(.caption.bold()).foregroundStyle(accent) }
            }
            .padding(.horizontal,10).frame(height:49)
            .background(active ? accent.opacity(0.115):Color.primary.opacity(hovered == edge ? 0.05:0),in:RoundedRectangle(cornerRadius:11))
            .contentShape(Rectangle())
        }.buttonStyle(.plain)
            .onHover { over in hovered = over ? edge : nil }
            .help(binding.movementHint)
            .accessibilityLabel(title + ", " + edge.rawValue + (completed.contains(edge) ? ", completed":""))
            .accessibilityAddTraits(active ? .isSelected:[])
    }

    private func keyCap(_ key: Key) -> some View {
        let held = practising && m.lessonKeyHeld
        return HStack(spacing:5) {
            if held { Image(systemName:"checkmark").fontWeight(.bold) }
            else if key == .option { Image(systemName:"option") }
            Text(key.rawValue)
        }
        .font(.system(size:12,weight:.semibold))
        .foregroundStyle(held ? Color.white : Color.primary)
        .padding(.horizontal,9).frame(height:26)
        .background(held ? Color(rgb:0x08735d) : Color(nsColor:.controlBackgroundColor),in:RoundedRectangle(cornerRadius:7))
        .overlay(RoundedRectangle(cornerRadius:7).stroke(Color.primary.opacity(0.16)))
        .shadow(color:.black.opacity(held ? 0:0.16),radius:1,y:2)
        .offset(y:held ? 1:0).padding(12)
        .animation(still ? nil:.easeOut(duration:0.15),value:held)
        .accessibilityElement(children:.ignore)
        .accessibilityLabel(held ? "\(key.rawValue) held" : "Hold \(key.rawValue) before touching. Take your time.")
    }

    private func feedback(_ item: LiveRoute) -> String {
        if !m.lesson.text.isEmpty { return m.lesson.text }
        if !item.supported { return "This action is unavailable for the current profile." }
        if item.trigger.doubleTap { return item.movementHint }
        if item.tuning.key != nil || !item.tuning.usesTurn { return item.movementHint }
        if item.tuning.centerTurn { return item.movementHint }
        return "With one finger, move \(item.inwardDirection) about 1 cm, then slide up or down 2 cm and lift."
    }

    @ViewBuilder private func actions(_ item: LiveRoute) -> some View {
        if practising {
            HStack(spacing:8) {
                Circle().fill(m.lesson.phase == .connecting ? Color.secondary:success).frame(width:8,height:8)
                Text(m.lesson.phase == .connecting ? "Getting ready" : "Practicing · No changes to your Mac")
                    .font(.callout.weight(.medium)).foregroundStyle(.secondary)
            }.frame(height:40)
        } else if done {
            HStack(spacing:14) {
                Button("Try again") { requested = selected }.buttonStyle(.link)
                if let next = edges.first(where:{ !completed.contains($0) && $0 != selected && route($0).supported }) {
                    Button("Next · " + next.rawValue) { select(next) }.buttonStyle(PrimaryButton())
                } else {
                    Button("Finish") { finish(review:true) }.buttonStyle(PrimaryButton())
                }
            }
        } else if item.supported {
            Button(m.lesson.phase == .stopped ? "Try again" : "Try " + selected.rawValue.lowercased()) {
                requested = selected
            }.buttonStyle(PrimaryButton()).keyboardShortcut(.defaultAction)
        } else {
            Button("Choose a different gesture") { finish(review:false) }.controlSize(.large)
        }
    }
}
