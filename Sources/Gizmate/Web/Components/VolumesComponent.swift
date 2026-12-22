import AppKit
import DiskArbitration

/// `gizmate.volumes`: the disks this Mac has mounted, how full they are, and
/// ejecting one, and what fills one (`DiskScan`). Mounts and ejects arrive as `system.on('volumeMounted')`.
enum VolumesComponent: WebGizmoComponent {
    static let namespace = "volumes"

    static let js = """
        volumes: {
          list: () => post('volumes.list'),
          eject: (path) => post('volumes.eject', { path: String(path) }),
          scan: (path, { onProgress } = {}) => {
            const id = 's' + Math.random().toString(36).slice(2);
            listeners['scan:' + id] = [(e) => { if (typeof onProgress === 'function') onProgress(e) }];
            const run = post('volumes.scan', { id, path: String(path) }).finally(() => { delete listeners['scan:' + id] });
            run.stop = () => post('volumes.stopScan', { id });
            return run;
          },
        },
    """

    static let docs = """
    // Disks
    volumes.list(): Promise<{name, path, total, available, internal, ejectable, image, root}[]>
        // bytes; available is the free space Finder shows; image: a mounted .dmg; root: the startup disk
    volumes.eject(path)                           // unmounts and ejects a disk or disk image; rejects if a file on it is open
    volumes.scan(path, {onProgress?: ({path, size, files}) => void}?): Promise<{name, path, size, files, items, denied} | null> & {stop()}
        // what fills a disk ('/') or a folder, as a tree: items, biggest first, are {name, size, files, items} for a folder and
        // {name, size} for a file; an item's path is its parent's path + '/' + name. size: bytes on the disk, everything inside
        // counted, blocks shared by copies (APFS clones, hard links) once, in the first one read; files: how many. Items under 1 MB or a 20,000th of the whole are not listed, so items can add up to less
        // than size. denied: folders macOS did not let Gizmate read (Full Disk Access). Other disks inside are left out.
        // A whole disk takes from seconds to a few minutes: scan on a press, never on load. stop() resolves it with null.
        // Not run in a preview: resolves null
    """

    static func call(_ call: WebGizmoCall) async throws -> Any? {
        switch call.name {
        case "list":
            return await Task.detached { list() }.value
        case "eject":
            let url = URL(fileURLWithPath: (call.string("path") as NSString).expandingTildeInPath)
            guard list().contains(where: { $0["path"] as? String == url.path }) else {
                throw WebGizmo.Problem("volumes.eject: \(url.path) is not a mounted disk; take paths from volumes.list()")
            }
            guard call.acts("eject \(url.path)") else { return true }
            try await Task.detached { try NSWorkspace.shared.unmountAndEjectDevice(at: url) }.value
            return true
        case "scan":
            let path = URL(fileURLWithPath: (call.string("path") as NSString).expandingTildeInPath).standardizedFileURL.path
            guard call.acts("scan \(path)") else { return NSNull() }
            let id = call.string("id"), scan = try DiskScan(path: path)
            let instance = call.instance
            instance.scans[id] = scan   // closing the page stops it
            let ticker = Task { @MainActor in
                while !Task.isCancelled {
                    instance.emit("scan:\(id)", scan.progress)
                    try? await Task.sleep(for: .milliseconds(150))
                }
            }
            defer { ticker.cancel(); instance.scans[id] = nil }
            return await scan.run() ?? NSNull()
        case "stopScan":
            call.instance.scans[call.string("id")]?.stop()
            return true
        default:
            throw call.unknown()
        }
    }

    nonisolated private static func list() -> [[String: Any]] {
        let keys: [URLResourceKey] = [.volumeLocalizedNameKey, .volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey,
                                      .volumeAvailableCapacityKey, .volumeIsInternalKey, .volumeIsEjectableKey, .volumeIsRootFileSystemKey]
        let session = DASessionCreate(kCFAllocatorDefault)
        return (FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: keys, options: [.skipHiddenVolumes]) ?? []).compactMap { url in
            guard let values = try? url.resourceValues(forKeys: Set(keys)) else { return nil }
            var image = false
            if let session, let disk = DADiskCreateFromVolumePath(kCFAllocatorDefault, session, url as CFURL),
               let description = DADiskCopyDescription(disk) as? [CFString: Any] {
                image = description[kDADiskDescriptionDeviceModelKey] as? String == "Disk Image"
            }
            let available = values.volumeAvailableCapacityForImportantUsage.map(Int.init) ?? values.volumeAvailableCapacity ?? 0
            return ["name": values.volumeLocalizedName ?? url.lastPathComponent, "path": url.path,
                    "total": values.volumeTotalCapacity ?? 0, "available": available,
                    "internal": values.volumeIsInternal ?? false, "ejectable": values.volumeIsEjectable ?? false,
                    "image": image, "root": values.volumeIsRootFileSystem ?? false]
        }
    }
}
