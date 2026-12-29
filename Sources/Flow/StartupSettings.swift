import SwiftUI
import ServiceManagement

/// Everything that decides what FLOW does by itself, in one place.
struct StartupSettings:View {
    @EnvironmentObject private var m:Workspace
    @Environment(\.scenePhase) private var phase
    @AppStorage(SetupCoordinator.menuKey) private var menuOnly = false
    @AppStorage(QuitGuard.askKey) private var asksToQuit = true
    @State private var status = SMAppService.mainApp.status
    @State private var resumes = true
    @State private var problem = ""
    var item = LoginItem()

    var body:some View {
        PaperSection(title:"Startup") {
            PreferenceSwitch(title:"Open at login",detail:"Start FLOW in the menu bar when you sign in to your Mac. No window opens.",value:Binding(
                get:{ status == .enabled || status == .requiresApproval },set:setLogin))
            if status == .requiresApproval {
                PreferenceRow(title:"Allow FLOW in Login Items to finish setup.") {
                    Button("Login Items…") { SMAppService.openSystemSettingsLoginItems() }.buttonStyle(.quiet)
                        .help("Open System Settings to allow FLOW to start when you sign in.")
                }
            }
            if !problem.isEmpty { Text(problem).foregroundStyle(.warning).fixedSize(horizontal:false,vertical:true) }
            PreferenceSwitch(title:"Turn gestures back on",detail:"When FLOW opens, continue if gestures were on last time. If you turned them off, they stay off.",value:Binding(
                get:{ resumes },set:{ resumes = $0; m.preferences?.set($0,forKey:LiveResume.startKey) }))
            PreferenceSwitch(title:"Menu bar only",detail:"Hide the Dock icon and open FLOW from the menu bar.",value:Binding(
                get:{ menuOnly },set:setMenuOnly))
            PreferenceSwitch(title:"Ask before quitting",detail:"Confirm before FLOW quits, because your gestures stop with it.",value:$asksToQuit)
        }
        .onAppear { status = item.status(); resumes = LiveResume.startsAtLaunch(m.preferences) }
        // The user can change this in System Settings while FLOW is open.
        .onChange(of:phase) { _,_ in status = item.status() }
        .onReceive(NotificationCenter.default.publisher(for:NSApplication.didBecomeActiveNotification)) { _ in status = item.status() }
    }

    private func setLogin(_ enabled:Bool) {
        problem = ""
        do { try item.set(enabled) }
        catch { problem = "Could not change Open at login. \(error.localizedDescription)" }
        status = item.status()
    }

    private func setMenuOnly(_ enabled:Bool) {
        let policy:NSApplication.ActivationPolicy = enabled ? .accessory:.regular
        guard NSApp.activationPolicy() == policy || NSApp.setActivationPolicy(policy) || NSApp.activationPolicy() == policy else {
            m.issue = "Unable to change Dock visibility. Try restarting FLOW."
            return
        }
        menuOnly = enabled
        NSApp.activate()
    }
}
