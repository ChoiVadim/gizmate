import AppKit

/// A gizmo is a folder of ordinary web code: `~/Gizmos/<id>/gizmo.json` says
/// where it lives, `index.html` is the tool, and `window.gizmate`
/// (WebGizmoBridge) is the Mac. The shipped tools are folders of the same
/// kind (`Sources/Gizmate/WebGizmos/`), seeded once and then the person's.
struct WebGizmo: Equatable {
    enum Place: String, CaseIterable { case ring, left, right, top, background, desktop }

    /// One choice in the fan around a ring button: `"Week"`, or `{ "label": "Work", "icon": "briefcase" }`.
    struct Option: Codable, Equatable {
        let label: String
        var icon: String?

        init(label: String, icon: String? = nil) { self.label = label; self.icon = icon }

        init(from decoder: Decoder) throws {
            if let label = try? decoder.singleValueContainer().decode(String.self) { self.init(label: label); return }
            let container = try decoder.container(keyedBy: CodingKeys.self)
            self.init(label: try container.decode(String.self, forKey: .label), icon: try container.decodeIfPresent(String.self, forKey: .icon))
        }

        init?(any value: Any) {
            if let label = value as? String { self.init(label: label) }
            else if let object = value as? [String: Any], let label = object["label"] as? String { self.init(label: label, icon: object["icon"] as? String) }
            else { return nil }
        }
    }

    let id: String
    let folder: URL
    let name: String
    /// What it does, in a sentence or two for someone who has never seen it (`"description"`); the Tools page shows it.
    var summary = ""
    let icon: RingIconKind
    /// `"icon": "frontApp"`: the ring button wears the icon of the app the person is in.
    let iconIsFrontApp: Bool
    let places: Set<Place>
    /// A ring press of a gizmo with no edge: false runs the page hidden.
    let window: Bool
    let size: NSSize
    /// A fan of choices around its ring button; the pick is `gizmate.option`.
    let options: [Option]
    /// Bundle IDs the ring button shows in; empty is everywhere.
    let apps: [String]
    /// False: a desktop gizmo with no glass behind it, only what the page draws (a character).
    var glass = true
    /// Web pages the ring button shows on (a host, or host/path with *); empty is everywhere.
    var sites: [String] = []
    /// File types its Finder Quick Action takes (["*"]: any file); empty is none (`FinderActions`).
    var finder: [String] = []
    /// The connections it calls (`"needs": ["treg"]`): switching it on asks for a missing one's key.
    var needs: [String] = []
    /// Whether its code mentions `selection` at all. A press waits for the selection read
    /// (an AX read, then a ⌘C polled for up to half a second) only for a gizmo that can use it.
    var readsSelection = true

    /// Whether `sites` lets the button show on a page at `url` (nil: not a browser, or its address unknown).
    func showsOn(_ url: URL?) -> Bool {
        guard !sites.isEmpty else { return true }
        guard let url, let host = url.host()?.lowercased() else { return false }
        let bare = host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
        return sites.contains { site in
            let pattern = site.lowercased().replacingOccurrences(of: "https://", with: "").replacingOccurrences(of: "http://", with: "")
            guard pattern.contains("/") else { return bare == pattern || bare.hasSuffix("." + pattern) }
            return fnmatch(pattern, bare + url.path(), 0) == 0
        }
    }

    var edge: DockEdge? {
        [Place.left, .right, .top].first(where: places.contains).flatMap { DockEdge(rawValue: $0.rawValue) }
    }
    /// One page loaded for as long as Gizmate runs; a ring press is an event to it.
    var resident: Bool { edge != nil || places.contains(.background) || onDesktop }
    var onDesktop: Bool { places.contains(.desktop) }
    var onRing: Bool { places.contains(.ring) }
    var log: URL { folder.appending(path: ".gizmate/log.txt") }
    var storage: URL { folder.appending(path: ".gizmate/storage.json") }
    var optionsFile: URL { folder.appending(path: ".gizmate/options.json") }

    private struct Manifest: Decodable {
        var name: String
        var description: String?
        var icon: String?
        var place: Places
        var window: Bool?
        var size: [Double]?
        var options: [Option]?
        var apps: [String]?
        var sites: [String]?
        var finder: FinderTypes?
        var glass: Bool?
        var needs: [String]?
    }

    /// `"finder": true` (any file) or `"finder": ["pdf", "heic"]`.
    private struct FinderTypes: Decodable {
        let types: [String]
        init(from decoder: Decoder) throws {
            let value = try decoder.singleValueContainer()
            if let all = try? value.decode(Bool.self) { types = all ? ["*"] : [] } else { types = try value.decode([String].self) }
        }
    }

