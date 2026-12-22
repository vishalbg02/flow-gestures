import SwiftUI
import FlowCore

/// Drag edits commit once on release. Keyboard or accessibility edits can
/// arrive without drag callbacks and commit directly against their snapshot.
struct LevelEdit<Snapshot:Equatable> {
    private var source:Snapshot?
    private(set) var draft:Double?
    var editing:Bool { source != nil }

    mutating func begin(_ snapshot:Snapshot) {
        source = snapshot
        draft = nil
    }

    mutating func change(_ value:Double) -> Double? {
        guard value.isFinite else { draft = nil; return nil }
        guard editing else { return value }
        draft = value
        return nil
    }

    mutating func end(_ current:Snapshot?) -> Double? {
        defer { cancel() }
        return current == source ? draft : nil
    }

    mutating func cancel() {
        source = nil
        draft = nil
    }
}

/// Sliders may have a nonzero lower bound. Report the same level as the
/// numeric readout, independent of the thumb's position along the track.
enum LevelReadout {
    static func percent(_ value: Double) -> String {
        guard value.isFinite else { return "Unavailable" }
        return "\(Int((min(1,max(0,value)) * 100).rounded()))%"
    }
    static func volume(_ value: Double, muted: Bool) -> String {
        (muted ? "Muted, " : "") + percent(value)
    }
}

