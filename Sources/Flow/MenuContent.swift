import SwiftUI
import FlowCore

/// Selecting an edge inspects its current assignment. Only the labelled controls
/// below the pad can change playback or levels.
struct MenuContent: View {
    @EnvironmentObject private var m:Workspace
    @ObservedObject var session:Session
    @AppStorage("theme.mode") private var theme = FlowTheme.system.rawValue
    @Environment(\.openWindow) private var open
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var edge:Trigger = .right
    @State private var volume = LevelEdit<SoundSnapshot>()
    @State private var brightness = LevelEdit<ScreenLevel>()
    @State private var hover:Trigger?
    @State private var review:MenuSession?
    @State private var inventory:HardwareInventory?
    private var busy:Bool { m.showingEveryday || session.running || session.capturing || m.draft != nil || m.picker != nil }
    private var locked:Bool { busy || m.paused || m.needsRecovery || m.page.isPracticePage || m.volumeStrip.visible }
    private var interactive:Bool { m.menuPresented && !locked && review == nil }
    private var profile:Profile {
        let front = m.config.profiles.first { $0.id == m.front }
        if let front, front.excluded { return front }
        return m.config.profiles.first { $0.id == (m.pinned ?? m.front) } ?? m.config.profiles[0]
    }
    private var route:LiveRoute {
        LiveRoute(edge,config:m.config,app:m.front,pinned:m.pinned,soundEnabled:m.sound.enabled)
    }
    private var sessionNote:String {
        if m.live && profile.excluded { return "This app is excluded" }
        if m.live && m.liveNote == "Ready in other apps" { return "Close this menu to use gestures in other apps." }
        return m.liveNote
    }
    private var status:String {
        if m.showingEveryday { return "Everyday test" }
        if m.paused { return "Paused" }
        if m.live { return "Stop gestures" }
        if review != nil { return "Cancel" }
        if session.running || session.capturing { return "Practice" }
        if m.page.isPracticePage { return "Open controls" }
        if m.draft != nil { return "Editing" }
        if m.picker != nil { return "Quick Tools" }
        if profile.excluded { return "Excluded" }
        return "Start gestures"
    }
    private func show(_ page:Page? = nil) {
        if let page {
            guard !busy else { return }
            if page.isPracticePage && m.live { m.endLive("Stopped for practice") }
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
        if m.paused { show(.settings); return }
        guard !busy else { return }
        if m.page.isPracticePage { show(.controls); return }
        if profile.excluded { show(.profiles); return }
        guard let plan = MenuSession.snapshot(m,playback:Playback.available) else { show(.controls); return }
        clearLevels()
        review = plan
    }

    var body:some View {
        VStack(spacing:12) {
            HStack(spacing:9) {
                Image(nsImage:Brand.logo).resizable().scaledToFit().frame(width:30,height:30)
                Text("FLOW").font(.system(size:18,weight:.bold,design:.rounded)).tracking(1.3)
                Spacer()
                Button(action:sessionButton) {
                    HStack(spacing:5) {
                        Image(systemName:m.live ? "stop.fill":review != nil ? "xmark":locked || profile.excluded ? "info.circle":"play.fill")
                            .font(.caption).foregroundStyle(m.live ? Color.orange:Color.flow)
                        Text(status).font(.callout.weight(.semibold))
                    }.padding(.horizontal,10).padding(.vertical,6).background((m.live ? Color.orange:Color.flow).opacity(0.13),in:Capsule())
                }.disabled(busy && !m.live && review == nil)
                Button { show(.settings) } label: { Image(systemName:"gearshape").font(.title3) }
                    .disabled(busy).help("Settings").accessibilityLabel("Settings").keyboardShortcut(",")
                options
            }
            HStack {
                Image(systemName:m.pinned == nil ? "app.dashed":"pin.fill").foregroundStyle(.secondary)
                Text(m.frontName).lineLimit(1).truncationMode(.middle)
                Spacer()
                Menu {
                    Button("Automatic") { if interactive { m.pinned = nil } }
                    Divider()
                    ForEach(m.config.profiles.filter { !$0.excluded }) { item in
                        Button(item.name) { if interactive { m.pinned = item.id } }
                    }
                } label: {
                    Text((m.pinned == nil ? "Auto · ":"Pinned · ") + profile.name).lineLimit(1)
                }.menuStyle(.borderlessButton).frame(maxWidth:177,alignment:.trailing).disabled(locked || profile.excluded || review != nil)
                .accessibilityLabel("Select live profile")
            }.font(.callout).padding(.horizontal,3)
            if m.showingEveryday {
                EverydayMenu(session:m.everyday)
            } else if let plan = review {
                MenuSessionReview(plan:plan,inventory:inventory,current:MenuSession.snapshot(m,playback:Playback.available) == plan,
                                  controls:{ show(.controls) },inspect:{ show(.audit) },confirm:{
                    guard review == plan, plan.canStart(m,inventory:inventory,playback:Playback.available) else { return }
                    cancelReview()
                    m.enableLive()
                }).task {
                    guard review == plan, plan.hasAction, MenuSession.snapshot(m,playback:Playback.available) == plan else { return }
                    let result = await HardwareInventory.check(Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/ContactSource"))
                    guard !Task.isCancelled, review == plan else { return }
                    inventory = result
                }
            } else {
                panel
            }
            Divider()
            HStack {
                Button { show() } label: { Label("Open FLOW",systemImage:"arrow.up.forward.app") }
                Spacer()
                Button {
                    cancelReview()
                    if m.needsRecovery { show(.settings) } else { m.togglePause() }
                } label: {
                    Label(m.needsRecovery ? "Recovery":m.paused ? "Resume":"Pause",
                          systemImage:m.paused ? "play.circle":"pause.circle")
                }
            }.font(.body.weight(.medium)).padding(.horizontal,3)
        }
        .buttonStyle(.plain).padding(16).frame(width:366)
        .background(.regularMaterial)
        .animation(reduced || m.reduce ? nil:.easeInOut(duration:0.18),value:edge)
        .onAppear { m.menuPresented = true; if !locked { m.refreshDevices() } }
        .onDisappear { m.menuPresented = false; cancelReview() }
        .onChange(of:locked) { _,off in if off { cancelReview() } }
        .onChange(of:m.live) { _,_ in cancelReview() }
    }

    @ViewBuilder private var panel:some View {
        pad
        if m.page.isPracticePage && !m.paused {
            Label("Live controls are off during practice.",systemImage:"hand.raised").font(.callout).foregroundStyle(.secondary)
        } else if m.live || (!locked && m.liveNote != "Off") {
            Label(sessionNote,
                  systemImage:m.live && !profile.excluded ? "waveform":"info.circle")
                .font(.callout).lineLimit(2).foregroundStyle(.secondary)
                .help(m.live && !m.lastAction.isEmpty ? m.lastAction:sessionNote)
        }
        VStack(spacing:11) {
            brightnessRow
            Divider()
            soundRow
        }.padding(14).background(.primary.opacity(0.05),in:RoundedRectangle(cornerRadius:16))
        HStack(spacing:12) {
            HStack(spacing:16) {
                playback("Previous track","backward.fill",.previous)
                playback("Play or pause",m.isPlaying == true ? "pause.fill":m.isPlaying == false ? "play.fill":"playpause.fill",.toggle)
                playback("Next track","forward.fill",.next)
            }.frame(maxWidth:.infinity).padding(.vertical,7)
                .background(.primary.opacity(0.05),in:RoundedRectangle(cornerRadius:13))
                .disabled(locked || !Playback.available)
            Button {
                guard interactive else { return }
                dismiss()
                m.openTools()
            } label: {
                Label("Quick Tools",systemImage:"square.grid.2x2.fill")
                    .font(.headline).frame(maxWidth:.infinity,minHeight:40)
                    .foregroundStyle(.white).background(Color.flow.gradient,in:RoundedRectangle(cornerRadius:13))
            }.disabled(locked || m.config.resolve(.shortcut,app:m.front,pinned:m.pinned).action != .tools)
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
            Button("Controls") { show(.controls) }.disabled(busy)
            Button("Check all gestures") { show(.audit) }.disabled(busy || m.paused)
            Button("Guided setup") { show(.setup) }.disabled(busy || m.paused)
            Button("Diagnostics") { show(.diagnostics) }.disabled(busy)
            Divider()
            Text("Shortcut · " + m.shortcutStatus)
            Text(AXIsProcessTrusted() ? "Accessibility allowed":"Accessibility optional for stabilization")
            Text("Setup works without Input Monitoring")
            Divider()
            Button("Quit FLOW") { NSApp.terminate(nil) }.keyboardShortcut("q")
        } label: { Image(systemName:"ellipsis.circle").font(.title3) }
            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().accessibilityLabel("More options")
    }

    private func clearLevels() {
        brightness.cancel()
        volume.cancel()
    }
    private func playback(_ title:String,_ icon:String,_ command:MediaCommand) -> some View {
        Button { if interactive && Playback.available { _ = m.media(command) } } label: { Image(systemName:icon).frame(width:26,height:26) }
            .accessibilityLabel(title).help(title)
    }

    private var pad:some View {
        let action = route.match.action
        let issue = MenuSession.issue(action,sound:m.sound.enabled && m.sound.current != nil,display:m.light != nil,playback:Playback.available)
        return VStack(spacing:10) {
            ZStack {
                RoundedRectangle(cornerRadius:19).fill(.white.opacity(0.045))
                    .overlay(RoundedRectangle(cornerRadius:19).stroke(.white.opacity(0.20)))
                VStack {
                    target(.top)
                    Spacer()
                    target(.bottom)
                }
                HStack {
                    target(.left)
                    Spacer()
                    target(.right)
                }
                Image(nsImage:Brand.logo).resizable().scaledToFit().frame(width:43,height:43)
                    .shadow(color:.cyan.opacity(0.45),radius:13)
                    .accessibilityHidden(true)
            }.frame(height:149)
            Button { show(.gestures) } label: {
                HStack(spacing:8) {
                    Image(systemName:action.icon).foregroundStyle(action.tint)
                        .frame(width:29,height:29).background(.white.opacity(0.08),in:Circle())
                    VStack(alignment:.leading,spacing:2) {
                        Text(edge.rawValue + " · " + action.rawValue).font(.headline)
                        Text(action == .off ? route.match.reason:(issue ?? route.instruction)).font(.callout).foregroundStyle(.white.opacity(0.75))
                            .help(route.instruction)
                    }.lineLimit(1)
                    Spacer()
                    Image(systemName:"chevron.right").foregroundStyle(.white.opacity(0.7))
                }.contentShape(Rectangle())
            }.disabled(locked).help("Edit this edge")
        }.padding(12).foregroundStyle(.white)
            .background(LinearGradient(colors:[Color(rgb:0x0d1b39),Color(rgb:0x0e3764),Color(rgb:0x102238)],
                                       startPoint:.topLeading,endPoint:.bottomTrailing),in:RoundedRectangle(cornerRadius:22))
    }

    private func target(_ item:Trigger) -> some View {
        let active = edge == item
        let action = m.config.resolve(item,app:m.front,pinned:m.pinned).action
        let tint = action.tint
        let title:String = switch action {
        case .tracks: "Tracks"
        case .tools: "Tools"
        default: action.rawValue
        }
        return Button { edge = item } label: {
            Label(title,systemImage:action.icon)
                .font(.system(size:12,weight:.semibold))
                .padding(.vertical,8).padding(.horizontal,10)
                .background(tint.opacity(active ? 0.35 : hover == item ? 0.19:0.04),in:Capsule())
                .overlay(Capsule().stroke(tint.opacity(active ? 0.9:0),lineWidth:1))
                .padding(7)
                .overlay(alignment:item == .left ? .leading:item == .right ? .trailing:item == .top ? .top:.bottom) {
                    Capsule().fill(tint).frame(width:item.vertical ? 4:65,height:item.vertical ? 38:4)
                        .shadow(color:tint.opacity(active ? 0.95:0.35),radius:active ? 6:2)
                }
                .contentShape(Rectangle())
        }.onHover { entered in hover = entered ? item:nil }
        .accessibilityLabel(item.rawValue + " · " + action.rawValue)
        .accessibilityValue(active ? "Selected":"")
    }

    private var brightnessRow:some View {
        HStack(spacing:11) {
            Image(systemName:"sun.max.fill").foregroundStyle(.orange).frame(width:19)
            if let screen = m.light {
                Slider(value:Binding(get:{ max(0.05,brightness.draft ?? screen.value) },set:{ value in
                    guard interactive, screen == m.light else { return }
                    if let level = brightness.change(value) { m.brightness(level,from:screen) }
                }),in:0.05...1,onEditingChanged:{ editing in
                    if editing && interactive { brightness.begin(screen) }
                    else if let level = brightness.end(m.light), interactive, screen == m.light {
                        m.brightness(level,from:screen)
                    }
                }).tint(.orange).accessibilityLabel("Built-in display brightness").disabled(locked)
                    .onDisappear { brightness.cancel() }
                Text("\(Int(((brightness.draft ?? screen.value)*100).rounded()))%").monospacedDigit().frame(width:42,alignment:.trailing)
            } else {
                Text("Built-in brightness unavailable").foregroundStyle(.secondary)
                Spacer()
                Button("Retry") { if interactive { m.refreshDevices() } }.foregroundStyle(Color.flow)
                    .disabled(locked).accessibilityLabel("Refresh device status")
            }
        }.frame(height:23)
    }

    private var soundRow:some View {
        HStack(spacing:11) {
            if m.sound.enabled, let current = m.sound.current {
                Button { if interactive && !m.sound.pending && current.canMute { m.sound.toggleMute(from:current) } } label: {
                    Image(systemName:current.muted ? "speaker.slash.fill":"speaker.wave.2.fill")
                        .foregroundStyle(Color.flow).frame(width:19)
                }.accessibilityLabel(current.muted ? "Unmute":"Mute").disabled(locked || m.sound.pending || !current.canMute)
                Slider(value:Binding(get:{volume.draft ?? current.value},set:{ value in
                    guard interactive, m.sound.enabled, !m.sound.pending, !current.muted,
                          current == m.sound.current else { return }
                    if let level = volume.change(value) { m.sound.apply(level,from:current) }
                }),in:0...1,onEditingChanged:{ editing in
                    if editing && interactive { volume.begin(current) }
                    else if let level = volume.end(m.sound.current), interactive, m.sound.enabled,
                            !m.sound.pending, !current.muted, current == m.sound.current {
                        m.sound.apply(level,from:current)
                    }
                }).tint(.flow).disabled(locked || m.sound.pending || current.muted).accessibilityLabel("Volume")
                    .onDisappear { volume.cancel() }
                Text("\(Int(((volume.draft ?? current.value)*100).rounded()))%").monospacedDigit().frame(width:42,alignment:.trailing)
            } else {
                Image(systemName:"speaker.wave.2.fill").foregroundStyle(Color.flow).frame(width:19)
                Text(m.sound.status == "Sound controls off" ? "Sound controls off" : "Sound unavailable")
                    .foregroundStyle(.secondary).help(m.sound.status)
                Spacer()
                Button("Set up") { show(.controls) }.foregroundStyle(Color.flow).disabled(locked)
            }
        }.frame(height:23)
    }
}
