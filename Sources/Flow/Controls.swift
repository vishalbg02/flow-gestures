import SwiftUI
import FlowCore

/// On-lift drags keep a draft. Live drags advance only on verified readbacks.
/// Keyboard and accessibility edits without drag callbacks commit directly.
struct LevelEdit<Snapshot:Equatable> {
    private final class Drag {
        var expected: Snapshot?
        init(_ source: Snapshot) { expected = source }
    }
    private var live: Drag?
    private var source:Snapshot?
    private(set) var draft:Double?
    var editing:Bool { source != nil }

    mutating func begin(_ snapshot:Snapshot, live:Bool = false) {
        source = snapshot
        self.live = live ? Drag(snapshot) : nil
        draft = nil
    }

    mutating func update(_ value:Double, current:Snapshot,
                         apply:(Double,Snapshot,@escaping (Snapshot) -> Void) -> Void) {
        guard let live else {
            if let level = change(value) { apply(level,current,{ _ in }) }
            return
        }
        guard value.isFinite, let expected = live.expected else { return }
        live.expected = nil
        guard current == expected else { return }
        apply(value,expected) { [weak live] actual in live?.expected = actual }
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
        live = nil
        source = nil
        draft = nil
    }
}

extension LevelEdit where Snapshot == SoundSnapshot {
    @MainActor mutating func setVolume(_ value:Double, from output:SoundSnapshot, sound:OutputSound) {
        guard sound.enabled, !sound.pending, !output.muted, output == sound.current else { return }
        update(value,current:output) { level,source,verified in
            _ = sound.apply(level,from:source,verified:verified,onDeferredResult:nil)
        }
    }
}

extension LevelEdit where Snapshot == ScreenLevel {
    @MainActor mutating func setBrightness(_ value:Double, from screen:ScreenLevel, owner:Workspace) {
        guard screen == owner.light else { return }
        update(value,current:screen) { level,source,verified in
            if let actual = owner.brightness(level,from:source) { verified(actual) }
        }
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
    var warm = false

    var body: some View {
        HStack(spacing:12) {
            InkIcon(symbol:symbol,warm:warm)
            VStack(alignment:.leading,spacing:2) {
                Text(title).font(.system(size:14,weight:.bold))
                if !detail.isEmpty {
                    Text(detail).font(.callout).foregroundStyle(Ink.soft)
                        .lineLimit(wrap ? nil : 1).fixedSize(horizontal:false,vertical:true)
                        .help(detail)
                }
            }
        }.accessibilityElement(children:.combine)
    }
}

/// The two rows of blocks under the gestures board.
enum ControlRow {
    static let level:CGFloat = 164
    static let tools:CGFloat = 138
}

/// A plain block with the same slanted seam as the levels.
struct BlockCard<Content:View>:View {
    var leading = false
    @ViewBuilder let content:() -> Content
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    var body:some View {
        let shape = Block(leading:leading,trailing:!leading)
        VStack(alignment:.leading,spacing:0,content:content)
            .padding(.leading,leading ? Block.limit+10:20).padding(.trailing,leading ? 18:Block.limit).padding(.vertical,18)
            .frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.topLeading)
            .background(Ink.card(scheme),in:shape)
            .overlay { if contrast == .increased { shape.strokeBorder(Color.primary.opacity(0.5),lineWidth:1) } }
    }
}

struct Controls: View {
    var wide = false
    @State private var inspected: Trigger = .right
    @EnvironmentObject private var m: Workspace
    @Environment(\.dismissWindow) private var dismissWindow
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @State private var brightness = LevelEdit<ScreenLevel>()
    @State private var confirming = false
    @State private var confirmPractice = false
    @State private var lastPress: MediaCommand?
    @State private var pressCount = 0
    private var blocked:Bool { m.paused || m.needsRecovery || m.runtime.running || m.runtime.capturing }
    private var still:Bool { reduced || m.reduce }
    private var value:Double { brightness.draft ?? m.light?.value ?? 0 }

    var body: some View {
        let session = OverviewSession(m)
        VStack(alignment:.leading,spacing:Block.gap) {
            gestures(session)
            AccessCard()
            Seam(height:ControlRow.level) { display } right: { SoundCard(sound:m.sound) }
            Seam(height:ControlRow.tools) { media } right: { tools }
            if !m.controlNote.isEmpty {
                Label(m.controlNote,systemImage:"info.circle").font(.callout).foregroundStyle(Ink.soft)
            }
        }
        .task {
            while !Task.isCancelled {
                if m.canRefreshDevices && NSApp.isActive && !brightness.editing { m.refreshDevices() }
                do { try await Task.sleep(for:.seconds(4)) } catch { return }
            }
        }
        .background(DashboardWindow(mode:m.controlsWindow).allowsHitTesting(false))
        .onAppear {
            inspected = m.lessonEdge
            if m.reviewAfterLesson {
                m.reviewAfterLesson = false
                confirming = !m.live && !blocked
            }
        }
        .onDisappear { brightness.cancel(); m.gestureHint = nil }
        .onChange(of:m.reviewAfterLesson) { _,requested in
            if requested && m.page == .controls {
                m.reviewAfterLesson = false
                confirming = !m.live && !blocked
            }
        }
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
        .alert("Stop gestures to practice?",isPresented:$confirmPractice) {
            Button("Cancel",role:.cancel) {}
            Button("Stop and practice") { startLesson() }
        } message: {
            Text("You can try this gesture without changing anything on your Mac. Turn gestures back on when you finish.")
        }
        .animation(still ? nil:Ink.glide,value:m.live)
    }

