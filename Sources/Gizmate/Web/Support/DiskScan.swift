import Darwin
import Foundation

/// `volumes.scan`: every folder under a path with what it takes on the disk, walked by a few threads at once
/// because a home folder is millions of files. Sizes are blocks on the disk, so a sparse file or one still in
/// iCloud counts for what it really takes. Blocks that several files share count once, in whichever is read
/// first: hard links, and APFS clones (Chrome leaves thousands of clones of itself, 5 TB on a 1 TB disk).
final class DiskScan: @unchecked Sendable {
    private final class Folder {
        let name: String
        var bytes = 0, count = 0
        var folders: [Folder] = []
        var files: [(name: String, bytes: Int)] = []
        init(_ name: String) { self.name = name }
    }

    /// The root's own doors to other volumes and to itself: following one counts the disk twice.
    private static let skipped: Set<String> = ["/System/Volumes", "/.vol", "/.nofollow", "/.resolve"]

    private let root: String
    private let floor: Int
    private let devices: Set<dev_t>
    private let top: Folder
    // All below are under `lock`.
    private let lock = NSCondition()
    private var waiting: [(path: String, folder: Folder)]
    private var working = 0
    private var stopped = false
    private var bytes = 0, count = 0, denied = 0
    private var current: String
    private let sharedLock = NSLock()
    private var shared: Set<Shared> = []   // under `sharedLock`

    /// Blocks more than one file has: a hard-linked file, or a family of clones.
    private struct Shared: Hashable { let device: dev_t, id: UInt64, clone: Bool }

    /// floor: a file smaller than this is counted in its folder but not listed.
    init(path: String, floor: Int = 1_000_000) throws {
        var info = stat()
        guard lstat(path, &info) == 0, info.st_mode & S_IFMT == S_IFDIR else {
            throw WebGizmo.Problem("volumes.scan: \(path) is not a folder")
        }
        var devices: Set<dev_t> = [info.st_dev]
        // The startup disk is two volumes seen as one: the sealed system, and the person's data.
        if path == "/", lstat("/System/Volumes/Data", &info) == 0 { devices.insert(info.st_dev) }
        self.root = path
        self.floor = floor
        self.devices = devices
        top = Folder(path)
        waiting = [(path, top)]
        current = path
    }

    func stop() {
        lock.lock(); stopped = true; lock.broadcast(); lock.unlock()
    }

    var progress: [String: Any] {
        lock.lock(); defer { lock.unlock() }
        return ["path": current, "size": bytes, "files": count]
    }

    /// The tree, or nil when stopped. Items under a 20,000th of the whole are left out, which keeps a full disk's
    /// tree small enough for a page; a folder's size still counts them.
    func run() async -> [String: Any]? {
        await withCheckedContinuation { done in
            DispatchQueue.global(qos: .userInitiated).async {
                DispatchQueue.concurrentPerform(iterations: 8) { _ in self.work() }
                guard !self.stopped else { return done.resume(returning: nil) }
                Self.total(self.top)
                var tree = Self.tree(self.top, least: max(self.floor, self.top.bytes / 20_000))
                tree["path"] = self.root
                tree["denied"] = self.denied
                done.resume(returning: tree)
            }
        }
    }

    private func work() {
        let buffer = UnsafeMutableRawBufferPointer.allocate(byteCount: 256 * 1024, alignment: 8)
        defer { buffer.deallocate() }
        while true {
            lock.lock()
            while waiting.isEmpty, working > 0, !stopped { lock.wait() }
            guard !stopped, let next = waiting.popLast() else { lock.broadcast(); lock.unlock(); return }
            working += 1
            current = next.path
            lock.unlock()

            let (found, failed) = read(next.path, into: next.folder, buffer)

            lock.lock()
            working -= 1
            waiting += found
            bytes += next.folder.bytes
            count += next.folder.count
            if failed { denied += 1 }
            lock.broadcast()
            lock.unlock()
        }
    }

