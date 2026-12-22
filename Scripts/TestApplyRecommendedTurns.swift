import Foundation

// swiftc -package-name FLOW -parse-as-library -D FLOW_TURN_TESTS Sources/FlowCore/*.swift Scripts/{ApplyRecommendedTurns,TestApplyRecommendedTurns}.swift -o .build/test-turns
// Fixtures are local to a new temporary directory. No system controls are linked.
@main enum TestApplyRecommendedTurns {
    typealias Tool = ApplyRecommendedTurns
    typealias Snapshot = Tool.Snapshot
    static func check(_ ok: @autoclosure () throws -> Bool, _ message: String) throws {
        guard try ok() else { throw Tool.Failure(message) }
    }

    static func refuse(_ reason: String, _ action: () throws -> Void) throws {
        do { try action() }
        catch { print("PASS rejected " + reason); return }
        throw Tool.Failure("Accepted " + reason)
    }

    static func main() throws {
        let manager = FileManager.default
        let root = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try manager.createDirectory(at:root,withIntermediateDirectories:false)
        defer { try? manager.removeItem(at:root) }
        let live = Storage(root.appendingPathComponent("settings.json"))
        let folder = root.appendingPathComponent("Original files",isDirectory:true)
        let baseline = Storage(folder.appendingPathComponent("settings.json"))
        let apply = ["--apply",live.file.path,"--baseline",folder.path]
        var prior = Config()
        prior.hud = false
        var saved = Config()
        saved.update(.right,app:"*",tuning:Tuning(key:nil,fresh:false,gain:1.25))
        for variant in 0...2 {
            if variant == 1 {
                saved.shortcut = true
                saved.profiles[2].excluded = true
                saved.update(.right,app:saved.profiles[1].id,tuning:Tuning(key:nil,fresh:false,gain:0.75,inward:true))
            }
            if variant == 2 { saved.update(.right,app:"*",tuning:Tuning(key:nil,fresh:false,gain:1.25,inward:true)) }
            try live.save(saved,previous:prior)
            if variant == 1 { try manager.removeItem(at:live.backup) }
            let before = try Snapshot(live)
            try manager.createDirectory(at:folder,withIntermediateDirectories:true)
            try before.bytes.write(to:baseline.file)
            if let prior = before.previous { try prior.write(to:baseline.backup) }
            else { try manager.removeItem(at:baseline.backup) }

            let reports = saved.profiles.map { GestureAudit($0,config:saved) }
            let expected = GestureAudit.compareDefaults(saved,reports:reports)!
            try check(expected.changed.count == (variant == 2 ? 3:4),"Unexpected edge count")
            try check(expected.conflicts == 0,"Fixture still has conflicts")
            try Tool.run(["--dry-run",live.file.path])
            try check(try Snapshot(live) == before,"Dry run wrote data")
            try refuse("self baseline") { try Tool.run(["--apply",live.file.path,"--baseline",root.path]) }
            try refuse("missing baseline") { try Tool.run(["--apply",live.file.path]) }

            // Same decoded value, different bytes. Both settings and Undo are checked.
            try (before.bytes + Data(" ".utf8)).write(to:live.file)
            try refuse("stale settings") { try Tool.run(apply) }
            try before.bytes.write(to:live.file)
            try ((before.previous ?? before.bytes) + Data(" ".utf8)).write(to:live.backup)
            try refuse("stale undo") { try Tool.run(apply) }
            if let prior = before.previous { try prior.write(to:live.backup) }
            else { try manager.removeItem(at:live.backup) }
            let alias = Storage(root.appendingPathComponent("alias"))
            try manager.createSymbolicLink(at:alias.file,withDestinationURL:live.file)
            try refuse("symbolic link") { try Tool.run(["--dry-run",alias.file.path]) }
            try manager.removeItem(at:alias.file)

            for partial in [true,false] {
                try refuse("simulated save failure") {
                    try Tool.commit(live,before:before,original:saved,target:expected.draft) { target, original in
                        if partial { try before.bytes.write(to:live.backup,options:.atomic) }
                        else { try live.save(target,previous:original) }
                        throw Tool.Failure("Simulated interruption.")
                    }
                }
                try check(try Snapshot(live) == before,"Rollback bytes changed")
            }
            try Tool.run(apply)
            try check(try Storage.load(live.file) == expected.draft,"Wrong proposal")
            try check(try Storage.load(live.backup) == saved,"Undo unavailable")
            try check(try Snapshot(baseline) == before,"Baseline changed")
            let result = try Snapshot(live)
            try Tool.run(apply)
            try Tool.run(["--dry-run",live.file.path])
            try check(try Snapshot(live) == result,"Repeat altered files")
            print("PASS fixture \(variant) and both rollback paths")
        }
        saved.update(.left,app:saved.profiles[1].id,tuning:Tuning(key:nil,fresh:false,gain:1))
        try live.save(saved,previous:prior)
        let before = try Snapshot(live)
        try refuse("residual app conflict") { try Tool.run(["--dry-run",live.file.path]) }
        try check(try Snapshot(live) == before,"Conflict altered files")
        print("PASS recommended turn migration")
    }
}
