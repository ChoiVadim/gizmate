import AppKit
import WebKit

/// The web view every gizmo page runs in, with the two things a page cannot
/// do from inside WebKit: drag a real file (or text, or a picture) out to
/// Finder and other apps, and learn the paths of files dropped on it.
final class WebGizmoView: WKWebView {
    /// What the next drag carries, armed by the page on mousedown
    /// (`data-drag-files`, `data-drag-text`, `data-drag-image`).
    var armedDrag: (files: [URL], text: String?, image: URL?)?
    /// A drop of files from outside: paths, where, and whether ⌥ was held.
    var onDrop: ((_ paths: [String], _ point: NSPoint, _ optionHeld: Bool) -> Void)?
    var onDragHover: ((_ point: NSPoint?) -> Void)?
    private var downPoint: NSPoint?
    /// A panel that has not taken the keyboard yet still answers its first press, not the second.
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    /// For `gizmate.dragWindow()`: moving a window needs the mouse-down that started it.
    private(set) var lastMouseDown: NSEvent?
    /// Gizmate's own items at the top of the page's right-click menu (a desktop window's Keep on Top).
    var menuItems: (() -> [NSMenuItem])?
    /// The radius of the window corner the page sits in. The kit draws the shapes at the
    /// page's edge from it (`--window-radius`), so their corners are concentric with the window's.
    var windowRadius = WebGizmoPanel.cornerRadius {
        didSet {
            guard windowRadius != oldValue else { return }
            evaluateJavaScript("document.documentElement.style.setProperty('--window-radius', '\(windowRadius)px')")
        }
    }

    override func willOpenMenu(_ menu: NSMenu, with event: NSEvent) {
        super.willOpenMenu(menu, with: event)
        // A gizmo is a tool, not a web page: Inspect Element is a developer's (Safari's Develop menu
        // still reaches the page). Reload stays, with an icon like Gizmate's own items.
        for item in menu.items {
            switch item.identifier?.rawValue {
            case "WKMenuItemIdentifierInspectElement": menu.removeItem(item)
            case "WKMenuItemIdentifierReload": item.image = NSImage(systemSymbolName: "arrow.clockwise", accessibilityDescription: nil)
            default: break
            }
        }
        while menu.items.first?.isSeparatorItem == true { menu.removeItem(at: 0) }
        while menu.items.last?.isSeparatorItem == true { menu.removeItem(at: menu.items.count - 1) }
        guard let items = menuItems?(), !items.isEmpty else { return }
        if menu.items.isEmpty { return items.forEach(menu.addItem) }
        menu.insertItem(.separator(), at: 0)
        items.reversed().forEach { menu.insertItem($0, at: 0) }
    }

    override func mouseDown(with event: NSEvent) {
        downPoint = event.locationInWindow
        lastMouseDown = event
        armedDrag = nil
        super.mouseDown(with: event)
    }

    override func mouseUp(with event: NSEvent) {
        downPoint = nil
        armedDrag = nil
        super.mouseUp(with: event)
    }

    override func mouseDragged(with event: NSEvent) {
        guard let armed = armedDrag, let start = downPoint,
              hypot(event.locationInWindow.x - start.x, event.locationInWindow.y - start.y) > 3 else {
            return super.mouseDragged(with: event)
        }
        armedDrag = nil
        let at = convert(event.locationInWindow, from: nil)
        var items: [NSDraggingItem] = armed.files.enumerated().map { index, url in
            let item = NSDraggingItem(pasteboardWriter: url as NSURL)
            let icon = NSWorkspace.shared.icon(forFile: url.path)
            item.setDraggingFrame(NSRect(x: at.x - 24 + CGFloat(index * 6), y: at.y - 24 - CGFloat(index * 6), width: 48, height: 48), contents: icon)
            return item
        }
        if let image = armed.image, let picture = NSImage(contentsOf: image) {
            // The picture's file, shown as the picture: Finder, browsers and chats
            // take a file, and bare image data (what an NSImage writes) only a few
            // editors take, so a picture dragged as one landed nowhere.
            let item = NSDraggingItem(pasteboardWriter: image as NSURL)
            let side: CGFloat = 64, scale = side / max(picture.size.width, picture.size.height, 1)
            item.setDraggingFrame(NSRect(x: at.x - 32, y: at.y - 32, width: picture.size.width * scale, height: picture.size.height * scale), contents: picture)
            items.append(item)
        }
        if let text = armed.text, items.isEmpty {
            let item = NSDraggingItem(pasteboardWriter: text as NSString)
            item.setDraggingFrame(NSRect(x: at.x - 12, y: at.y - 12, width: 24, height: 24),
                                  contents: NSImage(systemSymbolName: "text.alignleft", accessibilityDescription: nil))
            items.append(item)
        }
        guard !items.isEmpty else { return super.mouseDragged(with: event) }
        beginDraggingSession(with: items, event: event, source: self)
    }

    // MARK: - Files dropped in

    private func droppedFiles(_ info: any NSDraggingInfo) -> [URL] {
        // Only files from outside: a drag inside the page (a card reordered) is the page's own.
        guard info.draggingSource as? WebGizmoView !== self else { return [] }
        return info.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
    }

    private func pagePoint(_ info: any NSDraggingInfo) -> NSPoint {
        let local = convert(info.draggingLocation, from: nil)
        return NSPoint(x: local.x, y: bounds.height - local.y)
    }

