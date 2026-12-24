import SwiftUI
import FlowCore

/// The menu uses the same mark and ribbon as the main window. Keep the
/// ribbon still here so an open menu never runs a repeating animation.
struct MenuActionFill: View {
    var stopping = false
    var body: some View {
        let shape = RoundedRectangle(cornerRadius:11)
        let colors = stopping ? [Color(rgb:0xa33628),Color(rgb:0xb83d18)]
                              : [Color(rgb:0x1640ce),Color(rgb:0x0069b4)]
        shape.fill(LinearGradient(colors:colors,startPoint:.leading,endPoint:.trailing))
            .overlay(alignment:.trailing) {
                if !stopping {
                    Ribbon(edge:.right,action:.volume,value:0.89,impulse:0,active:false,still:true)
                        .frame(width:76).offset(x:18,y:9).opacity(0.36)
                        .accessibilityHidden(true).allowsHitTesting(false)
                }
            }
            .clipShape(shape)
            .overlay(shape.strokeBorder(.white.opacity(0.18),lineWidth:0.75))
    }
}

private struct MenuPress: ButtonStyle {
    let still: Bool
    @Environment(\.isEnabled) private var enabled
    @State private var hovering = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(Rectangle())
            .brightness(hovering && enabled ? 0.06:0)
            .opacity(enabled ? (configuration.isPressed ? 0.78:1):0.58)
            .scaleEffect(!still && configuration.isPressed ? 0.975:1)
            .animation(still ? nil:.easeOut(duration:0.12),value:configuration.isPressed)
            .onHover { hovering = $0 }
    }
}

