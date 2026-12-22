import AppKit
import SwiftUI

/// One position in the ring diagram: the disc, its label bubble, the ✕ that
/// empties it, and the press that either opens the picker or carries the disc
/// off to another slot.
struct RingDisc: View {
    struct Face {
        let label: String
        let icon: RingIconKind
        /// Set for a folder: how many gizmos it fans out.
        var folderCount: Int?

        init(label: String, icon: RingIconKind, folderCount: Int? = nil) {
            self.label = label
            self.icon = icon
            self.folderCount = folderCount
        }

        init(_ gizmo: WebGizmo) { self.init(label: gizmo.name, icon: gizmo.icon) }
    }

    /// Caps a long name so one wordy button can't blow out the diagram's width.
    static let bubbleMaxWidth: CGFloat = 132
    /// One line of 12pt text plus the bubble's padding.
    static let bubbleHeight: CGFloat = 28

    /// nil is an empty slot.
    let face: Face?
    let diameter: CGFloat
    let placement: RadialMenuLabelPlacement
    var showsLabel = true
    let action: () -> Void
    /// nil: no ✕ (a fan button belongs to its folder's settings).
    var clearAction: (() -> Void)?
    var onHover: (Bool) -> Void = { _ in }
    /// Non-nil for a disc that may be carried elsewhere. Reports how far the
    /// press has travelled, in screen points.
    var onDragChanged: ((CGSize) -> Void)?
    var onDragEnded: (() -> Void)?
    var isDragging = false
    var isDropTarget = false

    @State private var hovering = false
    /// The press travelled far enough to be a drag, so letting go drops the
    /// disc instead of opening the picker.
    @State private var carrying = false

    var body: some View {
        ZStack(alignment: .topTrailing) {
            disc
            if let clearAction, face != nil, hovering, !isDragging {
                Button(action: clearAction) {
                    Image(systemName: "xmark")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(FlowTheme.ink)
                        .frame(width: 20, height: 20)
                        .background(Circle().fill(Color.black.opacity(0.86)))
                        .overlay(Circle().stroke(FlowTheme.hairline, lineWidth: 1))
                        .frame(width: 28, height: 28)
                        .contentShape(Circle())
                }
                .plainButton()
                .offset(x: 8, y: -8)
                .zIndex(2)
                .help("Remove from the ring")
                .accessibilityLabel("Remove \(face?.label ?? "") from Ring")
                .transition(.opacity)
            }
        }
        // Keeps the slot centered while the hover region covers the ✕'s overhang.
        .padding(8)
        .contentShape(Rectangle())
        .onHover {
            hovering = $0
            onHover($0)
        }
        .animation(.easeOut(duration: 0.12), value: hovering)
    }

    private var disc: some View {
        discBody
            .frame(width: diameter, height: diameter)
            .overlay {
                if isDropTarget {
                    Circle().strokeBorder(FlowTheme.accent, lineWidth: 2).padding(-4)
                }
            }
            .scaleEffect(isDragging ? 1.06 : 1)
            .shadow(color: .black.opacity(isDragging ? 0.35 : 0), radius: 10, y: 4)
            .contentShape(Circle())
            .overlay(alignment: bubbleAlignment) {
                if showsLabel, !isDragging, let face {
                    bubble(face.label).offset(x: bubbleOffset.x, y: bubbleOffset.y)
                }
            }
            .cursor(.pointingHand)
            .gesture(press)
            .help(face == nil ? "Add a tool" : (face?.folderCount == nil ? face?.label ?? "" : "Folder settings"))
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel(face.map { Text($0.label) } ?? Text("Empty Ring slot"))
            .accessibilityAction { action() }
    }

