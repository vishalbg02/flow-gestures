import SwiftUI
import UniformTypeIdentifiers

/// Build an allowlist of support fields. Never serialize a Workspace, a Profile,
/// driver strings, a raw OS error, or a saved practice report.
struct SupportSnapshot:Encodable {
    struct Counts:Encodable {
        let directions, firstTries, attempts:Int
    }
    let version:String
    let macOS:String
    let profileCount:Int
    let paused, liveGestures, soundEnabled, pointerRequested, brightnessAvailable, accessibilityGranted:Bool
    private var practice:Counts?

    @MainActor init(_ m:Workspace) {
        version = Bundle.main.bundleIdentifier == "local.flow.studio"
            ? (Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String ?? "local") : "local"
        macOS = ProcessInfo.processInfo.operatingSystemVersionString
        profileCount = m.config.profiles.count
        paused = m.paused
        liveGestures = m.live
        soundEnabled = m.sound.enabled
        pointerRequested = m.stabilize
        brightnessAvailable = m.light != nil
        accessibilityGranted = SystemAccess.trusted()
    }

    func preview(including report:DraftReport = .absent) throws -> Data {
        var snapshot = self
        if case .saved(let summary) = report {
            snapshot.practice = Counts(directions:summary.rows.count,firstTries:summary.firstTries,attempts:summary.attempts)
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted,.sortedKeys]
        return try encoder.encode(snapshot)
    }
}

struct SupportReportButton:View {
    @EnvironmentObject private var m:Workspace
    @State private var previewing = false
    var body:some View {
        Button("Preview diagnostic report…",systemImage:"doc.text.magnifyingglass") { previewing = true }.buttonStyle(.quiet)
            .sheet(isPresented:$previewing) {
                SupportPreview(snapshot:SupportSnapshot(m),practice:DraftReport.load(from:Session.folder))
            }
    }
}

struct SupportPreview:View {
    let snapshot:SupportSnapshot
    let practice:DraftReport
    @Environment(\.dismiss) private var dismiss
    @State private var includeCounts = false
    @State private var failed = false

    var body:some View {
        let data = try? snapshot.preview(including:includeCounts ? practice:.absent)
        VStack(alignment:.leading,spacing:15) {
            Text("Diagnostic report").font(Ink.title(20)).accessibilityAddTraits(.isHeader)
            Text("Review the exact file before saving. FLOW excludes names, links, identifiers, file paths and finger movements. Nothing is sent.")
                .fixedSize(horizontal:false,vertical:true).foregroundStyle(.soft)
            if case .saved = practice {
                Toggle("Include totals from the last saved practice",isOn:$includeCounts).toggleStyle(.checkbox)
            }
            ScrollView {
                Text(data.map { String(decoding:$0,as:UTF8.self) } ?? "Couldn’t prepare a report.")
                    .font(.system(.callout,design:.monospaced))
                    .frame(maxWidth:.infinity,alignment:.leading)
                    .padding(14)
            }.background(FlowSurface(radius:12))
            if failed { Text("Couldn’t save this file. Choose another location.").foregroundStyle(.warning) }
            HStack {
                Button("Cancel") { dismiss() }.buttonStyle(.quiet).keyboardShortcut(.cancelAction)
                Spacer()
                Button("Save JSON…") {
                    guard let data else { return }
                    let panel = NSSavePanel()
                    panel.nameFieldStringValue = "FLOW Diagnostics.json"
                    panel.allowedContentTypes = [.json]
                    guard panel.runModal() == .OK, let file = panel.url else { return }
                    do {
                        try data.write(to:file,options:.atomic)
                        dismiss()
                    } catch { failed = true }
                }.buttonStyle(PrimaryButton()).disabled(data == nil)
            }
        }.padding(24).frame(width:528,height:516).background(FlowCanvas())
    }
}
