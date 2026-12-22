import SwiftUI
import FlowCore

struct ZoneMap: View {
    let config: Config
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        VStack(alignment:.leading,spacing:6) {
            HStack(spacing:20) {
                GeometryReader { geo in
                    let w = geo.size.width, h = geo.size.height, k = config.width
                    Canvas { canvas,_ in
                        for i in 0..<88 {
                            for j in 0..<44 {
                                let x = Double(i)/88, y = Double(j)/44
                                guard let trigger = Recognizer().zone(Frame(0,x+1/176,1-y-1/88),config) else { continue }
                                let shade: Color = trigger == .corner ? .orange : trigger.vertical ? .cyan : .blue
                                canvas.fill(Path(CGRect(x:x*w,y:y*h,width:w/88+0.1,height:h/44+0.1)),with:.color(shade))
                            }
                        }
                    }
                    .background(Color(rgb:0x112640)).clipShape(RoundedRectangle(cornerRadius:14))
                    .overlay { Text("\(Int((k*100).rounded()))%").foregroundStyle(.white).bold() }
                }.frame(width:228,height:122)
                VStack(alignment:.leading,spacing:7) {
                    Label("Side starts • \(Int((100*config.start).rounded()))–\(Int((100*config.end).rounded()))% from bottom",systemImage:"arrow.up.and.down").foregroundStyle(scheme == .dark ? Color.cyan:Color(rgb:0x006889))
                    Label("Top and bottom",systemImage:"arrow.left.and.right").foregroundStyle(.blue)
                    Label("Top right owns double tap",systemImage:"hand.tap").foregroundStyle(scheme == .dark ? Color.orange:Color(rgb:0x904900))
                    Text(config.excludeCorners == true ? "Other corners are inactive." : "Overlaps go to the nearest edge.").foregroundStyle(.secondary)
                }.font(.callout)
            }
            if config.excludeCorners == true && min(1-config.width,config.end) <= max(config.start,config.width) {
                Label("Excluded corners cover this side segment. Extend it before saving.",systemImage:"exclamationmark.triangle").foregroundStyle(.orange)
            }
        }
    }
}

struct FeedbackSettings: View {
    @EnvironmentObject private var m: Workspace
    private func toggle(_ key: WritableKeyPath<Config,Bool>) -> Binding<Bool> {
        Binding(get:{m.config[keyPath:key]},set:{ value in var c = m.config; c[keyPath:key] = value; m.commit(c) })
    }
    private func style(_ key: WritableKeyPath<Config,String?>, _ fallback:String) -> Binding<String> {
        Binding(get:{m.config[keyPath:key] ?? fallback},set:{ value in var c = m.config; c[keyPath:key] = value; m.commit(c) })
    }
    var body: some View {
        Card {
            Label("Slide feedback",systemImage:"waveform.path").font(.title3.bold())
            Toggle("Show level on screen",isOn:toggle(\.hud))
            HStack {
                Picker("Level display",selection:style(\.hudStyle,"system")) {
                    Text("System").tag("system"); Text("Light").tag("light"); Text("Dark").tag("dark")
                }.pickerStyle(.segmented)
                Button("Preview") { m.feedback.show("Brightness 68% on lift",icon:"sun.max.fill",still:m.reduce,style:m.config.hudStyle) }
            }.disabled(!m.config.hud)
            Toggle("Haptic ticks on supported trackpads",isOn:toggle(\.haptics))
            Picker("Tick pattern",selection:style(\.hapticStyle,"standard")) {
                Text("Light").tag("light"); Text("Standard").tag("standard"); Text("Strong").tag("strong")
            }.pickerStyle(.segmented).disabled(!m.config.haptics)
            Divider()
            Toggle("Always use fine steps (1/64)",isOn:toggle(\.precise))
            Toggle("Shift + Option for temporary fine steps",isOn:Binding(get:{m.config.precisionChord == true},set:{ flag in
                var next = m.config; next.precisionChord = flag; m.commit(next)
            })).disabled(m.config.precise)
            Text("On Option or Shift level gestures, hold both keys before contact until you lift. Other slides use 1/16 steps. Changing settings stops live gestures.").foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            Divider()
            Toggle("Stabilize pointer during a recognized level slide",isOn:Binding(get:{m.stabilize},set:{ value in
                if value && !AXIsProcessTrusted() {
                    m.issue = "This experimental option requires Accessibility for FLOW. Enable it in System Settings → Privacy & Security → Accessibility, then reopen FLOW. Other gestures work without it."
                } else { m.stabilize = value }
            })).disabled(m.live || m.paused || m.runtime.running)
            Text("Experimental • This session only. Movement before recognition can still move the pointer. Stop gestures before changing this setting.").font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
        }
    }
}
