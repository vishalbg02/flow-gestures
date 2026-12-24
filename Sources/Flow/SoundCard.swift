import SwiftUI
import FlowCore

struct SoundCard: View {
    @EnvironmentObject private var m: Workspace
    @Environment(\.accessibilityReduceMotion) private var reduced
    @ObservedObject var sound: OutputSound
    @State private var start: SoundSnapshot?
    @State private var draft: Double?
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
        return explanation + (hasStraightVolume ? " Straight slides can respond to everyday pointer movement." : "")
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
                Toggle("Enable sound controls",isOn:soundToggle)
                    .toggleStyle(.switch).labelsHidden()
                    .disabled(!sound.enabled && (disabled || sound.pending))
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
        .onChange(of:sound.enabled) { _,_ in start = nil; draft = nil; confirmSound = false }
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