    /// What `getattrlistbulk` is asked for, in the order it packs the answers.
    private static let wanted = attrlist(
        bitmapcount: UInt16(ATTR_BIT_MAP_COUNT), reserved: 0,
        commonattr: ATTR_CMN_RETURNED_ATTRS | attrgroup_t(ATTR_CMN_NAME) | attrgroup_t(ATTR_CMN_OBJTYPE) | attrgroup_t(ATTR_CMN_FLAGS) | attrgroup_t(ATTR_CMN_FILEID),
        volattr: 0, dirattr: 0, fileattr: attrgroup_t(ATTR_FILE_LINKCOUNT) | attrgroup_t(ATTR_FILE_ALLOCSIZE),
        forkattr: attrgroup_t(ATTR_CMNEXT_CLONEID) | attrgroup_t(ATTR_CMNEXT_CLONE_REFCNT))

    /// One folder's own files into `folder`, and the folders in it still to read. Read in bulk, many files a call.
    private func read(_ path: String, into folder: Folder, _ buffer: UnsafeMutableRawBufferPointer) -> (found: [(path: String, folder: Folder)], failed: Bool) {
        let descriptor = open(path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
        guard descriptor >= 0 else { return ([], errno == EPERM || errno == EACCES) }
        defer { close(descriptor) }
        var info = stat()
        // Another disk mounted here is not this one's.
        guard fstat(descriptor, &info) == 0, devices.contains(info.st_dev), let base = buffer.baseAddress else { return ([], false) }
        let prefix = path == "/" ? "/" : path + "/"
        var found: [(path: String, folder: Folder)] = [], sharing: [(name: String, bytes: Int, key: Shared)] = []
        func add(_ name: String, _ size: Int) {
            folder.bytes += size
            if size >= floor { folder.files.append((name, size)) }
        }
        var wanted = Self.wanted
        let options = UInt64(FSOPT_PACK_INVAL_ATTRS | FSOPT_ATTR_CMN_EXTENDED)
        while true {
            let read = getattrlistbulk(descriptor, &wanted, base, buffer.count, options)
            guard read > 0 else {
                if read < 0, errno == EINTR { continue }
                break
            }
            var entry = base
            for _ in 0..<read {
                // length 0, returned set 4, name reference 24, type 32, flags 36, file id 40, links 48, allocated 52, clone id 60, clones 68
                func value<T>(_ offset: Int, _ type: T.Type) -> T { entry.loadUnaligned(fromByteOffset: offset, as: type) }
                let name = String(cString: (entry + 24 + Int(value(24, Int32.self))).assumingMemoryBound(to: CChar.self))
                let kind = value(32, UInt32.self), flags = value(36, UInt32.self), id = value(40, UInt64.self)
                if kind == VDIR.rawValue {
                    let child = prefix + name
                    // Listing a folder that is only in iCloud would download it.
                    if !Self.skipped.contains(child), flags & UInt32(SF_DATALESS) == 0 {
                        let next = Folder(name)
                        folder.folders.append(next)
                        found.append((child, next))
                    }
                } else {
                    folder.count += 1
                    let size = Int(value(52, Int64.self))
                    if value(48, UInt32.self) > 1 {
                        sharing.append((name, size, Shared(device: info.st_dev, id: id, clone: false)))
                    } else if value(68, UInt32.self) > 1 {
                        sharing.append((name, size, Shared(device: info.st_dev, id: value(60, UInt64.self), clone: true)))
                    } else {
                        add(name, size)
                    }
                }
                entry += Int(value(0, UInt32.self))
            }
        }
        if !sharing.isEmpty {
            sharedLock.lock()
            let first = sharing.filter { shared.insert($0.key).inserted }
            sharedLock.unlock()
            for file in first { add(file.name, file.bytes) }
        }
        return (found, false)
    }

    private static func total(_ folder: Folder) {
        for child in folder.folders {
            total(child)
            folder.bytes += child.bytes
            folder.count += child.count
        }
    }

    private static func tree(_ folder: Folder, least: Int) -> [String: Any] {
        let folders = folder.folders.filter { $0.bytes >= least }.map { tree($0, least: least) }
        let files = folder.files.filter { $0.bytes >= least }.map { ["name": $0.name, "size": $0.bytes] as [String: Any] }
        let items = (folders + files).sorted { ($0["size"] as? Int ?? 0) > ($1["size"] as? Int ?? 0) }
        return ["name": folder.name, "size": folder.bytes, "files": folder.count, "items": items]
    }
}
