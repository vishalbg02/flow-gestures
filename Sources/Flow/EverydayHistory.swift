import SwiftUI
import FlowCore

/// The complete and stopped slots are independent. Never interpret a failed
/// read as a session with zero matches, or let a short run hide a full one.
struct EverydayHistory:Equatable {
    private(set) var reports:[EverydayReport] = []
    private(set) var unreadable = false

    static func load(from directory:URL) -> Self {
        var history = Self()
        for complete in [true,false] {
            let url = EverydayReport.file(in:directory,complete:complete)
            guard url.isFileURL else { history.unreadable = true; continue }
            guard FileManager.default.fileExists(atPath:url.path) else { continue }
            do {
                let attrs = try FileManager.default.attributesOfItem(atPath:url.path)
                guard attrs[.type] as? FileAttributeType == .typeRegular else {
                    history.unreadable = true; continue
                }
                let file = try FileHandle(forReadingFrom:url)
                defer { try? file.close() }
                let data = try file.read(upToCount:8193) ?? Data()
                let decoder = JSONDecoder()
                decoder.dateDecodingStrategy = .iso8601
                guard data.count <= 8192, let report = try? decoder.decode(EverydayReport.self,from:data),
                      report.complete == complete, report.isValid else {
                    history.unreadable = true; continue
                }
                history.reports.append(report)
            } catch { history.unreadable = true }
        }
        history.reports.sort { $0.finished > $1.finished }
        return history
    }
}

extension EverydayReport {
    static func file(in folder:URL,complete:Bool) -> URL {
        folder.appendingPathComponent(complete ? "everyday-latest.json":"everyday-partial.json")
    }

    private static func captions(_ edge:Trigger) -> Set<String> {
        let plain = Tuning(key:nil,fresh:false,gain:1)
        var options = [plain]
        for key in Key.allCases {
            for fresh in [false,true] { options.append(Tuning(key:key,fresh:fresh,gain:1)) }
            if !edge.vertical { options.append(Tuning(key:key,fresh:true,gain:1,inward:true)) }
        }
        if edge == .bottom { options.append(.bottomCenter(from:plain)) }
        if edge.vertical {
            options.append(Tuning(key:nil,fresh:false,gain:1,inward:true))
            for delay in [150,300,500] {
                var hold = plain
                hold.holdMS = delay
                options.append(hold)
            }
        }
        return Set(options.map(\.caption))
    }

    fileprivate var isValid:Bool {
        let pieces = version.components(separatedBy:".")
        guard version == "local" || (pieces.count <= 3 && pieces.allSatisfy({
            (1...8).contains($0.count) && $0.allSatisfy { "0123456789".contains($0) }
        })), (0...EverydayRun.duration).contains(seconds), !complete || (seconds == EverydayRun.duration && stopped == nil),
              (0...2).contains(rotations), (0...1_000_000).contains(interrupted),
              methods.count == Studio.edges.count, Studio.edges.allSatisfy({
                  Self.captions($0).contains(methods[$0.rawValue] ?? "")
              }) else { return false }
        let zones = Set((Studio.edges + Trigger.spots).map(\.rawValue))
        let total = counts.episodes
        guard (0...1_000_000).contains(total),
              (0...total).contains(counts.multi), (0...total).contains(counts.previews),
              (0...min(30,seconds/60+1)).contains(counts.activeMinutes),
              total != 0 || counts.activeMinutes == 0,
              counts.starts.allSatisfy({ zones.contains($0.key) && (0...total).contains($0.value) }),
              counts.proposals.allSatisfy({ (zones.contains($0.key) || Studio.allTaps.map(\.rawValue).contains($0.key))
                  && (0...total).contains($0.value) }) else { return false }
        // Bound each counter before adding values decoded from disk.
        return counts.starts.values.reduce(0,+) <= total && counts.matches <= total
    }

    var coverage:String {
        let untouched = Studio.edges.filter { counts.starts[$0.rawValue,default:0] == 0 }
        if untouched.count == Studio.edges.count { return "No touches started on any of the four edges." }
        if untouched.isEmpty { return "All four edges saw touch starts." }
        let edges = untouched.map { $0.rawValue.lowercased() }
        return "No starts on the " + edges.formatted(.list(type:.or)) + "."
    }

    var touchLabel:String { counts.episodes == 1 ? "1 touch" : "\(counts.episodes) touches" }
    var triggerLabel:String { counts.matches == 1 ? "1 possible trigger" : "\(counts.matches) possible triggers" }

    func changedDefaults(_ config:Config) -> Bool {
        Studio.edges.contains { methods[$0.rawValue] != config.tuning(for:$0,app:"*").caption }
    }
}

struct EverydayHistoryView:View {
    let history:EverydayHistory
    let config:Config
    var body:some View {
        if history.unreadable {
            Label("A saved everyday report couldn’t be read.",systemImage:"exclamationmark.triangle")
                .foregroundStyle(.soft)
        }
        ForEach(history.reports,id:\.complete) { report in
            Card {
                DisclosureGroup {
                    VStack(alignment:.leading,spacing:10) {
                        PaperLine()
                        EverydayResultView(report:report)
                        PaperLine()
                        Text("Default activation during this test").font(.headline)
                        ForEach(Studio.edges) { edge in
                            HStack {
                                Text(edge.rawValue)
                                Spacer()
                                Text(report.methods[edge.rawValue] ?? "")
                            }
                        }
                        Text(report.changedDefaults(config) ? "Default activation has changed since this test." :
                            "App overrides and other settings may differ today.")
                            .font(.callout).foregroundStyle(.soft)
                    }.padding(.top,6)
                } label: {
                    VStack(alignment:.leading,spacing:5) {
                        Label(report.complete ? "Last everyday test" : "Last stopped test",systemImage:"timer")
                            .font(.headline)
                        Text("FLOW \(report.version)  ·  \(report.finished.formatted())  ·  \(report.touchLabel)  ·  \(report.triggerLabel)")
                            .font(.callout).foregroundStyle(.soft)
                        Text(report.summary).fixedSize(horizontal:false,vertical:true)
                    }
                }
            }.disclosureGroupStyle(PaperDisclosure())
        }
    }
}
