import SwiftUI
import FlowCore

struct FlowCommand: Identifiable, Equatable {
    enum Destination:Hashable {
        case page(Page), settings(PreferencePane), practice(Trigger), pin(String?), pause, picker
    }
    let id: Destination
    let title, detail, icon, keywords: String

    @MainActor static func results(_ query:String, in m:Workspace) -> [Self] {
        var commands = [Self]()
        func add(_ id:Destination,_ text:String,_ detail:String,_ icon:String,_ keywords:String = "") {
            let stopsLive:Bool
            switch id {
            case .page(let page): stopsLive = page.isPracticePage
            case .practice: stopsLive = true
            default: stopsLive = false
            }
            let warning = m.live && stopsLive ? "Stops live gestures · " : ""
            commands.append(Self(id:id,title:text,detail:warning + detail,icon:icon,keywords:keywords))
        }
        if !m.paused {
            add(.page(.setup),"Learn FLOW","Follow a guided setup and preview a gesture","book",
                "help tutorial beginner basics getting started guide how to use flow set up")
            add(.page(.controls),"Controls","Start gestures or adjust volume, brightness and media",Page.controls.icon,
                "review rules enable disable stop turn on off live sound audio mute music playback play pause skip tracks display windows")
            add(.page(.audit),"Check all gestures","Simulate rules or review everyday use test results",Page.audit.icon,
                "audit history accidental activation reliability")
            add(.picker,"Open Quick Tools","Choose a tool for the frontmost app","bolt")
            add(.page(.gestures),"Gestures","Preview a movement or change your gesture rules",Page.gestures.icon,
                "edit configure activation modifier key hold slide inward turn trackpad edge width")
            add(.page(.profiles),"Profiles","Set app rules, exclude apps or import and export profiles",Page.profiles.icon,
                "per app specific settings disable ignore exclusions presets backup restore")
            add(.page(.tools),"Edit Quick Tools","Manage shortcuts, app links and workflows",Page.tools.icon,
                "add remove change configure websites")
            add(.page(.overview),"Overview","See your current profile and gesture assignments",Page.overview.icon,"home dashboard")
            add(.page(.test),"Test Gesture","Practice one movement at a time",Page.test.icon,"try trackpad")
            add(.page(.compare),"Compare gestures","See how straight slides and inward turns differ",Page.compare.icon,"activation methods")
        }
        add(.page(.settings),"Settings","Appearance, login, menu bar and VoiceOver check",Page.settings.icon,
            "preferences dark light mode theme open at launch startup hide dock icon reduce motion voiceover voice over speech check")
        if !m.paused {
            add(.settings(.feedback),"Slide feedback","Haptics, level display and pointer stabilization","waveform.path",
                "settings fine steps precision hud cursor stabilize haptic ticks")
            add(.settings(.tools),"Quick Tools shortcut","Keyboard shortcut and screen edges","keyboard",
                "settings control option space shortcuts hotkey")
            add(.settings(.updates),"Updates","Check the current version and upgrade options","shippingbox",
                "settings homebrew uninstall remove source archive")
            add(.settings(.recovery),"Settings recovery","Practice, review backups or restore factory settings","clock.arrow.circlepath",
                "reset undo previous")
        }
        add(.page(.diagnostics),"Diagnostics","Check permissions, device status and practice reports",Page.diagnostics.icon,
            "accessibility support troubleshoot problems not working hardware")
        if !m.paused {
            for edge in Studio.edges + [.corner,.media] {
                let route = LiveRoute(edge,config:m.config,app:m.selected,pinned:nil)
                add(.practice(edge),"Practice " + edge.rawValue.lowercased(),
                    "\(m.profile.name) · \(route.match.action.rawValue) · \(route.instruction)",route.match.action.icon,
                    edge.doubleTap ? "try test doubletap" : "try test slide swipe")
            }
            if m.pinned != nil { add(.pin(nil),"Use automatic profiles","Follow the frontmost app","pin.slash","unpin release pin") }
            for p in m.config.profiles where !p.excluded && m.pinned != p.id {
                add(.pin(p.id),"Pin " + p.name,"Use this profile until unpinned · " + (p.id == "*" ? "Default" : p.id),"pin")
            }
        }
        add(.pause,m.paused ? "Resume FLOW":"Pause FLOW",
            m.paused ? "Restore shortcuts and leave live gestures off" : "Stop gestures and release the keyboard shortcut",
            m.paused ? "play":"pause",m.paused ? "unpause" : "")
        if query.allSatisfy(\.isWhitespace) { return commands }
        let words = query.lowercased().split { !$0.isLetter && !$0.isNumber }
        guard !words.isEmpty else { return [] }
        return commands.compactMap { command -> (Self,Int)? in
            let title = command.title.lowercased()
            let detail = command.detail.lowercased()
            let parts = title.split { !$0.isLetter && !$0.isNumber }
            let aliases = command.keywords.split(separator:" ")
            var score = 0
            for word in words {
                if parts.contains(where:{ $0.hasPrefix(word) }) { score += 4 }
                else if aliases.contains(word) { score += 3 }
                else if title.contains(word) { score += 2 }
                else if detail.contains(word) { score += 1 }
                else if aliases.contains(where:{ $0.hasPrefix(word) }) { continue }
                else { return nil }
            }
            return (command,score)
        }.sorted { $0.1 > $1.1 }.map { $0.0 }
    }

