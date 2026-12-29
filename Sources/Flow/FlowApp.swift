import SwiftUI
import FlowCore

@main
struct FlowApp: App {
    @NSApplicationDelegateAdaptor(QuitGuard.self) private var quitGuard
    @StateObject private var model = Workspace(initialConfig:.personal)
    @Environment(\.scenePhase) private var phase
    @Environment(\.openWindow) private var openWindow
    var body: some Scene {
        Window("FLOW",id:"main") {
            Dashboard().environmentObject(model).preferredColorScheme(model.dark ? .dark : .light)
                .onAppear { model.launch() }
                .onDisappear { model.stop() }
        }
        .windowStyle(.hiddenTitleBar)
        .defaultLaunchBehavior(SetupCoordinator.menuOnly && !Workspace.opensAudit ? .suppressed : .presented)
        .restorationBehavior(.disabled)
        .defaultSize(width: 1112,height: 758)
        .commands {
            DashboardCommands()
            CommandGroup(replacing:.help) {
                Button("FLOW Help & Feedback") { model.openSupport(using:openWindow) }
                    .keyboardShortcut("?",modifiers:.command)
                    .disabled(!model.canOpenSupport)
            }
        }
        Window("FLOW Help & Feedback",id:"support") {
            HelpSupportView().preferredColorScheme(model.dark ? .dark : .light)
        }
        .commandsRemoved()
        .defaultLaunchBehavior(.suppressed)
        .restorationBehavior(.disabled)
        .defaultSize(width:560,height:672)
        Window("Quick Tools",id:"picker") {
            PickerPanel().environmentObject(model).preferredColorScheme(model.dark ? .dark : .light)
        }
        .defaultLaunchBehavior(.suppressed)
        .restorationBehavior(.disabled)
        .windowResizability(.contentSize)
        MenuBarExtra {
            MenuContent(session:model.runtime).environmentObject(model)
                .preferredColorScheme(model.dark ? .dark:.light)
        } label: {
            let mark = MenuMark(live:model.live,paused:model.paused)
            Image(nsImage:mark.image).renderingMode(.template).accessibilityLabel(mark.label)
        }
        .menuBarExtraStyle(.window)
        .onChange(of:phase,initial:true) { _,_ in
            // The main window might never mount during a menu-only launch.
            if model.showPicker == nil { model.showPicker = { [openWindow] in openWindow(id:"picker") } }
            model.launch()
        }
    }
}
