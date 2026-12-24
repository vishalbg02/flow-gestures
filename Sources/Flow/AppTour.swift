import SwiftUI

/// Navigate the actual pages. Only an explicit request from Learn FLOW can
/// lead to the separate activation review, never to activation itself.
struct AppTour: Equatable {
    static let seenKey = "appTour.seen.v1"
    enum Stop: Int, CaseIterable {
        case controls, gestures, profiles, tools, settings, menu
        var page: Page {
            switch self {
            case .controls, .menu: .controls
            case .gestures: .gestures
            case .profiles: .profiles
            case .tools: .tools
            case .settings: .settings
            }
        }
        var title: String {
            switch self {
            case .controls: "Start here"
            case .gestures: "Make each edge yours"
            case .profiles: "Choose where gestures work"
            case .tools: "Keep favorites close"
            case .settings: "Adjust how FLOW feels"
            case .menu: "Find FLOW in the menu bar"
            }
        }
        func detail(live: Bool) -> String {
            switch self {
            case .controls:
                return live ? "Select an edge to see its action. Use Stop gestures to switch off background controls." :
                    "Select an edge and choose Try it to practice. Turn on gestures lets you review sound and other controls before starting."
            case .gestures: return "Choose an edge to change its action or how it starts. Select Double taps to edit mute and playback."
            case .profiles: return "Add an app to give it different gestures or exclude it. Other apps keep your default controls."
            case .tools: return "Choose apps, websites or shortcuts to open from the top edge. You can keep a different set for each profile."
            case .settings: return "Open Feedback to choose haptics and when volume and brightness change. General has appearance and startup options."
            case .menu: return "Click FLOW at the top of your Mac to pause or resume. Come back to Controls for App tour or choose Learn FLOW to practice."
            }
        }
    }
    var stop: Stop = .controls
    var review = false
}

extension Workspace {
    func leavePractice(review: Bool, completed: Bool) {
        stopLesson()
        let show = (isFirstLesson || completed) && !tourSeen && !paused && !needsRecovery
        isFirstLesson = false
        if canRefreshDevices { UserDefaults.standard.set(true,forKey:SetupCoordinator.completedKey) }
        reviewAfterLesson = !show && review
        if show {
            tourSeen = true
            tour = AppTour(review:review)
        }
        page = .controls
    }

    func moveTour(back: Bool = false, skip: Bool = false) {
        guard let current = tour, current.stop.page == page else { return }
        if back && current.stop == .controls { return }
        if !skip, let next = AppTour.Stop(rawValue:current.stop.rawValue + (back ? -1 : 1)) {
            tour?.stop = next
            page = next.page
        } else {
            tour = nil
            reviewAfterLesson = current.review && !live && canUseTools && picker == nil && issue == nil
            page = .controls
        }
    }
}

struct TourBanner: View {
    @EnvironmentObject private var m: Workspace
    let stop: AppTour.Stop
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.colorScheme) private var scheme
    private var accent: Color { Color(rgb:scheme == .dark ? 0x94d2ff:0x124fb1) }

    var body: some View {
        VStack(alignment:.leading,spacing:9) {
            HStack(spacing:10) {
                Image(systemName:stop == .menu ? "menubar.rectangle" : stop.page.icon)
                    .foregroundStyle(accent).accessibilityHidden(true)
                Text(stop.title).font(.system(size:16,weight:.semibold)).accessibilityAddTraits(.isHeader)
                Spacer(minLength:4)
                Button("Skip tour") { m.moveTour(skip:true) }
                    .buttonStyle(.link).foregroundStyle(accent).keyboardShortcut(.cancelAction)
            }
            Text(stop.detail(live:m.live)).font(.system(size:14)).lineSpacing(2)
                .fixedSize(horizontal:false,vertical:true)
            HStack(spacing:10) {
                Text("App tour · \(stop.rawValue + 1) of \(AppTour.Stop.allCases.count)")
                    .font(.callout.weight(.medium)).monospacedDigit().foregroundStyle(accent)
                HStack(spacing:4) {
                    ForEach(AppTour.Stop.allCases,id:\.self) { part in
                        Capsule().fill(accent.opacity(part.rawValue <= stop.rawValue ? 1 : 0.22))
                            .frame(width:14,height:4)
                    }
                }.accessibilityHidden(true)
                Spacer()
                if stop != .controls { Button("Back") { m.moveTour(back:true) } }
                Button(stop == .menu ? "Finish tour" : "Next") { m.moveTour() }
                    .buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
            }
        }
        .padding(.horizontal,18).padding(.vertical,14)
        .background(RoundedRectangle(cornerRadius:15).fill(accent.opacity(0.08)))
        .overlay(RoundedRectangle(cornerRadius:15).strokeBorder(accent.opacity(0.21)))
        .animation(reduced || m.reduce ? nil:.easeInOut(duration:0.18),value:stop)
    }
}