    @MainActor func perform(in m:Workspace) {
        guard !m.showingEveryday, !m.everyday.running, !m.runtime.running, !m.runtime.capturing,
              !m.volumeStrip.visible, m.draft == nil, m.picker == nil,
              Self.results("",in:m).contains(self) else { return }
        m.notice = ""
        switch id {
        case .settings(let pane):
            m.preferencesPane = pane
            m.page = .settings
        case .page(let p):
            if p == .settings { m.preferencesPane = .general }
            if p == .test { m.guided = false }
            if p == .compare && !m.edge.vertical { m.edge = .right }
            m.page = p
        case .practice(let edge):
            m.guided = false; m.edge = edge; m.page = .test
        case .pin(let target):
            m.pinned = target
            m.notice = target.flatMap { id in m.config.profiles.first { $0.id == id }?.name }
                .map { "Pinned to " + $0 } ?? "Profiles now follow the frontmost app."
        case .pause: m.togglePause()
        case .picker: m.openTools()
        }
    }
}

/// Keep Return attached to the highlighted command if the list changes while searching.
struct CommandSelection {
    private var choice:FlowCommand?

    init(first:FlowCommand? = nil) { choice = first }

    func index(in commands:[FlowCommand]) -> Int? {
        guard let choice else { return commands.indices.first }
        return commands.firstIndex(of:choice)
    }

    mutating func move(up:Bool, in commands:[FlowCommand]) {
        guard !commands.isEmpty else { return }
        let current = index(in:commands) ?? (up ? 0 : -1)
        choice = commands[(current + commands.count + (up ? -1 : 1)) % commands.count]
    }
}

struct CommandPalette: View {
    @EnvironmentObject private var m:Workspace
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var selection = CommandSelection()
    @FocusState private var focused:Bool
    var body:some View {
        let commands = FlowCommand.results(query,in:m)
        let index = selection.index(in:commands)
        VStack(spacing:12) {
            HStack(spacing:12) {
                Image(systemName:"magnifyingglass").foregroundStyle(Color.flow).font(.title2).accessibilityHidden(true)
                TextField("Search for help, a gesture or a setting",text:$query)
                    .font(.title3).textFieldStyle(.plain).focused($focused)
                    .accessibilityLabel("Search FLOW")
                    .accessibilityHint(index.map { "\(commands[$0].title), \($0+1) of \(commands.count). Use arrow keys to select and Return to choose." } ?? "No selection")
                    .onSubmit { if let index { run(commands[index]) } }
                    .onKeyPress(keys:[.upArrow,.downArrow]) { key in
                        guard !commands.isEmpty else { return .ignored }
                        selection.move(up:key.key == .upArrow,in:commands)
                        return .handled
                    }
                if !query.isEmpty {
                    Button { query = ""; focused = true } label: { Image(systemName:"xmark.circle.fill") }
                        .buttonStyle(.plain).accessibilityLabel("Clear search")
                }
                Button("Close") { dismiss() }.keyboardShortcut(.cancelAction)
            }.padding(.horizontal,6).padding(.top,4)
            Divider()
            ScrollViewReader { scroll in
                ScrollView {
                    if commands.isEmpty {
                        Text(m.paused ? "FLOW is paused. Search for “resume”, “settings” or “diagnostics”." :
                                "No matches. Try “help”, “right edge” or “dark mode”.")
                            .foregroundStyle(.secondary).padding(.top,40)
                    }
                    LazyVStack(spacing:3) {
                        ForEach(Array(commands.enumerated()),id:\.element.id) { n,command in
                            Button { run(command) } label: {
                                HStack(spacing:12) {
                                    Image(systemName:command.icon).font(.title3).foregroundStyle(Color.flow).frame(width:26).accessibilityHidden(true)
                                    VStack(alignment:.leading,spacing:3) {
                                        Text(command.title).font(.headline)
                                        Text(command.detail).font(.callout).foregroundStyle(.secondary).lineLimit(1)
                                    }
                                    Spacer()
                                    if n == index { Image(systemName:"return").foregroundStyle(.secondary).accessibilityHidden(true) }
                                }.padding(10).contentShape(Rectangle())
                                    .background(Color.flow.opacity(n == index ? 0.14:0),in:RoundedRectangle(cornerRadius:10))
                            }.buttonStyle(.plain).id(n)
                                .accessibilityLabel(command.title)
                                .accessibilityValue(command.detail)
                                .accessibilityAddTraits(n == index ? .isSelected : [])
                                .help(command.detail)
                        }
                    }
                }
                .onChange(of:query,initial:true) { _,_ in
                    selection = CommandSelection(first:commands.first)
                    scroll.scrollTo(0,anchor:.top)
                }
                .onChange(of:index) { _,i in if let i { scroll.scrollTo(i) } }
            }
            Divider()
            HStack(spacing:16) {
                Text("↑ ↓   Select")
                Text("Return   Choose")
                Text("Esc   Close")
                Spacer()
                if let index { Text("\(index + 1) of \(commands.count)").monospacedDigit() }
            }
                .font(.callout).foregroundStyle(.secondary)
        }.padding(18).frame(width:540,height:452)
            .onAppear { focused = true }
    }
    private func run(_ command:FlowCommand) {
        dismiss()
        command.perform(in:m)
    }
}