    private func startLesson() {
        guard !blocked, !m.sound.pending, m.picker == nil, m.draft == nil else { return }
        m.lessonEdge = inspected
        m.page = .setup
    }

    private func gestures(_ session:OverviewSession) -> some View {
        let route = LiveRoute(inspected,config:m.config,app:m.front,pinned:m.pinned,soundEnabled:true)
        let excluded = session.profile.excluded
        let on = m.live
        return HStack(alignment:.center,spacing:wide ? 48:24) {
            VStack(alignment:.leading,spacing:0) {
                Text(on ? "Gestures on":"Gestures off").font(Ink.title(wide ? 40:27)).lineLimit(1).minimumScaleFactor(0.7)
                    .contentTransition(still ? .identity:.opacity)
                    .accessibilityLabel("Trackpad gestures " + (on ? "on":"off")).accessibilityAddTraits(.isHeader)
                Text(gestureCaption(session)).font(.system(size:14,weight:.medium)).opacity(0.86)
                    .lineLimit(3).fixedSize(horizontal:false,vertical:true).padding(.top,6)
                ViewThatFits(in:.horizontal) {
                    HStack(spacing:8) { switchButtons(on,excluded) }
                    VStack(alignment:.leading,spacing:8) { switchButtons(on,excluded) }
                }.padding(.top,16)
                Spacer(minLength:wide ? 26:20)
                VStack(alignment:.leading,spacing:3) {
                    Text(inspected.rawValue).font(.system(size:13,weight:.semibold)).opacity(0.8)
                    Text(route.match.title).font(Ink.title(wide ? 24:19)).lineLimit(2).minimumScaleFactor(0.7)
                }.accessibilityElement(children:.combine)
                Group {
                    // What just happened wins over the steps while a hint is up.
                    if let note = instruction(route) {
                        Text(note).font(.system(size:14,weight:.semibold)).lineSpacing(2)
                            .fixedSize(horizontal:false,vertical:true).frame(maxWidth:430,alignment:.leading)
                    } else { StepList(steps:route.steps(flipped:m.config.flip),label:route.movementHint) }
                }.frame(minHeight:74,alignment:.topLeading).padding(.top,9)
                HStack(spacing:8) {
                    if route.supported {
                        Button {
                            if m.live { confirmPractice = true } else { startLesson() }
                        } label: {
                            Label("Try it",systemImage:"hand.point.up.left")
                        }
                        .disabled(blocked || m.sound.pending || m.picker != nil || m.draft != nil)
                        .help("Practice without changing anything on your Mac")
                        .accessibilityLabel("Try it")
                        .accessibilityHint("Practice " + inspected.rawValue.lowercased() + " without changing settings.")
                    }
                    if !excluded {
                        Button("Edit") {
                            m.selected = session.profile.id
                            if inspected.doubleTap { m.edit() }
                            else { m.edge = inspected; m.page = .gestures }
                        }.disabled(blocked)
                            .accessibilityLabel("Edit " + inspected.rawValue)
                            .help("Change this gesture for the active profile.")
                    }
                }.buttonStyle(BoardButton(on:on)).padding(.top,12)
                if !m.lastAction.isEmpty && !excluded {
                    let action = "Last action · " + m.lastAction
                    Label(action,systemImage:"clock").lineLimit(2).font(.callout).opacity(0.86).help(action).padding(.top,12)
                }
            }.frame(minWidth:200,maxWidth:.infinity,alignment:.leading)
            EdgeMap(config:m.config,app:m.front,pin:m.pinned,edge:$inspected,still:still,
                    compact:!wide,canEdit:false,embedded:true) {}
                .frame(minWidth:236,maxWidth:wide ? 460:290)
        }
        .foregroundStyle(.white)
        .padding(.leading,wide ? 32:22).padding(.trailing,wide ? 32:20).padding(.vertical,wide ? 30:22)
        .fixedSize(horizontal:false,vertical:true)
        .background {
            // Turning gestures on pulls a sheet of blue across the board.
            ZStack {
                Ink.slab
                SlantFill(value:on ? 1:0).fill(Ink.fold).animation(still ? nil:.easeOut(duration:0.34),value:on)
                SlantFill(value:on ? 1:0).fill(Ink.action).animation(still ? nil:.easeInOut(duration:0.55),value:on)
            }.clipShape(Sheet(radius:22))
        }
        .overlay { if contrast == .increased { Sheet(radius:22).strokeBorder(.white.opacity(0.7),lineWidth:1).allowsHitTesting(false) } }
        // The board is dark in both modes, so everything on it is too.
        .environment(\.colorScheme,.dark)
    }