    /// One gesture does both jobs: a `Button` and a drag gesture fight over the
    /// same mouse-down, so the press decides. Barely moved is a click.
    private var press: some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .global)
            .onChanged { value in
                guard let onDragChanged else { return }
                if !carrying {
                    guard hypot(value.translation.width, value.translation.height) > 4 else { return }
                    carrying = true
                }
                onDragChanged(value.translation)
            }
            .onEnded { _ in
                guard carrying else { return action() }
                carrying = false
                onDragEnded?()
            }
    }

    @ViewBuilder
    private var discBody: some View {
        if let face {
            ZStack {
                Circle().fill(Color.white.opacity(hovering ? 0.16 : 0.10))
                Circle().strokeBorder(FlowTheme.hairline, lineWidth: 1)
                Image(nsImage: face.icon.image(pointSize: 19))
                    .renderingMode(face.icon.isTemplate ? .template : .original)
                    .foregroundStyle(FlowTheme.ink)
                // A second ring around the disc says "more behind this one".
                if face.folderCount != nil {
                    Circle().strokeBorder(FlowTheme.hairline, lineWidth: 1).padding(-5)
                }
            }
            .overlay(alignment: .bottomTrailing) {
                if let count = face.folderCount {
                    Text("\(count)")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(FlowTheme.ink)
                        .frame(width: 16, height: 16)
                        .background(Circle().fill(Color.black.opacity(0.86)))
                        .overlay(Circle().stroke(FlowTheme.hairline, lineWidth: 1))
                        .offset(x: 3, y: 3)
                }
            }
        } else {
            ZStack {
                Circle()
                    .strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                    .foregroundStyle(hovering ? FlowTheme.inkSecondary : FlowTheme.hairline)
                Image(systemName: "plus")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(hovering ? FlowTheme.inkSecondary : FlowTheme.inkTertiary)
            }
        }
    }

    private func bubble(_ label: String) -> some View {
        Text(label)
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(FlowTheme.ink)
            .lineLimit(1)
            .padding(.vertical, 5)
            .padding(.horizontal, 10)
            .background(Capsule().fill(FlowTheme.raised))
            // As wide as its name, up to the room beside the disc: an overlay is offered only the disc's own width.
            .fixedSize()
            .frame(maxWidth: Self.bubbleMaxWidth)
    }

    /// Align the bubble's far edge to the disc's same-side edge, then push it
    /// one diameter plus the gap outward: no measuring needed.
    private var bubbleAlignment: Alignment {
        switch placement {
        case .right: .leading
        case .left: .trailing
        case .top: .bottom
        case .bottom: .top
        case .topRight: .bottomLeading
        case .topLeft: .bottomTrailing
        case .bottomRight: .topLeading
        case .bottomLeft: .topTrailing
        }
    }

    private var bubbleOffset: CGPoint {
        let step = diameter + RadialMenuLayoutPolicy.bubbleGap
        let inset = (diameter / 2 + RadialMenuLayoutPolicy.bubbleGap) * (0.5).squareRoot()
        let diagonal = diameter / 2 + inset
        switch placement {
        case .right: return CGPoint(x: step, y: 0)
        case .left: return CGPoint(x: -step, y: 0)
        case .top: return CGPoint(x: 0, y: -step)
        case .bottom: return CGPoint(x: 0, y: step)
        case .topRight: return CGPoint(x: diagonal, y: -diagonal)
        case .topLeft: return CGPoint(x: -diagonal, y: -diagonal)
        case .bottomRight: return CGPoint(x: diagonal, y: diagonal)
        case .bottomLeft: return CGPoint(x: -diagonal, y: diagonal)
        }
    }
}

/// A gizmo as one fixed-size tile: the ring's picker and the Edges figure.
struct GizmoTile: View {
    let gizmo: WebGizmo
    var selected = false

    static let height: CGFloat = 76

