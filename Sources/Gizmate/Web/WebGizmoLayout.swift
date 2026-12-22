import Foundation

/// `~/Gizmos/layout.json`: the person's arrangement. Ring slots in order
/// (`null` leaves a gap, an object is a folder, `"*"` in a folder is every
/// ring gizmo the layout does not name), each edge's tabs in order, and `off`:
/// gizmos taken off the ring and the edges without being deleted. A gizmo it
/// does not name goes where its own `place` says. Written by the Ring and
/// Edges pages and by the person's agent alike.
struct WebGizmoLayout: Codable, Equatable {
    enum RingEntry: Codable, Equatable {
        case empty
        case gizmo(String)
        case folder(name: String, icon: String, items: [String])

        /// The gizmos this slot names, `"*"` included.
        var ids: [String] {
            switch self {
            case .empty: []
            case .gizmo(let id): [id]
            case .folder(_, _, let items): items
            }
        }

        /// This slot with `ids` taken out of it: a gizmo lives in one place on the ring.
        func without(_ ids: [String]) -> RingEntry {
            switch self {
            case .gizmo(let id) where ids.contains(id): .empty
            case .folder(let name, let icon, let items): .folder(name: name, icon: icon, items: items.filter { !ids.contains($0) })
            default: self
            }
        }

        private struct Folder: Codable { let folder: String; let icon: String?; let items: [String] }

        init(from decoder: Decoder) throws {
            let container = try decoder.singleValueContainer()
            if container.decodeNil() { self = .empty }
            else if let id = try? container.decode(String.self) { self = .gizmo(id) }
            else {
                let folder = try container.decode(Folder.self)
                self = .folder(name: folder.folder, icon: folder.icon ?? "folder", items: folder.items)
            }
        }

        func encode(to encoder: Encoder) throws {
            var container = encoder.singleValueContainer()
            switch self {
            case .empty: try container.encodeNil()
            case .gizmo(let id): try container.encode(id)
            case .folder(let name, let icon, let items): try container.encode(Folder(folder: name, icon: icon, items: items))
            }
        }
    }

    var ring: [RingEntry] = []
    var left: [String] = []
    var right: [String] = []
    var top: [String] = []
    var off: [String] = []
    /// Where each desktop window stands, by gizmo id (`"todo"`) or gizmo id and window name (`"pets/rex"`).
    var desktop: [String: DesktopSpot] = [:]

    /// A desktop window's frame, in points from the top-left of the main display, and whether the
    /// person keeps it over every window instead of on the desktop.
    struct DesktopSpot: Codable, Equatable {
        var x: Double, y: Double, width: Double, height: Double
        var onTop: Bool?
    }

    private enum CodingKeys: String, CodingKey { case ring, left, right, top, off, desktop }

