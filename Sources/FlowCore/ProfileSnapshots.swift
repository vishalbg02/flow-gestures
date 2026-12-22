import Foundation

/// Five fixed filenames keep the history bounded. A full collection requires
/// an explicit deletion. No background writes or rotation of the undo file.
package struct ProfileSnapshots {
    package static let capacity = 5
    package struct Entry: Identifiable, Equatable {
        package let id:Int
        package let saved:Date
        fileprivate let size:Int
        fileprivate let fileNumber:UInt64
    }
    package enum Problem:Error { case full, unavailable, changed, invalid, exclusions }
    private let folder:URL
    private let manager = FileManager.default

    package init(settings:URL) {
        folder = settings.deletingLastPathComponent().appendingPathComponent("Snapshots",isDirectory:true)
    }

    private func file(_ id:Int) -> URL {
        folder.appendingPathComponent("profile-\(id).json")
    }

    private func attributes(_ url:URL) throws -> [FileAttributeKey:Any]? {
        do { return try manager.attributesOfItem(atPath:url.path) }
        catch let error as CocoaError where error.code == .fileReadNoSuchFile { return nil }
    }

    package func list() throws -> [Entry] {
        guard let root = try attributes(folder) else { return [] }
        guard root[.type] as? FileAttributeType == .typeDirectory else { throw Problem.unavailable }
        var entries = [Entry]()
        for id in 1...Self.capacity {
            guard let info = try attributes(file(id)) else { continue }
            guard info[.type] as? FileAttributeType == .typeRegular,
                  let modified = info[.modificationDate] as? Date,
                  let size = info[.size] as? Int,
                  let number = info[.systemFileNumber] as? UInt64 else { throw Problem.unavailable }
            entries.append(Entry(id:id,saved:modified,size:size,fileNumber:number))
        }
        return entries.sorted { $0.saved == $1.saved ? $0.id > $1.id : $0.saved > $1.saved }
    }

    package func create(_ value:Config) throws {
        guard value.error == nil else { throw Problem.invalid }
        let occupied = Set(try list().map(\.id))
        guard let slot = (1...Self.capacity).first(where:{ !occupied.contains($0) }) else { throw Problem.full }
        var copy = value
        copy.shortcut = false
        let data = try JSONEncoder().encode(copy)
        guard data.count <= 1_000_000 else { throw Problem.invalid }
        try manager.createDirectory(at:folder,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
        let stage = folder.appendingPathComponent(UUID().uuidString)
        try data.write(to:stage,options:.withoutOverwriting)
        defer { try? manager.removeItem(at:stage) }
        try manager.setAttributes([.posixPermissions:0o600],ofItemAtPath:stage.path)
        // Reject a snapshot that could never pass portable import review.
        guard try Storage.reviewImport(stage) == copy else { throw Problem.invalid }
        try manager.moveItem(at:stage,to:file(slot))
    }

    package func review(_ row:Entry, local:Config) throws -> Config {
        guard try list().contains(row) else { throw Problem.changed }
        guard (1...1_000_000).contains(row.size) else { throw Problem.invalid }
        var draft = try Storage.reviewImport(file(row.id))
        for profile in local.profiles where profile.excluded {
            guard draft.keepExclusion(for:profile.id,baseline:local) else { throw Problem.exclusions }
        }
        guard draft.error == nil, Set(draft.profiles.map { $0.id.lowercased() }).count == draft.profiles.count
        else { throw Problem.exclusions }
        return draft
    }

    package func remove(_ row:Entry) throws {
        guard try list().contains(row) else { throw Problem.changed }
        try manager.removeItem(at:file(row.id))
    }
}