    var body: some View {
        VStack(spacing: 6) {
            Image(nsImage: gizmo.icon.image(pointSize: 19))
                .renderingMode(gizmo.icon.isTemplate ? .template : .original)
                .foregroundStyle(FlowTheme.ink)
            Text(gizmo.name)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(FlowTheme.inkSecondary)
                .lineLimit(2)
                .multilineTextAlignment(.center)
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 6)
        // Fixed, not a minimum: a two-line name must not make a taller tile.
        .frame(maxWidth: .infinity, minHeight: Self.height, maxHeight: Self.height)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(selected ? FlowTheme.accentSoft : FlowTheme.subtleFill))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(selected ? FlowTheme.accent : Color.clear, lineWidth: 1))
        .contentShape(Rectangle())
        .help(gizmo.name)
    }
}

// MARK: - Panels

/// What goes in one ring slot: any ring gizmo in ~/Gizmos, a new folder, or nothing.
struct RingPickerPanel: View {
    let current: WebGizmoLayout.RingEntry
    let gizmos: [WebGizmo]
    /// Named somewhere on the ring already: left out, so the grid offers only what is not there yet.
    let onRing: Set<String>
    /// A place in a folder's fan takes a gizmo, never another folder.
    var allowsFolder = true
    let onClose: () -> Void
    let onPick: (WebGizmoLayout.RingEntry) -> Void
    @State private var query = ""

    private var currentGizmo: WebGizmo? {
        guard case .gizmo(let id) = current else { return nil }
        return gizmos.first { $0.id == id }
    }

    /// The slot's own gizmo stays, so the person sees what is there now.
    private var shown: [WebGizmo] {
        let words = query.trimmingCharacters(in: .whitespaces)
        return gizmos.filter { gizmo in
            (gizmo.id == currentGizmo?.id || !onRing.contains(gizmo.id))
                && (words.isEmpty || [gizmo.name, gizmo.id, gizmo.summary].contains { $0.localizedCaseInsensitiveContains(words) })
        }
    }

    var body: some View {
        PanelOverlay(title: "Choose a Tool",
                     subtitle: currentGizmo.map { "Now: \($0.name)" } ?? "Ask your agent on Home for one that isn't here.",
                     width: 560, onClose: onClose) {
            let gizmos = shown
            SearchField(text: $query, takesFocus: true)
                .padding(.horizontal, 20)
            ScrollView {
                if gizmos.isEmpty {
                    Text(query.isEmpty ? "Every tool is on the ring already." : "No tool matches “\(query)”.")
                        .font(.system(size: 13))
                        .foregroundStyle(FlowTheme.inkSecondary)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 40)
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 96, maximum: 124), spacing: 10)], spacing: 10) {
                    ForEach(gizmos, id: \.id) { gizmo in
                        Button { onPick(.gizmo(gizmo.id)) } label: {
                            GizmoTile(gizmo: gizmo, selected: gizmo.id == currentGizmo?.id)
                        }
                        .plainButton()
                        .help(gizmo.summary)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
            }
            .frame(height: 320)
        } footer: {
            if allowsFolder {
                SecondaryButton(title: "New Folder") { onPick(.folder(name: "Folder", icon: "folder", items: [])) }
            }
            if current != .empty {
                SecondaryButton(title: "Empty Slot") { onPick(.empty) }
            }
            if let gizmo = currentGizmo {
                SecondaryButton(title: "Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([gizmo.folder]) }
            }
            Spacer()
            SecondaryButton(title: "Cancel", action: onClose)
        }
    }
}

/// A folder's name, icon and what it fans out, in order. "Everything else"
/// is `"*"`: every ring gizmo the layout does not name, where a new one lands.
struct RingFolderPanel: View {
    let gizmos: [WebGizmo]
    let onRemove: () -> Void
    let onClose: () -> Void
    let onSave: (WebGizmoLayout.RingEntry) -> Void
    @State private var name: String
    @State private var icon: String
    @State private var items: [String]

    private static let icons = ["folder", "ellipsis.circle", "camera", "star", "bolt", "wand.and.stars",
                                "doc.text", "globe", "paintbrush", "bubble.left", "hammer", "square.grid.2x2"]