    init() {}

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        ring = try container.decodeIfPresent([RingEntry].self, forKey: .ring) ?? []
        left = try container.decodeIfPresent([String].self, forKey: .left) ?? []
        right = try container.decodeIfPresent([String].self, forKey: .right) ?? []
        top = try container.decodeIfPresent([String].self, forKey: .top) ?? []
        off = try container.decodeIfPresent([String].self, forKey: .off) ?? []
        desktop = try container.decodeIfPresent([String: DesktopSpot].self, forKey: .desktop) ?? [:]
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(ring, forKey: .ring)
        try container.encode(left, forKey: .left)
        try container.encode(right, forKey: .right)
        try container.encode(top, forKey: .top)
        if !off.isEmpty { try container.encode(off, forKey: .off) }
        if !desktop.isEmpty { try container.encode(desktop, forKey: .desktop) }
    }

    func ids(on edge: DockEdge) -> [String] {
        switch edge { case .left: left; case .right: right; case .top: top }
    }

    mutating func setIDs(_ ids: [String], on edge: DockEdge) {
        switch edge { case .left: left = ids; case .right: right = ids; case .top: top = ids }
    }

    func names(_ id: String, onAnEdgeOtherThan edge: DockEdge) -> Bool {
        DockEdge.allCases.contains { $0 != edge && ids(on: $0).contains(id) }
    }

    /// Whether some edge's dock names the gizmo.
    func namesOnAnEdge(_ id: String) -> Bool {
        DockEdge.allCases.contains { ids(on: $0).contains(id) }
    }

    /// Every id the ring names, in a slot or a folder.
    var ringIDs: Set<String> { Set(ring.flatMap(\.ids)) }

    /// Where a ring button can be: a slot, or a position in the fan of the
    /// folder in a slot, counted as the fan is drawn (`"*"` expanded).
    enum RingSpot: Equatable {
        case slot(Int)
        case fan(Int, Int)
    }

    /// A ring button carried from one spot and let go over another. It lands
    /// where it is dropped: on a slot it takes the slot and the occupant takes
    /// its old place (a gizmo dropped on a folder goes into it instead); in a
    /// fan it ends at that position. Nothing leaves the ring, so `off` stays.
    /// `unnamed` is what `"*"` stands for now, in order.
    mutating func moveOnRing(from: RingSpot, to: RingSpot, unnamed: [String], slotCount: Int) {
        var slots = (0..<slotCount).map { $0 < ring.count ? ring[$0] : .empty }
        func drawn(_ slot: Int) -> [String] { slots[slot].ids.flatMap { $0 == "*" ? unnamed : [$0] } }
        func insert(_ id: String, into slot: Int, at position: Int) {
            guard case .folder(let name, let icon, var items) = slots[slot] else { return }
            items.removeAll { $0 == id }
            var shown = 0
            var index = items.count
            for (i, each) in items.enumerated() {
                if shown >= position { index = i; break }
                shown += each == "*" ? unnamed.filter { $0 != id }.count : 1
            }
            items.insert(id, at: index)
            slots[slot] = .folder(name: name, icon: icon, items: items)
        }

        let carried: RingEntry
        switch from {
        case .slot(let i):
            carried = slots[i]
            slots[i] = .empty
        case .fan(let folder, let position):
            guard let id = drawn(folder)[safe: position] else { return }
            carried = .gizmo(id)
            slots[folder] = slots[folder].without([id])
        }
        switch to {
        case .slot(let j):
            let occupant = slots[j]
            if case .gizmo(let id) = carried, case .folder = occupant {
                insert(id, into: j, at: .max)
            } else {
                slots[j] = carried
                switch from {
                case .slot(let i): slots[i] = occupant
                case .fan(let folder, let position):
                    if case .gizmo(let id) = occupant { insert(id, into: folder, at: position) }
                }
            }
        case .fan(let folder, let position):
            // One level of folders: a folder never goes into a fan.
            guard case .gizmo(let id) = carried else { return }
            insert(id, into: folder, at: position)
        }
        ring = slots
    }

    /// The Tools page's switch. Off takes a gizmo off the ring and every edge
    /// and puts it in `off`; on takes it out of `off`, and its own `place`
    /// brings it back (`"*"` on the ring, the end of its edge, the background).
    mutating func setOn(_ id: String, _ on: Bool, slotCount: Int) {
        guard !on else { return off.removeAll { $0 == id } }
        ring = (0..<slotCount).map { $0 < ring.count ? ring[$0] : .empty }.map { $0.without([id]) }
        for edge in DockEdge.allCases { setIDs(ids(on: edge).filter { $0 != id }, on: edge) }
        if !off.contains(id) { off.append(id) }
    }

    /// Puts a gizmo last in the folder in ring slot `slot`: out of any other
    /// place on the ring, and out of `off`.
    mutating func addToFolder(_ id: String, at slot: Int, slotCount: Int) {
        var slots = (0..<slotCount).map { $0 < ring.count ? ring[$0] : .empty }.map { $0.without([id]) }
        guard case .folder(let name, let icon, let items) = slots[slot] else { return }
        slots[slot] = .folder(name: name, icon: icon, items: items + [id])
        ring = slots
        off.removeAll { $0 == id }
    }

    /// Puts `entry` in ring slot `index`. A gizmo it names leaves any other
    /// slot, and one no slot names any more is taken off: otherwise
    /// `"*"` (or a free slot) brings it straight back and the change looks
    /// like it did nothing.
    mutating func setRing(_ entry: RingEntry, at index: Int, slotCount: Int) {
        let before = ringIDs
        var slots = (0..<slotCount).map { $0 < ring.count ? ring[$0] : .empty }.map { $0.without(entry.ids) }
        slots[index] = entry
        ring = slots
        let after = ringIDs
        off.removeAll(where: after.contains)
        off += before.subtracting(after).subtracting(["*"]).subtracting(off).sorted()
    }
}
