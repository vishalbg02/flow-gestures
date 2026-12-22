import SwiftUI
import FlowCore

/// Selecting an edge inspects its current assignment. Only the labelled controls
/// below the pad can change playback or levels.
struct MenuContent: View {
    @EnvironmentObject private var m:Workspace
    @ObservedObject var session:Session
    @Environment(\.openWindow) private var open
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var edge:Trigger = .right
    @State private var volume:Double?
    @State private var output:SoundSnapshot?
    @State private var brightness:Double?
    @State private var display:ScreenLevel?
    @State private var hover:Trigger?
    private var busy:Bool { session.running || m.draft != nil || m.picker != nil }
    private var locked:Bool { busy || m.paused }
    private var profile:Profile {
        let front = m.config.profiles.first { $0.id == m.front }
        if let front, front.excluded { return front }
        return m.config.profiles.first { $0.id == (m.pinned ?? m.front) } ?? m.config.profiles[0]
    }
    private var route:LiveRoute {
        LiveRoute(edge,config:m.config,app:m.front,pinned:m.pinned,soundEnabled:m.sound.enabled)
    }
    private var status:String {
        if m.paused { return "Paused" }
        if session.running { return "Practice" }
        if profile.excluded { return "Excluded" }
        return m.live ? "Gestures on":"Gestures off"
    }
    private func show(_ page:Page? = nil) {
        if let page {
            guard !busy else { return }
            if page == .setup && m.live { m.endLive("Stopped for setup") }
            if page == .gestures { m.selected = profile.id; m.edge = edge }
            m.page = page
        }
        dismiss()
        open(id:"main")
        NSApp.activate()
    }

    var body:some View {
        VStack(spacing:12) {
            HStack(spacing:9) {
                Image(nsImage:Brand.logo).resizable().scaledToFit().frame(width:30,height:30)
                Text("FLOW").font(.system(size:18,weight:.bold,design:.rounded)).tracking(1.3)
                Spacer()
                Button { show(m.paused ? .settings:.controls) } label: {
                    HStack(spacing:5) {
                        Circle().fill(m.paused ? .orange:m.live && !profile.excluded ? .green:.secondary).frame(width:7,height:7)
                        Text(status).font(.callout.weight(.medium))
                    }.padding(.horizontal,10).padding(.vertical,6).background(.primary.opacity(0.06),in:Capsule())
                }.disabled(busy)
                Button { show(.settings) } label: { Image(systemName:"gearshape").font(.title3) }
                    .disabled(busy).help("Settings").accessibilityLabel("Settings").keyboardShortcut(",")
                options
            }
            HStack {
                Image(systemName:m.pinned == nil ? "app.dashed":"pin.fill").foregroundStyle(.secondary)
                Text(m.frontName).lineLimit(1).truncationMode(.middle)
                Spacer()
                Menu {
                    Button("Automatic") { m.pinned = nil }
                    Divider()
                    ForEach(m.config.profiles.filter { !$0.excluded }) { item in
                        Button(item.name) { m.pinned = item.id }
                    }
                } label: {
                    Text((m.pinned == nil ? "Auto · ":"Pinned · ") + profile.name).lineLimit(1)
                }.menuStyle(.borderlessButton).frame(maxWidth:177,alignment:.trailing).disabled(locked || profile.excluded)
                .accessibilityLabel("Select live profile")
            }.font(.callout).padding(.horizontal,3)
            pad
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
                    dismiss()
                    m.openTools()
                } label: {
                    Label("Quick Tools",systemImage:"square.grid.2x2.fill")
                        .font(.headline).frame(maxWidth:.infinity,minHeight:40)
                        .foregroundStyle(.white).background(Color.flow.gradient,in:RoundedRectangle(cornerRadius:13))
                }.disabled(locked || m.config.resolve(.shortcut,app:m.front,pinned:m.pinned).action != .tools)
            }
            Divider()
            HStack {
                Button { show() } label: { Label("Open FLOW",systemImage:"arrow.up.forward.app") }
                Spacer()
                Button {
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
        .onDisappear { m.menuPresented = false; clearLevels() }
        .onChange(of:locked) { _,off in if off { clearLevels() } }
    }

    private var options:some View {
        Menu {
            if m.live { Button("Stop background gestures") { m.endLive() } }
            if m.needsRecovery { Button("Try saved settings") { m.togglePause() } }
            if m.pinned != nil { Button("Use automatic profile") { m.pinned = nil }.disabled(busy) }
            Button("Controls") { show(.controls) }.disabled(busy)
            Button("Check all gestures") { show(.audit) }.disabled(locked)
            Button("Guided setup") { show(.setup) }.disabled(locked)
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
        display = nil; brightness = nil; volume = nil; output = nil
    }
    private func playback(_ title:String,_ icon:String,_ command:MediaCommand) -> some View {
        Button { _ = m.media(command) } label: { Image(systemName:icon).frame(width:26,height:26) }
            .accessibilityLabel(title).help(title)
    }

    private var pad:some View {
        let action = route.match.action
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
                        Text(action == .off ? route.match.reason:route.instruction).font(.callout).foregroundStyle(.white.opacity(0.75))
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
                Slider(value:Binding(get:{ brightness ?? screen.value },set:{ value in
                    if display == nil { display = screen }
                    brightness = value
                }),in:0.05...1,onEditingChanged:{ editing in
                    if editing { display = screen }
                    else {
                        if let display, let brightness, !locked { m.brightness(brightness,display:display.display) }
                        self.display = nil; self.brightness = nil
                    }
                }).tint(.orange).accessibilityLabel("Built-in display brightness").disabled(locked)
                Text("\(Int(((brightness ?? screen.value)*100).rounded()))%").monospacedDigit().frame(width:42,alignment:.trailing)
            } else {
                Text("Brightness unavailable").foregroundStyle(.secondary)
                Spacer()
            }
        }.frame(height:23)
    }

    private var soundRow:some View {
        HStack(spacing:11) {
            if m.sound.enabled, let current = m.sound.current {
                Button { if !locked { m.sound.toggleMute(from:current) } } label: {
                    Image(systemName:current.muted ? "speaker.slash.fill":"speaker.wave.2.fill")
                        .foregroundStyle(Color.flow).frame(width:19)
                }.accessibilityLabel(current.muted ? "Unmute":"Mute").disabled(locked || m.sound.pending || !current.canMute)
                Slider(value:Binding(get:{volume ?? current.value},set:{ value in
                    if output == nil { output = current }
                    volume = value
                }),in:0...1,onEditingChanged:{ editing in
                    if editing { output = current }
                    else {
                        if let output, let volume, !locked { m.sound.apply(volume,from:output) }
                        self.output = nil; self.volume = nil
                    }
                }).tint(.flow).disabled(locked || m.sound.pending || current.muted).accessibilityLabel("Volume")
                Text("\(Int(((volume ?? current.value)*100).rounded()))%").monospacedDigit().frame(width:42,alignment:.trailing)
            } else {
                Image(systemName:"speaker.wave.2.fill").foregroundStyle(Color.flow).frame(width:19)
                Text("Sound controls off").foregroundStyle(.secondary)
                Spacer()
                Button("Set up") { show(.controls) }.foregroundStyle(Color.flow).disabled(locked)
            }
        }.frame(height:23)
    }
}
