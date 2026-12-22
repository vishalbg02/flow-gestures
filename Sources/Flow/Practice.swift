import SwiftUI
import FlowCore

struct Practice: View {
    @EnvironmentObject var m: Workspace
    @ObservedObject var session: Session
    var guided: Bool { m.guided }
    var selected: Trigger { guided ? .right:m.edge }
    var tuning: Tuning { LiveRoute(selected,config:m.config,app:m.selected,pinned:nil).tuning }
    var match: Match { guided ? Config().resolve(.right,app:"*"):m.config.resolve(selected,app:m.selected) }
    var turnInstruction:String {
        if tuning.centerTurn { return "Start at the very bottom center without a key. Move up a little, then left or right by a fifth of the pad and lift." }
        if selected.vertical { return "Move about 8% toward the center, then slide up or down without lifting. No key needed." }
        return "Hold \(tuning.key?.rawValue ?? "Option") just before touching the middle of the edge. Slide \(selected == .top ? "down" : "up") a little, then turn left or right. Lift before releasing the key."
    }
    var tapInstruction: String {
        let spot = selected == .media ? "middle of the bottom edge" : "top-right corner"
        let route = LiveRoute(selected,config:m.config,app:m.selected,pinned:nil)
        return route.instruction + " at the " + spot + ". Keep any required key held through both taps."
    }
    @State private var more = false
    private var easy: Bool {
        !guided && selected.vertical && tuning.usesTurn && match.action != .off && match.action != .zoom
    }
    var body: some View {
        if easy && !more {
            TurnLesson(session:session,edge:selected,more:$more)
            if !session.running { PracticeReasonPanel() }
        } else {
            if easy && !session.running {
                Button("Back to two turns",systemImage:"chevron.left") { more = false }.buttonStyle(.link)
            }
            advanced
        }
    }
    @ViewBuilder private var advanced: some View {
        Heading("Physical trackpad",guided ? "Guided practice uses a sample Option + Volume rule. Your profiles and pins are ignored. No actions run." : "Follow the cues here. Volume, pointer filtering and tool launches stay off.")
        HStack {
            Picker("Mode",selection:$m.guided) {
                Text("Guided confirmation").tag(true)
                Text("Movement check").tag(false)
            }.labelsHidden().pickerStyle(.segmented).frame(maxWidth:300).disabled(session.running)
            Spacer()
            if !guided {
                Picker("Edge",selection:$m.edge) { ForEach(Studio.edges + [.corner,.media]) { Text($0.rawValue).tag($0) } }.labelsHidden().frame(width:135).disabled(session.running)
            }
        }
        HStack(spacing:20) {
            GlassPad(edge:selected,action:match.action,value:session.level,label:Studio.readout(match,level:session.level,reverse:m.config.reverse),active:session.point != nil,contact:session.point,showMeter:false)
                .overlay {
                    if !guided && tuning.usesTurn && !selected.doubleTap && match.action != .off &&
                        (!session.running || (session.checking && session.checks.count < 2 && !session.settled && session.point == nil)) {
                        TurnGuide(edge:selected,up:session.running ? session.checks.isEmpty : nil)
                    }
                }
                .aspectRatio(1.69,contentMode:.fit)
                .frame(minWidth:184,maxWidth:300)
            VStack(alignment:.leading,spacing:13) {
                if session.running {
                    HStack {
                        if session.checking { Text("MOVEMENT \(min(7,session.checks.count+(session.settled ? 0:1))) / 7") }
                        else if let intro = session.intro {
                            Text(intro == .slide ? "EXAMPLE 1 / 2" : "EXAMPLE 2 / 2")
                        } else {
                            Text(guided ? "STEP \(min(Session.tasks.count,session.scores.count+1)) / \(Session.tasks.count)":"\(session.count) MATCHES")
                        }
                        Spacer()
                        if guided || session.checking { Text("AT YOUR PACE") }
                        else { Text("\(session.seconds)s").monospacedDigit() }
                    }.font(.caption.bold()).tracking(1.1).foregroundStyle(.cyan)
                    Text(session.checking && (session.settled || session.capturing && !session.pausedForReading && !session.status.hasPrefix("Connecting")) ? session.checkCue : guided ? session.prompt : session.status).font(.title3.bold()).fixedSize(horizontal:false,vertical:true)
                    if guided && session.intro == nil { ProgressView(value:Double(session.scores.count),total:Double(Session.tasks.count)).tint(.cyan) }
                    if session.settled {
                        Button(session.checks.count == 7 ? "Finish ↵":"Next ↵") { session.nextCheck() }.buttonStyle(PrimaryButton()).keyboardShortcut(.defaultAction)
                    } else if session.pausedForReading {
                        Button("Resume") { session.resumeReading() }.buttonStyle(PrimaryButton())
                    } else if let direction = session.pendingDirection {
                        Label("Preview • Volume \(direction)",systemImage:"speaker.wave.2")
                            .font(.headline).foregroundStyle(.cyan).monospacedDigit()
                        HStack {
                            Button("Confirm ↵") { session.respond(.confirmed) }
                                .buttonStyle(PrimaryButton()).keyboardShortcut(.defaultAction)
                            Button("Skip") { session.respond(.dismissed) }.controlSize(.large)
                        }
                    } else {
                        Text(!guided && tuning.key == nil ? "No key needed" : session.fresh ? "Fresh press" : session.held ? "Key held":"Key released").font(.callout).foregroundStyle(.white.opacity(0.8))
                    }
                    Button("Stop") { session.stop() }.keyboardShortcut(.cancelAction).controlSize(.large)
                } else {
                    Text(guided ? "Practice at your pace" : selected.doubleTap ? "Practice two taps" : "Check your own movements").font(.title2.bold())
                    Text(match.action == .off ? "Disabled for \(m.profile.name). Open “Why this rule?” below." : !guided && selected.doubleTap ? tapInstruction : guided ? "Two examples, then eight movements. Read each cue before you move. Every preview waits for your choice." : "\(tuning.caption) on the \(selected.rawValue.lowercased()). \(tuning.usesTurn ? turnInstruction : tuning.fresh ? "Touch within half a second of pressing the key." : "Start with a clean contact.")")
                        .foregroundStyle(.white.opacity(0.84)).fixedSize(horizontal:false,vertical:true)
                    if !guided && !selected.doubleTap && match.action != .zoom {
                        Text("Two slides and five ordinary movements. Only the latest completed summary is saved locally.").font(.callout).fixedSize(horizontal:false,vertical:true)
                        Button {
                            session.start(config:m.config,app:m.selected,guided:false,edge:selected,check:true)
                        } label: { Label("Start movement check",systemImage:"play.fill") }
                            .buttonStyle(PrimaryButton()).disabled(m.paused || match.action == .off)
                    }
                    Button {
                        session.start(config:m.config,app:m.selected,guided:guided,edge:selected)
                    } label: {
                        Text(guided ? "Start guided confirmation" : "Free practice")
                    }.controlSize(.large).disabled(m.paused || match.action == .off)
                }
            }.frame(maxWidth:.infinity,alignment:.leading)
        }.padding(23).frame(minHeight:218)
        .background(LinearGradient(colors:[Color(red:0.05,green:0.12,blue:0.22),Color(red:0.08,green:0.24,blue:0.37)],startPoint:.topLeading,endPoint:.bottomTrailing),in:RoundedRectangle(cornerRadius:20))
        .foregroundStyle(.white)
        if !guided && !session.running { PracticeReasonPanel() }
        if !guided && !session.running && Studio.edges.contains(selected) {
            if !session.quickTurn && !session.checks.isEmpty {
                Card {
                    Text(session.status).font(.headline)
                    Text(session.checkContext).foregroundStyle(.secondary)
                    if !session.report.isEmpty { Button("Show local summary") { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath:session.report)]) } }
                    ForEach(session.checks,id:\.self) { row in Text(row).font(.callout) }
                }
            }
            SafetyCheck()
        }
        Card {
            Text(session.status).font(.headline)
            if guided && !session.running && session.scores.isEmpty {
                Button("Try the buttons only") {
                    session.start(config:m.config,app:m.selected,guided:true,examplesOnly:true)
                }.buttonStyle(.link)
            }
            if session.guided && guided && !session.scores.isEmpty {
                Text(session.summary).monospacedDigit().lineSpacing(4)
                if !session.report.isEmpty {
                    Button("Show local report") { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath:session.report)]) }
                }
            }
            if !session.result.isEmpty && session.running && !guided {
                Text(session.result).font(.title3.bold())
                if m.config.hud { ProgressView(value:session.level).tint(Color.flow) }
                Text(session.explanation).foregroundStyle(.secondary)
            }
            Text(match.action == .off ? "To try a different rule, choose another profile or edge above." : session.checking ? "Follow the cue above. Lift fully between movements. Compact results stay here until you start another practice session." : guided ? "Keep FLOW in front. Start halfway up the right edge. Move about a fifth of the trackpad height, then lift before releasing Option. Confirm a matching slide. Skip any preview when pointing." : selected.doubleTap ? tapInstruction : tuning.usesTurn ? turnInstruction : "Start with one finger near the middle of the \(selected.rawValue.lowercased()). Move \(selected.vertical ? "up or down":"left or right") to preview \(match.action.rawValue). Keep any required key held through lift.")
                .fixedSize(horizontal:false,vertical:true)
            Text(guided ? "After both examples, FLOW connects to the built-in trackpad through a private macOS framework. Capture pauses while you decide. Switching apps ends practice. Only completed scores are saved locally." : "Start connects to the built-in trackpad through a private macOS framework. Switching apps ends capture.").font(.callout).foregroundStyle(.secondary)
        }
    }
}

