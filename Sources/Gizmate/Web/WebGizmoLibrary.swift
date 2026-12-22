import AppKit
import CryptoKit

/// The shipped tools, as folders in the app bundle (`Sources/Gizmate/WebGizmos/`).
/// Each is copied into `~/Gizmos` once, and one the person deletes is not copied
/// back. Every launch then brings in what the app changed, file by file, measured
/// from `.gizmate/shipped/` (what the app last put there): a file the person never
/// touched takes the new version. When both sides changed the same file the tool
/// stays theirs, and the new version waits in `.gizmate/update/` until they choose
/// on the Tools page, or their agent merges the two as AGENTS.md says.
enum WebGizmoLibrary {
    /// `nil` under a build that ships none.
    static var bundled: URL? { GizmateResources.bundle.url(forResource: "WebGizmos", withExtension: nil) }

    /// Inside a tool's folder: the version the app last shipped, and the newer one waiting for the person.
    static let shipped = ".gizmate/shipped", waiting = ".gizmate/update"

    static func seed(into root: URL) {
        guard let bundled else { return }
        let fm = FileManager.default
        // The same app as last time has nothing new to bring: reading every shipped file twice to
        // find that out was a fifth of the launch.
        let stamp = root.appending(path: ".seeded-from")
        guard (try? Data(contentsOf: stamp)) != state(of: root, from: bundled) || !fm.fileExists(atPath: root.appending(path: ".seeded.json").path)
        else { return }
        // Read again after, and only once every tool here has the app's version beside it, or waiting for the
        // person: a pass that could not write something is done again next time.
        defer {
            let done = ((try? fm.contentsOfDirectory(atPath: bundled.path)) ?? []).allSatisfy { name in
                let tool = root.appending(path: name), new = bundled.appending(path: name)
                return name.contains(".") || !fm.fileExists(atPath: tool.path)
                    || [shipped, waiting].contains { fm.contentsEqual(atPath: tool.appending(path: $0).path, andPath: new.path) }
            }
            if done { try? state(of: root, from: bundled).write(to: stamp, options: .atomic) }
        }
        let record = root.appending(path: ".seeded.json")
        var seeded = (try? Data(contentsOf: record)).flatMap { try? JSONDecoder().decode(Set<String>.self, from: $0) } ?? []
        let layoutFile = root.appending(path: "layout.json")
        let hadLayout = fm.fileExists(atPath: layoutFile.path)
        var arrived: [String] = []
        let names = (try? fm.contentsOfDirectory(atPath: bundled.path)) ?? []
        for name in names where !name.hasPrefix(".") && !seeded.contains(name) {
            let target = root.appending(path: name)
            if !fm.fileExists(atPath: target.path) {
                try? fm.copyItem(at: bundled.appending(path: name), to: target)
                arrived.append(name)
            }
            seeded.insert(name)
        }
        try? JSONEncoder().encode(seeded).write(to: record, options: .atomic)
        for name in names where !name.hasPrefix(".") && !name.contains(".") { update(name, from: bundled, in: root) }
        // A tool shipped after the person's layout was made starts where the shipped
        // layout puts it: off stays off, so an update never fills their edges.
        guard hadLayout, !arrived.isEmpty,
              let shipped = try? JSONDecoder().decode(WebGizmoLayout.self, from: Data(contentsOf: bundled.appending(path: "layout.json"))),
              var mine = try? JSONDecoder().decode(WebGizmoLayout.self, from: Data(contentsOf: layoutFile)) else { return }
        let offNow = arrived.filter { shipped.off.contains($0) && !mine.off.contains($0) }
        guard !offNow.isEmpty else { return }
        mine.off += offNow
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        try? encoder.encode(mine).write(to: layoutFile, options: .atomic)
    }

