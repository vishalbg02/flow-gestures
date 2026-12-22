import SwiftUI

@MainActor final class SourceUpdates:ObservableObject {
    static let interval:TimeInterval = 24*3600
    private let defaults:UserDefaults
    private let installed:String
    private let fetch:(String) async -> SourceRelease.Result
    private let preference = "sourceUpdates.automatic"
    private let lastAttempt = "sourceUpdates.lastAttempt"
    @Published private(set) var automatic:Bool
    @Published private(set) var checking = false
    @Published private(set) var result:SourceRelease.Result?
    @Published private(set) var verification:String?
    private var token = UUID()
    private var worker:Task<Void,Never>?

    init(defaults:UserDefaults = .standard,
         installed:String = Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String ?? "",
         fetch:@escaping (String) async -> SourceRelease.Result = SourceRelease.fetch) {
        self.defaults = defaults
        self.installed = installed
        self.fetch = fetch
        automatic = defaults.bool(forKey:preference)
    }

    func optIn(_ enabled:Bool) {
        automatic = enabled
        defaults.set(enabled,forKey:preference)
        if !enabled { cancel(); defaults.removeObject(forKey:lastAttempt) }
    }

    func cancel() {
        token = UUID()
        worker?.cancel()
        worker = nil
        checking = false
    }

    @discardableResult
    func check(onLaunch:Bool,at date:Date = Date(),notify:((SourceRelease) -> Void)? = nil) -> Task<Void,Never>? {
        guard !checking, !installed.isEmpty else { return nil }
        if onLaunch {
            guard automatic else { return nil }
            if let last = defaults.object(forKey:lastAttempt) as? Date,
               (0..<Self.interval).contains(date.timeIntervalSince(last)) { return nil }
        }
        if automatic { defaults.set(date,forKey:lastAttempt) }
        checking = true
        result = nil
        verification = nil
        let id = UUID()
        token = id
        worker = Task { [weak self,fetch,installed] in
            guard !Task.isCancelled else { return }
            let answer = await fetch(installed)
            guard let self, !Task.isCancelled, self.token == id else { return }
            self.result = answer
            self.checking = false
            self.worker = nil
            if case .newer(let release) = answer { notify?(release) }
        }
        return worker
    }

    func verify(_ url:URL,for release:SourceRelease) {
        guard !checking, result == .newer(release) else { return }
        verification = nil
        checking = true
        let id = UUID()
        token = id
        worker = Task { [weak self] in
            let read = Task.detached(priority:.userInitiated) { release.matches(url) }
            let match = await withTaskCancellationHandler { await read.value } onCancel: { read.cancel() }
            guard let self, !Task.isCancelled, self.token == id else { return }
            self.verification = match ? "File size and SHA-256 match the GitHub release. Review the code before building." :
                "Couldn’t verify this file. Check the version and download location before using it."
            self.checking = false
            self.worker = nil
        }
    }
}

struct SourceUpdatesView:View {
    @ObservedObject var updates:SourceUpdates

    var body:some View {
        VStack(alignment:.leading,spacing:10) {
            Toggle("Check GitHub at launch, at most once a day",isOn:Binding(
                get:{ updates.automatic },set:{ updates.optIn($0) }))
            Text("Checks contact GitHub for public release details. GitHub sees your IP address. FLOW sends no settings, device IDs or gesture history. Installation stays manual.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            HStack {
                Button("Check for updates",systemImage:"arrow.clockwise") { updates.check(onLaunch:false) }
                    .disabled(updates.checking)
                if updates.checking {
                    ProgressView().controlSize(.small)
                    Button("Cancel") { updates.cancel() }
                }
            }
            if let result = updates.result {
                Text(result.message).fixedSize(horizontal:false,vertical:true)
                if case .newer(let release) = result {
                    VStack(alignment:.leading,spacing:8) {
                        Text(release.name).font(.callout.monospaced()).textSelection(.enabled)
                            .fixedSize(horizontal:false,vertical:true)
                        HStack {
                            Link("View release on GitHub",destination:release.page)
                            Spacer()
                            Button("Verify archive…") {
                                let panel = NSOpenPanel()
                                panel.prompt = "Verify"
                                panel.allowsMultipleSelection = false
                                panel.canChooseDirectories = false
                                if panel.runModal() == .OK, let url = panel.url {
                                    updates.verify(url,for:release)
                                }
                            }.disabled(updates.checking)
                        }
                        Text(updates.verification ?? "Compare a local .tar.gz with GitHub’s checksum. A match does not verify the publisher.")
                            .font(.callout).fixedSize(horizontal:false,vertical:true)
                    }.padding(12).background(Color.flow.opacity(0.08),in:RoundedRectangle(cornerRadius:12))
                }
            }
        }
    }
}
