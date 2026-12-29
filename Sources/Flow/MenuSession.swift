import SwiftUI
import FlowCore

extension Workspace {
    var menuCanSetSound: Bool {
        menuPresented && canUseTools && !live && !page.isPracticePage &&
            picker == nil && !sound.pending && !sound.enabled
    }
    func enableMenuSound() {
        guard menuCanSetSound else { return }
        sound.enabled = true
    }
}

extension Page {
    var isPracticePage: Bool {
        self == .audit || self == .test || self == .setup || self == .compare
    }
}

/// Take a fresh snapshot on each side of confirmation. A hardware check only
/// supplies device counts. It never grants permission or starts live input.
struct MenuSession: Equatable {
    let config: Config
    let app: String
    let pin: String?
    let sound: SoundSnapshot?
    let display: CGDirectDisplayID?
    let playback: Bool
    let stabilize: Bool
    let page: Page

    @MainActor static func snapshot(_ m: Workspace, playback: Bool) -> Self? {
        guard m.menuPresented, !m.live, !m.paused, !m.needsRecovery,
              !m.runtime.running, !m.runtime.capturing, !m.page.isPracticePage,
              m.draft == nil, m.picker == nil, !m.volumeStrip.visible,
              !m.sound.pending, !m.sound.enabled || m.sound.current != nil,
              m.config.error == nil else { return nil }
        let app = m.front
        guard m.config.profiles.first(where: { $0.id == app })?.excluded != true,
              m.pinned == nil || m.config.profiles.contains(where: { $0.id == m.pinned && !$0.excluded }) else { return nil }
        return Self(config:m.config,app:app,pin:m.pinned,sound:m.sound.enabled ? m.sound.current:nil,
                    display:m.sessionDisplay,playback:playback,stabilize:m.stabilize,page:m.page)
    }

    static let triggers = Trigger.allCases.filter { $0 != .shortcut }
    var routes: [LiveRoute] {
        Self.triggers.map { LiveRoute($0,config:config,app:app,pinned:pin,soundEnabled:sound != nil) }
            .filter { !Trigger.optional.contains($0.trigger) || $0.match.action != .off }
    }
    static func issue(_ action: Action, sound: Bool, display: Bool, playback: Bool,
                      access: Bool = SystemAccess.trusted()) -> String? {
        switch action {
        case .volume, .mute: sound ? nil : "Sound off"
        case .brightness: display ? nil : "No display control"
        case .play, .tracks, .seek, .next, .previous: playback ? nil : "Player unavailable"
        case .keylight: KeyboardLight.available ? nil : "No adjustable keyboard"
        case .micLevel: MicrophoneLevel.available ? nil : "No adjustable microphone"
        case .warmth: ScreenWarmth.available ? nil : "Not available on this Mac"
        case .off: "Off"
        default: action.needsAccess && !access ? "Needs permission in System Settings":nil
        }
    }
    var scope: SessionScope {
        SessionScope(config:config,pin:pin,sound:sound,display:display,playback:playback,stabilize:stabilize)
    }
    func issue(_ route: LiveRoute) -> String? { scope.issue(route.match) }
    var effectiveProfile:String {
        pin ?? config.profiles.first { $0.id == app }?.id ?? "*"
    }

    var hasAction: Bool { routes.contains { issue($0) == nil } }
    var allowsKeyless: Bool {
        config.profiles.contains { profile in
            guard pin == nil || profile.id == pin else { return false }
            return Self.triggers.contains { trigger in
                let route = LiveRoute(trigger,config:config,app:profile.id,pinned:pin,soundEnabled:sound != nil)
                return route.supported && route.tuning.key == nil
            }
        }
    }

    @MainActor func canStart(_ m: Workspace, inventory: HardwareInventory?, playback: Bool) -> Bool {
        inventory?.usable == true && hasAction && Self.snapshot(m,playback:playback) == self
    }
}

struct MenuSessionReview: View {
    let plan: MenuSession
    let inventory: HardwareInventory?
    let current: Bool
    let controls: () -> Void
    let confirm: () -> Void
    private var ready:Bool { current && plan.hasAction && inventory?.usable == true }
    var body:some View {
        VStack(alignment:.leading,spacing:13) {
            Text("Turn on gestures?").font(Ink.title(16)).accessibilityAddTraits(.isHeader)
            Text("FLOW reads your trackpad in Controls and other apps. Stop gestures here or quit FLOW at any time.")
                .fixedSize(horizontal:false,vertical:true)
            if !current {
                Label("The active app or settings changed. Cancel and try again.",systemImage:"arrow.clockwise")
            } else if !plan.hasAction {
                Label("There are no available gestures for this app.",systemImage:"info.circle")
            } else if let inventory {
                if inventory.usable {
                    Text(plan.scope.effectSummary)
                    if plan.scope.hasStraightSlides {
                        Label("Straight slides may respond to ordinary pointing.",systemImage:"exclamationmark.triangle.fill")
                            .fontWeight(.semibold)
                    }
                    if plan.stabilize { Label("Pointer stabilization is on",systemImage:"cursorarrow") }
                } else { Label(inventory.summary,systemImage:"info.circle") }
            } else {
                HStack(spacing:9) {
                    ProgressView().controlSize(.small).accessibilityHidden(true)
                    Text("Connecting to your trackpad…")
                }
            }
            HStack {
                Button("Controls",action:controls).buttonStyle(.quiet)
                    .help("Open FLOW to review your controls before starting.")
                Spacer()
                Button("Turn on",action:confirm).buttonStyle(PrimaryButton()).disabled(!ready)
                    .help("Start trackpad gestures with the controls shown here.")
            }
        }.font(.body).fixedSize(horizontal:false,vertical:true)
            .padding(16).background(FlowSurface())
    }
}
