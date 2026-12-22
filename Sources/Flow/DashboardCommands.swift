import SwiftUI

/// These actions belong to the dashboard scene. A picker, editor sheet or
/// active practice session must not turn a navigation key into a dismissal.
enum DashboardAction: CaseIterable {
    case settings, find, addProfile, reviewBackup

    @MainActor func allowed(in m:Workspace) -> Bool {
        guard !m.menuPresented, m.picker == nil, m.draft == nil, m.issue == nil,
              !m.runtime.running, !m.runtime.capturing, !m.volumeStrip.visible,
              !m.showingEveryday, !m.everyday.running else { return false }
        switch self {
        case .settings, .find: return true
        case .addProfile: return !m.paused && (m.page == .gestures || m.page == .profiles)
        case .reviewBackup: return !m.paused && m.canUndo
        }
    }

    @MainActor func perform(in m:Workspace, find:() -> Void) {
        guard allowed(in:m) else { return }
        switch self {
        case .settings: m.page = .settings
        case .find: m.input.invalidate(); find()
        case .addProfile: m.addProfile()
        case .reviewBackup: m.reviewPreviousSettings()
        }
    }
}

struct DashboardShortcuts {
    let available: Set<DashboardAction>
    let perform: (DashboardAction) -> Void
}

private struct DashboardKey: FocusedValueKey {
    typealias Value = DashboardShortcuts
}

extension FocusedValues {
    var dashboardShortcuts: DashboardShortcuts? {
        get { self[DashboardKey.self] }
        set { self[DashboardKey.self] = newValue }
    }
}

struct DashboardCommands: Commands {
    @FocusedValue(\.dashboardShortcuts) private var commands

    private func item(_ title:String,_ action:DashboardAction) -> some View {
        Button(title) { commands?.perform(action) }
            .disabled(commands?.available.contains(action) != true || NSApp.keyWindow?.attachedSheet != nil)
    }

    var body: some Commands {
        CommandGroup(replacing:.appSettings) {
            item("Settings…",.settings).keyboardShortcut(",")
        }
        CommandGroup(after:.newItem) {
            item("Add App Profile…",.addProfile).keyboardShortcut("n")
            item("Review Previous Settings…",.reviewBackup)
        }
        CommandGroup(after:.textEditing) {
            item("Find a FLOW Command…",.find).keyboardShortcut("f")
        }
    }
}
