import SwiftUI

/// Local to the settings page. A slider change alone cannot verify speech.
struct VoiceOverTrial: Equatable {
    enum Stage { case idle, waiting, listen, confirm, heard, retry }
    private(set) var stage: Stage = .idle
    private(set) var amount = 5.0

    mutating func start(enabled: Bool) {
        amount = 5
        stage = enabled ? .listen : .waiting
    }
    mutating func changed(enabled: Bool) {
        switch stage {
        case .waiting, .listen, .confirm: start(enabled:enabled)
        default: break
        }
    }
    mutating func adjust(_ value: Double) {
        guard stage == .listen || stage == .confirm, value.isFinite else { return }
        amount = min(10,max(0,value.rounded()))
        stage = amount == 5 ? .listen : .confirm
    }
    mutating func answer(heard: Bool) {
        guard stage == .confirm else { return }
        stage = heard ? .heard : .retry
    }
}

struct VoiceOverGuide: View {
    let enabled: Bool
    @State private var trial = VoiceOverTrial()
    @AccessibilityFocusState(for:.voiceOver) private var reading: Bool
    private var value: String { LevelReadout.percent(trial.amount / 10) }

    var body: some View {
        Card {
            HStack {
                Label("VoiceOver check",systemImage:"accessibility").font(.headline)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Text(enabled ? "VoiceOver on" : "VoiceOver off").foregroundStyle(.soft)
            }
            switch trial.stage {
            case .idle:
                Text("Try a sample slider with VoiceOver. Your volume and brightness stay the same.")
                Button("Start VoiceOver check") { trial.start(enabled:enabled) }.buttonStyle(.quiet)
            case .waiting:
                Text("Turn on VoiceOver in System Settings → Accessibility → VoiceOver. If a welcome window opens, press Return. Return here when you hear speech.")
            case .listen, .confirm:
                Text("Adjust the sample slider one step. Listen for the new percentage, then check it against the number shown here.")
                HStack {
                    Slider(value:Binding(get:{ trial.amount },set:{ trial.adjust($0) }),in:0...10,step:1) {
                        Text("Sample level")
                    }
                    .accessibilityValue(value)
                    .accessibilityFocused($reading)
                    .onAppear { reading = true }
                    Text(value).monospacedDigit().frame(width:55,alignment:.trailing).accessibilityHidden(true)
                }
                if trial.stage == .confirm {
                    Text("Did VoiceOver say \(value)?")
                    HStack {
                        Button("Yes, it matched") { trial.answer(heard:true) }.buttonStyle(.quiet)
                        Button("No or unclear") { trial.answer(heard:false) }.buttonStyle(.quiet)
                    }
                }
            case .heard:
                Label("You confirmed the spoken level matched \(value).",systemImage:"checkmark.circle")
            case .retry:
                Text("Speech wasn’t confirmed. Check that VoiceOver speech is on, then try the sample again.")
            }
            if trial.stage != .idle {
                if trial.stage == .heard || trial.stage == .retry {
                    Text("If you turned on VoiceOver for this check, you can turn it off again in System Settings.")
                        .foregroundStyle(.soft)
                    Button("Try again") { trial.start(enabled:enabled) }.buttonStyle(.quiet)
                }
                Button("Close check") { trial = VoiceOverTrial() }.buttonStyle(.quietSmall)
            }
        }
        .onChange(of:enabled) { _,on in trial.changed(enabled:on) }
    }
}