enum PreferencePane:String,CaseIterable {
    case general = "General", feedback = "Feedback", tools = "Quick Tools", updates = "Updates", recovery = "Recovery"
}

struct Preferences: View {
    @EnvironmentObject var m: Workspace
    @State private var selection: PreferencePane = .general
    var body: some View {
        if m.paused { PausedRecoveryView() }
        Picker("Settings section",selection:$selection) {
            ForEach(PreferencePane.allCases,id:\.self) { pane in
                Text(pane.rawValue).tag(pane)
            }
        }.labelsHidden().pickerStyle(.segmented).controlSize(.large)
            .accessibilityLabel("Settings section")
        PreferenceContent(selection:selection)
    }
}

struct PreferenceContent:View {
    @EnvironmentObject var m:Workspace
    let selection:PreferencePane
    var body:some View {
        switch selection {
        case .general:
            MaintenanceView()
            voiceOver
        case .feedback:
            FeedbackSettings()
        case .tools:
            shortcut
            ScreenEdgeSettings()
        case .updates:
            MaintenanceView(updates:true)
        case .recovery:
            recovery
        }
    }

    @ViewBuilder private var voiceOver:some View {
        // Leaving the app to enable VoiceOver must never leave the sample
        // check running alongside live effects. Swapping branches resets it.
        if m.live {
            Card {
                Label("VoiceOver check",systemImage:"accessibility").font(.headline)
                    .accessibilityAddTraits(.isHeader)
                Text("Stop background gestures before trying the sample slider. This also turns off sound controls and pointer stabilization.")
                Button("Stop background gestures") { m.endLive() }
            }
        } else {
            VoiceOverGuide(enabled:m.voiceOverEnabled)
        }
    }

