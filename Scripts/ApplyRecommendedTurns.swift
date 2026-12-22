import Foundation

// Offline migration. Quit FLOW before --apply and keep a private copy of
// settings.json and settings.json.previous (if present) in the baseline folder.
// No contact helper, permissions, or action drivers are linked.
#if !FLOW_TURN_TESTS
@main
#endif
enum ApplyRecommendedTurns {
    struct Failure: Error {
        let message: String
        init(_ message: String) { self.message = message }
    }

    struct Snapshot: Equatable {
        let bytes: Data
        let previous: Data?

        static func read(_ url: URL) throws -> Data? {
            let info: [FileAttributeKey:Any]
            do { info = try FileManager.default.attributesOfItem(atPath:url.path) }
            catch let error as CocoaError where error.code == .fileReadNoSuchFile { return nil }
            guard info[.type] as? FileAttributeType == .typeRegular,
                  let size = info[.size] as? Int, size <= 1_000_000 else {
                throw Failure("Expected a regular settings file within FLOW’s size limit.")
            }
            return try Data(contentsOf:url)
        }

        init(_ store: Storage) throws {
            guard let bytes = try Self.read(store.file) else { throw Failure("Missing settings.") }
            self.bytes = bytes
            previous = try Self.read(store.backup)
        }
    }

    /// The same Default recommendation as Gesture check, including keyed
    /// top and bottom turns. Never substitute the experimental center turn.
    static func recommended(_ value: Config) throws -> Config {
        let reports = value.profiles.map { GestureAudit($0,config:value) }
        let plan = GestureAudit.compareDefaults(value,reports:reports)
        let target = plan?.draft ?? value
        var expected = value
        for edge in plan?.changed ?? [] {
            let old = value.tuning(for:edge,app:"*")
            let new = target.tuning(for:edge,app:"*")
            guard Studio.edges.contains(edge), new.usesTurn, !new.centerTurn, new.gain == old.gain else {
                throw Failure("Unexpected activation change.")
            }
            expected.update(edge,app:"*",tuning:new)
            print("Default \(edge.rawValue) • \(old.caption) → \(new.caption)")
        }
        guard target == expected, target.error == nil else {
            throw Failure("The proposal changes more than Default activation.")
        }
        var sequence = SequenceAudit()
        for profile in target.profiles { sequence.check(profile,config:target) }
        let after = target.profiles.map { GestureAudit($0,config:target) }
        let intended = after.map(\.intended).reduce(0,+)
        let matched = after.map(\.matched).reduce(0,+)
        let collisions = after.map(\.collisions).reduce(0,+)
        print("Simulation • \(matched)/\(intended) intended, \(collisions) unintended, \(sequence.blocked)/\(sequence.interruptions) interruptions blocked, \(sequence.matched)/\(sequence.expected) recoveries")
        guard sequence.expected > 0, sequence.matched == sequence.expected,
              sequence.blocked == sequence.interruptions, matched == intended, collisions == 0 else {
            throw Failure("The proposal leaves missed or unintended matches. Review in FLOW.")
        }
        return target
    }

    // Storage saves the undo record first. If a write or readback fails,
    // undo only changes attributable to this save and retain the baseline.
    static func commit(_ store: Storage, before: Snapshot, original: Config, target: Config,
                       save: (Config,Config) throws -> Void) throws {
        guard try Snapshot(store) == before else { throw Failure("Settings or undo changed. Stopping.") }
        do {
            try save(target,original)
            guard try Storage.load(store.file) == target, try Storage.load(store.backup) == original else {
                throw Failure("Readback did not match.")
            }
        } catch {
            do {
                let now = try Snapshot(store)
                if now.bytes != before.bytes {
                    guard try Storage.load(store.file) == target else { throw Failure("Concurrent edit.") }
                    try before.bytes.write(to:store.file,options:.atomic)
                }
                if now.previous != before.previous {
                    guard try Storage.load(store.backup) == original else { throw Failure("Concurrent undo edit.") }
                    if let previous = before.previous { try previous.write(to:store.backup,options:.atomic) }
                    else { try FileManager.default.removeItem(at:store.backup) }
                }
                guard try Snapshot(store) == before else { throw Failure("Rollback mismatch.") }
            } catch {
                throw Failure("Could not confirm rollback. Keep FLOW closed and compare the retained baseline.")
            }
            throw Failure("Save failed. Verified both original files restored.")
        }
    }

    static func run(_ args: [String]) throws {
        let apply = args.count == 4 && args[0] == "--apply" && args[2] == "--baseline"
        guard apply || (args.count == 2 && args[0] == "--dry-run") else {
            throw Failure("Usage: turns --dry-run SETTINGS | turns --apply SETTINGS --baseline DIRECTORY")
        }
        let store = Storage(URL(fileURLWithPath:args[1]))
        let live = try Snapshot(store)
        let source = apply ? Storage(URL(fileURLWithPath:args[3],isDirectory:true)
            .appendingPathComponent(store.file.lastPathComponent)) : store
        if apply && source.file.resolvingSymlinksInPath() == store.file.resolvingSymlinksInPath() {
            throw Failure("Keep a separate baseline copy.")
        }
        let before = try Snapshot(source)
        let original = try Storage.load(source.file)
        let target = try recommended(original)
        guard try Snapshot(source) == before, try Snapshot(store) == live else {
            throw Failure("Files changed during review.")
        }
        if apply && live != before {
            // An identical second invocation must not erase the Undo record.
            guard original != target, try Storage.load(store.file) == target,
                  try Storage.load(store.backup) == original else {
                throw Failure("Settings or undo differ from baseline. Stopping.")
            }
            print("Already applied. No files changed.")
            return
        }
        guard original != target else { print("No changes recommended."); return }
        guard apply else { print("Dry run. No files changed."); return }
        try commit(store,before:before,original:original,target:target,save:store.save)
        print("Applied and verified. Previous settings available through Undo. Baseline retained.")
    }

    static func main() {
        do { try run(Array(CommandLine.arguments.dropFirst())) }
        catch let failure as Failure { print("FAIL \(failure.message)"); exit(1) }
        catch { print("FAIL Could not read or validate the settings files."); exit(1) }
    }
}
