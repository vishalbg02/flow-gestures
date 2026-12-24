import SwiftUI
import FlowCore

/// Keyboard and accessibility actions move one meaningful preview step.
struct PadPreview {
    let match: Match
    let precise: Bool

    var adjustable: Bool {
        switch match.action {
        case .volume, .brightness, .zoom, .tracks: true
        case .tools: match.tools.count > 1
        case .off, .play, .mute: false
        }
    }

    func step(from level: Double, increasing: Bool) -> Double? {
        guard adjustable else { return nil }
        let direction = increasing ? 1 : -1
        switch match.action {
        case .volume, .brightness:
            return LiveRoute.level(base:level,change:Double(direction) / (precise ? 64 : 16),
                                   precise:precise,minimum:match.action == .brightness ? 0.05 : 0)
        case .tools:
            let count = match.tools.count
            let index = max(0,min(count-1,Int(level * Double(count))))
            let next = index + direction
            guard match.tools.indices.contains(next) else { return level }
            return (Double(next) + 0.5) / Double(count)
        case .tracks:
            // The middle band represents "Now playing" in Studio.readout.
            let current = level < 0.38 ? 0.0 : level > 0.62 ? 1.0 : 0.5
            return max(0,min(1,current + Double(direction) * 0.5))
        case .zoom:
            return max(0,min(1,level + Double(direction) * 0.02))
        case .off, .play, .mute: return nil
        }
    }
}

struct GestureStudio: View {
    @EnvironmentObject var m: Workspace
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var showActivationHelp = false
    @State private var slider:Double?
    @State private var enabledActions = [String:Action]()
    var edge: Trigger { m.edge }
    var match: Match { m.config.resolve(edge,app:m.selected) }
    var action: Action { match.action }
    var tuning: Tuning { m.config.tuning(for:edge,app:m.selected) }
    var gain: Double { slider ?? tuning.gain }
    var edgeKey: String { m.selected + edge.rawValue }
    var overridden: Bool { m.selected != "*" && (m.profile.bindings[edge] != nil || m.profile.tuning?[edge] != nil) }

    var body: some View {
        GeometryReader { area in
            let short = area.size.height < 610
            ScrollView {
                VStack(alignment:.leading,spacing:short ? 14 : 22) {
                    HStack(spacing:26) {
                        VStack(spacing:4) {
                            ForEach(Studio.edges) { item in
                                let active = edge == item
                                let choice = m.config.resolve(item,app:m.selected).action
                                Button {
                                    withAnimation(reduce || m.reduce ? nil : .easeOut(duration:0.18)) {
                                        slider = nil
                                        m.edge = item
                                    }
                                } label: {
                                    HStack(spacing:12) {
                                        Image(systemName:choice.icon).font(.title3).frame(width:26)
                                            .foregroundStyle(choice.tint)
                                        VStack(alignment:.leading,spacing:2) {
                                            Text(item.rawValue).font(.headline)
                                            Text(choice.rawValue).foregroundStyle(.secondary).lineLimit(1)
                                        }
                                        Spacer()
                                        if active { Image(systemName:"chevron.right").foregroundStyle(Color.flow) }
                                    }.padding(.horizontal,13).frame(height:short ? 47:57)
                                        .background(Color.flow.opacity(active ? 0.14:0),in:RoundedRectangle(cornerRadius:10))
                                        .contentShape(Rectangle())
                                }.buttonStyle(.plain).accessibilityAddTraits(active ? .isSelected:[])
                            }
                        }.frame(width:min(248,area.size.width*0.34))
                        VStack(spacing:14) {
                            WelcomeTrackpad(config:m.config,edge:edge,action:action,forward:m.config.start + m.config.end <= 1 || !edge.vertical,turn:tuning.usesTurn)
                                .id(edgeKey + tuning.caption).aspectRatio(1.62,contentMode:.fit)
                                .frame(maxHeight:short ? 124:184).accessibilityHidden(true)
                            Text(action == .off ? "This edge is off." : LiveRoute(edge,config:m.config,app:m.selected,pinned:nil,soundEnabled:true).movementHint)
                                .font(.system(size:14,weight:.medium)).multilineTextAlignment(.center)
                                .fixedSize(horizontal:false,vertical:true)
                        }.frame(maxWidth:.infinity)
                    }
                    inspector(short)
                    HStack {
                        Button("Double taps…") { m.edit() }.controlSize(.large)
                        Button("Trackpad area…") { m.edit(); m.editorTab = 2 }.controlSize(.large)
                        Spacer()
                        if m.profile.excluded { Text("This app is excluded.").foregroundStyle(.secondary) }
                    }
                }.frame(maxWidth:790).padding(.horizontal,26).padding(.top,12)
                    .padding(.bottom,24).frame(maxWidth:.infinity)
            }
        }.onChange(of:m.selected) { _,_ in slider = nil }
    }

