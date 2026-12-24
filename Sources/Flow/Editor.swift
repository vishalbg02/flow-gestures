import SwiftUI
import FlowCore

struct Editor: View {
    @EnvironmentObject var m: Workspace
    @State var value: Config
    @State var selected: String
    @State var tab = 0
    @State private var link = ""
    @State private var title = ""
    @State private var shortcut = ""
    @State private var toolMessage = ""
    @State private var sideSwaps: [String:SideSwap] = [:]
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var initial:Config?
    @State private var reviewedShortcuts = false
    @State private var reviewedExclusions = false
    private var lostExclusions:Int { value.removedExclusions(from:m.config).count }
    private var needsReview: Bool { !value.addedShortcuts(comparedTo:m.config).isEmpty }
    var index: Int { value.profiles.firstIndex { $0.id == selected } ?? 0 }
    var profile: Profile { value.profiles[index] }
    private var stale:Bool { initial.map { $0 != m.config } ?? false }
    private var canSave:Bool {
        !stale && !m.needsRecovery && value.error == nil && value != m.config &&
            (!needsReview || reviewedShortcuts) && (lostExclusions == 0 || reviewedExclusions)
    }
    var body: some View {
        VStack(spacing:11) {
            HStack(spacing:10) {
                Image(nsImage:Brand.logo).resizable().scaledToFit().frame(width:29,height:29).accessibilityHidden(true)
                Text(tab == 3 ? "Check changes":"Edit profile").font(.title2.bold()).accessibilityAddTraits(.isHeader)
                Spacer()
                Picker("Profile",selection:$selected) {
                    ForEach(value.profiles) { Text($0.name).tag($0.id) }
                }.frame(maxWidth:230)
            }
            Picker("Section",selection:$tab) {
                Text("Gestures").tag(0); Text("Quick Tools").tag(1); Text("Trackpad").tag(2); Text("Check changes").tag(3)
            }.labelsHidden().pickerStyle(.segmented).controlSize(.large).accessibilityLabel("Editor section")
            ScrollView {
                VStack(alignment:.leading,spacing:tab == 0 ? 10:15) {
                    switch tab {
                    case 0: rules
                    case 1: tools
                    case 2: settings
                    default: ProfileReviewView(value:$value,selected:$selected,tab:$tab)
                    }
                }.frame(maxWidth:.infinity,alignment:.leading).padding(6)
            }
            .id(tab)
            Divider()
            if tab == 3 && lostExclusions > 0 {
                Toggle(lostExclusions == 1 ? "Allow FLOW in the previously excluded app" :
                    "Allow FLOW in all \(lostExclusions) previously excluded apps",isOn:$reviewedExclusions)
            }
            if tab == 3 && needsReview {
                Toggle("I reviewed the new Apple Shortcuts on this Mac",isOn:$reviewedShortcuts)
            }
            HStack {
                Button("Cancel") {
                    if !m.config.profiles.contains(where:{ $0.id == m.selected }) { m.selected = "*" }
                    m.draft = nil
                }.keyboardShortcut(.cancelAction)
                Spacer()
                if stale {
                    Text("Saved settings changed. Cancel and reopen this draft.").foregroundStyle(.orange)
                } else if let error = value.error {
                    Text(error).foregroundStyle(.red).lineLimit(3)
                } else {
                    Label(value == m.config ? "No changes" : "Draft only",systemImage:value == m.config ? "checkmark.circle" : "pencil")
                        .font(.callout).foregroundStyle(.secondary)
                }
                Spacer()
                if tab == 3 {
                    Button("Save settings") { if canSave { m.commit(value) } }.buttonStyle(PrimaryButton())
                        .keyboardShortcut("s").disabled(!canSave)
                } else {
                    Button("Review changes") { tab = 3 }.buttonStyle(PrimaryButton()).keyboardShortcut("s")
                }
            }
        }.padding(18).frame(width:630,height:545)
        .background(Color(rgb:m.dark ? 0x0e141e : 0xf3f6fb))
        .animation(reduced || m.reduce ? nil:.easeOut(duration:0.16),value:tab)
        .onAppear { if initial == nil { initial = m.config } }
        .interactiveDismissDisabled()
        .onChange(of:value) { _,draft in
            reviewedShortcuts = false; reviewedExclusions = false
            sideSwaps = sideSwaps.filter { $0.value.stillApplied(in:draft) }
        }
        .onChange(of:m.config) { _,_ in reviewedShortcuts = false; reviewedExclusions = false }
        .onChange(of:selected) { _,_ in
            link = ""; title = ""; shortcut = ""; toolMessage = ""
        }
    }
    var rules: some View {
        Group {
            if index > 0 { Toggle("Exclude \(profile.name) from FLOW",isOn:$value.profiles[index].excluded) }
            ForEach(Trigger.allCases) { trigger in
                let match = value.resolve(trigger,app:profile.id)
                HStack(spacing:9) {
                    Image(systemName:match.action.icon).font(.body.weight(.semibold)).foregroundStyle(match.action.tint)
                        .frame(width:23,height:23).background(match.action.tint.opacity(0.11),in:RoundedRectangle(cornerRadius:7))
                        .accessibilityHidden(true)
                    Text(trigger == .shortcut ? "Keyboard shortcut" : trigger.rawValue)
                    Spacer()
                    if index > 0 && profile.bindings[trigger] == nil && !profile.excluded {
                        Text(match.action.rawValue).font(.callout).foregroundStyle(.secondary)
                    }
                    Picker(trigger.rawValue,selection:Binding<Action?>(get:{profile.bindings[trigger]},set:{value.profiles[index].bindings[trigger] = $0})) {
                        if index > 0 { Text("Use default").tag(nil as Action?) }
                        ForEach(trigger.choices.filter { $0 != .zoom || profile.bindings[trigger] == .zoom },id:\.self) { a in Text(a.rawValue).tag(Optional(a)) }
                    }.labelsHidden().frame(width:205).disabled(profile.excluded)
                }
            }
            HStack {
                if let previous = sideSwaps[selected], previous.stillApplied(in:value) {
                    Button("Undo swap",systemImage:"arrow.uturn.backward") {
                        if previous.undo(in:&value) { sideSwaps[selected] = nil }
                    }.disabled(profile.excluded)
                } else {
                    let swap = SideSwap(value,app:selected)
                    Button("Swap left and right",systemImage:"arrow.left.arrow.right") {
                        if let swap, swap.apply(to:&value) { sideSwaps[selected] = swap }
                    }.disabled(swap == nil)
                }
                Spacer()
                if index > 0 {
                    Button("Remove profile",role:.destructive) {
                        let old = index; selected = "*"; value.profiles.remove(at:old)
                    }
                }
            }
            Text(index == 0 ?
                 "Swapping sides changes the actions. The gesture area and movement stay the same." :
                 "Swapping sides changes only this app.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            Text("Choose Disabled to turn a gesture off. A double tap in the top-right corner takes priority.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
        }
    }
    var tools: some View {
        Group {
            Text("Choose 2–5 tools. Opening a tool always takes an explicit selection.").foregroundStyle(.secondary)
            ForEach(profile.tools.indices,id:\.self) { i in
                let item = profile.tools[i]
                HStack {
                    ToolIcon(item:item,size:30).frame(width:30,height:30).accessibilityHidden(true)
                    VStack(alignment:.leading) {
                        Text(item.title).bold()
                        Text(item.shortcutName == nil ? item.target : "Apple Shortcut · asks before running").foregroundStyle(.secondary).textSelection(.enabled)
                    }
                    Spacer()
                    if m.target(item) == nil { Text("Unavailable").foregroundStyle(.orange) }
                    Button("Remove") { value.profiles[index].tools.remove(at:i); toolMessage = "" }
                }
            }
            Divider()
            Button("Add application…") {
                if let item = m.chooseApp() { add(item) }
            }.disabled(profile.tools.count >= 5)
            HStack {
                TextField("Label",text:$title).frame(width:145)
                TextField("https://",text:$link)
                Button("Add link") {
                    if add(Tool(title,link)) { title = ""; link = "" }
                }.disabled(profile.tools.count >= 5 || Tool(title,link).url == nil || !Tool(title,link).valid)
            }
            HStack {
                TextField("Exact name from Apple Shortcuts",text:$shortcut)
                    .disableAutocorrection(true)
                Button("Add shortcut") {
                    if let item = Tool.shortcut(shortcut), add(item) { shortcut = "" }
                }.disabled(profile.tools.count >= 5 || Tool.shortcut(shortcut) == nil)
            }
            if !toolMessage.isEmpty { Text(toolMessage).foregroundStyle(.orange) }
            Text("Check the shortcut’s name and actions in Shortcuts first. FLOW passes no input and asks before each run.").font(.callout).foregroundStyle(.secondary)
        }
    }
    @discardableResult private func add(_ item: Tool) -> Bool {
        guard item.valid else { toolMessage = "Choose a valid tool."; return false }
        guard !profile.tools.contains(where:{ $0.target == item.target }) else {
            toolMessage = "This tool is already in \(profile.name)."
            return false
        }
        guard profile.tools.count < 5 else { return false }
        toolMessage = ""
        value.profiles[index].tools.append(item)
        return true
    }
    var settings: some View {
        Group {
            ZoneMap(config:value,app:profile.id)
            slider("Edge width",$value.width,0.06...0.20)
            slider("Side zone starts",$value.start,0...0.85)
            slider("Side zone ends",$value.end,0.15...1)
            HStack {
                Text("Measured from the bottom").foregroundStyle(.secondary)
                Spacer()
                Button("Full height") { value.start = 0; value.end = 1 }
                Button("Lower quarter") { value.start = 0; value.end = 0.25 }
            }
            Toggle("Exclude the other three corners",isOn:Binding(
                get:{ value.excludeCorners ?? false },set:{ value.excludeCorners = $0 }))
            Divider()
            Text("Trackpad defaults").font(.headline)
            Picker("Required key",selection:$value.key) { ForEach(Key.allCases,id:\.self) { Text($0.rawValue) } }
            Toggle("Require a recent key press (0.5 s)",isOn:$value.fresh)
            Text("Option can change drag behavior. Control can open a context menu. Shift or Command can extend selection. Fn may activate system shortcuts. Test your key in each app before enabling gestures.").font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            slider("Sensitivity",$value.sensitivity,0.5...2)
            Toggle("Use 64 steps instead of 16",isOn:$value.precise)
            Toggle("Flip vertical direction",isOn:$value.flip)
            Toggle("Reverse track swipes",isOn:$value.reverse)
            Toggle("Haptic feedback in gestures and practice",isOn:$value.haptics)
            Toggle("Show level on screen",isOn:$value.hud)
        }
    }
    func slider(_ text:String,_ binding:Binding<Double>,_ range:ClosedRange<Double>) -> some View {
        HStack {
            Text(text).frame(width:134,alignment:.leading); Slider(value:binding,in:range,step:0.01)
            Text("\(Int((binding.wrappedValue*100).rounded()))%").monospacedDigit().frame(width:48)
        }
    }
}
