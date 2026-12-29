import SwiftUI
import FlowCore

struct FlowCommand: Identifiable, Equatable {
    enum Destination:Hashable {
        case page(Page), settings(PreferencePane), gesture(Trigger), pin(String?), pause, picker
    }
    let id: Destination
    let title, detail, icon, keywords: String

    @MainActor static func results(_ query:String, in m:Workspace) -> [Self] {
        var commands = [Self]()
        func add(_ id:Destination,_ text:String,_ detail:String,_ icon:String,_ keywords:String = "") {
            let stopsLive:Bool
            switch id {
            case .page(let page): stopsLive = page.isPracticePage
            case .gesture: stopsLive = false
            default: stopsLive = false
            }
            let warning = m.live && stopsLive ? "Stops live gestures · " : ""
            commands.append(Self(id:id,title:text,detail:warning + detail,icon:icon,keywords:keywords))
        }
        if !m.paused {
            add(.page(.setup),"Learn FLOW","See how to move your finger along each edge","book",
                "help tutorial beginner basics getting started guide how to use flow set up")
            add(.page(.controls),"Controls","Start gestures or adjust volume, brightness and media",Page.controls.icon,
                "review rules enable disable stop turn on off live sound audio mute music playback play pause skip tracks display windows")
            add(.picker,"Open Quick Tools","Choose a tool for the frontmost app","bolt")
            add(.page(.gestures),"Gestures","Change what each edge does",Page.gestures.icon,
                "edit configure activation modifier key hold slide inward turn trackpad edge width")
            add(.page(.profiles),"Profiles","Set app rules, exclude apps or import and export profiles",Page.profiles.icon,
                "per app specific settings disable ignore exclusions presets backup restore")
            add(.page(.tools),"Edit Quick Tools","Manage shortcuts, app links and workflows",Page.tools.icon,
                "add remove change configure websites")
        }
        add(.page(.settings),"Settings","Appearance, login and menu bar",Page.settings.icon,
            "preferences dark light mode theme open at launch startup hide dock icon reduce motion accessibility")
        if !m.paused {
            add(.settings(.feedback),"Slide feedback","Level timing, haptics, display and pointer stabilization","waveform.path",
                "settings fine steps precision hud cursor stabilize haptic ticks strong live volume brightness on lift apply")
            add(.settings(.tools),"Quick Tools shortcut","Keyboard shortcut and screen edges","keyboard",
                "settings control option space shortcuts hotkey")
            add(.settings(.recovery),"Settings recovery","Review backups or restore defaults","clock.arrow.circlepath",
                "reset undo previous factory")
        }
        if !m.paused {
            for edge in Studio.edges + Studio.taps(m.config,app:m.selected) {
                let route = LiveRoute(edge,config:m.config,app:m.selected,pinned:nil)
                add(.gesture(edge),"Edit " + edge.rawValue.lowercased(),
                    "\(m.profile.name) · \(route.match.title) · \(route.instruction)",route.match.action.icon,
                    edge.doubleTap ? "try test doubletap" : "try test slide swipe")
            }
            if m.pinned != nil { add(.pin(nil),"Use automatic profiles","Follow the frontmost app","pin.slash","unpin release pin") }
            for p in m.config.profiles where m.config.profiles.count > 1 && !p.excluded && m.pinned != p.id {
                add(.pin(p.id),"Pin " + p.name,"Use this profile across apps until you unpin it","pin")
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
            m.page = p
        case .gesture(let edge):
            if edge.doubleTap {
                m.page = .profiles
                m.edit()
            } else {
                m.edge = edge
                m.page = .gestures
            }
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
    @Environment(\.colorScheme) private var scheme
    @State private var query = ""
    @State private var selection = CommandSelection()
    @FocusState private var focused:Bool
    var body:some View {
        let commands = FlowCommand.results(query,in:m)
        let index = selection.index(in:commands)
        VStack(spacing:0) {
            HStack(spacing:12) {
                Image(systemName:"magnifyingglass").foregroundStyle(Ink.accent(scheme)).font(.system(size:18,weight:.bold)).accessibilityHidden(true)
                TextField("Search for help, a gesture or a setting",text:$query)
                    .font(.system(size:18,weight:.medium)).textFieldStyle(.plain).focused($focused)
                    .accessibilityLabel("Search FLOW")
                    .accessibilityHint(index.map { "\(commands[$0].title), \($0+1) of \(commands.count). Use arrow keys to select and Return to choose." } ?? "No selection")
                    .onSubmit { if let index { run(commands[index]) } }
                    .onKeyPress(keys:[.upArrow,.downArrow]) { key in
                        guard !commands.isEmpty else { return .ignored }
                        selection.move(up:key.key == .upArrow,in:commands)
                        return .handled
                    }
                if !query.isEmpty {
                    Button { query = ""; focused = true } label: { Image(systemName:"xmark").font(.system(size:11,weight:.bold)) }
                        .buttonStyle(PaperIconButton(side:26)).accessibilityLabel("Clear search").help("Clear search")
                }
                Button("Close") { dismiss() }.buttonStyle(.quietSmall).keyboardShortcut(.cancelAction)
            }.padding(.horizontal,20).frame(height:62).background(Ink.card(scheme))
            rule
            ScrollViewReader { scroll in
                ScrollView {
                    if commands.isEmpty {
                        Text(m.paused ? "FLOW is paused. Search for “resume” or “settings”." :
                                "No matches. Try “help”, “right edge” or “dark mode”.")
                            .foregroundStyle(Color.soft).padding(.top,40)
                    }
                    LazyVStack(spacing:2) {
                        ForEach(Array(commands.enumerated()),id:\.element.id) { n,command in
                            let on = n == index
                            Button { run(command) } label: {
                                HStack(spacing:12) {
                                    Image(systemName:command.icon).font(.system(size:14,weight:.bold))
                                        .foregroundStyle(on ? Color.white:Ink.accent(scheme)).frame(width:32,height:32)
                                        .background(on ? Color.white.opacity(0.18):Ink.raised(scheme),in:RoundedRectangle(cornerRadius:9,style:.continuous))
                                        .accessibilityHidden(true)
                                    VStack(alignment:.leading,spacing:2) {
                                        Text(command.title).font(.system(size:14,weight:.semibold))
                                        Text(command.detail).font(.system(size:12)).opacity(on ? 0.9:0.7).lineLimit(1)
                                    }
                                    Spacer(minLength:4)
                                    if on { Image(systemName:"return").font(.system(size:13,weight:.bold)).accessibilityHidden(true) }
                                }.frame(minHeight:50).contentShape(Rectangle())
                            }.buttonStyle(PaperRow(selected:on,still:m.reduce)).id(n)
                                .accessibilityLabel(command.title)
                                .accessibilityValue(command.detail)
                                .accessibilityAddTraits(on ? .isSelected : [])
                                .help(command.detail)
                        }
                    }.padding(.horizontal,12)
                }.contentMargins(.vertical,10,for:.scrollContent)
                .onChange(of:query,initial:true) { _,_ in
                    selection = CommandSelection(first:commands.first)
                    scroll.scrollTo(0,anchor:.top)
                }
                .onChange(of:index) { _,i in if let i { scroll.scrollTo(i) } }
            }
            rule
            HStack(spacing:16) {
                HStack(spacing:4) { KeyCap("↑"); KeyCap("↓"); Text("Select").padding(.leading,3) }
                HStack(spacing:7) { KeyCap("↩"); Text("Choose") }
                HStack(spacing:7) { KeyCap("esc"); Text("Close") }
                Spacer()
                if let index { Text("\(index + 1) of \(commands.count)").monospacedDigit() }
            }.font(.callout).foregroundStyle(Color.soft).padding(.horizontal,20).frame(height:46).background(Ink.card(scheme))
        }.frame(width:540,height:452).background(FlowCanvas())
            .onAppear { focused = true }
    }
    private var rule:some View { Rectangle().fill(Ink.line(scheme)).frame(height:1).accessibilityHidden(true) }
    private func run(_ command:FlowCommand) {
        dismiss()
        command.perform(in:m)
    }
}
