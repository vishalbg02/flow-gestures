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
                    display:m.light?.display,playback:playback,stabilize:m.stabilize,page:m.page)
    }

    static let triggers = Trigger.allCases.filter { $0 != .shortcut }
    var routes: [LiveRoute] {
        Self.triggers.map { LiveRoute($0,config:config,app:app,pinned:pin,soundEnabled:sound != nil) }
    }
    static func issue(_ action: Action, sound: Bool, display: Bool, playback: Bool) -> String? {
        switch action {
        case .volume, .mute: sound ? nil : "Sound off"
        case .brightness: display ? nil : "No display control"
        case .play, .tracks: playback ? nil : "Player unavailable"
        case .zoom: "Preview only"
        case .off: "Off"
        case .tools: nil
        }
    }
    func issue(_ route: LiveRoute) -> String? {
        Self.issue(route.match.action,sound:sound != nil,display:display != nil,playback:playback)
    }
    // Restrict the warning to this app and actions that can actually run now.
    var unintended:[Trigger] {
        let profile = config.profiles.first { $0.id == app } ?? config.profiles[0]
        let audit = GestureAudit(profile,config:config,pinned:pin)
        let enabled = Set(routes.filter { issue($0) == nil }.map(\.trigger))
        return audit.rows.filter { enabled.contains($0.id) && !$0.collisions.isEmpty }.map(\.id)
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
    let inspect: () -> Void
    let confirm: () -> Void

    private var message: String {
        if !current { return "Settings or app changed. Cancel and review again." }
        if !plan.hasAction { return "No available gestures in this profile. Review Controls." }
        return inventory?.summary ?? "Checking the built-in trackpad…"
    }

    var body: some View {
        let ready = current && plan.hasAction && inventory?.usable == true
        let risks = current ? plan.unintended : []
        VStack(alignment:.leading,spacing:11) {
            VStack(alignment:.leading,spacing:9) {
                Text("Gestures for this session").font(.headline)
                ForEach(plan.routes,id:\.trigger) { route in
                    let issue = plan.issue(route)
                    HStack(spacing:8) {
                        Image(systemName:route.match.action.icon).frame(width:17)
                            .foregroundStyle(issue == nil ? route.match.action.tint:Color.gray)
                        Text(route.trigger.rawValue)
                        if risks.contains(route.trigger) {
                            Image(systemName:"exclamationmark.triangle.fill").foregroundStyle(.orange)
                                .accessibilityLabel("Also matched ordinary movement in simulation")
                        }
                        Spacer(minLength:0)
                        Text(issue ?? route.match.action.rawValue).foregroundStyle(.white.opacity(issue == nil ? 1:0.66))
                    }.font(.callout)
                }
                Divider().overlay(.white.opacity(0.2))
                Label(message,systemImage:ready ? "checkmark.circle":"info.circle")
                    .font(.callout.weight(.medium)).fixedSize(horizontal:false,vertical:true)
            }.padding(14).foregroundStyle(.white)
                .background(LinearGradient(colors:[Color(rgb:0x0d1b39),Color(rgb:0x0e3764),Color(rgb:0x102238)],
                                           startPoint:.topLeading,endPoint:.bottomTrailing),in:RoundedRectangle(cornerRadius:19))
            VStack(alignment:.leading,spacing:5) {
                Text("FLOW’s private trackpad helper runs in other apps until you stop, pause or quit.")
                Text(plan.pin == nil ? "Rules switch with apps. Exclusions still apply." : "Your pin applies across apps except exclusions.")
                Text("Sound \(plan.sound == nil ? "off":"on") · Pointer stabilization \(plan.stabilize ? "requested":"off")")
                    .fontWeight(.semibold)
                if plan.allowsKeyless {
                    Label("Some gestures can trigger without a key.",systemImage:"exclamationmark.triangle")
                        .foregroundStyle(.orange)
                }
            }.font(.callout).fixedSize(horizontal:false,vertical:true)
            HStack {
                if risks.isEmpty {
                    Button("Review controls",action:controls)
                } else {
                    Button("Check flagged rules",action:inspect).foregroundStyle(.orange)
                        .help("These rules matched ordinary movement in simulation. Open Gesture check.")
                }
                Spacer()
                Button(action:confirm) {
                    Text("Enable gestures").font(.headline).foregroundStyle(.white)
                        .padding(.vertical,9).padding(.horizontal,15)
                        .background(Color.flow.gradient,in:RoundedRectangle(cornerRadius:11))
                }.disabled(!ready).opacity(ready ? 1:0.45)
            }
        }
    }
}