    override func draggingEntered(_ info: any NSDraggingInfo) -> NSDragOperation {
        guard onDrop != nil, !droppedFiles(info).isEmpty else { return super.draggingEntered(info) }
        onDragHover?(pagePoint(info))
        return .copy
    }

    override func draggingUpdated(_ info: any NSDraggingInfo) -> NSDragOperation {
        guard onDrop != nil, !droppedFiles(info).isEmpty else { return super.draggingUpdated(info) }
        onDragHover?(pagePoint(info))
        return .copy
    }

    override func draggingExited(_ info: (any NSDraggingInfo)?) {
        onDragHover?(nil)
        super.draggingExited(info)
    }

    override func performDragOperation(_ info: any NSDraggingInfo) -> Bool {
        let files = droppedFiles(info)
        guard let onDrop, !files.isEmpty else { return super.performDragOperation(info) }
        onDragHover?(nil)
        onDrop(files.map(\.path), pagePoint(info), NSEvent.modifierFlags.contains(.option))
        return true
    }
}

extension WebGizmoView: NSDraggingSource {
    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        // Never .move: dragging a file out of a gizmo leaves it where it was.
        context == .outsideApplication ? [.copy, .link, .generic] : .copy
    }
}

/// A menu item that runs a closure: the menu keeps the item, the item is its own target.
final class ActionMenuItem: NSMenuItem {
    private let handler: () -> Void

    init(_ title: String, checked: Bool = false, symbol: String? = nil, _ handler: @escaping () -> Void) {
        self.handler = handler
        super.init(title: title, action: #selector(run), keyEquivalent: "")
        target = self
        state = checked ? .on : .off
        if let symbol { image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil) }
    }

    required init(coder: NSCoder) { fatalError("not from a nib") }

    @objc private func run() { handler() }
}

// MARK: - Made ahead

extension WebGizmoView {
    /// A blank page with its WebContent process already running. Starting that process was most of a
    /// ring press's wait, so one is always kept ahead of the next press.
    private static var spare: WebGizmoView?
    private static var making: DispatchWorkItem?
    private static let pool = WKProcessPool()

    /// The pages of each group still open: the group's next page shares its process with any of them.
    private static var mates: [String: [Mate]] = [:]
    private struct Mate { weak var view: WebGizmoView? }

    /// A view for a gizmo's page: the one made ahead, or a new one when it is taken. Pages of one `group`
    /// share a WebContent process: some twenty tools with one each were 350 MB and most of a launch.
    static func fresh(size: NSSize, group: String? = nil) -> WebGizmoView {
        if let group {
            let open = (mates[group] ?? []).filter { $0.view != nil }
            let view = make(size: size, beside: open.first?.view)
            mates[group] = open + [Mate(view: view)]
            return view
        }
        // Only once its blank page is in: a file loaded over one still coming was refused ("Cannot open file"),
        // and the press with it. Not ready yet, it is left for the next.
        // One whose process never came up will not either: another is made in its place.
        if let view = spare, view.url == nil, !view.isLoading { spare = nil; prepareSpare() }
        guard let view = spare, view.url != nil, !view.isLoading else { return make(size: size) }
        spare = nil
        view.setFrameSize(size)
        prepareSpare()
        return view
    }

    /// Makes the next one, once the page that took the last has had the main thread to itself.
    static func prepareSpare(after delay: TimeInterval = 0.15) {
        PerfRun.spares = { spare.map { [$0] } ?? [] }
        making?.cancel()
        let work = DispatchWorkItem {
            // On a turn of its own, so neither holds up the page that was just opened.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { WebGizmoPanel.prepareSpare() }
            guard spare == nil else { return }
            let view = make(size: NSSize(width: 360, height: 280))
            // From a file, as every gizmo is: WebKit gives a page of another kind of origin another process.
            view.loadHTMLString("<!doctype html>", baseURL: URL(fileURLWithPath: "/"))
            spare = view
        }
        making = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private static func make(size: NSSize, beside mate: WebGizmoView? = nil) -> WebGizmoView {
        let config = WKWebViewConfiguration()
        // One pool for every page, whatever its header says about pools no longer mattering: a pool of its
        // own had WebKit read every font the person installed again, on the main thread, for each page.
        config.processPool = pool
        let related = NSSelectorFromString("_setRelatedWebView:") // WebKit SPI; absent means a process each, as before
        if let mate, config.responds(to: related) { config.perform(related, with: mate) }
        // A gizmo is the person's own code, from their own disk: it reads any
        // file (a screenshot, a download) and fetches any site, like their shell.
        config.preferences.setValue(true, forKey: "allowFileAccessFromFileURLs")
        config.setValue(true, forKey: "allowUniversalAccessFromFileURLs")
        config.preferences.setValue(true, forKey: "developerExtrasEnabled")
        // A hidden resident still keeps its timers: a pomodoro on a closed edge.
        config.preferences.inactiveSchedulingPolicy = .none
        // A page without <meta charset> is read as Latin-1, which turns every "—" in a prompt into "â€”".
        let encoding = Selector(("_setDefaultTextEncodingName:"))
        if config.preferences.responds(to: encoding) { config.preferences.perform(encoding, with: "UTF-8") }
        let schemes = WebGizmoSchemes()
        for scheme in WebGizmoSchemes.schemes { config.setURLSchemeHandler(schemes, forURLScheme: scheme) }
        let view = WebGizmoView(frame: NSRect(origin: .zero, size: size), configuration: config)
        view.setValue(false, forKey: "drawsBackground")
        return view
    }
}
