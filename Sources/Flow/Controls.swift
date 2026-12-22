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

struct ControlHeading: View {
    let title: String
    let symbol: String
    let detail: String
    var wrap = false
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        HStack(spacing:11) {
            Image(systemName:symbol)
                .font(.system(size:16,weight:.semibold))
                .foregroundStyle(Color(rgb:scheme == .dark ? 0x79d4ff : 0x105dcc))
                .frame(width:36,height:36)
                .background(LinearGradient(colors:[Color.flow.opacity(0.17),Color.cyan.opacity(0.08)],
                                           startPoint:.topLeading,endPoint:.bottomTrailing),in:RoundedRectangle(cornerRadius:11))
                .accessibilityHidden(true)
            VStack(alignment:.leading,spacing:3) {
                Text(title).font(.system(size:16,weight:.semibold))
                if !detail.isEmpty {
                    Text(detail).font(.callout).foregroundStyle(.secondary)
                        .lineLimit(wrap ? nil : 1).fixedSize(horizontal:false,vertical:true)
                        .help(detail)
                }
            }
        }.accessibilityElement(children:.combine)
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
        VStack(alignment:.leading,spacing:14) {
            HStack(alignment:.top,spacing:22) {
                VStack(alignment:.leading,spacing:14) {
                    Color.clear.aspectRatio(3.7,contentMode:.fit)
                        .frame(maxWidth:.infinity,minHeight:148,maxHeight:172)
                        .overlay { display }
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
                            .help("Choose a slide or double tap on the trackpad to see how it works.")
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
            LinearGradient(colors:[Color(rgb:0x0a1934),Color(rgb:0x0b2855),Color(rgb:0x0c4673)],
                           startPoint:.topLeading,endPoint:.bottomTrailing)
            GeometryReader { area in
                // The ribbon runs past the panel edge, leaving room for the native slider.
                let width = area.size.width
                let height = area.size.height
                let start = max(252,width * 0.32)
                RadialGradient(colors:[Color.flow.opacity(0.34),.clear],
                               center:UnitPoint(x:0.73,y:0.72),startRadius:0,endRadius:width * 0.43)
                Ribbon(edge:.right,action:.volume,value:value,impulse:0,active:adjusting,still:still)
                    .frame(width:(width - start) * 1.1,height:height * 1.42)
                    .mask {
                        LinearGradient(stops:[.init(color:.clear,location:0),.init(color:.white,location:0.30)],
                                       startPoint:.leading,endPoint:.trailing)
                    }
                    .offset(x:start,y:-height * 0.23)
            }.allowsHitTesting(false).accessibilityHidden(true)
            VStack(alignment:.leading,spacing:8) {
                Label("Built-in display",systemImage:"sun.max.fill")
                    .font(.system(size:14,weight:.semibold)).foregroundStyle(Color(rgb:0x8ce5ff))
                Text(m.light == nil ? "Unavailable" : LevelReadout.percent(value))
                    .font(.system(size:m.light == nil ? 26:52,weight:.semibold)).monospacedDigit()
                    .contentTransition(.numericText())
                    .animation(still || adjusting ? nil:.easeOut(duration:0.18),value:value)
                if let light = m.light {
                    HStack(spacing:12) {
                        Button { m.brightness(light.value-0.0625,from:light) } label: { brightnessIcon("sun.min") }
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
                        Button { m.brightness(light.value+0.0625,from:light) } label: { brightnessIcon("sun.max.fill") }
                            .accessibilityLabel("Increase brightness").disabled(adjusting)
                    }.buttonStyle(.plain).frame(width:244).disabled(blocked)
                } else {
                    Button("Check again") { m.refreshDevices() }.buttonStyle(.bordered)
                }
            }.padding(.horizontal,24).frame(maxWidth:.infinity,alignment:.leading)
        }.foregroundStyle(.white).clipShape(RoundedRectangle(cornerRadius:21))
            .overlay(RoundedRectangle(cornerRadius:21).strokeBorder(.white.opacity(0.13)))
            .environment(\.colorScheme,.dark)
    }
    private func brightnessIcon(_ symbol: String) -> some View {
        Image(systemName:symbol).font(.system(size:15,weight:.medium))
            .frame(width:30,height:30).background(.white.opacity(0.11),in:Circle())
            .contentShape(Circle())
    }
    var media: some View {
        Card {
            ControlHeading(title:"Playback",symbol:"waveform",detail:m.player)
            HStack(spacing:21) {
                transport(.previous,"backward.end.fill")
                transport(.toggle,m.isPlaying.map { $0 ? "pause.fill":"play.fill" } ?? "playpause.fill")
                transport(.next,"forward.end.fill")
            }.frame(maxWidth:.infinity,minHeight:50).disabled(!Playback.available || blocked)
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
                .frame(width:primary ? 48:40,height:primary ? 48:40)
                .background {
                    if primary {
                        Circle().fill(LinearGradient(colors:[Color(rgb:0x299cff),Color(rgb:0x1356ee)],
                                                     startPoint:.topLeading,endPoint:.bottomTrailing))
                            .shadow(color:Color.flow.opacity(0.24),radius:6,y:3)
                    } else {
                        Circle().fill(Color.primary.opacity(0.055))
                    }
                }
                .contentShape(Circle())
                .scaleEffect(!still && lastPress == command ? 0.86:1)
                .animation(still ? nil:.smooth(duration:0.18),value:lastPress)
        }.buttonStyle(.plain).help(command.title).accessibilityLabel(command.title)
    }
    var tools: some View {
        let rule = m.config.resolve(.shortcut,app:m.front,pinned:m.pinned)
        return Card {
            HStack {
                ControlHeading(title:"Quick Tools",symbol:"square.grid.2x2.fill",
                               detail:rule.action == .off || m.pinned != nil ? rule.reason : "Automatic · " + m.frontName)
                Spacer()
                Button("Edit") {
                    m.selected = m.pinned ?? m.config.profiles.first { $0.id == m.front }?.id ?? "*"
                    m.edit(tools:true)
                }.buttonStyle(.link).accessibilityLabel("Edit Quick Tools")
            }
            HStack(spacing:5) {
                ForEach(Array(rule.tools.prefix(3))) { item in
                    let resolved = m.target(item)
                    let action = item.url != nil || item.shortcutName != nil ? "Review " : "Open "
                    let description = action + item.title + " · " + ToolSelection.destination(item,resolved:resolved)
                    Button { m.openShortcutItem(item) } label: {
                        ToolIcon(item:item,size:34).contentShape(Rectangle())
                    }.buttonStyle(.plain).disabled(resolved == nil)
                        .help(description).accessibilityLabel(description)
                }
                Spacer()
                Button("Open") { m.openTools() }.controlSize(.large).disabled(rule.action == .off)
                    .accessibilityLabel("Open Quick Tools")
            }.frame(height:50)
        }
    }
    var gestures: some View {
        Card {
            HStack {
                let pin = m.config.profiles.first { $0.id == m.pinned }
                let scope = pin.map { "Pinned to " + $0.name } ?? "Follows the active app"
                ControlHeading(title:"Background gestures",symbol:"hand.draw",
                               detail:(m.live ? "On" : "Off") + " · " + scope,wrap:true)
                Spacer()
                if m.live {
                    Button("Stop gestures") { m.endLive() }.controlSize(.large)
                } else {
                    Button("Try a preview") { if !Studio.edges.contains(m.edge) { m.edge = .right }; m.page = .gestures }
                        .controlSize(.large)
                    Button(expanded ? "Hide rules":"Review rules") { expanded.toggle() }
                        .controlSize(.large).buttonStyle(.borderedProminent)
                        .help("Check your gestures before enabling them for this session.")
                }
            }
            if m.live {
                Text(m.liveNote + " · Switch apps to use the trackpad.")
                    .foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            }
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
                        }.buttonStyle(.link).accessibilityLabel("Edit " + trigger.rawValue)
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
                    SessionStart()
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
