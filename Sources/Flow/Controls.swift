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
                .frame(width:22,height:30)
                .accessibilityHidden(true)
            VStack(alignment:.leading,spacing:3) {
                Text(title).font(.system(size:15,weight:.semibold))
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
    @State private var confirming = false
    @State private var lastPress: MediaCommand?
    @State private var pressCount = 0
    private var blocked:Bool { m.paused || m.needsRecovery || m.runtime.running || m.runtime.capturing }
    private var still:Bool { reduced || m.reduce }
    private var value:Double { brightness.draft ?? m.light?.value ?? 0 }

    var body: some View {
        let session = OverviewSession(m)
        VStack(alignment:.leading,spacing:16) {
            gestures(session)
            VStack(spacing:0) {
                display
                Divider()
                SoundCard(sound:m.sound)
            }.padding(.horizontal,20).padding(.vertical,4)
                .background(FlowSurface())
            HStack(alignment:.top,spacing:16) {
                media
                tools
            }
            if !m.controlNote.isEmpty {
                Label(m.controlNote,systemImage:"info.circle").font(.callout).foregroundStyle(.secondary)
            }
        }
        .task {
            while !Task.isCancelled {
                if m.canRefreshDevices && NSApp.isActive && !brightness.editing { m.refreshDevices() }
                do { try await Task.sleep(for:.seconds(4)) } catch { return }
            }
        }
        .background(DashboardWindow(mode:m.controlsWindow).allowsHitTesting(false))
        .onDisappear { brightness.cancel(); m.gestureHint = nil }
        .onChange(of:inspected) { m.gestureHint = nil }
        .onChange(of:m.sound.enabled) { m.gestureHint = nil }
        .task(id:m.gestureHint) {
            guard m.gestureHint != nil else { return }
            do { try await Task.sleep(for:.seconds(6)) } catch { return }
            m.gestureHint = nil
        }
        .onChange(of:blocked) { _,off in if off { brightness.cancel(); confirming = false } }
        .onChange(of:m.live) { _,on in if on { confirming = false } }
        .sheet(isPresented:$confirming) { SessionStart().environmentObject(m) }
        .animation(still ? nil:.easeInOut(duration:0.2),value:m.live)
    }

    private func gestures(_ session:OverviewSession) -> some View {
        HStack(spacing:wide ? 44:22) {
            VStack(alignment:.leading,spacing:14) {
                Label(session.profile.excluded ? "Excluded app" : session.pinned ? "Pinned to " + session.profile.name :
                        session.profile.id == "*" ? "Default profile" : session.profile.name,
                      systemImage:session.profile.excluded ? "hand.raised" : session.pinned ? "pin.fill" : "macwindow")
                    .lineLimit(1).truncationMode(.middle).help(session.profile.name)
                    .font(.system(size:13,weight:.medium)).foregroundStyle(Color(rgb:0xa3d4ff))
                VStack(alignment:.leading,spacing:8) {
                    Text(m.live ? "Gestures on" : "Gestures off")
                        .font(.system(size:wide ? 38:29,weight:.semibold)).tracking(-0.75)
                        .lineLimit(1).minimumScaleFactor(0.82).accessibilityAddTraits(.isHeader)
                    Text(gestureCaption(session))
                        .font(.system(size:14)).lineSpacing(2).lineLimit(2...4)
                        .foregroundStyle(Color(rgb:0xd4e4f6)).fixedSize(horizontal:false,vertical:true)
                        .frame(maxWidth:340,alignment:.leading)
                }
                Button {
                    if m.live { m.endLive() }
                    else if session.profile.excluded { m.page = .profiles }
                    else { confirming = true }
                } label: {
                    Label(m.live ? "Stop gestures" : session.profile.excluded ? "Manage apps" : "Turn on gestures",
                          systemImage:m.live ? "stop.fill" : session.profile.excluded ? "macwindow" : "power")
                    .font(.system(size:14,weight:.semibold))
                    .padding(.horizontal,16).frame(height:38)
                    .foregroundStyle(Color(rgb:0x0e2a4e))
                    .background(Color(rgb:m.live ? 0xe0edff:0xacebff),in:RoundedRectangle(cornerRadius:10))
                    .contentShape(Rectangle())
                }.buttonStyle(.plain).disabled(!m.live && blocked).padding(.top,4)
                if let action = session.lastAction {
                    Label(action,systemImage:"clock")
                        .lineLimit(2).font(.callout).foregroundStyle(.white.opacity(0.8)).help(action)
                }
            }.frame(maxWidth:.infinity,alignment:.leading)
            EdgeMap(config:m.config,app:m.front,pin:m.pinned,edge:$inspected,still:still,
                    compact:!wide,canEdit:!blocked && !session.profile.excluded,embedded:true) {
                m.selected = session.profile.id
                if inspected.doubleTap { m.edit() }
                else { m.edge = inspected; m.page = .gestures }
            }.frame(minWidth:288,maxWidth:wide ? 460:352)
        }
        .padding(.horizontal,wide ? 36:22).padding(.vertical,wide ? 30:20)
        .foregroundStyle(.white)
        .background {
            RoundedRectangle(cornerRadius:20,style:.continuous)
                .fill(LinearGradient(colors:[Color(rgb:0x0c1c35),Color(rgb:0x123860)],
                                     startPoint:.topLeading,endPoint:.bottomTrailing))
                .overlay(RoundedRectangle(cornerRadius:20).strokeBorder(.white.opacity(0.10)))
        }
    }

    private func gestureCaption(_ session:OverviewSession) -> String {
        if session.profile.excluded { return "Gestures are disabled in " + session.app + "." }
        if m.live {
            if m.liveNote != LiveInput.connectedNote { return m.liveNote }
            if let hint = m.gestureHint { return hint }
            let action = m.config.resolve(inspected,app:m.front,pinned:m.pinned).action
            if !m.sound.enabled && (action == .volume || action == .mute) {
                return "Turn on Sound below to use \(inspected.rawValue.lowercased()) for \(action.rawValue.lowercased())."
            }
            return "Use your trackpad here or in another app. Lift your finger to apply the change."
        }
        if !["Off","Stopped for practice","Paused • enable gestures to resume"].contains(m.liveNote) {
            return m.liveNote == "Trackpad unavailable. Open the packaged app." ?
                "Open FLOW from Applications to reconnect your trackpad." : m.liveNote
        }
        return "Choose an edge to see the movement. Turn on gestures to use it here or in another app."
    }

    private var display:some View {
        HStack(spacing:14) {
            ControlHeading(title:"Brightness",symbol:"sun.max.fill",detail:"")
                .frame(minWidth:130,alignment:.leading)
            if let light = m.light {
                Text(LevelReadout.percent(value))
                    .font(.headline.monospacedDigit()).frame(width:45,alignment:.trailing)
                    .contentTransition(.numericText())
                    .animation(still || brightness.editing ? nil:.easeOut(duration:0.18),value:value)
                Slider(value:Binding(get:{ max(0.05,value) },set:{ target in
                    guard !blocked, light == m.light else { return }
                    if let level = brightness.change(target) { m.brightness(level,from:light) }
                }),in:0.05...1) { active in
                    if active && !blocked { brightness.begin(light) }
                    else if let target = brightness.end(m.light), !blocked, light == m.light {
                        m.brightness(target,from:light)
                    }
                }.accessibilityLabel("Display brightness").accessibilityValue(LevelReadout.percent(value)).tint(.flow)
                    .onDisappear { brightness.cancel() }
                HStack(spacing:8) {
                    brightnessButton("sun.min","Decrease brightness",light,-0.0625)
                    brightnessButton("sun.max.fill","Increase brightness",light,0.0625)
                }.frame(width:110,alignment:.trailing)
            } else {
                Text("Built-in display unavailable").foregroundStyle(.secondary)
                Spacer()
                Button("Retry") { m.refreshDevices() }
            }
        }.frame(minHeight:62).disabled(blocked)
    }

    private func brightnessButton(_ symbol:String,_ name:String,_ light:ScreenLevel,_ change:Double) -> some View {
        Button { m.brightness(light.value + change,from:light) } label: {
            Image(systemName:symbol).font(.system(size:15,weight:.medium))
        }.accessibilityLabel(name).help(name).buttonStyle(FlowIconButton()).disabled(brightness.editing)
    }
    var media: some View {
        Card {
            ControlHeading(title:"Playback",symbol:"waveform",detail:m.player)
            HStack(spacing:16) {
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
                               detail:rule.action == .off ? "Off for this app" : m.pinned == nil ? m.frontName : "Pinned")
                    .layoutPriority(1)
                Spacer()
                Button("Edit") {
                    m.selected = m.pinned ?? m.config.profiles.first { $0.id == m.front }?.id ?? "*"
                    m.edit(tools:true)
                }.buttonStyle(.link).accessibilityLabel("Edit Quick Tools")
            }
            HStack(spacing:5) {
                ForEach(Array(rule.tools.prefix(rule.action == .off ? 0:3))) { item in
                    let resolved = m.target(item)
                    let action = item.url != nil || item.shortcutName != nil ? "Review " : "Open "
                    let description = action + item.title + " · " + ToolSelection.destination(item,resolved:resolved)
                    Button { m.openShortcutItem(item) } label: {
                        ToolIcon(item:item,size:34).contentShape(Rectangle())
                    }.buttonStyle(.plain).disabled(resolved == nil || rule.action == .off)
                        .help(description).accessibilityLabel(description)
                }
                Spacer(minLength:0)
                Button("Open") { m.openTools() }.controlSize(.large).disabled(rule.action == .off)
                    .accessibilityLabel("Open Quick Tools")
            }.frame(height:50)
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