    private var shortcut:some View {
        Card {
            Toggle("Open Quick Tools with ⌃⌥Space",isOn:Binding(get:{m.config.shortcut},set:{ flag in
                var next = m.config; next.shortcut = flag; m.commit(next)
            }))
            .accessibilityLabel("Open Quick Tools with Control Option Space")
            .disabled(m.voiceOverEnabled && !m.config.shortcut)
            if m.voiceOverEnabled {
                Text(QuickToolsShortcutState.voiceOverHelp)
                    .fixedSize(horizontal:false,vertical:true)
                if m.config.shortcut {
                    Text("FLOW will try to restore this shortcut when VoiceOver stops. Turn it off here to keep it disabled.")
                        .foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                }
            } else {
                Text("Shortcut • \(m.shortcutStatus)").foregroundStyle(.secondary)
            }
            Divider()
            Text("Closing the main window keeps FLOW in the menu bar. Pause to release the shortcut and stop practice.").fixedSize(horizontal:false,vertical:true)
        }
    }

    @ViewBuilder private var recovery:some View {
        Card {
            Label("Practice",systemImage:"hand.draw").font(.headline)
            Text("Right edge  ·  \(m.config.tuning(for:.right,app:m.selected).caption)  ·  \(Int((m.config.width*100).rounded()))% edge width")
            Button("Configure gestures…") { m.edit() }
            Button("Run guided confirmation") { m.guided = true; m.page = .test }.disabled(m.paused)
        }
        Card {
            Label("Settings recovery",systemImage:"clock.arrow.circlepath").font(.headline)
            Text("Review a copy before replacing your settings.").foregroundStyle(.secondary)
            Button("Review previous settings…") { m.reviewPreviousSettings() }.disabled(!m.canUndo || m.paused)
            Button("Review factory settings…") { m.selected = "*"; m.editorTab = 3; m.draft = Config.factory }.disabled(m.needsRecovery)
        }
        Button("Diagnostics") { m.page = .diagnostics }
    }
}
struct Diagnostics: View {
    @EnvironmentObject var m: Workspace
    var body: some View {
        Heading("System status","Local development build • \(ProcessInfo.processInfo.operatingSystemVersionString)")
        DeviceStatus()
        Card {
            LabeledContent("Input source",value:FileManager.default.isExecutableFile(atPath:Bundle.main.bundlePath+"/Contents/Helpers/ContactSource") ? "Bundled · built-in trackpad":"Unavailable")
            LabeledContent("Capture",value:m.live ? m.liveNote:m.runtime.capturing ? "Practice":"Stopped")
            LabeledContent("Volume control",value:m.sound.enabled ? m.sound.status : "Off")
            LabeledContent("Built-in brightness",value:m.light == nil ? "Unavailable":"Available")
            LabeledContent("Media controls",value:Playback.available ? m.player:"Unavailable")
            LabeledContent("Pointer filter",value:m.stabilize ? "Requested for slides" : "Off")
            LabeledContent("Keyboard shortcut",value:m.shortcutStatus)
            LabeledContent("Accessibility",value:AXIsProcessTrusted() ? "Allowed" : "Optional for pointer stabilization")
            Divider()
            SupportReportButton()
        }
        Card {
            Text("Last session").font(.headline)
            Text(m.runtime.status)
            if !m.runtime.scores.isEmpty { Text(m.runtime.summary) }
            if let last = m.runtime.lastTurns {
                Text("\(last.edge) · \(last.upAttempts) up attempts · \(last.downAttempts) down attempts")
                if let up = last.upRetries, let down = last.downRetries {
                    ForEach(TurnMiss.allCases,id:\.rawValue) { issue in
                        let a = up[issue.rawValue,default:0], b = down[issue.rawValue,default:0]
                        if a+b > 0 {
                            Text("\(a) up · \(b) down  —  " + issue.tip(edge:Trigger(rawValue:last.edge) ?? .right,up:a >= b))
                                .foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                        }
                    }
                } else {
                    Text("This earlier run saved counts only.").foregroundStyle(.secondary)
                }
            }
            Text("Physical capture uses an experimental private macOS framework. Check your rules before enabling background gestures.").foregroundStyle(.secondary)
            Button("Check all gestures") { m.page = .audit }.disabled(m.paused)
            if FileManager.default.fileExists(atPath:Session.folder.path) {
                Button("Show practice reports") { NSWorkspace.shared.open(Session.folder) }
            }
        }
    }
}