    /// `"place": "ring"` or `"place": ["ring", "left"]`.
    private struct Places: Decodable {
        let values: [String]
        init(from decoder: Decoder) throws {
            let container = try decoder.singleValueContainer()
            values = try (try? container.decode([String].self)) ?? [container.decode(String.self)]
        }
    }

    static func load(id: String, folder: URL) throws -> WebGizmo {
        guard let data = try? Data(contentsOf: folder.appending(path: "gizmo.json")) else { throw Problem("gizmo.json is missing") }
        let raw: Manifest
        do { raw = try JSONDecoder().decode(Manifest.self, from: data) } catch { throw Problem("gizmo.json: \(error)") }
        var places = Set<Place>()
        for value in raw.place.values {
            guard let place = Place(rawValue: value) else {
                throw Problem("gizmo.json: place takes ring, left, right, top, background, desktop, or a list of them (got \"\(value)\")")
            }
            places.insert(place)
        }
        guard places.intersection([.left, .right, .top]).count <= 1 else { throw Problem("gizmo.json: a gizmo lives on one edge at most") }
        guard !(places.contains(.desktop) && places.intersection([.left, .right, .top]).count > 0) else {
            throw Problem("gizmo.json: a gizmo is on the desktop or on an edge, not both (one page cannot be in two places)")
        }
        guard !places.isEmpty else { throw Problem("gizmo.json: place is empty") }
        guard FileManager.default.fileExists(atPath: folder.appending(path: "index.html").path) else { throw Problem("index.html is missing") }
        let icon: RingIconKind
        if let name = raw.icon, ["svg", "png"].contains((name as NSString).pathExtension.lowercased()),
           FileManager.default.fileExists(atPath: folder.appending(path: name).path) {
            icon = .file(folder.appending(path: name))
        } else if let name = raw.icon, NSImage(systemSymbolName: name, accessibilityDescription: nil) != nil {
            icon = .symbol(name)
        } else {
            icon = .symbol("sparkles")
        }
        let edge = places.contains(.top) ? NSSize(width: DockGeometry.topContentWidth, height: DockGeometry.topDefaultHeight) : DockGeometry.sideContentSize
        let ringOnly = places.isDisjoint(with: [.left, .right, .top, .background, .desktop])
        let defaultSize = ringOnly ? NSSize(width: 360, height: 280) : edge
        let size = raw.size.flatMap { $0.count == 2 ? NSSize(width: max(160, $0[0]), height: max(80, $0[1])) : nil } ?? defaultSize
        // A panel on an edge has the dock's size, whatever `size` asks (the top keeps its height):
        // the preview is drawn at it, so what the agent checks is what the person sees.
        let docked = places.contains(.top) ? NSSize(width: DockGeometry.topContentWidth, height: size.height)
            : !places.isDisjoint(with: [.left, .right]) ? DockGeometry.sideContentSize : size
        var gizmo = WebGizmo(id: id, folder: folder, name: raw.name, icon: icon, iconIsFrontApp: raw.icon == "frontApp",
                             places: places, window: raw.window ?? true, size: docked, options: raw.options ?? [], apps: raw.apps ?? [])
        gizmo.sites = raw.sites ?? []
        gizmo.finder = raw.finder?.types ?? []
        gizmo.glass = raw.glass ?? true
        gizmo.needs = raw.needs ?? []
        // A shipped tool the person changed keeps its own gizmo.json through updates, so one without a description borrows the bundled copy's.
        gizmo.summary = raw.description ?? WebGizmoLibrary.bundled.flatMap { bundled in
            (try? Data(contentsOf: bundled.appending(path: "\(id)/gizmo.json"))).flatMap { try? JSONDecoder().decode(Manifest.self, from: $0).description }
        } ?? ""
        gizmo.readsSelection = mentionsSelection(folder)
        return gizmo
    }

    /// `gizmate.selection()` and a `press` event's `selection` are the only ways a page gets it,
    /// so a folder whose pages and scripts never say "selection" cannot be waiting for one.
    private static func mentionsSelection(_ folder: URL) -> Bool {
        let files = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])
        while let url = files?.nextObject() as? URL {
            if url.lastPathComponent == "node_modules" { files?.skipDescendants(); continue }
            guard ["html", "js", "mjs"].contains(url.pathExtension.lowercased()) else { continue }
            // Bytes, not text: a file that is not UTF-8 must still count.
            if let data = try? Data(contentsOf: url), data.range(of: Data("selection".utf8)) != nil { return true }
        }
        return false
    }

    struct Problem: LocalizedError { let errorDescription: String?; init(_ s: String) { errorDescription = s } }
}
