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
        PaperSection(title:"Levels") {
            let timing = m.config.applyOnLift == true
                ? "Lift your finger to apply the new level. An interrupted slide leaves the level unchanged."
                : "Adjust as you slide. If interrupted, the last level stays in place."
            PreferenceRow(title:"Volume and brightness",detail:timing) {
                CutTabs("Apply volume and brightness changes",[(false,"Live"),(true,"On lift")],selection:onLift)
                    .accessibilityHint(timing)
                    .help("Live changes the level as you move. On lift waits until you let go.")
            }
            PreferenceSwitch(title:"Show levels on screen",detail:"See the percentage as you slide.",value:toggle(\.hud))
            if m.config.hud {
                    PreferenceRow(title:"Appearance") {
                    CutTabs("Level display appearance",[("system","System"),("light","Light"),("dark","Dark")],selection:style(\.hudStyle,"system"))
                        .help("Choose a light or dark level display, or let it follow the system.")
                }
                PreferenceRow(title:"Position") {
                    CutTabs("Level display position",LevelPosition.allCases.map { ($0.rawValue,$0.rawValue) },selection:$levelPosition)
                        .help("Show the percentage near the top or bottom of the screen.")
                }
                Button("Preview display") {
                    m.feedback.show(m.config.applyOnLift == true ? "Brightness 68% on lift" : "Brightness 68%",
                                    icon:"sun.max.fill",still:m.reduce,style:m.config.hudStyle)
                }.buttonStyle(.quiet).help("Show an example without changing brightness")
            }
        }
        PaperSection(title:"Touch") {
            PreferenceSwitch(title:"Haptic feedback",detail:"Feel turns and level changes on supported trackpads. Practice also confirms the first tap and successful gestures.",value:toggle(\.haptics))
            if m.config.haptics {
                HStack {
                    Button("Try pattern") { m.feedback.tick(m.config,cue:m.config.effectiveHapticStyle == "strong" ? .confirmed : .step) }.buttonStyle(.quiet)
                        .accessibilityLabel("Try the selected haptic pattern")
                        .help("Feel the selected pattern without changing a level")
                    Spacer()
                    CutTabs("Haptic pattern",[("light","Light"),("standard","Standard"),("strong","Strong")],selection:style(\.hapticStyle,Config.defaultHapticStyle))
                        .help("Choose how taps feel. Strong adds a second pulse when FLOW confirms a gesture.")
                }
            }
        }
        PaperSection(title:"Accuracy") {
            PreferenceSwitch(title:"Fine adjustments",detail:"Use smaller steps when levels are set on lift. Live slides are always smooth.",value:toggle(\.precise))
            let supportsChord = m.config.profiles.contains { !m.config.precisionEdges(in:$0.id).isEmpty }
            if supportsChord || m.config.precisionChord == true {
                    PreferenceSwitch(title:"Use Shift + Option to go slower",
                    detail:supportsChord ? "Hold both keys to move the level at half speed during slides that use Shift or Option." : "Choose Shift or Option for a volume or brightness gesture first.",
                    value:Binding(get:{m.config.precisionChord == true},set:{ flag in
                        var next = m.config; next.precisionChord = flag; m.commit(next)
                    }))
            }
            PreferenceSwitch(title:"Keep the pointer still",
                detail:m.live ? "Turn gestures off in Controls to change this option." : "Keep the cursor in place while adjusting a level.",
                value:Binding(get:{m.stabilize},set:{ value in
                    if value && !AXIsProcessTrusted() {
                        m.issue = "To keep the pointer still, allow FLOW in System Settings → Privacy & Security → Accessibility, then reopen FLOW. Other gestures work without this permission."
                    } else { m.stabilize = value }
                }),disabled:m.live || m.paused || m.runtime.running)
        }
    }
}
