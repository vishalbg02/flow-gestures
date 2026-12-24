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
                    .help("Choose a profile to edit. Apps without their own profile use Default.")
            }
            Picker("Section",selection:$tab) {
                Text("Gestures").tag(0); Text("Quick Tools").tag(1); Text("Trackpad").tag(2); Text("Check changes").tag(3)
            }.labelsHidden().pickerStyle(.segmented).controlSize(.large).accessibilityLabel("Editor section")
                .help("Gestures and Quick Tools belong to the selected profile. Trackpad settings apply across profiles.")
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
                    .help("Allow gestures and Quick Tools in the apps listed for review when you save.")
            }
            if tab == 3 && needsReview {
                Toggle("I reviewed the new Apple Shortcuts on this Mac",isOn:$reviewedShortcuts)
                    .help("Check each shortcut’s actions in Apple Shortcuts before adding it to FLOW.")
            }
            HStack {
                Button("Cancel") {
                    if !m.config.profiles.contains(where:{ $0.id == m.selected }) { m.selected = "*" }
                    m.draft = nil
                }.keyboardShortcut(.cancelAction)
                    .help("Discard this draft for all profiles and keep your saved settings.")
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
                        .help(m.live ? "Save changes and stop gestures. Restart in Controls." : "Save all profile changes in this draft.")
                } else {
                    Button("Review changes") { tab = 3 }.buttonStyle(PrimaryButton()).keyboardShortcut("s")
                        .help("Compare this draft with your saved settings before applying changes.")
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
    private func actionHelp(_ trigger:Trigger) -> String {
        if trigger == .shortcut { return "Allow Quick Tools from the keyboard and screen edge for this profile." }
        if index == 0 { return "Apps inherit this action unless they have their own rule." }
        return "“Use default” follows the Default profile. “Disabled” turns this gesture off for this app."
    }

    var rules: some View {
        Group {
            if index > 0 {
                Toggle("Exclude \(profile.name) from FLOW",isOn:$value.profiles[index].excluded)
                    .help("Block gestures and Quick Tools while this app is in front, even if a profile is pinned.")
            }
            ForEach(Trigger.allCases) { trigger in
                let match = value.resolve(trigger,app:profile.id)
                HStack(spacing:9) {
                    Image(systemName:match.action.icon).font(.body.weight(.semibold)).foregroundStyle(match.action.tint)
                        .frame(width:23,height:23).background(match.action.tint.opacity(0.11),in:RoundedRectangle(cornerRadius:7))
                        .accessibilityHidden(true)
                    Text(trigger == .shortcut ? "Keyboard & screen edge" : trigger.rawValue)
                    Spacer()
                    if index > 0 && profile.bindings[trigger] == nil && !profile.excluded {
                        Text(match.action.rawValue).font(.callout).foregroundStyle(.secondary)
                    }
                    Picker(trigger.rawValue,selection:Binding<Action?>(get:{profile.bindings[trigger]},set:{value.profiles[index].bindings[trigger] = $0})) {
                        if index > 0 { Text("Use default").tag(nil as Action?) }
                        ForEach(trigger.choices.filter { $0 != .zoom || profile.bindings[trigger] == .zoom },id:\.self) { a in Text(a.rawValue).tag(Optional(a)) }
                    }.labelsHidden().frame(width:205).disabled(profile.excluded)
                        .help(actionHelp(trigger))
                }
            }
            HStack {
                if let previous = sideSwaps[selected], previous.stillApplied(in:value) {
                    Button("Undo swap",systemImage:"arrow.uturn.backward") {
                        if previous.undo(in:&value) { sideSwaps[selected] = nil }
                    }.disabled(profile.excluded)
                        .help("Put the left and right actions back where they were before the swap.")
                } else {
                    let swap = SideSwap(value,app:selected)
                    Button("Swap left and right",systemImage:"arrow.left.arrow.right") {
                        if let swap, swap.apply(to:&value) { sideSwaps[selected] = swap }
                    }.disabled(swap == nil)
                        .help("Exchange the left and right actions while keeping each edge’s movement and area.")
                }
                Spacer()
                if index > 0 {
                    Button("Remove profile",role:.destructive) {
                        let old = index; selected = "*"; value.profiles.remove(at:old)
                    }
                    .help("Remove this app’s rules and Quick Tools from the draft. The app will use Default when you save.")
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
            Text("Choose 2–5 apps, links or Apple Shortcuts. A tool opens only when you select it.").foregroundStyle(.secondary)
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
                        .help("Remove " + item.title + " from this profile’s Quick Tools. Keep at least two tools to save.")
                }
            }
            Divider()
            Button("Add application…") {
                if let item = m.chooseApp() { add(item) }
            }.disabled(profile.tools.count >= 5)
                .help("Add an installed app to Quick Tools. This leaves its gesture rules unchanged.")
            HStack {
                TextField("Label",text:$title).frame(width:145)
                    .help("Enter a name of up to 60 characters to show in Quick Tools.")
                TextField("https://",text:$link)
                    .help("Paste the full web address, including https://, without a username or password.")
                Button("Add link") {
                    if add(Tool(title,link)) { title = ""; link = "" }
                }.disabled(profile.tools.count >= 5 || Tool(title,link).url == nil || !Tool(title,link).valid)
                    .help("Add this website to Quick Tools without opening it.")
            }
            HStack {
                TextField("Exact name from Apple Shortcuts",text:$shortcut)
                    .disableAutocorrection(true)
                    .help("Copy the exact name of a shortcut you already have in Apple Shortcuts.")
                Button("Add shortcut") {
                    if let item = Tool.shortcut(shortcut), add(item) { shortcut = "" }
                }.disabled(profile.tools.count >= 5 || Tool.shortcut(shortcut) == nil)
                    .help("Add the named Apple Shortcut to Quick Tools. FLOW asks before running it.")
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
            slider("Edge width",$value.width,0.06...0.20,"Narrower edges leave more room for everyday pointer movement.")
            slider("Side zone starts",$value.start,0...0.85,"Set the lower boundary of both side edges. Zero starts at the bottom.")
            slider("Side zone ends",$value.end,0.15...1,"Set the upper boundary of both side edges. Keep the zone at least 15% tall.")
            HStack {
                Text("Measured from the bottom").foregroundStyle(.secondary)
                Spacer()
                Button("Full height") { value.start = 0; value.end = 1 }
                    .help("Use each side’s full height except reserved corners.")
                Button("Lower quarter") { value.start = 0; value.end = 0.25 }
                    .help("Limit the left and right edges to the bottom 25% of the trackpad.")
            }
            Toggle("Exclude the other three corners",isOn:Binding(
                get:{ value.excludeCorners ?? false },set:{ value.excludeCorners = $0 }))
                .help("Ignore starts in three corners. The top-right corner stays reserved for double taps.")
            Divider()
            Text("Trackpad defaults").font(.headline)
            Picker("Required key",selection:$value.key) { ForEach(Key.allCases,id:\.self) { Text($0.rawValue) } }
                .help("Choose which key to hold for gestures that use the trackpad defaults. Custom edge settings take priority.")
            Toggle("Require a recent key press (0.5 s)",isOn:$value.fresh)
                .help("Start within half a second of pressing the key. Top and bottom Option turns have no time limit.")
            Text("Option can change drag behavior. Control can open a context menu. Shift or Command can extend selection. Fn may activate system shortcuts. Test your key in each app before enabling gestures.").font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            slider("Sensitivity",$value.sensitivity,0.5...2,"Higher values change the level more for the same slide. Custom edge settings take priority.")
            Toggle("Use 64 steps instead of 16",isOn:$value.precise)
                .help("Use smaller steps for finer control of volume and brightness.")
            Toggle("Flip vertical direction",isOn:$value.flip)
                .help("Reverse what moving up and down does on the left and right edges.")
            Toggle("Reverse track swipes",isOn:$value.reverse)
                .help("Swap the directions for next and previous track.")
            Toggle("Haptic feedback in gestures and practice",isOn:$value.haptics)
                .help("Feel taps on supported trackpads. Choose a pattern in Settings under Feedback.")
            Toggle("Show level on screen",isOn:$value.hud)
                .help("Show a percentage while you adjust volume or brightness.")
        }
    }
    func slider(_ text:String,_ binding:Binding<Double>,_ range:ClosedRange<Double>,_ tip:String) -> some View {
        HStack {
            Text(text).frame(width:134,alignment:.leading)
            Slider(value:binding,in:range,step:0.01)
                .accessibilityLabel(text).accessibilityValue("\(Int((binding.wrappedValue * 100).rounded()))%")
                .help(tip)
            Text("\(Int((binding.wrappedValue*100).rounded()))%").monospacedDigit().frame(width:48)
        }
    }
}
