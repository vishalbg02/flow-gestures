import SwiftUI
import FlowCore

struct FeedbackSettings: View {
    @EnvironmentObject private var m: Workspace
    @AppStorage(LevelPosition.key) private var levelPosition = LevelPosition.top.rawValue
    private func toggle(_ key: WritableKeyPath<Config,Bool>) -> Binding<Bool> {
        Binding(get:{m.config[keyPath:key]},set:{ value in var c = m.config; c[keyPath:key] = value; m.commit(c) })
    }
    private func style(_ key: WritableKeyPath<Config,String?>, _ fallback:String) -> Binding<String> {
        Binding(get:{m.config[keyPath:key] ?? fallback},set:{ value in var c = m.config; c[keyPath:key] = value; m.commit(c) })
    }
    private var onLift: Binding<Bool> {
        Binding(get:{ m.config.applyOnLift == true },set:{ value in
            var next = m.config
            next.applyOnLift = value
            m.commit(next)
        })
    }
    var body: some View {
        if m.live {
            Label("Changing gesture settings stops gestures. Restart them in Controls.",systemImage:"info.circle")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
        }
        Card {
            let timing = m.config.applyOnLift == true
                ? "Lift your finger to apply the new level. An interrupted slide leaves the level unchanged."
                : "Adjust as you slide. If interrupted, the last level stays in place."
            PreferenceRow(title:"Volume and brightness",detail:timing) {
                Picker("Apply volume and brightness changes",selection:onLift) {
                    Text("Live").tag(false)
                    Text("On lift").tag(true)
                }.labelsHidden().pickerStyle(.segmented)
                    .accessibilityLabel("Apply volume and brightness changes")
                    .accessibilityHint(timing)
                    .help("Live changes the level as you move. On lift waits until you let go.")
            }
            Divider()
            PreferenceSwitch(title:"Show levels on screen",detail:"See the percentage as you slide.",value:toggle(\.hud))
            if m.config.hud {
                Divider()
                PreferenceRow(title:"Appearance") {
                    Picker("Level display appearance",selection:style(\.hudStyle,"system")) {
                        Text("System").tag("system")
                        Text("Light").tag("light")
                        Text("Dark").tag("dark")
                    }.labelsHidden().pickerStyle(.segmented)
                        .help("Choose a light or dark level display, or let it follow the system.")
                }
                PreferenceRow(title:"Position") {
                    Picker("Level display position",selection:$levelPosition) {
                        ForEach(LevelPosition.allCases,id:\.self) { place in Text(place.rawValue).tag(place.rawValue) }
                    }.labelsHidden().pickerStyle(.segmented)
                        .help("Show the percentage near the top or bottom of the screen.")
                }
                Button("Preview display") {
                    m.feedback.show(m.config.applyOnLift == true ? "Brightness 68% on lift" : "Brightness 68%",
                                    icon:"sun.max.fill",still:m.reduce,style:m.config.hudStyle)
                }.help("Show an example without changing brightness")
            }
        }
        Card {
            PreferenceSwitch(title:"Haptic feedback",detail:"Feel turns and level changes on supported trackpads. Practice also confirms the first tap and successful gestures.",value:toggle(\.haptics))
            if m.config.haptics {
                HStack {
                    Button("Try pattern") { m.feedback.tick(m.config,cue:m.config.effectiveHapticStyle == "strong" ? .confirmed : .step) }
                        .accessibilityLabel("Try the selected haptic pattern")
                        .help("Feel the selected pattern without changing a level")
                    Spacer()
                    Picker("Haptic pattern",selection:style(\.hapticStyle,Config.defaultHapticStyle)) {
                        Text("Light").tag("light")
                        Text("Standard").tag("standard")
                        Text("Strong").tag("strong")
                    }.labelsHidden().pickerStyle(.segmented)
                        .accessibilityLabel("Haptic pattern")
                        .help("Choose how taps feel. Strong adds a second pulse when FLOW confirms a gesture.")
                }
            }
        }
        Card {
            PreferenceSwitch(title:"Fine adjustments",detail:"Use smaller steps for volume and brightness.",value:toggle(\.precise))
            let supportsChord = m.config.profiles.contains { !m.config.precisionEdges(in:$0.id).isEmpty }
            if supportsChord || m.config.precisionChord == true {
                Divider()
                PreferenceSwitch(title:"Use Shift + Option for fine adjustments",
                    detail:supportsChord ? "Hold both keys during slides that use Shift or Option." : "Choose Shift or Option for a volume or brightness gesture first.",
                    value:Binding(get:{m.config.precisionChord == true},set:{ flag in
                        var next = m.config; next.precisionChord = flag; m.commit(next)
                    }))
            }
            Divider()
            PreferenceSwitch(title:"Keep the pointer still",
                detail:m.live ? "Turn gestures off in Controls to change this option." : "Keep the cursor in place while adjusting a level. Turns off when you quit FLOW.",
                value:Binding(get:{m.stabilize},set:{ value in
                    if value && !AXIsProcessTrusted() {
                        m.issue = "To keep the pointer still, allow FLOW in System Settings → Privacy & Security → Accessibility, then reopen FLOW. Other gestures work without this permission."
                    } else { m.stabilize = value }
                }),disabled:m.live || m.paused || m.runtime.running)
        }
    }
}
