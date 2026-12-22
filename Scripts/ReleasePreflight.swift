import Foundation
import Security

// Run with release-preflight.sh. Only inspect files and their code signatures.
// Offline validation cannot confirm recent revocations or replace Gatekeeper.
guard CommandLine.arguments.count == 3 else { exit(2) }
let app = URL(fileURLWithPath:CommandLine.arguments[1]).standardizedFileURL
let expected = URL(fileURLWithPath:CommandLine.arguments[2])
let team = ProcessInfo.processInfo.environment["FLOW_RELEASE_TEAM"] ?? ""
let fm = FileManager.default
var blockers = 0

func check(_ ok: Bool, _ message: String) {
    print(ok ? "PASS " : "BLOCK",message)
    if !ok { blockers += 1 }
}

guard app.pathExtension == "app", app.path == app.resolvingSymlinksInPath().path,
      let root = try? app.resourceValues(forKeys:[.volumeIsLocalKey,.isUbiquitousItemKey,.isDirectoryKey]),
      root.volumeIsLocal == true, root.isUbiquitousItem != true, root.isDirectory == true else {
    print("BLOCK Choose an existing local .app outside cloud storage, without symlinks.")
    exit(1)
}
print("FLOW release preflight •",app.path)

func inspectFile(_ relative: String, executable: Bool = false) -> URL? {
    let file = app.appendingPathComponent("Contents/" + relative)
    let details = try? file.resourceValues(forKeys:[.isRegularFileKey,.fileSizeKey])
    let ok = file.path == file.resolvingSymlinksInPath().path && details?.isRegularFile == true
        && (details?.fileSize ?? 0) > 0 && (!executable || fm.isExecutableFile(atPath:file.path))
    check(ok,relative + (executable ? " executable" : ""))
    return ok ? file : nil
}

func plist(_ file: URL?) -> [String:Any]? {
    guard let file, let bytes = try? Data(contentsOf:file) else { return nil }
    return (try? PropertyListSerialization.propertyList(from:bytes,format:nil)) as? [String:Any]
}
let metadata = plist(inspectFile("Info.plist"))
let reference = plist(expected)
for (key,required) in [("CFBundleIdentifier","local.flow.studio"),("CFBundleExecutable","Flow"),
                        ("CFBundlePackageType","APPL"),("CFBundleIconFile","FlowRibbon.icns")] {
    check(metadata?[key] as? String == required,"\(key) = \(required)")
}
for key in ["CFBundleShortVersionString","CFBundleVersion","LSMinimumSystemVersion"] {
    let value = metadata?[key] as? String ?? ""
    let parts = value.split(separator:".",omittingEmptySubsequences:false)
    let valid = (1...3).contains(parts.count) && parts.allSatisfy {
        $0.utf8.allSatisfy { (48...57).contains($0) } && Int($0) != nil
    }
    let expectedValue = reference?[key] as? String ?? ""
    check(valid && value == expectedValue,"\(key) • packaged \(value), expected \(expectedValue)")
}
for name in ["FLOW-Icon.png","FLOW-Menu.png","FLOW-Wordmark.png","FLOW.png","FlowRibbon.icns"] {
    _ = inspectFile("Resources/" + name)
}

func architectures(_ url: URL) -> [String] {
    let task = Process()
    let pipe = Pipe()
    task.executableURL = URL(fileURLWithPath:"/usr/bin/lipo")
    task.arguments = ["-archs",url.path]
    task.standardOutput = pipe
    do { try task.run() } catch { return [] }
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    task.waitUntilExit()
    guard task.terminationStatus == 0 else { return [] }
    return String(decoding:data,as:UTF8.self).split(whereSeparator:\.isWhitespace).map(String.init)
}

let pinned = team.utf8.count == 10 && team.utf8.allSatisfy { (48...57).contains($0) || (65...90).contains($0) }
check(pinned,"FLOW_RELEASE_TEAM • " + (pinned ? "expected publisher set" : "set the expected 10-character Developer ID team"))
let developer = "anchor apple generic and certificate 1[field.1.2.840.113635.100.6.2.6] exists and certificate leaf[field.1.2.840.113635.100.6.1.13] exists"
let flags = SecCSFlags(rawValue:kSecCSCheckNestedCode | kSecCSStrictValidate | kSecCSRestrictSymlinks).union(.noNetworkAccess)

func inspectCode(_ path: URL, label: String, arch: String, main: Bool) {
    let name = "\(label) [\(arch)]"
    let attributes = [kSecCodeAttributeArchitecture as String:arch]
    var object: SecStaticCode?
    guard SecStaticCodeCreateWithPathAndAttributes(path as CFURL,[],attributes as CFDictionary,&object) == errSecSuccess,
          let code = object else { check(false,"\(name) unreadable"); return }
    let valid = SecStaticCodeCheckValidity(code,flags,nil) == errSecSuccess
    check(valid,"\(name) strict signature and nested code")
    var info: CFDictionary?
    guard SecCodeCopySigningInformation(code,SecCSFlags(rawValue:kSecCSSigningInformation),&info) == errSecSuccess,
          let fields = info as? [String:Any] else { check(false,"\(name) unsigned or missing signing information"); return }
    let signature = (fields[kSecCodeInfoFlags as String] as? NSNumber)?.uint32Value ?? 0
    let publisher = fields[kSecCodeInfoTeamIdentifier as String] as? String
    if main {
        check(fields[kSecCodeInfoIdentifier as String] as? String == "local.flow.studio","\(name) signed app identifier")
    }
    check(signature & SecCodeSignatureFlags.runtime.rawValue != 0,"\(name) hardened runtime")
    check(pinned && publisher == team,"\(name) signing team • \(publisher ?? "missing")")
    func satisfies(_ policy: String) -> Bool {
        var requirement: SecRequirement?
        guard valid, SecRequirementCreateWithString(policy as CFString,[],&requirement) == errSecSuccess,
              let requirement else { return false }
        return SecStaticCodeCheckValidity(code,flags.union(.checkTrustedAnchors),requirement) == errSecSuccess
    }
    let policy = pinned ? developer + " and certificate leaf[subject.OU] = \"\(team)\"" : developer
    check(satisfies(policy),"\(name) trusted Developer ID Application signature")
    check(satisfies("notarized"),"\(name) local notarization evidence")
}

let executable = inspectFile("MacOS/Flow",executable:true)
let helper = inspectFile("Helpers/ContactSource",executable:true)
let slices = executable.map(architectures) ?? []
let helperSlices = helper.map(architectures) ?? []
check(!slices.isEmpty && Set(slices) == Set(helperSlices),"App and helper have matching Mach-O architectures")
for arch in slices { inspectCode(app,label:"FLOW",arch:arch,main:true) }
if let helper {
    for arch in helperSlices { inspectCode(helper,label:"ContactSource",arch:arch,main:false) }
}
print("Offline only. Recheck revocation and Gatekeeper before distribution.")
if blockers > 0 { print("RELEASE BLOCKED • \(blockers) failed checks"); exit(1) }
print("Offline preflight passed.")
