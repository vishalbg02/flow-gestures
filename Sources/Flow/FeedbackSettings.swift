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
    var body: some View {
        if m.live {
            Text("Changing gesture settings stops gestures. Turn them back on in Controls when you’re ready.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
        }
        Card {
            PreferenceSwitch(title:"Show volume and brightness",detail:"See the new level as you slide. Lift your finger to apply it.",value:toggle(\.hud))
            if m.config.hud {
                Divider()
                PreferenceRow(title:"Appearance") {
                    Picker("Level display appearance",selection:style(\.hudStyle,"system")) {
                        Text("System").tag("system")
                        Text("Light").tag("light")
                        Text("Dark").tag("dark")
                    }.labelsHidden().pickerStyle(.segmented)
                }
                PreferenceRow(title:"Position") {
                    Picker("Level display position",selection:$levelPosition) {
                        ForEach(LevelPosition.allCases,id:\.self) { place in Text(place.rawValue).tag(place.rawValue) }
                    }.labelsHidden().pickerStyle(.segmented)
                }
                Button("Preview display") {
                    m.feedback.show("Brightness 68% on lift",icon:"sun.max.fill",still:m.reduce,style:m.config.hudStyle)
                }.help("Show an example without changing brightness")
            }
        }
        Card {
            PreferenceSwitch(title:"Haptic feedback",detail:"Feel each step on a supported trackpad.",value:toggle(\.haptics))
            if m.config.haptics {
                HStack {
                    Button("Try it") { Feedback.tick(m.config) }
                        .accessibilityLabel("Preview haptic feedback")
                    Spacer()
                    Picker("Haptic strength",selection:style(\.hapticStyle,"standard")) {
                        Text("Light").tag("light")
                        Text("Standard").tag("standard")
                        Text("Strong").tag("strong")
                    }.labelsHidden().pickerStyle(.segmented)
                }
            }
            Divider()
            PreferenceSwitch(title:"Fine adjustments",detail:"Adjust volume and brightness in 64 steps instead of 16.",value:toggle(\.precise))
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
                detail:m.live ? "Turn gestures off in Controls to change this option." : "Holds the pointer once a level slide starts. Turns off when you quit FLOW.",
                value:Binding(get:{m.stabilize},set:{ value in
                    if value && !AXIsProcessTrusted() {
                        m.issue = "To keep the pointer still, allow FLOW in System Settings → Privacy & Security → Accessibility, then reopen FLOW. Other gestures work without this permission."
                    } else { m.stabilize = value }
                }),disabled:m.live || m.paused || m.runtime.running)
        }
    }
}