/// Selecting an edge inspects its current assignment. Only the labelled controls
/// below the pad can change playback or levels.
struct MenuContent: View {
    @EnvironmentObject private var m:Workspace
    @ObservedObject var session:Session
    @AppStorage("theme.mode") private var theme = FlowTheme.system.rawValue
    @Environment(\.openWindow) private var open
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.colorScheme) private var scheme
    @State private var edge:Trigger = .right
    @State private var guideExpanded = false

    private var dark: Bool { scheme == .dark }
    private var accent: Color { Color(rgb:dark ? 0x71cdff:0x0759bc) }
    private var secondary: Color { Color(rgb:dark ? 0xb1c4db:0x465a73) }
    private var hairline: Color { Color(rgb:dark ? 0x405675:0xc5d8ec).opacity(0.62) }
    private var backdrop: LinearGradient {
        LinearGradient(colors:dark ? [Color(rgb:0x121f36),Color(rgb:0x0a101e)] :
            [Color(rgb:0xf8fcff),Color(rgb:0xeaf2fc)],startPoint:.topLeading,endPoint:.bottomTrailing)
    }

    init(session: Session, initialEdge: Trigger = .right) {
        self.session = session
        _edge = State(initialValue:initialEdge)
        _guideExpanded = State(initialValue:initialEdge != .right)
    }
    @State private var volume = LevelEdit<SoundSnapshot>()
    @State private var brightness = LevelEdit<ScreenLevel>()
    @State private var review:MenuSession?
    @State private var inventory:HardwareInventory?
    private var busy:Bool { m.showingEveryday || m.everyday.running || session.running || session.capturing || m.draft != nil || m.picker != nil }
    private var locked:Bool { busy || m.paused || m.needsRecovery || m.page.isPracticePage || m.volumeStrip.visible }
    private var interactive:Bool { m.menuPresented && !locked && review == nil }
    private var profile:Profile {
        let front = m.config.profiles.first { $0.id == m.front }
        if let front, front.excluded { return front }
        return m.config.profiles.first { $0.id == (m.pinned ?? m.front) } ?? m.config.profiles[0]
    }
    private var canSetSound: Bool { m.menuCanSetSound && review == nil }
    private var setupTitle: String { m.live ? "Stop & learn" : "Learn" }
    private var sessionNote:String {
        if m.live && profile.excluded { return "This app is excluded" }
        if m.live && m.liveNote == LiveInput.connectedNote {
            if !guideExpanded { return "Close this menu to use gestures." }
            let action = m.config.resolve(edge,app:m.front,pinned:m.pinned).action
            if let issue = MenuSession.issue(action,sound:m.sound.enabled && m.sound.current != nil,display:m.light != nil,playback:Playback.available) {
                return action.rawValue + " · " + issue
            }
            return "Close this menu to use gestures in Controls or another app."
        }
        return m.liveNote
    }
    private var status:String {
        if m.showingEveryday { return "Busy" }
        if m.paused { return m.needsRecovery ? "Recovery" : "Paused" }
        if m.live { return "Stop gestures" }
        if review != nil { return "Cancel" }
        if session.running || session.capturing { return "Busy" }
        if m.page.isPracticePage { return "Open controls" }
        if m.draft != nil { return "Editing" }
        if m.picker != nil { return "Quick Tools" }
        if profile.excluded { return "Excluded" }
        return "Start gestures"
    }
    private func show(_ page:Page? = nil) {
        if let page {
            guard !busy else { return }
            if page.isPracticePage && m.live { m.endLive() }
            if page == .setup { m.lessonEdge = edge }
            if page == .gestures { m.selected = profile.id; m.edge = edge }
            m.page = page
        }
        dismiss()
        open(id:"main")
        NSApp.activate()
    }

    private func cancelReview() {
        review = nil
        inventory = nil
        clearLevels()
    }
    private func sessionButton() {
        guard m.menuPresented else { return }
        if m.live { cancelReview(); m.endLive(); return }
        if review != nil { cancelReview(); return }
        if m.paused { if m.needsRecovery { show(.settings) } else { m.togglePause() }; return }
        guard !busy else { return }
        if m.page.isPracticePage { show(.controls); return }
        if profile.excluded { show(.profiles); return }
        guard let plan = MenuSession.snapshot(m,playback:Playback.available) else { show(.controls); return }
        clearLevels()
        review = plan
    }

    var body:some View {
        VStack(spacing:9) {
            HStack(spacing:8) {
                Wordmark().scaleEffect(0.74,anchor:.leading)
                    .frame(width:110,height:32,alignment:.leading)
                Spacer(minLength:2)
                Button(action:sessionButton) {
                    HStack(spacing:5) {
                        Image(systemName:m.live ? "stop.fill":review != nil ? "xmark":locked || profile.excluded ? "info.circle":"play.fill")
                            .font(.caption.weight(.semibold))
                        Text(status).font(.callout.weight(.semibold)).lineLimit(1)
                    }.padding(.horizontal,12).frame(height:32).foregroundStyle(.white)
                        .background(MenuActionFill(stopping:m.live))
                }.disabled((busy && !m.live && review == nil) || (m.paused && !m.needsRecovery))
                Button { show(.settings) } label: { Image(systemName:"gearshape").font(.title3).frame(width:24,height:28) }
                    .disabled(busy).help("Settings").accessibilityLabel("Settings").keyboardShortcut(",")
                options
            }
            HStack {
                Image(systemName:m.pinned == nil ? "macwindow":"pin.fill").foregroundStyle(accent)
                Text(m.frontName).fontWeight(.medium).lineLimit(1).truncationMode(.middle)
                Spacer()
                Menu {
                    Button("Automatic") { if interactive { m.pinned = nil } }
                    Divider()
                    ForEach(m.config.profiles.filter { !$0.excluded }) { item in
                        Button(item.name) { if interactive { m.pinned = item.id } }
                    }
                } label: {
                    Text((m.pinned == nil ? "Auto · ":"Pinned · ") + profile.name).lineLimit(1)
                }.menuStyle(.borderlessButton).frame(maxWidth:177,alignment:.trailing)
                .foregroundStyle(secondary).disabled(locked || profile.excluded || review != nil)
                .accessibilityLabel("Select live profile")
                .help("Automatic follows the app you’re using. Choose a profile to pin its controls across apps, except excluded ones.")
                .accessibilityValue(profile.excluded ? "Excluded, " + profile.name :
                    (m.pinned == nil ? "Automatic, " : "Pinned, ") + profile.name)
            }.font(.callout).padding(.horizontal,3).frame(height:20)
            if let plan = review {
                MenuSessionReview(plan:plan,inventory:inventory,current:MenuSession.snapshot(m,playback:Playback.available) == plan,
                                  controls:{ show(.controls) },confirm:{
                    guard review == plan,
                          plan.canStart(m,inventory:inventory,playback:Playback.available) else { return }
                    cancelReview()
                    m.enableLive()
                }).task(id:plan) {
                    guard review == plan, plan.hasAction, MenuSession.snapshot(m,playback:Playback.available) == plan else { return }
                    let result = await HardwareInventory.check(Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/ContactSource"))
                    guard !Task.isCancelled, review == plan else { return }
                    inventory = result
                }
            } else {
                panel
            }
            Rectangle().fill(hairline).frame(height:0.75).accessibilityHidden(true)
            HStack {
                Button { show() } label: { Label("Open FLOW",systemImage:"arrow.up.forward.app") }
                Spacer()
                Button { show(.setup) } label: { Label(setupTitle,systemImage:"book") }
                    .disabled(busy || m.paused || review != nil)
                    .help(m.live ? "Stop gestures and open guided setup" : "Learn to use FLOW")
                Spacer()
                Button {
                    cancelReview()
                    if m.needsRecovery { show(.settings) } else { m.togglePause() }
                } label: {
                    Label(m.needsRecovery ? "Recovery":m.paused ? "Resume":"Pause",
                          systemImage:m.paused ? "play.circle":"pause.circle")
                }
            }.font(.callout.weight(.medium)).padding(.horizontal,3).frame(height:23)
                .foregroundStyle(secondary)
        }
        .buttonStyle(MenuPress(still:reduced || m.reduce)).padding(.horizontal,16).padding(.vertical,14).frame(width:366)
        .foregroundStyle(Color(rgb:dark ? 0xeff6ff:0x112344))
        .background(backdrop)
        .animation(reduced || m.reduce ? nil:.easeInOut(duration:0.18),value:edge)
        .onAppear { m.menuPresented = true; if !locked && m.canRefreshDevices { m.refreshDevices() } }
        .onDisappear { m.menuPresented = false; guideExpanded = false; cancelReview() }
        .onChange(of:locked) { _,off in if off { cancelReview() } }
        .onChange(of:m.live) { _,_ in cancelReview() }
        .onChange(of:m.pinned) { _,_ in clearLevels() }
        .onChange(of:m.sound.enabled) { _,_ in volume.cancel() }
    }

    @ViewBuilder private var panel:some View {
        if m.paused {
            Label("Paused. Resume to use the controls.",systemImage:"pause.circle").font(.callout).foregroundStyle(secondary)
        } else if m.page.isPracticePage {
            Label("Open Controls to use your gestures.",systemImage:"hand.raised").font(.callout).foregroundStyle(secondary)
        } else if m.live || (!locked && m.liveNote != "Off") {
            Label(sessionNote,
                  systemImage:m.live && !profile.excluded ? "waveform":"info.circle")
                .font(.callout).lineLimit(2).foregroundStyle(secondary)
                .help(m.live && !m.lastAction.isEmpty ? m.lastAction:sessionNote)
        }
        if !guideExpanded {
            VStack(spacing:7) {
                brightnessRow
                Rectangle().fill(hairline).frame(height:0.75).accessibilityHidden(true)
                soundRow
            }.padding(.horizontal,12).padding(.vertical,10).background(FlowSurface(radius:14))
            HStack(spacing:9) {
                HStack(spacing:10) {
                    playback("Previous track","backward.fill",.previous)
                    playback("Play or pause",m.isPlaying == true ? "pause.fill":m.isPlaying == false ? "play.fill":"playpause.fill",.toggle)
                    playback("Next track","forward.fill",.next)
                }.frame(maxWidth:.infinity,minHeight:40)
                    .background(FlowSurface(radius:14))
                    .disabled(locked || !Playback.available)
                Button {
                    guard interactive else { return }
                    dismiss()
                    m.openTools()
                } label: {
                    Label("Quick Tools",systemImage:"square.grid.2x2.fill")
                        .font(.headline).frame(maxWidth:.infinity,minHeight:40)
                        .foregroundStyle(accent).background(FlowSurface(radius:14))
                }.help("Choose a tool from the active profile.").disabled(locked || m.config.resolve(.shortcut,app:m.front,pinned:m.pinned).action != .tools)
            }
        }
        Button {
            withAnimation(reduced || m.reduce ? nil:.easeOut(duration:0.16)) { guideExpanded.toggle() }
        } label: {
            HStack(spacing:9) {
                Image(systemName:guideExpanded ? "chevron.left" : "hand.draw").foregroundStyle(accent)
                Text(guideExpanded ? "Back to controls" : "Gesture guide").font(.callout.weight(.medium))
                Spacer()
                if !guideExpanded {
                    Text(edge.rawValue).font(.callout).foregroundStyle(secondary)
                }
                if !guideExpanded { Image(systemName:"chevron.right").font(.caption) }
            }.padding(.horizontal,5).frame(height:28).contentShape(Rectangle())
        }.accessibilityValue(guideExpanded ? "Expanded":"Collapsed")
            .help(guideExpanded ? "Show the controls again." : "See the movement for each gesture in the active profile.")
        if guideExpanded {
            EdgeMap(config:m.config,app:m.front,pin:m.pinned,edge:$edge,still:reduced || m.reduce,
                    compact:true,canEdit:!locked && !profile.excluded) {
                guard interactive, !profile.excluded else { return }
                if edge.doubleTap {
                    m.selected = profile.id
                    show(.profiles)
                    m.edit()
                } else { show(.gestures) }
            }
        }
    }

    private var options:some View {
        Menu {
            if m.live { Button("Stop background gestures") { m.endLive() } }
            if m.needsRecovery { Button("Try saved settings") { m.togglePause() } }
            if m.pinned != nil { Button("Use automatic profile") { if interactive { m.pinned = nil } }.disabled(locked || review != nil) }
            Picker("Appearance",selection:Binding(
                get:{ FlowTheme(rawValue:theme) ?? .system },
                set:{ SetupCoordinator.apply($0,to:m) }
            )) {
                ForEach(FlowTheme.allCases,id:\.self) { Text($0.rawValue).tag($0) }
            }
            Toggle("Reduce motion",isOn:$m.reduce)
            if m.sound.enabled {
                Button("Turn off sound controls") { if interactive { m.sound.enabled = false } }
                    .disabled(locked || review != nil || m.sound.pending)
            }
            Button("Refresh devices") { if interactive { clearLevels(); m.refreshDevices() } }.disabled(locked || review != nil)
            Button("Controls") { show(.controls) }.disabled(busy)
            Button("Help & Feedback") {
                guard m.canOpenSupport, review == nil else { return }
                dismiss()
                m.openSupport(using:open)
            }.disabled(!m.canOpenSupport || review != nil)
            Divider()
            Button(m.live ? "Quit FLOW and stop gestures" : "Quit FLOW") {
                NSApp.terminate(nil)
            }.keyboardShortcut("q")
        } label: { Image(systemName:"ellipsis.circle").font(.title3).frame(width:22,height:28) }
            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().accessibilityLabel("More options")
    }

    private func clearLevels() {
        brightness.cancel()
        volume.cancel()
    }
    private func playback(_ title:String,_ icon:String,_ command:MediaCommand) -> some View {
        Button { if interactive && Playback.available { _ = m.media(command) } } label: {
            Image(systemName:icon).font(.body.weight(.semibold)).frame(width:33,height:30)
                .background(Circle().fill(accent.opacity(command == .toggle ? 0.14:0)))
        }.accessibilityLabel(title).help(title)
    }

    private var brightnessRow:some View {
        HStack(spacing:11) {
            Image(systemName:"sun.max.fill").foregroundStyle(Color(rgb:dark ? 0xffc46e:0xb96000)).frame(width:21)
            if let screen = m.light {
                Slider(value:Binding(get:{ max(0.05,brightness.draft ?? screen.value) },set:{ value in
                    guard interactive else { return }
                    brightness.setBrightness(value,from:screen,owner:m)
                }),in:0.05...1,onEditingChanged:{ editing in
                    if editing && interactive { brightness.begin(screen,live:m.config.applyOnLift != true) }
                    else if let level = brightness.end(m.light), interactive, screen == m.light {
                        m.brightness(level,from:screen)
                    }
                }).tint(accent).accessibilityLabel("Built-in display brightness").disabled(locked)
                    .accessibilityValue(LevelReadout.percent(brightness.draft ?? screen.value))
                    .onDisappear { brightness.cancel() }
                Text(LevelReadout.percent(brightness.draft ?? screen.value)).accessibilityHidden(true)
                    .font(.callout.weight(.semibold)).monospacedDigit().frame(width:42,alignment:.trailing)
            } else {
                Text("Built-in brightness unavailable").font(.callout).foregroundStyle(secondary)
                Spacer()
                Button("Retry") { if interactive { m.refreshDevices() } }.foregroundStyle(accent)
                    .disabled(locked).accessibilityLabel("Refresh device status")
            }
        }.frame(height:23)
    }

    private var soundRow:some View {
        HStack(spacing:11) {
            if m.sound.enabled, let current = m.sound.current {
                Button { if interactive && !m.sound.pending && current.canMute { m.sound.toggleMute(from:current) } } label: {
                    Image(systemName:current.muted ? "speaker.slash.fill":"speaker.wave.2.fill")
                        .foregroundStyle(accent).frame(width:21,height:23)
                }.accessibilityLabel(current.muted ? "Unmute":"Mute").disabled(locked || m.sound.pending || !current.canMute)
                Slider(value:Binding(get:{volume.draft ?? current.value},set:{ value in
                    guard interactive else { return }
                    volume.setVolume(value,from:current,sound:m.sound)
                }),in:0...1,onEditingChanged:{ editing in
                    if editing && interactive { volume.begin(current,live:m.config.applyOnLift != true) }
                    else if let level = volume.end(m.sound.current), interactive, m.sound.enabled,
                            !m.sound.pending, !current.muted, current == m.sound.current {
                        m.sound.apply(level,from:current)
                    }
                }).tint(accent).disabled(locked || m.sound.pending || current.muted).accessibilityLabel("Volume")
                    .accessibilityValue(LevelReadout.volume(volume.draft ?? current.value,muted:current.muted))
                    .onDisappear { volume.cancel() }
                Text(LevelReadout.percent(volume.draft ?? current.value)).accessibilityHidden(true)
                    .font(.callout.weight(.semibold)).monospacedDigit().frame(width:42,alignment:.trailing)
            } else {
                Image(systemName:"speaker.wave.2.fill").foregroundStyle(accent).frame(width:21)
                Text(m.sound.status == "Sound controls off" ? "Volume and mute are off" : "Sound unavailable")
                    .font(.callout).foregroundStyle(secondary).help(m.sound.status)
                Spacer()
                if m.live {
                    Button("Controls") { show(.controls) }
                        .font(.callout.weight(.semibold)).foregroundStyle(accent)
                        .disabled(locked).help("Turn on Sound in Controls")
                } else {
                    Button {
                        guard canSetSound else { return }
                        m.enableMenuSound()
                    } label: {
                        Text(m.sound.status == "Sound controls off" ? "Enable" : "Retry")
                            .font(.callout.weight(.semibold)).foregroundStyle(accent)
                            .padding(.horizontal,10).frame(height:23).background(accent.opacity(0.12),in:Capsule())
                    }.disabled(locked || m.sound.pending)
                        .accessibilityLabel("Enable volume and mute for this session")
                        .help("Show volume controls for this session. Your volume stays the same.")
                }
            }
        }.frame(height:23)
    }
}
