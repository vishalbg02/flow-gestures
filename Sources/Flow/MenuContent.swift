import SwiftUI
import FlowCore

/// For the few controls in the menu that are not a kit button.
private struct MenuPress: ButtonStyle {
    let still: Bool
    @Environment(\.isEnabled) private var enabled
    @State private var hovering = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(Rectangle())
            .opacity(enabled ? (configuration.isPressed ? 0.7:hovering ? 0.85:1):0.5)
            .animation(still ? nil:Ink.quick,value:hovering)
            .onHover { hovering = $0 }
    }
}

/// White paper on the blue slab, for the one action offered while gestures run.
private struct MenuStop: ButtonStyle {
    let still: Bool
    @State private var hover = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.system(size:13,weight:.bold)).foregroundStyle(Ink.action)
            .padding(.leading,13).padding(.trailing,18).frame(height:34)
            .background(.white.opacity(configuration.isPressed ? 0.8:hover ? 0.92:1),in:Cut())
            .contentShape(Rectangle()).animation(still ? nil:Ink.quick,value:hover).onHover { hover = $0 }
    }
}

/// Selecting an edge inspects its current assignment. Only the labelled controls
/// below the pad can change playback or levels.
struct MenuContent: View {
    @ObservedObject private var awake = StayAwake.shared
    @EnvironmentObject private var m:Workspace
    @ObservedObject var session:Session
    @AppStorage("theme.mode") private var theme = FlowTheme.system.rawValue
    @Environment(\.openWindow) private var open
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.colorScheme) private var scheme
    @State private var edge:Trigger = .right
    @State private var guideExpanded = false
    @State private var tab: MenuTab

    private var still: Bool { reduced || m.reduce }
    private var accent: Color { Ink.accent(scheme) }

    init(session: Session, initialEdge: Trigger = .right, initialTab: MenuTab = .controls) {
        self.session = session
        _tab = State(initialValue:initialTab)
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
            let match = m.config.resolve(edge,app:m.front,pinned:m.pinned), action = match.action
            if action.needsDetail && match.detail == nil { return match.title }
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
    /// The open panel holds gestures back, so close it as they start.
    private func start() {
        cancelReview()
        m.startAgain()
        guard m.live else { return }
        dismiss()
        m.menuPresented = false
        m.returnFocus()
    }
    private func sessionButton() {
        guard m.menuPresented else { return }
        if m.live { cancelReview(); m.endLive(); return }
        if review != nil { cancelReview(); return }
        if m.paused { if m.needsRecovery { show(.settings) } else { resume() }; return }
        guard !busy else { return }
        if m.page.isPracticePage { show(.controls); return }
        if profile.excluded { show(.profiles); return }
        if m.startedBefore { start(); return }
        guard let plan = MenuSession.snapshot(m,playback:Playback.available) else { show(.controls); return }
        clearLevels()
        review = plan
    }

    private func resume() {
        m.togglePause()
        guard m.live else { return }
        dismiss()
        m.menuPresented = false
        m.returnFocus()
    }

    private var headline:String {
        m.live ? "Gestures on":m.paused ? "Paused":"Gestures off"
    }
    private var note:String {
        if m.paused { return m.needsRecovery ? "Open Recovery to restore your settings.":"Resume to use the controls." }
        if m.page.isPracticePage { return "Open Controls to use your gestures." }
        if m.live || (!locked && m.liveNote != "Off") { return sessionNote }
        return profile.excluded ? "This app is excluded":"Start to use your trackpad edges."
    }

    /// The state is the slab itself: solid blue while FLOW reads the trackpad.
    private var stateSlab:some View {
        HStack(spacing:10) {
            VStack(alignment:.leading,spacing:3) {
                Text(headline).font(Ink.title(15)).lineLimit(1).minimumScaleFactor(0.8)
                Text(note).font(.system(size:12)).lineLimit(3).fixedSize(horizontal:false,vertical:true).opacity(m.live ? 0.92:0.72)
                    .help(m.live && !m.lastAction.isEmpty ? m.lastAction:note)
            }.frame(maxWidth:.infinity,alignment:.leading)
            let blocked = busy && !m.live && review == nil
            if m.live {
                Button(action:sessionButton) { Label(status,systemImage:"stop.fill") }.buttonStyle(MenuStop(still:still))
            } else if m.paused && !m.needsRecovery && !blocked {
                Button(action:sessionButton) { Label("Resume",systemImage:"play.fill") }.buttonStyle(PrimaryButton())
            } else if review != nil || blocked || locked || profile.excluded {
                Button(status,action:sessionButton).buttonStyle(.quiet).disabled(blocked)
            } else {
                Button(action:sessionButton) { Label(status,systemImage:"play.fill").lineLimit(1).fixedSize() }.buttonStyle(PrimaryButton())
            }
        }.fixedSize(horizontal:false,vertical:true)
        .foregroundStyle(m.live ? Color.white:.primary)
        .padding(.leading,14).padding(.trailing,m.live ? 26:14).padding(.vertical,12)
        .background {
            // On: the bright face of the ribbon. Off: a plain sheet on the fold.
            if m.live { Cut(radius:14).fill(Ink.action) } else { Sheet(radius:14).fill(Ink.card(scheme)) }
        }
    }

    var body:some View {
        VStack(spacing:10) {
            HStack(spacing:4) {
                FlowMark(onFold:true).frame(width:29,height:25)
                Text("FLOW").font(Ink.title(18)).padding(.leading,6).accessibilityAddTraits(.isHeader)
                Spacer(minLength:2)
                Button { show(.settings) } label: { Image(systemName:"gearshape.fill").font(.system(size:14,weight:.semibold)) }
                    .buttonStyle(PaperIconButton())
                    .disabled(busy).help("Settings").accessibilityLabel("Settings").keyboardShortcut(",")
                options
                Button { NSApp.terminate(nil) } label: { Image(systemName:"power").font(.system(size:14,weight:.bold)) }
                    .buttonStyle(PaperIconButton()).keyboardShortcut("q")
                    .help("Quit FLOW. Gestures stop until you open it again.").accessibilityLabel("Quit FLOW")
            }.foregroundStyle(.white).environment(\.colorScheme,.dark)
            stateSlab
            if review == nil && !guideExpanded && tab == .controls { AccessCard(compact:true) }
            if awake.on {
                HStack(spacing:7) {
                    Image(systemName:Action.awake.icon).font(.system(size:12,weight:.bold)).foregroundStyle(accent)
                    Text("Keeping your Mac awake").fontWeight(.semibold)
                    Spacer()
                    Button("Turn off") { awake.stop() }.buttonStyle(.quietSmall)
                }.font(.callout).padding(.horizontal,4)
            }
            HStack(spacing:7) {
                Image(systemName:m.pinned == nil ? "macwindow":"pin.fill").font(.system(size:12,weight:.bold)).foregroundStyle(accent)
                Text(m.frontName).fontWeight(.semibold).lineLimit(1).truncationMode(.middle)
                Spacer()
                Menu {
                    Button("Automatic") { if interactive { m.pinned = nil } }
                    Divider()
                    ForEach(m.config.profiles.filter { !$0.excluded }) { item in
                        Button(item.name) { if interactive { m.pinned = item.id } }
                    }
                } label: {
                    HStack(spacing:5) {
                        Text((m.pinned == nil ? "Auto · ":"Pinned · ") + profile.name).lineLimit(1)
                        Image(systemName:"chevron.down").font(.system(size:9,weight:.bold))
                    }.frame(height:28).padding(.leading,8).contentShape(Rectangle())
                }.menuStyle(.button).buttonStyle(MenuPress(still:still)).menuIndicator(.hidden).frame(maxWidth:177,alignment:.trailing)
                .disabled(locked || profile.excluded || review != nil)
                .accessibilityLabel("Select live profile")
                .help("Automatic follows the app you’re using. Choose a profile to pin its controls across apps, except excluded ones.")
                .accessibilityValue(profile.excluded ? "Excluded, " + profile.name :
                    (m.pinned == nil ? "Automatic, " : "Pinned, ") + profile.name)
            }.font(.callout).padding(.horizontal,4).frame(height:22)
            if let plan = review {
                MenuSessionReview(plan:plan,inventory:inventory,current:MenuSession.snapshot(m,playback:Playback.available) == plan,
                                  controls:{ show(.controls) },confirm:{
                    guard review == plan,
                          plan.canStart(m,inventory:inventory,playback:Playback.available) else { return }
                    start()
                }).task(id:plan) {
                    guard review == plan, plan.hasAction, MenuSession.snapshot(m,playback:Playback.available) == plan else { return }
                    let result = await HardwareInventory.check(Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/ContactSource"))
                    guard !Task.isCancelled, review == plan else { return }
                    inventory = result
                }
            } else {
                panel
            }
            HStack(spacing:0) {
                Button { show() } label: { Label("Open FLOW",systemImage:"arrow.up.forward.app.fill") }
                Spacer(minLength:4)
                Button { show(.setup) } label: { Label(setupTitle,systemImage:"book.fill") }
                    .disabled(busy || m.paused || review != nil)
                    .help(m.live ? "Stop gestures and open guided setup" : "Learn to use FLOW")
                Spacer(minLength:4)
                Button {
                    cancelReview()
                    if m.needsRecovery { show(.settings) } else { resume() }
                } label: {
                    Label(m.needsRecovery ? "Recovery":m.paused ? "Resume":"Pause",
                          systemImage:m.paused ? "play.fill":"pause.fill")
                }
            }.buttonStyle(.quietSmall)
        }
        .buttonStyle(MenuPress(still:still)).padding(14).frame(width:366)
        .background(alignment:.top) {
            ZStack(alignment:.top) {
                FlowCanvas()
                Ink.fold.frame(height:92).overlay(alignment:.bottomLeading) {
                    FlowMark(mono:Color(rgb:0x1212a6)).frame(width:230,height:200).offset(x:120,y:96)
                }.clipped()
            }
        }
        .animation(still ? nil:Ink.glide,value:edge)
        .onAppear { m.menuPresented = true; if m.canRefreshDevices { m.refreshAccess() }; if !locked && m.canRefreshDevices { m.refreshDevices() } }
        .background(PanelWatch { open in m.menuPresented = open; if !open { m.returnFocus() } })
        .onDisappear { m.menuPresented = false; m.returnFocus(); guideExpanded = false; cancelReview() }
        .onChange(of:locked) { _,off in if off { cancelReview() } }
        .onChange(of:m.live) { _,_ in cancelReview() }
        .onChange(of:m.pinned) { _,_ in clearLevels() }
        .onChange(of:m.sound.enabled) { _,_ in volume.cancel() }
    }

    @ViewBuilder private var panel:some View {
        if !guideExpanded {
            CutTabs("Menu section",MenuTab.allCases.map { ($0,$0.rawValue) },selection:$tab,wide:true)
        }
        if tab == .gestures && !guideExpanded {
            MenuGestures(profile:profile,still:still,allowed:{ interactive && !profile.excluded },edit:editGesture)
                .disabled(locked || profile.excluded)
        } else if tab == .feel && !guideExpanded {
            MenuFeel(allowed:{ interactive }).disabled(locked)
        } else if tab == .haptics && !guideExpanded {
            MenuHaptics(allowed:{ interactive }).disabled(locked)
        } else {
            controls
        }
    }

    private func editGesture(_ trigger: Trigger) {
        guard interactive, !profile.excluded else { return }
        edge = trigger
        if trigger.doubleTap {
            m.selected = profile.id
            show(.profiles)
            m.edit()
        } else { show(.gestures) }
    }

    @ViewBuilder private var controls:some View {
        if !guideExpanded {
            VStack(spacing:6) {
                brightnessRow
                soundRow
            }
            HStack(spacing:10) {
                HStack(spacing:2) {
                    playback("Previous track","backward.fill",.previous)
                    playback("Play or pause",m.isPlaying == true ? "pause.fill":m.isPlaying == false ? "play.fill":"playpause.fill",.toggle)
                    playback("Next track","forward.fill",.next)
                }.padding(4).frame(maxWidth:.infinity).background(FlowSurface(radius:12))
                    .disabled(locked || !Playback.available)
                Button {
                    guard interactive else { return }
                    dismiss()
                    m.openTools()
                } label: {
                    Label("Quick Tools",systemImage:"square.grid.2x2.fill").frame(maxWidth:.infinity,maxHeight:.infinity)
                }.buttonStyle(.quiet).frame(height:42).help("Choose a tool from the active profile.").disabled(locked || m.config.resolve(.shortcut,app:m.front,pinned:m.pinned).action != .tools)
            }
        }
        Button {
            withAnimation(still ? nil:Ink.glide) { guideExpanded.toggle() }
        } label: {
            HStack(spacing:9) {
                Image(systemName:guideExpanded ? "chevron.left" : "hand.draw.fill").font(.system(size:13,weight:.bold)).foregroundStyle(accent).frame(width:18)
                Text(guideExpanded ? "Back to controls" : "Gesture guide").font(.system(size:13,weight:.semibold))
                Spacer()
                if !guideExpanded {
                    Text(edge.rawValue).font(.callout).foregroundStyle(Color.soft)
                    Image(systemName:"chevron.right").font(.system(size:11,weight:.bold)).foregroundStyle(Color.soft)
                }
            }.frame(height:32)
        }.buttonStyle(PaperRow(still:still)).accessibilityValue(guideExpanded ? "Expanded":"Collapsed")
            .help(guideExpanded ? "Show the controls again." : "See the movement for each gesture in the active profile.")
        if guideExpanded {
            EdgeMap(config:m.config,app:m.front,pin:m.pinned,edge:$edge,still:still,
                    compact:true,canEdit:!locked && !profile.excluded) { editGesture(edge) }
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
        } label: { Image(systemName:"ellipsis").font(.system(size:15,weight:.bold)) }
            // The borderless style only answers on the dots themselves.
            .menuStyle(.button).buttonStyle(PaperIconButton()).menuIndicator(.hidden).fixedSize()
            .help("More options").accessibilityLabel("More options")
    }

    private func clearLevels() {
        brightness.cancel()
        volume.cancel()
    }
    private func playback(_ title:String,_ icon:String,_ command:MediaCommand) -> some View {
        Button { if interactive && Playback.available { _ = m.media(command) } } label: {
            Image(systemName:icon).font(.system(size:14,weight:.bold)).frame(maxWidth:.infinity)
        }.buttonStyle(MediaPress(main:command == .toggle)).accessibilityLabel(title).help(title)
    }
    /// A row without a level: the reason on the left, one way forward on the right.
    private func plainRow<Control:View>(_ symbol:String,_ text:String,@ViewBuilder control:() -> Control) -> some View {
        HStack(spacing:10) {
            Image(systemName:symbol).font(.system(size:15,weight:.bold)).frame(width:22)
            Text(text).font(.system(size:13,weight:.semibold)).lineLimit(1).minimumScaleFactor(0.85)
            Spacer(minLength:4)
            control().buttonStyle(.quietSmall)
        }.padding(.leading,14).padding(.trailing,18).frame(height:42)
            .background(Ink.card(scheme),in:Block(trailing:true,radius:12))
    }

    @ViewBuilder private var brightnessRow:some View {
        if let screen = m.light {
            let value = brightness.draft ?? screen.value
            LevelTile(title:"Brightness",symbol:"sun.max.fill",label:DisplayLight.name(screen.display) + " brightness",
                      value:Binding(get:{ max(0.05,brightness.draft ?? screen.value) },set:{ value in
                guard interactive else { return }
                brightness.setBrightness(value,from:screen,owner:m)
            }),range:0.05...1,percent:LevelPreview(level:value).percent,valueText:LevelReadout.percent(value),warm:true,
                      waiting:brightness.draft != nil && m.config.applyOnLift == true,still:still,compact:true,
                      shape:Block(trailing:true,radius:12),onEditingChanged:{ editing in
                if editing && interactive { brightness.begin(screen,live:m.config.applyOnLift != true) }
                else if let level = brightness.end(m.light), interactive, screen == m.light {
                    m.brightness(level,from:screen)
                }
            },onCancel:{ brightness.cancel() })
                .frame(height:42).help("Drag to adjust " + DisplayLight.name(screen.display)).disabled(locked)
                .onDisappear { brightness.cancel() }
        } else {
            plainRow("sun.max.fill","Brightness unavailable") {
                Button("Retry") { if interactive { m.refreshDevices() } }
                    .disabled(locked).accessibilityLabel("Refresh device status")
            }
        }
    }

    @ViewBuilder private var soundRow:some View {
        if m.sound.enabled, let current = m.sound.current {
            let value = volume.draft ?? current.value
            HStack(spacing:6) {
                LevelTile(title:current.muted ? "Muted":"Volume",symbol:current.muted ? "speaker.slash.fill":"speaker.wave.2.fill",label:"Volume",
                          value:Binding(get:{volume.draft ?? current.value},set:{ value in
                    guard interactive else { return }
                    volume.setVolume(value,from:current,sound:m.sound)
                }),percent:LevelPreview(level:min(1,max(0,value))).percent,valueText:LevelReadout.volume(value,muted:current.muted),
                          muted:current.muted,waiting:volume.draft != nil && m.config.applyOnLift == true,still:still,compact:true,
                          shape:Block(trailing:true,radius:12),onEditingChanged:{ editing in
                    if editing && interactive { volume.begin(current,live:m.config.applyOnLift != true) }
                    else if let level = volume.end(m.sound.current), interactive, m.sound.enabled,
                            !m.sound.pending, !current.muted, current == m.sound.current {
                        m.sound.apply(level,from:current)
                    }
                },onCancel:{ volume.cancel() })
                    .help("Drag to adjust the volume").disabled(locked || m.sound.pending || current.muted)
                    .onDisappear { volume.cancel() }
                Button { if interactive && !m.sound.pending && current.canMute { m.sound.toggleMute(from:current) } } label: {
                    Image(systemName:current.muted ? "speaker.wave.2.fill":"speaker.slash.fill").font(.system(size:14,weight:.bold))
                }.buttonStyle(CutIconButton(size:42)).accessibilityLabel(current.muted ? "Unmute":"Mute").help(current.muted ? "Unmute":"Mute")
                    .disabled(locked || m.sound.pending || !current.canMute)
            }.frame(height:42)
        } else {
            let off = m.sound.status == "Sound controls off"
            plainRow("speaker.wave.2.fill",off ? "Volume control is off":"Sound unavailable") {
                if m.live {
                    Button("Controls") { show(.controls) }
                        .disabled(locked).help("Turn on Sound in Controls")
                } else {
                    Button(off ? "Turn on":"Retry") {
                        guard canSetSound else { return }
                        m.enableMenuSound()
                    }.disabled(locked || m.sound.pending)
                        .accessibilityLabel("Enable volume and mute for this session")
                        .help("Show volume controls for this session. Your volume stays the same.")
                }
            }.help(m.sound.status)
        }
    }
}

/// Follows the panel's real window. A closed panel that never reports its
/// disappearance would otherwise hold back every gesture.
private struct PanelWatch: NSViewRepresentable {
    let changed: (Bool) -> Void
    func makeNSView(context: Context) -> Watcher { Watcher() }
    func updateNSView(_ view: Watcher, context: Context) { view.changed = changed }

    final class Watcher: NSView {
        var changed: ((Bool) -> Void)?
        private var token: NSObjectProtocol?
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let token { NotificationCenter.default.removeObserver(token); self.token = nil }
            guard let window else { return }
            token = NotificationCenter.default.addObserver(forName:NSWindow.didChangeOcclusionStateNotification,object:window,queue:.main) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self, let window = self.window else { return }
                    self.changed?(window.isVisible)
                }
            }
        }
        deinit { if let token { NotificationCenter.default.removeObserver(token) } }
    }
}

private struct MediaPress: ButtonStyle {
    let main: Bool
    @Environment(\.colorScheme) private var scheme
    @Environment(\.isEnabled) private var enabled
    @State private var hover = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.frame(height:32)
            .background(main || hover && enabled ? Ink.raised(scheme):.clear,in:RoundedRectangle(cornerRadius:8,style:.continuous))
            .overlay(RoundedRectangle(cornerRadius:8,style:.continuous).fill(.primary.opacity(configuration.isPressed ? 0.12:main && hover && enabled ? 0.05:0)))
            .contentShape(Rectangle()).opacity(enabled ? 1:0.45).onHover { hover = $0 }
    }
}
