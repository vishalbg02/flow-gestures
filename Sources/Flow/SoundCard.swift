import SwiftUI
import FlowCore

struct SoundCard: View {
    @EnvironmentObject private var m: Workspace
    @Environment(\.accessibilityReduceMotion) private var reduced
    @ObservedObject var sound: OutputSound
    @State private var volume = LevelEdit<SoundSnapshot>()
    private var draft: Double? { volume.draft }
    @State private var confirmSound = false
    private var disabled: Bool { m.paused || m.runtime.running }

    private var inactiveNote: String {
        if m.paused { return "Resume FLOW to use sound controls." }
        if m.runtime.running { return "Sound stays off during practice." }
        if m.live {
            let warning = sound.status == "Sound controls off" ? "" : sound.status + " "
            return warning + "Turn on to use volume and mute gestures."
        }
        if sound.status != "Sound controls off" { return sound.status }
        return "Turn on volume and mute for this session."
    }

    private var soundConsent: String {
        let explanation = "Gestures you assigned to volume or mute can change your Mac’s sound until you stop gestures or turn Sound off."
        let hasStraightVolume = m.config.profiles.contains { profile in
            guard !profile.excluded, m.pinned == nil || m.pinned == profile.id else { return false }
            return Studio.edges.contains { edge in
                let route = LiveRoute(edge,config:m.config,app:profile.id,pinned:m.pinned,soundEnabled:true)
                return route.match.action == .volume && !route.tuning.usesTurn
            }
        }
        let timing = m.config.applyOnLift == true ? " Volume changes on lift." : " Volume changes as you slide."
        return explanation + timing + (hasStraightVolume ? " Straight slides can respond to everyday pointer movement." : "")
    }

    private var soundToggle: Binding<Bool> {
        Binding(get:{ sound.enabled },set:{ enable in
            if !enable {
                m.input.invalidate()
                sound.enabled = false
            } else if !disabled && !sound.pending {
                if m.live {
                    m.input.invalidate()
                    confirmSound = true
                } else {
                    sound.enabled = true
                }
            }
        })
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
                        .animation(reduced || m.reduce || volume.editing ? nil:.easeOut(duration:0.16),value:output.value)
                    Slider(value:level(output),in:0...1) { editing in
                        if editing {
                            volume.begin(output,live:m.config.applyOnLift != true)
                        } else if let target = volume.end(sound.current), !disabled, output == sound.current {
                            sound.apply(target,from:output)
                        }
                    }
                    .tint(.flow).accessibilityLabel("Output volume")
                    .help(volumeHelp(output))
                    .accessibilityValue(LevelReadout.volume(draft ?? output.value,muted:output.muted))
                    .disabled(disabled || output.muted || sound.pending)
                    .onDisappear { volume.cancel() }
                    Button {
                        if !disabled { sound.toggleMute(from:output) }
                    } label: {
                        Image(systemName:output.muted ? "speaker.wave.2":"speaker.slash").font(.title3)
                    }.buttonStyle(FlowIconButton()).accessibilityLabel(output.muted ? "Unmute":"Mute")
                    .help(output.canMute ? (output.muted ? "Unmute this output." : "Mute this output.") : "This output doesn’t support mute.")
                    .frame(width:50,alignment:.trailing)
                    .disabled(disabled || !output.canMute || sound.pending)
                } else {
                    Spacer()
                }
                Toggle("Enable sound controls",isOn:soundToggle)
                    .toggleStyle(.switch).labelsHidden()
                    .disabled(!sound.enabled && (disabled || sound.pending))
                    .help(sound.enabled ? "Stop FLOW’s sound controls. Volume stays the same." : "Allow volume and mute controls for this session.")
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
        .alert("Turn on sound gestures?",isPresented:$confirmSound) {
            Button("Cancel",role:.cancel) {}
            Button("Turn on") {
                guard m.live, m.page == .controls, m.acceptsBackgroundGestures,
                      !disabled, !sound.pending, !sound.enabled else { return }
                m.input.invalidate()
                sound.enabled = true
            }
        } message: {
            Text(soundConsent)
        }
        .onChange(of:m.live) { _,live in if !live { confirmSound = false } }
        .onChange(of:sound.enabled) { _,_ in volume.cancel(); confirmSound = false }
        .onChange(of:disabled) { _,blocked in
            if blocked {
                volume.cancel()
                if sound.enabled { sound.enabled = false }
            }
        }
        .task(id:sound.enabled) {
            while sound.enabled && !Task.isCancelled {
                do { try await Task.sleep(for:.seconds(2)) } catch { return }
                if NSApp.isActive && !volume.editing { sound.refresh() }
            }
        }
    }

    private func volumeHelp(_ output: SoundSnapshot) -> String {
        if output.muted { return "Unmute before adjusting volume." }
        return m.config.applyOnLift == true ? "Release the slider to set your Mac’s volume." : "Dragging changes your Mac’s volume immediately."
    }

    private func level(_ output: SoundSnapshot) -> Binding<Double> {
        Binding(get:{draft ?? output.value},set:{ value in
            guard !disabled else { return }
            volume.setVolume(value,from:output,sound:sound)
        })
    }
}