    @ViewBuilder private func switchButtons(_ on:Bool,_ excluded:Bool) -> some View {
        if on {
            Button("Stop gestures") { m.endLive() }
                .buttonStyle(BoardButton(on:true,main:true)).help("Stop listening for trackpad gestures. Your saved rules stay in place.")
            Button {
                guard m.live, m.draft == nil, m.picker == nil else { return }
                m.input.invalidate()
                dismissWindow(id:"main")
                m.returnFocus()
            } label: { Text("Keep running in menu bar") }
                .buttonStyle(BoardButton(on:true))
                .disabled(m.draft != nil || m.picker != nil)
                .help("Close this window and keep gestures on. Reopen FLOW from the menu bar. Quit (⌘Q) stops them until FLOW opens again.")
        } else {
            Button(excluded ? "Manage apps" : "Turn on gestures") {
                if excluded { m.page = .profiles }
                else { confirming = true }
            }.buttonStyle(PrimaryButton()).disabled(blocked)
                .help(excluded ? "See which apps ignore gestures." : "Review sound and other controls before starting background gestures.")
        }
    }

    private func instruction(_ route:LiveRoute) -> String? {
        if m.live, let hint = m.gestureHint { return hint }
        if route.match.action == .off { return "This gesture is off for the current profile." }
        if !m.sound.enabled && (route.match.action == .volume || route.match.action == .mute) && m.live {
            return "Turn on Sound below, or choose Try it to practice without changing your volume."
        }
        return nil
    }

    private func gestureCaption(_ session:OverviewSession) -> String {
        if session.profile.excluded { return "Gestures are disabled in " + session.app + "." }
        if m.live && m.liveNote != LiveInput.connectedNote { return m.liveNote }
        if !m.live && !["Off","Stopped for practice","Paused • enable gestures to resume"].contains(m.liveNote) {
            return m.liveNote == "Trackpad unavailable. Open the packaged app." ?
                "Open FLOW from Applications to reconnect your trackpad." : m.liveNote
        }
        if session.pinned { return "Pinned to " + session.profile.name }
        if session.profile.id != "*" { return "Using gestures for " + session.profile.name }
        return m.live ? "Active here and in other apps." : "Turn them on to control your Mac from the edges of your trackpad."
    }

    @ViewBuilder private var display:some View {
        if let light = m.light {
            LevelTile(title:"Brightness",detail:DisplayLight.name(light.display),symbol:"sun.max.fill",label:"Display brightness",
                      value:Binding(get:{ max(0.05,value) },set:{ target in
                guard !blocked else { return }
                brightness.setBrightness(target,from:light,owner:m)
            }),range:0.05...1,percent:LevelPreview(level:value).percent,valueText:LevelReadout.percent(value),warm:true,
                      waiting:brightness.draft != nil && m.config.applyOnLift == true,still:still,shape:Block(trailing:true),
                      onEditingChanged:{ active in
                if active && !blocked { brightness.begin(light,live:m.config.applyOnLift != true) }
                else if let target = brightness.end(m.light), !blocked, light == m.light {
                    m.brightness(target,from:light)
                }
            },onCancel:{ brightness.cancel() })
                .help("Drag anywhere on this block to adjust the display. Choose Live or On lift in Settings → Feedback.")
                .onDisappear { brightness.cancel() }
                .overlay(alignment:.topTrailing) {
                    HStack(spacing:6) {
                        brightnessButton("minus","Decrease brightness",light,-0.0625)
                        brightnessButton("plus","Increase brightness",light,0.0625)
                    }.padding(.top,14).padding(.trailing,22)
                }.disabled(blocked)
        } else {
            BlockCard {
                ControlHeading(title:"Brightness",symbol:"sun.max.fill",detail:"No adjustable display",wrap:true,warm:true)
                Spacer(minLength:0)
                Button("Retry") { m.refreshDevices() }.buttonStyle(.quiet).disabled(blocked)
            }
        }
    }