    private func save(_ change: Action? = nil, _ tune: Tuning? = nil, inherit: Bool = false) {
        var next = m.config
        next.update(edge,app:m.selected,action:change,tuning:tune,inherit:inherit)
        slider = nil
        if next != m.config {
            m.stop(); m.picker = nil
            m.editorTab = 3; m.draft = next
        }
    }
    private func inspector(_ short: Bool) -> some View {
        let height: CGFloat = short ? 40:46
        return VStack(spacing:0) {
            HStack(spacing:14) {
                Text(edge.rawValue).font(.system(size:17,weight:.semibold))
                Spacer()
                if overridden { Button("Use default") { save(inherit:true) }.buttonStyle(.link) }
                Toggle("Enable edge",isOn:Binding(get:{action != .off},set:{ on in
                    if !on { enabledActions[edgeKey] = action }
                    save(on ? (enabledActions[edgeKey] ?? Config.personal.resolve(edge,app:"*").action):.off)
                })).toggleStyle(.switch).tint(.blue)
            }.frame(height:short ? 43:54).disabled(m.profile.excluded)
            Divider()
            row(action.icon,"Action",height) {
                Picker("Action",selection:Binding(get:{action},set:{save($0)})) {
                    ForEach(edge.choices.filter { $0 != .zoom || action == .zoom },id:\.self) { item in Text(item.rawValue).tag(item) }
                }.labelsHidden().pickerStyle(.menu).buttonStyle(.borderless).fixedSize()
            }
            Divider()
            row("hand.draw","Movement",height) {
                Button { showActivationHelp = true } label: {
                    Image(systemName:"questionmark.circle")
                }.buttonStyle(.plain).foregroundStyle(.secondary)
                    .accessibilityLabel("Activation tips and possible shortcut conflicts")
                    .help("Activation tips and possible shortcut conflicts")
                    .popover(isPresented:$showActivationHelp) {
                        VStack(alignment:.leading,spacing:10) {
                            Text(tuning.caption).font(.headline)
                            Text(LiveRoute(edge,config:m.config,app:m.selected,pinned:nil,soundEnabled:true)
                                .activationGuidance(config:m.config)).fixedSize(horizontal:false,vertical:true)
                        }.frame(width:260,alignment:.leading).padding(18)
                    }
                Menu {
                    Menu("Hold a key and slide") {
                        ForEach(Key.allCases,id:\.self) { key in
                            Button(key.rawValue) { save(nil,Tuning(key:key,fresh:false,gain:gain)) }
                        }
                    }
                    Menu("Press a key just before sliding") {
                        ForEach(Key.allCases,id:\.self) { key in
                            Button(key.rawValue) { save(nil,Tuning(key:key,fresh:true,gain:gain)) }
                        }
                    }
                    Divider()
                    Button("Slide only") { save(nil,Tuning(key:nil,fresh:false,gain:gain)) }
                    if edge.vertical {
                        ForEach([150,300,500],id:\.self) { delay in
                            Button("Hold \(delay) ms + Slide") {
                                var mode = Tuning(key:nil,fresh:false,gain:gain)
                                mode.holdMS = delay; save(nil,mode)
                            }
                        }
                        Button("Inward turn") { save(nil,Tuning(key:nil,fresh:false,gain:gain,inward:true)) }
                    } else {
                        let key = tuning.bottomTapKey ?? tuning.key ?? .option
                        if edge == .bottom {
                            Button("Center turn · No key") { save(nil,.bottomCenter(from:tuning)) }
                        }
                        Button("Press " + key.rawValue + ", then turn inward") {
                            save(nil,Tuning(key:key,fresh:true,gain:gain,inward:true))
                        }
                    }
                } label: { Text(tuning.caption.replacingOccurrences(of:"Fresh ",with:"Press ")) }.menuStyle(.borderlessButton).fixedSize()
            }
            Divider()
            row("slider.horizontal.3","Sensitivity",height) {
                Text("\(Int((gain*100).rounded()))%").font(.callout).monospacedDigit().foregroundStyle(.secondary)
                Slider(value:Binding(get:{gain},set:{ newValue in
                    slider = (newValue*60).rounded()/60
                }),in:0.5...2,onEditingChanged:{ editing in
                    if !editing, let slider {
                        var tune = tuning; tune.gain = slider
                        save(nil,tune)
                    }
                }) { Text("Sensitivity") }.labelsHidden().frame(width:176).tint(.blue)
            }
        }
        .padding(.horizontal,20)
        .background { FlowSurface(radius:18) }
    }
    private func row<V:View>(_ symbol:String,_ name:String,_ height: CGFloat,@ViewBuilder control:()->V) -> some View {
        HStack(spacing:12) {
            Image(systemName:symbol).frame(width:21)
            Text(name)
            Spacer()
            control()
        }.font(.system(size:15)).frame(height:height).disabled(m.profile.excluded)
    }
}
