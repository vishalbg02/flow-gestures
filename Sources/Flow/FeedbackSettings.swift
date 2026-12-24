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
        Card {
            Label("Slide feedback",systemImage:"waveform.path").font(.title3.bold())
            Text("Slide to preview a level. Lift to apply it. Ticks mark changes during the slide. The on-screen display works even if your trackpad can’t play ticks.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            Toggle("Show level on screen",isOn:toggle(\.hud))
            HStack {
                Picker("Level display",selection:style(\.hudStyle,"system")) {
                    Text("System").tag("system"); Text("Light").tag("light"); Text("Dark").tag("dark")
                }.pickerStyle(.segmented)
                Button("Preview display") { m.feedback.show("Brightness 68% on lift",icon:"sun.max.fill",still:m.reduce,style:m.config.hudStyle) }
                    .help("Show a sample without changing brightness")
            }.disabled(!m.config.hud)
            Picker("Screen position",selection:$levelPosition) {
                ForEach(LevelPosition.allCases,id:\.self) { place in Text(place.rawValue).tag(place.rawValue) }
            }.pickerStyle(.segmented).disabled(!m.config.hud)
            Toggle("Haptic ticks on supported trackpads",isOn:toggle(\.haptics))
            HStack {
                Picker("Tick pattern",selection:style(\.hapticStyle,"standard")) {
                    Text("Light").tag("light"); Text("Standard").tag("standard"); Text("Strong").tag("strong")
                }.pickerStyle(.segmented)
                Button("Try tick") { Feedback.tick(m.config) }
                    .help("Play one tick on a supported trackpad without changing any level")
            }.disabled(!m.config.haptics)
            Divider()
            Toggle("Always use fine steps (1/64)",isOn:toggle(\.precise))
            Toggle(m.config.precise ? "Also accept Shift + Option on eligible slides" : "Shift + Option for temporary fine steps",isOn:Binding(get:{m.config.precisionChord == true},set:{ flag in
                var next = m.config; next.precisionChord = flag; m.commit(next)
            }))
            Text(m.config.precisionGuidance + " Changing settings stops live gestures.").foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            Divider()
            Toggle("Stabilize pointer during a recognized level slide",isOn:Binding(get:{m.stabilize},set:{ value in
                if value && !AXIsProcessTrusted() {
                    m.issue = "This experimental option requires Accessibility for FLOW. Enable it in System Settings → Privacy & Security → Accessibility, then reopen FLOW. Other gestures work without it."
                } else { m.stabilize = value }
            })).disabled(m.live || m.paused || m.runtime.running)
            Text("Experimental • This session only. Movement before recognition can move the pointer. If the filter or Accessibility access stops, FLOW cancels the current slide and turns stabilization off.").font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
        }
    }
}
