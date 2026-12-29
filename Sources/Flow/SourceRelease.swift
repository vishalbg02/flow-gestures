import Foundation
import CryptoKit

/// Only the public stable release and the source archive created by
/// prepare-source-release.sh qualify. Never follow URLs from release metadata.
struct SourceRelease:Equatable,Sendable {
    static let repo = "https://github.com/vishalbg02/flow-gestures"
    static let endpoint = URL(string:"https://api.github.com/repos/vishalbg02/flow-gestures/releases/latest")!
    static let maximum = 512 * 1024
    let version:String
    let name:String
    let bytes:Int
    let sha256:String
    var page:URL { URL(string:Self.repo + "/releases/tag/v" + version)! }

    enum Result:Equatable,Sendable {
        case unavailable, invalid, offline, current, limited, newer(SourceRelease)
        var message:String {
            switch self {
            case .unavailable: "GitHub shows no public FLOW release, so this copy couldn’t be compared."
            case .invalid: "Couldn’t verify the release details. Keep your installed build."
            case .offline: "Couldn’t get an answer from GitHub. Try again later."
            case .current: "No newer stable source release found."
            case .limited: "GitHub limited this check. Try again later."
            case .newer(let release): "FLOW \(release.version) source is available."
            }
        }
    }

    private struct Metadata:Decodable {
        let tag_name:String
        let html_url:String
        let draft, prerelease:Bool
        let assets:[Asset]
        struct Asset:Decodable {
            let name, state, browser_download_url:String
            let size:Int
            let digest:String?
        }
    }

    private static func components(_ raw:String) -> [Int]? {
        let parts = raw.split(separator:".",omittingEmptySubsequences:false)
        guard parts.count == 3, parts.allSatisfy({
            (1...8).contains($0.count) && ($0.count == 1 || $0.first != "0") &&
                $0.utf8.allSatisfy { (48...57).contains($0) }
        }) else { return nil }
        return parts.compactMap { Int($0) }
    }

    static func assess(status:Int,data:Data,installed:String) -> Result {
        if status == 404 { return .unavailable }
        if status == 403 || status == 429 { return .limited }
        guard status == 200 else { return .offline }
        guard data.count <= maximum, let metadata = try? JSONDecoder().decode(Metadata.self,from:data),
              !metadata.draft, !metadata.prerelease, metadata.tag_name.first == "v",
              metadata.html_url == repo + "/releases/tag/" + metadata.tag_name,
              let current = components(installed) else { return .invalid }
        let version = String(metadata.tag_name.dropFirst())
        guard let latest = components(version) else { return .invalid }
        let prefix = "FLOW-" + version + "-source-"
        let assets = metadata.assets.filter { $0.name.hasPrefix(prefix) && $0.name.hasSuffix(".tar.gz") }
        guard assets.count == 1, let asset = assets.first, asset.state == "uploaded",
              (1...128*1024*1024).contains(asset.size),
              asset.browser_download_url == repo + "/releases/download/v" + version + "/" + asset.name,
              let digest = asset.digest, digest.hasPrefix("sha256:") else { return .invalid }
        let commit = asset.name.dropFirst(prefix.count).dropLast(7)
        let hash = digest.dropFirst(7)
        guard commit.utf8.count == 12, hash.utf8.count == 64,
              [commit,hash].allSatisfy({ $0.utf8.allSatisfy { (48...57).contains($0) || (97...102).contains($0) } })
        else { return .invalid }
        guard current.lexicographicallyPrecedes(latest) else { return .current }
        return .newer(Self(version:version,name:asset.name,bytes:asset.size,sha256:String(hash)))
    }

    private final class NoRedirect:NSObject,URLSessionTaskDelegate {
        func urlSession(_ session:URLSession,task:URLSessionTask,willPerformHTTPRedirection response:HTTPURLResponse,
                        newRequest request:URLRequest,completionHandler:@escaping (URLRequest?) -> Void) {
            completionHandler(nil)
        }
    }

    static func configuration() -> URLSessionConfiguration {
        let config = URLSessionConfiguration.ephemeral
        config.httpCookieStorage = nil
        config.httpShouldSetCookies = false
        config.urlCredentialStorage = nil
        config.urlCache = nil
        config.timeoutIntervalForRequest = 10
        config.timeoutIntervalForResource = 20
        return config
    }

    static func fetch(installed:String) async -> Result {
        let session = URLSession(configuration:configuration(),delegate:NoRedirect(),delegateQueue:nil)
        defer { session.invalidateAndCancel() }
        var request = URLRequest(url:endpoint)
        request.setValue("FLOW-release-check",forHTTPHeaderField:"User-Agent")
        request.setValue("application/vnd.github+json",forHTTPHeaderField:"Accept")
        do {
            let (stream,response) = try await session.bytes(for:request)
            guard let http = response as? HTTPURLResponse, http.url == endpoint else { return .invalid }
            guard http.statusCode == 200 else { return assess(status:http.statusCode,data:Data(),installed:installed) }
            guard http.expectedContentLength <= maximum else { return .invalid }
            var data = Data()
            for try await byte in stream {
                guard data.count < maximum else { return .invalid }
                data.append(byte)
            }
            return assess(status:200,data:data,installed:installed)
        } catch { return .offline }
    }

    /// Read only a local regular file. Never extract, launch or install it.
    func matches(_ file:URL) -> Bool {
        guard file.isFileURL, file.host == nil || file.host == "",
              file.pathExtension == "gz",
              let info = try? file.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey,.volumeIsLocalKey,.fileSizeKey,.isUbiquitousItemKey]),
              info.isRegularFile == true, info.isSymbolicLink != true, info.volumeIsLocal == true,
              info.isUbiquitousItem != true, info.fileSize == bytes,
              let input = try? FileHandle(forReadingFrom:file) else { return false }
        defer { try? input.close() }
        var total = 0
        var hash = SHA256()
        do {
            while let data = try input.read(upToCount:65536), !data.isEmpty {
                total += data.count
                guard total <= bytes, !Task.isCancelled else { return false }
                hash.update(data:data)
            }
        } catch { return false }
        return total == bytes && hash.finalize().map { String(format:"%02x",$0) }.joined() == sha256
    }
}
