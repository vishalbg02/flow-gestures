import SwiftUI
import FlowCore

struct FlowCommand: Identifiable {
    enum Destination:Hashable {
        case page(Page), practice(Trigger), pin(String?), pause, picker
    }
    let id: Destination
    let title, detail, icon: String

    @MainActor static func results(_ query:String, in m:Workspace) -> [Self] {
        var commands = [Self]()
        func add(_ id:Destination,_ text:String,_ detail:String,_ icon:String) {
            commands.append(Self(id:id,title:text,detail:detail,icon:icon))
        }
        if !m.paused {
            add(.page(.audit),"Check all gestures","Simulate rules or review everyday use test results",Page.audit.icon)
            add(.picker,"Open Quick Tools","Choose a tool for the frontmost app","bolt")
        }
        for page in Page.allCases where page != .audit && (!m.paused || page == .settings || page == .diagnostics) {
            let detail:String
            switch page {
            case .controls: detail = "Volume, brightness, media and windows"
            case .tools: detail = "Shortcuts, app links and workflows"
            case .profiles: detail = "Presets, exclusions, import and export"
            case .settings: detail = "Appearance, updates, permissions and feedback"
            default: detail = "Open in FLOW"
            }
            add(.page(page),page.rawValue,detail,page.icon)
        }
        if !m.paused {
            for edge in Studio.edges + [.corner,.media] {
                let route = LiveRoute(edge,config:m.config,app:m.selected,pinned:nil)
                add(.practice(edge),"Practice " + edge.rawValue.lowercased(),
                    "\(m.profile.name) · \(route.match.action.rawValue) · \(route.instruction)",route.match.action.icon)
            }
            if m.pinned != nil { add(.pin(nil),"Use automatic profiles","Follow the frontmost app","pin.slash") }
            for p in m.config.profiles where !p.excluded && m.pinned != p.id {
                add(.pin(p.id),"Pin " + p.name,"Use this profile until unpinned · " + (p.id == "*" ? "Default" : p.id),"pin")
            }
        }
        add(.pause,m.paused ? "Resume FLOW":"Pause FLOW","Live gestures stay off after resuming",m.paused ? "play":"pause")
        let words = query.lowercased().split(whereSeparator:\.isWhitespace)
        if words.isEmpty { return commands }
        return commands.compactMap { command -> (Self,Int)? in
            let title = command.title.lowercased()
            let detail = command.detail.lowercased()
            let parts = title.split { !$0.isLetter && !$0.isNumber }
            var score = 0
            for word in words {
                if parts.contains(where:{ $0.hasPrefix(word) }) { score += 3 }
                else if title.contains(word) { score += 2 }
                else if detail.contains(word) { score += 1 }
                else { return nil }
            }
            return (command,score)
        }.sorted { $0.1 > $1.1 }.map { $0.0 }
    }

    @MainActor func perform(in m:Workspace) {
        guard !m.showingEveryday, !m.runtime.running, m.draft == nil, m.picker == nil,
              Self.results("",in:m).contains(where: { $0.id == id }) else { return }
        m.notice = ""
        switch id {
        case .page(let p):
            if p == .test { m.guided = false }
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

struct CommandPalette: View {
    @EnvironmentObject private var m:Workspace
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var index = 0
    @FocusState private var focused:Bool
    var body:some View {
        let commands = FlowCommand.results(query,in:m)
        VStack(spacing:12) {
            HStack(spacing:12) {
                Image(systemName:"magnifyingglass").foregroundStyle(Color.flow).font(.title2)
                TextField("Find a gesture, profile or command",text:$query)
                    .font(.title3).textFieldStyle(.plain).focused($focused)
                    .onSubmit { if commands.indices.contains(index) { run(commands[index]) } }
                    .onKeyPress(keys:[.upArrow,.downArrow]) { key in
                        guard !commands.isEmpty else { return .ignored }
                        index = (index + commands.count + (key.key == .upArrow ? -1:1)) % commands.count
                        return .handled
                    }
                Button("Close") { dismiss() }.keyboardShortcut(.cancelAction)
            }.padding(.horizontal,6).padding(.top,4)
            Divider()
            ScrollViewReader { scroll in
                ScrollView {
                    if commands.isEmpty {
                        Text("No matches. Try “right edge” or “settings”.").foregroundStyle(.secondary).padding(.top,40)
                    }
                    LazyVStack(spacing:3) {
                        ForEach(Array(commands.enumerated()),id:\.element.id) { n,command in
                            Button { run(command) } label: {
                                HStack(spacing:12) {
                                    Image(systemName:command.icon).font(.title3).foregroundStyle(Color.flow).frame(width:26)
                                    VStack(alignment:.leading,spacing:3) {
                                        Text(command.title).font(.headline)
                                        Text(command.detail).font(.callout).foregroundStyle(.secondary).lineLimit(1)
                                    }
                                    Spacer()
                                    if n == index { Image(systemName:"return").foregroundStyle(.secondary) }
                                }.padding(10).contentShape(Rectangle())
                                    .background(Color.flow.opacity(n == index ? 0.14:0),in:RoundedRectangle(cornerRadius:10))
                            }.buttonStyle(.plain).id(n)
                        }
                    }
                }
                .onChange(of:query) { _,_ in index = 0; scroll.scrollTo(0,anchor:.top) }
                .onChange(of:index) { _,i in scroll.scrollTo(i) }
            }
            Divider()
            HStack { Text("↑ ↓   Select"); Text("↩   Open"); Spacer(); Text("esc   Close") }
                .font(.callout).foregroundStyle(.secondary)
        }.padding(18).frame(width:540,height:452)
            .onAppear { focused = true }
    }
    private func run(_ command:FlowCommand) {
        dismiss()
        command.perform(in:m)
    }
}
