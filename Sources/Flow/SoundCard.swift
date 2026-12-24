import SwiftUI

struct SoundCard: View {
    @EnvironmentObject private var m: Workspace
    @Environment(\.accessibilityReduceMotion) private var reduced
    @ObservedObject var sound: OutputSound
    @State private var start: SoundSnapshot?
    @State private var draft: Double?
    private var disabled: Bool { m.paused || m.runtime.running }

    private var inactiveNote: String {
        if m.paused { return "Resume FLOW to use sound controls." }
        if m.runtime.running { return "Sound stays off during practice." }
        if m.live {
            let warning = sound.status == "Sound controls off" ? "" : sound.status + " "
            return warning + "Stop live gestures before enabling sound."
        }
        if sound.status != "Sound controls off" { return sound.status }
        return "Turn on volume and mute for this session."
    }

    var body: some View {
        VStack(alignment:.leading,spacing:0) {
            HStack(spacing:14) {
                ControlHeading(title:"Sound",symbol:sound.current?.muted == true ? "speaker.slash.fill":"speaker.wave.2.fill",
                               detail:sound.enabled ? "" : inactiveNote,wrap:true)
                    .frame(minWidth:130,alignment:.leading)
                if let output = sound.current, sound.enabled {
                    Text(draft.map { "\(Int(($0*100).rounded()))%" } ?? output.levelText)
                        .font(.headline.monospacedDigit()).frame(width:45,alignment:.trailing).contentTransition(.numericText())
                        .animation(reduced || m.reduce || start != nil ? nil:.easeOut(duration:0.16),value:output.value)
                    Slider(value:level(output),in:0...1) { editing in
                        if editing {
                            start = output
                        } else {
                            if let start, let draft, !disabled { sound.apply(draft,from:start) }
                            start = nil; draft = nil
                        }
                    }
                    .tint(.flow).accessibilityLabel("Output volume")
                    .accessibilityValue(LevelReadout.volume(draft ?? output.value,muted:output.muted))
                    .disabled(disabled || output.muted || sound.pending)
                    Button {
                        if !disabled { sound.toggleMute(from:output) }
                    } label: {
                        Image(systemName:output.muted ? "speaker.wave.2":"speaker.slash").font(.title3)
                    }.buttonStyle(FlowIconButton()).accessibilityLabel(output.muted ? "Unmute":"Mute")
                    .help(output.muted ? "Unmute":"Mute").frame(width:50,alignment:.trailing)
                    .disabled(disabled || !output.canMute || sound.pending)
                } else {
                    Spacer()
                }
                Toggle("Enable sound controls",isOn:$sound.enabled)
                    .toggleStyle(.switch).labelsHidden()
                    .disabled(!sound.enabled && (disabled || m.live))
                    .help("Enable volume and quick mute for this session")
            }.frame(minHeight:62)
            if sound.enabled {
                HStack {
                    if sound.current?.summary != sound.status { Text(sound.status) }
                    else if sound.current?.muted == true { Text("Muted") }
                    else if sound.current?.canMute == false { Text("Mute unavailable") }
                    Spacer()
                    VolumeStripButton().controlSize(.small)
                }.font(.callout).foregroundStyle(.secondary).padding(.bottom,10)
            }
        }
        .animation(reduced || m.reduce ? nil : .easeInOut(duration:0.2),value:sound.enabled)
        .onChange(of:sound.enabled) { _,_ in start = nil; draft = nil }
        .onChange(of:disabled) { _,blocked in
            if blocked {
                start = nil; draft = nil
                if sound.enabled { sound.enabled = false }
            }
        }
        .task(id:sound.enabled) {
            while sound.enabled && !Task.isCancelled {
                do { try await Task.sleep(for:.seconds(2)) } catch { return }
                if NSApp.isActive && start == nil { sound.refresh() }
            }
        }
    }

    private func level(_ output: SoundSnapshot) -> Binding<Double> {
        Binding(get:{draft ?? output.value},set:{ value in
            guard !disabled, sound.enabled, !sound.pending, !output.muted else { return }
            if start != nil { draft = value }
            else { sound.apply(value,from:output) } // keyboard and accessibility adjustments
        })
    }
}