struct Controls: View {
    var wide = false
    @State private var inspected: Trigger = .right
    @EnvironmentObject private var m: Workspace
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var brightness = LevelEdit<ScreenLevel>()
    private var adjusting:Bool { brightness.editing }
    private var blocked:Bool { m.paused || m.needsRecovery || m.runtime.running || m.runtime.capturing }
    @State private var expanded = false
    @State private var lastPress: MediaCommand?
    @State private var pressCount = 0
    var still: Bool { reduced || m.reduce }
    var value: Double { brightness.draft ?? m.light?.value ?? 0 }
    var body: some View {
        VStack(alignment:.leading,spacing:18) {
            HStack(alignment:.top,spacing:22) {
                VStack(alignment:.leading,spacing:16) {
                    display
                    SoundCard(sound:m.sound)
                    HStack(alignment:.top,spacing:14) {
                        media
                        tools
                    }
                    if !m.controlNote.isEmpty {
                        Label(m.controlNote,systemImage:"info.circle").font(.callout).foregroundStyle(.secondary)
                    }
                }.frame(maxWidth:.infinity)
                if wide {
                    VStack(alignment:.leading,spacing:12) {
                        EdgeMap(config:m.config,app:m.selected,pin:nil,edge:$inspected,still:still,
                                compact:false,canEdit:!blocked) {
                            if inspected.doubleTap { m.edit() }
                            else { m.edge = inspected; m.page = .gestures }
                        }
                        Label("Preview only · " + m.profile.name,systemImage:"eye")
                            .font(.callout).lineLimit(1).foregroundStyle(.secondary)
                        Text("Choose a slide or double tap above to learn the movement.").foregroundStyle(.secondary)
                            .fixedSize(horizontal:false,vertical:true)
                    }.frame(width:354)
                }
            }
            gestures
        }
        .task {
            while !Task.isCancelled {
                if m.canRefreshDevices && NSApp.isActive && !adjusting { m.refreshDevices() }
                do { try await Task.sleep(for:.seconds(4)) } catch { return }
            }
        }
        .onDisappear { brightness.cancel() }
        .onChange(of:blocked) { _,off in if off { brightness.cancel() } }
        .animation(still ? nil:.easeInOut(duration:0.22),value:expanded)
        .animation(still ? nil:.easeInOut(duration:0.2),value:m.live)
    }
    var display: some View {
        ZStack {
            LinearGradient(colors:[Color(rgb:0x101f39),Color(rgb:0x0e3457)],startPoint:.topLeading,endPoint:.bottomTrailing)
            HStack(spacing:0) {
                Spacer(minLength:272)
                Ribbon(edge:.right,action:.volume,value:value,impulse:0,active:adjusting,still:still)
                    .environment(\.colorScheme,.dark).frame(maxWidth:375).allowsHitTesting(false)
            }.padding(.trailing,18).padding(.vertical,16)
            VStack(alignment:.leading,spacing:13) {
                Label("Built-in display",systemImage:"sun.max.fill").font(.headline).foregroundStyle(.cyan)
                Text(m.light == nil ? "Unavailable" : LevelReadout.percent(value))
                    .font(.system(size:m.light == nil ? 26:46,weight:.semibold,design:.rounded)).monospacedDigit()
                if let light = m.light {
                    HStack(spacing:12) {
                        Button { m.brightness(light.value-0.0625,from:light) } label: { Image(systemName:"sun.min") }
                            .accessibilityLabel("Decrease brightness").disabled(adjusting)
                        Slider(value:Binding(get:{ max(0.05,value) },set:{ target in
                            guard !blocked, light == m.light else { return }
                            if let level = brightness.change(target) { m.brightness(level,from:light) }
                        }),in:0.05...1) { active in
                            if active && !blocked { brightness.begin(light) }
                            else if let target = brightness.end(m.light), !blocked, light == m.light {
                                m.brightness(target,from:light)
                            }
                        }.accessibilityLabel("Display brightness").accessibilityValue(LevelReadout.percent(value)).tint(.cyan)
                            .onDisappear { brightness.cancel() }
                        Button { m.brightness(light.value+0.0625,from:light) } label: { Image(systemName:"sun.max.fill") }
                            .accessibilityLabel("Increase brightness").disabled(adjusting)
                    }.buttonStyle(.plain).font(.system(size:17)).frame(width:218).disabled(blocked)
                } else {
                    Button("Check again") { m.refreshDevices() }.buttonStyle(.bordered)
                }
            }.padding(22).frame(maxWidth:.infinity,alignment:.leading)
        }.frame(height:168).foregroundStyle(.white).clipShape(RoundedRectangle(cornerRadius:21))
            .overlay(RoundedRectangle(cornerRadius:21).stroke(.cyan.opacity(0.19)))
    }
    var media: some View {
        Card {
            Label("Playback",systemImage:"waveform").font(.title3.bold())
            Text(m.player).foregroundStyle(.secondary).lineLimit(1)
            HStack(spacing:21) {
                transport(.previous,"backward.end.fill")
                transport(.toggle,m.isPlaying.map { $0 ? "pause.fill":"play.fill" } ?? "playpause.fill")
                transport(.next,"forward.end.fill")
            }.frame(maxWidth:.infinity).disabled(!Playback.available)
        }.task(id:pressCount) {
            do { try await Task.sleep(for:.milliseconds(210)) } catch { return }
            lastPress = nil
        }
    }
    func transport(_ command: MediaCommand,_ symbol: String) -> some View {
        let primary = command == .toggle
        return Button {
            lastPress = command; pressCount += 1; m.media(command)
        } label: {
            Image(systemName:symbol).font(.system(size:18,weight:.medium))
                .foregroundStyle(primary ? Color.white:.primary)
                .frame(width:46,height:46)
                .background(primary ? Color.flow:Color.primary.opacity(0.06),in:Circle())
                .scaleEffect(!still && lastPress == command ? 0.86:1)
                .animation(still ? nil:.smooth(duration:0.18),value:lastPress)
        }.buttonStyle(.plain).help(command.title).accessibilityLabel(command.title)
    }
    var tools: some View {
        let rule = m.config.resolve(.shortcut,app:m.front,pinned:m.pinned)
        return Card {
            HStack {
                Label("Quick Tools",systemImage:"square.grid.2x2.fill").font(.title3.bold())
                Spacer()
                Button("Edit") {
                    m.selected = m.pinned ?? m.config.profiles.first { $0.id == m.front }?.id ?? "*"
                    m.edit(tools:true)
                }.buttonStyle(.link)
            }
            Text(rule.action == .off ? rule.reason : m.pinned == nil ? "Automatic • "+m.frontName : rule.reason)
                .foregroundStyle(.secondary).lineLimit(1)
            HStack(spacing:5) {
                ForEach(Array(rule.tools.prefix(3))) { item in
                    let resolved = m.target(item)
                    let action = item.url != nil || item.shortcutName != nil ? "Review " : "Open "
                    let description = action + item.title + " · " + ToolSelection.destination(item,resolved:resolved)
                    Button { m.openShortcutItem(item) } label: {
                        ToolIcon(item:item,size:29)
                    }.buttonStyle(.plain).disabled(resolved == nil)
                        .help(description).accessibilityLabel(description)
                }
                Spacer()
                Button("Open") { m.openTools() }.controlSize(.large).disabled(rule.action == .off)
                    .accessibilityLabel("Open Quick Tools")
            }.frame(height:46)
        }
    }
    var gestures: some View {
        Card {
            HStack {
                Label("Background gestures",systemImage:"hand.draw").font(.title3.bold())
                Spacer()
                if m.live {
                    Button("Stop gestures") { m.endLive() }.controlSize(.large)
                } else {
                    Button("Try a preview") { if !Studio.edges.contains(m.edge) { m.edge = .right }; m.page = .gestures }.controlSize(.large)
                    Button(expanded ? "Hide rules":"Review rules") { expanded.toggle() }.controlSize(.large)
                }
            }
            Text(m.live ? m.liveNote+" • Switch apps to use the trackpad." : "Gestures are off. Try a preview, or review your rules to turn them on.")
                .foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            Text("Live profile · " + (m.pinned.flatMap { id in m.config.profiles.first { $0.id == id }?.name } ?? "Follows the active app"))
                .font(.callout)
                .foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            if !m.live && m.liveNote != "Off" { Text(m.liveNote).foregroundStyle(.orange) }
            if m.live && !m.lastAction.isEmpty { Text(m.lastAction).font(.callout) }
            if expanded || m.live {
                Divider()
                HStack {
                    Text(m.profile.name+" • Rule preview").font(.headline)
                    Spacer()
                    if m.live { Button("Stop and test") { m.guided = false; m.page = .test }.buttonStyle(.link) }
                }
                ForEach(Trigger.allCases.filter { $0 != .shortcut }) { trigger in
                    let route = LiveRoute(trigger,config:m.config,app:m.selected,pinned:nil,soundEnabled:m.sound.enabled)
                    HStack {
                        Text(trigger.rawValue).frame(width:135,alignment:.leading)
                        Text(route.match.action == .off ? "Off" : route.instruction)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text(route.supported || route.match.action == .off ? route.match.action.rawValue : route.match.action.rawValue + " · Preview")
                        Button("Edit") {
                            if trigger.doubleTap { m.edit() }
                            else { m.edge = trigger; m.page = .gestures }
                        }.buttonStyle(.link)
                    }
                }
                Divider()
                Text("The profile above is for review. Live rules follow the frontmost app or your pin. For Fresh, press the key within half a second before touching the edge. Keep holding it, slide at least 12% along the pad and lift. Quick Tools waits for a selection.").fixedSize(horizontal:false,vertical:true)
                if Studio.edges.contains(where:{ m.config.tuning(for:$0,app:m.selected).usesTurn }) {
                    Label("Inward turn • Move a little toward the center. From a side edge, turn up or down. From the top or bottom, start near the middle and turn left or right. Lift to finish.",systemImage:"arrow.turn.up.left").fixedSize(horizontal:false,vertical:true)
                    if let tapKey = m.config.tuning(for:.bottom,app:m.selected).bottomTapKey {
                        Text("Center turn • Start in the middle third of the bottom 6%. Move up slightly, then slide across at least 18% of the pad. No key. Bottom double taps require a fresh \(tapKey.rawValue) press.").fixedSize(horizontal:false,vertical:true)
                    }
                }
                if m.config.profiles.contains(where: { profile in
                    Trigger.allCases.contains { trigger in
                        let r = LiveRoute(trigger,config:m.config,app:profile.id,pinned:nil,soundEnabled:m.sound.enabled)
                        return r.supported && trigger != .shortcut && r.tuning.key == nil && !r.tuning.usesTurn
                    }
                }) {
                    Label("Some profiles allow gestures without a key. Ordinary pointing may trigger them. Review each profile before enabling.",systemImage:"exclamationmark.triangle")
                        .foregroundStyle(.orange).fixedSize(horizontal:false,vertical:true)
                }
                Text("Uses the private built-in trackpad helper. Closing this window keeps gestures running. Pause in the menu bar to stop. Sound is \(m.sound.enabled ? "enabled" : "off"). Pointer stabilization is \(m.stabilize ? "requested" : "off"). Zoom is preview only.")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                if !m.live {
                    HStack {
                        Button("Enable gestures") { m.enableLive() }.buttonStyle(PrimaryButton())
                        Text("For this session").foregroundStyle(.secondary)
                        Spacer()
                        Button("Check all gestures") { m.page = .audit }.controlSize(.large)
                    }
                }
            }
        }
    }
}

struct ToolIcon: View {
    @EnvironmentObject var m: Workspace
    let item: Tool
    let size: CGFloat
    var body: some View {
        if let url = m.target(item), item.url == nil, item.shortcutName == nil {
            Image(nsImage:NSWorkspace.shared.icon(forFile:url.path)).resizable().frame(width:size,height:size)
        } else {
            Image(systemName:item.shortcutName != nil ? "square.stack.3d.up.fill" : item.url == nil ? "app.dashed":"globe").font(.system(size:size*0.72)).frame(width:size,height:size)
        }
    }
}