    private func brightnessButton(_ symbol:String,_ name:String,_ light:ScreenLevel,_ change:Double) -> some View {
        Button { m.brightness(light.value + change,from:light) } label: {
            Image(systemName:symbol).font(.system(size:13,weight:.bold))
        }.accessibilityLabel(name).help(name).buttonStyle(CutIconButton()).disabled(brightness.editing)
    }
    var media: some View {
        BlockCard {
            ControlHeading(title:"Playback",symbol:"waveform",detail:m.player)
            Spacer(minLength:0)
            HStack(spacing:8) {
                transport(.previous,"backward.end.fill")
                transport(.toggle,m.isPlaying.map { $0 ? "pause.fill":"play.fill" } ?? "playpause.fill")
                transport(.next,"forward.end.fill")
            }.disabled(!Playback.available || blocked)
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
            Image(systemName:symbol).font(.system(size:primary ? 17:15,weight:.bold))
        }.buttonStyle(TransportButton(primary:primary,flash:!still && lastPress == command,still:still))
            .help(command.title).accessibilityLabel(command.title)
    }
    var tools: some View {
        let rule = m.config.resolve(.shortcut,app:m.front,pinned:m.pinned)
        return BlockCard(leading:true) {
            HStack {
                ControlHeading(title:"Quick Tools",symbol:"square.grid.2x2.fill",
                               detail:rule.action == .off ? "Off for this app" : m.pinned == nil ? m.frontName : "Pinned")
                    .layoutPriority(1)
                Spacer()
                Button("Edit") {
                    m.selected = m.pinned ?? m.config.profiles.first { $0.id == m.front }?.id ?? "*"
                    m.edit(tools:true)
                }.buttonStyle(.quietSmall).accessibilityLabel("Edit Quick Tools").help("Choose the tools for the active profile.")
            }
            Spacer(minLength:0)
            HStack(spacing:4) {
                ForEach(Array(rule.tools.prefix(rule.action == .off ? 0:3))) { item in
                    let resolved = m.target(item)
                    let action = item.url != nil || item.shortcutName != nil ? "Review " : "Open "
                    let description = action + item.title + " · " + ToolSelection.destination(item,resolved:resolved)
                    Button { m.openShortcutItem(item) } label: {
                        ToolIcon(item:item,size:34).padding(4)
                    }.buttonStyle(PaperTap(radius:9)).disabled(resolved == nil || rule.action == .off)
                        .help(description).accessibilityLabel(description)
                }
                Spacer(minLength:0)
                Button("Open") { m.openTools() }.buttonStyle(.quiet).disabled(rule.action == .off)
                    .accessibilityLabel("Open Quick Tools").help("Pick an app, website or Shortcut to open.")
            }.frame(height:42)
        }
    }
}

/// Buttons on the gestures board. White is the main one while the board is blue.
struct BoardButton: ButtonStyle {
    let on:Bool
    var main = false
    /// On the indigo page itself the quiet button is one step lighter.
    var onFold = false
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var hover = false
    func makeBody(configuration:Configuration) -> some View {
        let down = configuration.isPressed
        let paper = main ? (down ? 0xcdd5ff:hover ? 0xe6eaff:0xffffff):onFold ? (down ? 0x06066b:hover ? 0x2a2acb:0x1c1cb4):on ? (down ? 0x06066b:hover ? 0x0b0ba8:0x090995):(down ? 0x434986:hover ? 0x373d74:0x2b3062)
        configuration.label.font(.system(size:main ? 14:13,weight:main ? .bold:.semibold)).foregroundStyle(main ? Ink.action:.white).lineLimit(1)
            .padding(.leading,main ? 17:13).padding(.trailing,main ? 22:18).frame(height:main ? 40:34)
            .background(Color(rgb:paper),in:Cut())
            .contentShape(Rectangle())
            .scaleEffect(down && !reduced ? 0.975:1)
            .animation(reduced ? nil:Ink.quick,value:down).animation(reduced ? nil:Ink.quick,value:hover)
            .opacity(enabled ? 1:0.45).onHover { hover = $0 }
    }
}

private struct TransportButton: ButtonStyle {
    let primary:Bool
    let flash:Bool
    let still:Bool
    @Environment(\.isEnabled) private var enabled
    @Environment(\.colorScheme) private var scheme
    @State private var hover = false
    func makeBody(configuration:Configuration) -> some View {
        let down = configuration.isPressed || flash
        configuration.label.foregroundStyle(primary ? Color.white:.primary).padding(.trailing,5)
            .frame(width:primary ? 78:58,height:40)
            .background(primary ? Ink.action:Ink.raised(scheme),in:Cut())
            .overlay(Cut().fill(Color(rgb:primary ? 0xffffff:scheme == .dark ? 0xffffff:0x000000).opacity(down ? 0.16:hover && enabled ? 0.07:0)))
            .contentShape(Rectangle()).scaleEffect(down && !still ? 0.93:1)
            .animation(still ? nil:Ink.quick,value:down).animation(still ? nil:Ink.quick,value:hover)
            .opacity(enabled ? 1:0.42).onHover { hover = $0 }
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