    init(name: String, icon: String, items: [String], gizmos: [WebGizmo],
         onRemove: @escaping () -> Void, onClose: @escaping () -> Void,
         onSave: @escaping (WebGizmoLayout.RingEntry) -> Void) {
        self.gizmos = gizmos
        self.onRemove = onRemove
        self.onClose = onClose
        self.onSave = onSave
        _name = State(initialValue: name)
        _icon = State(initialValue: icon)
        _items = State(initialValue: items)
    }

    private func save() {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        onSave(.folder(name: trimmed.isEmpty ? "Folder" : trimmed, icon: icon, items: items))
    }

    var body: some View {
        PanelOverlay(title: "Folder", subtitle: "Point at it in the ring to fan out what's inside.", width: 460, onClose: onClose) {
            VStack(alignment: .leading, spacing: 14) {
                TextField("Name", text: $name, onCommit: save)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 13))
                HStack(spacing: 6) {
                    ForEach(Self.icons, id: \.self) { symbol in
                        Button { icon = symbol } label: {
                            Image(systemName: symbol)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(icon == symbol ? Color.white : FlowTheme.inkSecondary)
                                .frame(width: 28, height: 28)
                                .background(Circle().fill(icon == symbol ? FlowTheme.selected : Color.clear))
                                .contentShape(Circle())
                        }
                        .plainButton()
                        .accessibilityLabel(symbol)
                    }
                }
                VStack(spacing: 0) {
                    ForEach(Array(items.enumerated()), id: \.element) { index, id in
                        if index > 0 { Divider().background(FlowTheme.hairline) }
                        row(index, id)
                    }
                    if items.isEmpty {
                        Text("Empty. A folder with nothing in it leaves its slot blank.")
                            .font(.system(size: 13))
                            .foregroundStyle(FlowTheme.inkSecondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 8)
                    }
                }
                addMenu
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 16)
        } footer: {
            SecondaryButton(title: "Remove Folder", destructive: true, action: onRemove)
            Spacer()
            Button("Done", action: save).buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
        }
    }

    private func row(_ index: Int, _ id: String) -> some View {
        HStack(spacing: 10) {
            if id == "*" {
                Image(systemName: "sparkles").foregroundStyle(FlowTheme.inkSecondary).frame(width: 18)
                Text("Everything else").font(.system(size: 13)).foregroundStyle(FlowTheme.ink)
            } else if let gizmo = gizmos.first(where: { $0.id == id }) {
                Image(nsImage: gizmo.icon.image(pointSize: 13))
                    .renderingMode(gizmo.icon.isTemplate ? .template : .original)
                    .foregroundStyle(FlowTheme.inkSecondary)
                    .frame(width: 18)
                Text(gizmo.name).font(.system(size: 13)).foregroundStyle(FlowTheme.ink)
            } else {
                Image(systemName: "exclamationmark.triangle").foregroundStyle(FlowTheme.inkTertiary).frame(width: 18)
                Text("\(id) (not loaded)").font(.system(size: 13)).foregroundStyle(FlowTheme.inkTertiary)
            }
            Spacer()
            RowIconButton(symbol: "chevron.up", help: "Move up") { items.swapAt(index, index - 1) }.disabled(index == 0)
            RowIconButton(symbol: "chevron.down", help: "Move down") { items.swapAt(index, index + 1) }.disabled(index == items.count - 1)
            RowIconButton(symbol: "xmark", help: "Take out") { items.remove(at: index) }
        }
        .padding(.vertical, 4)
    }

    private var addMenu: some View {
        Menu("Add Tool") {
            if !items.contains("*") {
                Button("Everything else") { items.append("*") }
                Divider()
            }
            ForEach(gizmos.filter { !items.contains($0.id) }, id: \.id) { gizmo in
                Button(gizmo.name) { items.append(gizmo.id) }
            }
        }
        .fixedSize()
        .plainTint()
    }
}
