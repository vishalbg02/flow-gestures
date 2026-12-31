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
    static var menuOnly: Bool { UserDefaults.standard.object(forKey:menuKey) as? Bool ?? true }
    /// FLOW works from the menu bar. Only a first start needs its window.
    static var opensWindow: Bool { Workspace.opensAudit || !welcomed(UserDefaults.standard) }
    static func welcomed(_ d: UserDefaults) -> Bool { d.bool(forKey:completedKey) || d.object(forKey:LiveResume.soundKey) != nil }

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
    @State var completed: Set<Trigger> = []
    @State private var replay = 0
    @State private var requested: Trigger?
    @State private var calibrating = false
    private var edges: [Trigger] { [.right,.left,.top,.bottom] + Studio.taps(m.config,app:m.front,pinned:m.pinned) }
    @Namespace private var picked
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
        VStack(alignment:.leading,spacing:12) {
            HStack(spacing:14) {
                FlowMark(onFold:true).frame(width:56,height:48)
                VStack(alignment:.leading,spacing:2) {
                    Text(m.isFirstLesson ? "Welcome to FLOW" : "Learn FLOW").font(Ink.title(30))
                        .accessibilityAddTraits(.isHeader)
                    Text(completed.isEmpty ? "Pick how gestures start, then try one on your trackpad." :
                        "\(completed.count) of \(edges.count) gestures practiced")
                        .font(.system(size:14,weight:.medium)).opacity(0.86)
                }
                Spacer()
                if let guide = PageHelp.guide(for:.setup) {
                    PageHelpButton(guide:guide)
                }
                Button("Open Controls") { finish(review:false) }.buttonStyle(BoardButton(on:true,onFold:true))
                    .help("Leave practice with gestures off")
            }.foregroundStyle(.white).environment(\.colorScheme,.dark).padding(.bottom,6)
            GestureStyle(compact:true) {
                // The practiced edges now move differently.
                completed.subtract(Studio.edges)
                replay += 1
            }
            HStack(spacing:0) {
                VStack(spacing:1) {
                    ForEach(edges) { edge in
                        if edge == .corner { PaperLine().padding(.vertical,4) }
                        choice(edge)
                    }
                }.padding(10).frame(minWidth:216,idealWidth:240,maxWidth:262)
                Rectangle().fill(Ink.line(scheme)).frame(width:1).accessibilityHidden(true)
                lesson(item).padding(.horizontal,20).padding(.vertical,13).frame(maxWidth:.infinity)
            }
            .fixedSize(horizontal:false,vertical:true)
            .background(FlowSurface(radius:14))
            .animation(still ? nil:.easeInOut(duration:0.19),value:selected)
            footer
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
            m.startLesson(calibrating:calibrating)
        }
        .onDisappear { requested = nil; m.stopLesson() }
        .onChange(of:m.lesson.phase) { _,phase in
            if phase == .success { completed.insert(selected) }
        }
    }

    private func lesson(_ item: LiveRoute) -> some View {
        VStack(spacing:10) {
            HStack {
                Text(item.trigger.rawValue).font(Ink.title(15)).accessibilityAddTraits(.isHeader)
                Spacer()
                if practising {
                    Button("Stop practice") { m.stopLesson() }.buttonStyle(.quietSmall)
                        .help("Stop reading the trackpad and stay on this lesson.")
                } else {
                    Button { select(selected) } label: { Label("Replay",systemImage:"arrow.clockwise") }
                        .buttonStyle(.quietSmall).disabled(still)
                        .help("Watch the movement again before you try it.")
                }
            }
            HStack(alignment:.center,spacing:20) {
                WelcomeTrackpad(config:m.config,edge:selected,action:item.match.action,forward:true,
                                 tuning:item.tuning,practising:practising || done,point:m.lesson.point)
                    .frame(maxWidth:300).aspectRatio(1.68,contentMode:.fit)
                    .frame(maxHeight:172).id(replay).accessibilityHidden(true)
                    .overlay(alignment:selected == .bottom || selected == .media ? .topLeading : .bottomLeading) {
                        if item.supported, let key = item.tuning.key, !item.tuning.fresh, !done {
                            keyCap(key)
                        }
                    }
                HStack(alignment:.firstTextBaseline,spacing:8) {
                    if done {
                        Image(systemName:"checkmark").font(.system(size:14,weight:.heavy)).foregroundStyle(.ink)
                            .transition(still ? .identity:.scale(scale:0.4).combined(with:.opacity)).accessibilityHidden(true)
                    }
                    if m.lesson.text.isEmpty && item.supported {
                        StepList(steps:item.steps(flipped:m.config.flip),label:feedback(item))
                    } else { Text(feedback(item))
                        .font(.system(size:14,weight:done ? .semibold:.medium)).lineSpacing(1)
                        .multilineTextAlignment(.leading).lineLimit(1...7).fixedSize(horizontal:false,vertical:true)
                        .accessibilityLabel(feedback(item)) }
                }.frame(minWidth:150,maxWidth:260,alignment:.leading).animation(still ? nil:Ink.glide,value:done)
            }.frame(minHeight:172)
            actions(item)
        }
    }

    /// The ribbon grows one piece per gesture and points at the next step.
    private var footer: some View {
        HStack(spacing:16) {
            VStack(alignment:.leading,spacing:4) {
                RibbonPieces(filled:completed.count,count:edges.count,onFold:true).frame(maxWidth:330).frame(height:17)
                    .help("\(completed.count) of \(edges.count) gestures practiced")
                Text("Practice leaves volume, brightness and playback unchanged.")
                    .fixedSize(horizontal:false,vertical:true)
                if !m.lastAction.isEmpty {
                    Text("Last live action · " + m.lastAction).lineLimit(2)
                }
            }.font(.system(size:12,weight:.medium)).opacity(0.9)
            Spacer(minLength:0)
            Toggle("Haptics",isOn:Binding(get:{ m.config.haptics },set:{ enabled in
                guard !practising, !m.live else { return }
                var config = m.config
                config.haptics = enabled
                m.commit(config,quietly:true)
            })).toggleStyle(CutToggle()).disabled(practising).fixedSize()
                .help("Feel each turn, level change, first tap and successful finish on a supported trackpad.")
            Button("Turn on gestures…") { finish(review:true) }.buttonStyle(BoardButton(on:true,main:true)).fixedSize()
                .help("Leave practice and review the controls before starting gestures.")
                .disabled(practising)
        }.foregroundStyle(.white).environment(\.colorScheme,.dark)
    }

    private func choice(_ edge: Trigger) -> some View {
        let active = selected == edge
        let binding = route(edge)
        let title = binding.match.action == .tracks ? "Change track" : binding.match.action.rawValue
        return Button {
            select(edge)
        } label: {
            HStack(spacing:11) {
                EdgeGlyph(edge:edge,action:binding.match.action,width:32,raised:active)
                VStack(alignment:.leading,spacing:0) {
                    Text(title).font(.system(size:14,weight:.bold)).lineLimit(1).minimumScaleFactor(0.8)
                    Text(edge.rawValue).font(.system(size:12,weight:.medium)).foregroundStyle(.soft)
                        .lineLimit(1).minimumScaleFactor(0.82)
                }
                Spacer(minLength:2)
                if completed.contains(edge) {
                    Image(systemName:"checkmark").font(.system(size:12,weight:.heavy))
                        .foregroundStyle(.ink)
                }
            }.padding(.leading,14).padding(.trailing,18).frame(height:42)
            .background { if active { PickedRow().matchedGeometryEffect(id:"lesson",in:picked) } }
        }.buttonStyle(PaperPress(shape:Cut(radius:9)))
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
        .padding(.leading,9).padding(.trailing,13).frame(height:26)
        .background(held ? Ink.action : Ink.raised(scheme),in:Cut(radius:7))
        .overlay(Cut(radius:7).strokeBorder(.primary.opacity(held ? 0:0.3)))
        .offset(y:held ? 1:0).padding(12)
        .animation(still ? nil:.easeOut(duration:0.15),value:held)
        .accessibilityElement(children:.ignore)
        .accessibilityLabel(held ? "\(key.rawValue) held" : "Hold \(key.rawValue) before touching. Take your time.")
    }

    private func feedback(_ item: LiveRoute) -> String {
        if !m.lesson.text.isEmpty { return m.lesson.text }
        if !item.supported { return "This action is unavailable for the current profile." }
        if item.trigger.vertical && item.tuning.usesTurn && item.tuning.key == nil {
            return "Use one finger. " + item.movementHint
        }
        return item.movementHint
    }

    private func start(calibrate: Bool = false) {
        calibrating = calibrate
        requested = selected
    }

    @ViewBuilder private func actions(_ item: LiveRoute) -> some View {
        if practising {
            HStack(spacing:8) {
                Cut(radius:2).fill(m.lesson.phase == .connecting ? Color.secondary:Ink.accent(scheme)).frame(width:13,height:9).accessibilityHidden(true)
                Text(m.lesson.phase == .connecting ? "Getting ready" : calibrating ? "Measuring · No changes to your Mac" : "Practicing · No changes to your Mac")
                    .font(.callout.weight(.medium)).foregroundStyle(.soft)
            }.frame(height:40)
        } else if done, let result = m.lesson.calibration {
            HStack(spacing:10) {
                Button("Measure again") { start(calibrate:true) }.buttonStyle(.quiet)
                if let gain = result.suggestion, result.changes {
                    Button("Discard") { m.lesson = LessonFeedback() }.buttonStyle(.quiet)
                    Button("Use " + GuidedLesson.percent(gain)) { m.applyCalibration() }.buttonStyle(PrimaryButton())
                        .help(result.owner == "*" ? "Save this sensitivity for apps that use the Default movement." : "Save this sensitivity for this app’s profile.")
                } else {
                    Button("Done") { m.lesson = LessonFeedback() }.buttonStyle(PrimaryButton())
                }
            }
        } else if m.lesson.applied {
            HStack(spacing:14) {
                Button("Undo") { m.undoCalibration() }.buttonStyle(.quiet)
                    .help("Put back the sensitivity you had before calibrating.")
                Button("Done") { m.lesson = LessonFeedback() }.buttonStyle(PrimaryButton())
            }
        } else if done {
            HStack(spacing:14) {
                Button("Try again") { start() }.buttonStyle(.quiet)
                if let next = edges.first(where:{ !completed.contains($0) && $0 != selected && route($0).supported }) {
                    Button("Next · " + next.rawValue) { select(next) }.buttonStyle(PrimaryButton())
                } else {
                    Button("Finish") { finish(review:true) }.buttonStyle(PrimaryButton())
                }
            }
        } else if item.supported {
            HStack(spacing:14) {
                if !selected.doubleTap && item.match.action.isLevel {
                    Button("Calibrate") { start(calibrate:true) }.buttonStyle(.quiet)
                        .help("Measure a few comfortable slides and get a suggested sensitivity.")
                }
                Button(m.lesson.phase == .stopped ? "Try again" : "Try " + selected.rawValue.lowercased()) {
                    start(calibrate:calibrating && m.lesson.phase == .stopped)
                }.buttonStyle(PrimaryButton()).keyboardShortcut(.defaultAction)
            }
        } else {
            Button("Choose a different gesture") { finish(review:false) }.buttonStyle(.quiet)
        }
    }
}