    /// What the app ships, and what each tool here was last brought to: by each file's path, size and date.
    /// A tool brought back from a backup, or one whose update did not land, makes it another state.
    static func state(of root: URL, from bundled: URL) -> Data {
        let keys: Set<URLResourceKey> = [.contentModificationDateKey, .fileSizeKey]
        var lines: [String] = []
        func add(_ folder: URL) {
            let files = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: Array(keys))
            while let url = files?.nextObject() as? URL {
                let values = try? url.resourceValues(forKeys: keys)
                lines.append("\(url.path) \(values?.fileSize ?? 0) \(values?.contentModificationDate?.timeIntervalSince1970 ?? 0)")
            }
        }
        add(bundled)
        for name in (try? FileManager.default.contentsOfDirectory(atPath: bundled.path)) ?? [] {
            for place in [shipped, waiting] { add(root.appending(path: name).appending(path: place)) }
        }
        return Data(SHA256.hash(data: Data(lines.sorted().joined(separator: "\n").utf8)))
    }

    /// Brings one shipped tool to the version in `bundled`, leaving alone every file the person changed.
    static func update(_ id: String, from bundled: URL, in root: URL, known: Set<String> = everShipped) {
        let fm = FileManager.default
        let folder = root.appending(path: id), base = folder.appending(path: shipped), next = bundled.appending(path: id)
        guard fm.fileExists(atPath: folder.path) else { return }  // deleted, and stays so
        let new = files(next), old = fm.fileExists(atPath: base.path) ? files(base) : nil
        var writes: [(String, Data?)] = [], clash = false, ours = old != nil
        for path in Set(new.keys).union(old.map { Array($0.keys) } ?? []) {
            let mine = try? Data(contentsOf: folder.appending(path: path))
            if mine == new[path] { ours = ours || mine != nil; continue }  // already the new one
            if let old {
                if new[path] == old[path] { continue }  // the app did not change it
                if mine == old[path] { writes.append((path, new[path])) } else { clash = true }
            } else if let mine {
                // Seeded before `.gizmate/shipped` was kept: any version the app ever shipped is untouched.
                if known.contains(gitID(mine)) { ours = true; writes.append((path, new[path])) } else { clash = true }
            } else {
                writes.append((path, new[path]))  // a file the tool did not have yet
            }
        }
        // Nothing in it was ever the app's: the person's own tool under a name the app ships now.
        guard ours else { return }
        let update = folder.appending(path: waiting)
        if clash {
            if files(update) != new { replace(update, with: next) }
            return
        }
        // What the next update is measured from moves on only once the tool itself has.
        guard writes.reduce(true, { put($1.1, at: folder.appending(path: $1.0)) && $0 }) else { return }
        if old != new { replace(base, with: next) }
        try? fm.removeItem(at: update)
    }

    /// Whether a new version of the tool in `folder` waits for the person to choose.
    static func hasUpdate(_ folder: URL) -> Bool { FileManager.default.fileExists(atPath: folder.appending(path: waiting).path) }

    /// Whether the tool in `folder` is, file for file, the one in the app, so its code is known to be ours.
    static func isAsShipped(_ folder: URL, from bundled: URL? = bundled) -> Bool {
        guard let ours = bundled?.appending(path: folder.lastPathComponent),
              let paths = FileManager.default.subpaths(atPath: ours.path), !paths.isEmpty else { return false }
        return paths.allSatisfy { FileManager.default.contentsEqual(atPath: ours.appending(path: $0).path, andPath: folder.appending(path: $0).path) }
    }

    /// Their version stays, and the waiting one becomes what the next update is measured from.
    static func keepMine(_ folder: URL) {
        let base = folder.appending(path: shipped)
        try? FileManager.default.removeItem(at: base)
        try? FileManager.default.moveItem(at: folder.appending(path: waiting), to: base)
    }

    /// The waiting version in place of theirs; every file it replaces is kept in `.gizmate/mine-<date>/`.
    static func takeUpdate(_ folder: URL) {
        let new = files(folder.appending(path: waiting)), old = files(folder.appending(path: shipped))
        guard !new.isEmpty else { return }  // taken or set aside meanwhile: nothing to put in, so nothing removed
        let stamp = DateFormatter()
        stamp.dateFormat = "yyyy-MM-dd-HHmmss"
        let kept = folder.appending(path: ".gizmate/mine-\(stamp.string(from: Date()))")
        for path in Set(new.keys).union(old.keys) {
            let url = folder.appending(path: path)
            if let mine = try? Data(contentsOf: url) { put(mine, at: kept.appending(path: path)) }
            put(new[path], at: url)
        }
        keepMine(folder)
    }

    /// A tool's files by their path in it. Hidden ones, `.gizmate` among them, are not the tool.
    static func files(_ folder: URL) -> [String: Data] {
        var found: [String: Data] = [:]
        for path in FileManager.default.subpaths(atPath: folder.path) ?? []
        where !path.split(separator: "/").contains(where: { $0.hasPrefix(".") }) {
            found[path] = try? Data(contentsOf: folder.appending(path: path))  // nil for a folder, so not kept
        }
        return found
    }

    /// Every version of a shipped file ever committed, as git blob ids (`git hash-object`): how a tool
    /// seeded before `.gizmate/shipped` was kept tells an untouched file from an edited one.
    /// ponytail: frozen at the commit that brought `.gizmate/shipped` in. Every install from then on
    /// keeps its own, so no later version is ever looked up here.
    static let everShipped: Set<String> = {
        guard let url = GizmateResources.bundle.url(forResource: "shipped-gizmo-history", withExtension: "txt"),
              let text = try? String(contentsOf: url, encoding: .utf8) else { return [] }
        return Set(text.split(separator: "\n").map(String.init))
    }()

    static func gitID(_ data: Data) -> String {
        var sha = Insecure.SHA1()
        sha.update(data: Data("blob \(data.count)\0".utf8))
        sha.update(data: data)
        return sha.finalize().map { String(format: "%02x", $0) }.joined()
    }

    /// Writes `data` at `url`, or removes the file when there is none.
    @discardableResult
    private static func put(_ data: Data?, at url: URL) -> Bool {
        guard let data else {
            try? FileManager.default.removeItem(at: url)
            return !FileManager.default.fileExists(atPath: url.path)
        }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        return (try? data.write(to: url, options: .atomic)) != nil
    }

    private static func replace(_ target: URL, with source: URL) {
        try? FileManager.default.removeItem(at: target)
        try? FileManager.default.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? FileManager.default.copyItem(at: source, to: target)
    }
}
