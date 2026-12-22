import AppKit
import ApplicationServices
import Foundation

@MainActor
final class FloatingTranslateButtonController {
    private let panel: NSPanel
    /// The text the bar was armed with, as selected. Read by the app when a
    /// gesture that carries no selection of its own (the quick menu, a
    /// shortcut, an edge) runs a built-in: `GizmateApp.gestureSelection`.
    private(set) var selectedText: String
    private let buttonView: FloatingTranslateButtonView
    private var radialMenu: RadialActionMenuController?
    /// Fired whenever the ring closes for any reason (pick, dismiss, toggle).
    /// The quick menu uses it to fade this button away — for the persistent
    /// selection bar it stays nil and the bar lives on.
    var onMenuClosed: (() -> Void)?

    /// The button the selection bar and the quick menu share: pressed, it opens
    /// the ring of gizmos, each press carrying `selectedText`.
    init(screenPoint: NSPoint, selectedText: String) {
        self.selectedText = selectedText

        let buttonSize = AskGizmateFloatingTargetPresentationPolicy.buttonSize
        let shadowPadding = AskGizmateFloatingTargetPresentationPolicy.shadowPadding
        let totalSize = AskGizmateFloatingTargetPresentationPolicy.totalSize
        panel = NSPanel(
            contentRect: NSRect(origin: Self.origin(for: screenPoint), size: NSSize(width: totalSize, height: totalSize)),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )

        panel.level = .gizmateOverlay
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        InvisibilityState.apply(to: panel)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.ignoresMouseEvents = false

        let container = NSView(frame: NSRect(origin: .zero, size: NSSize(width: totalSize, height: totalSize)))
        buttonView = FloatingTranslateButtonView()
        buttonView.frame = NSRect(x: shadowPadding, y: shadowPadding, width: buttonSize, height: buttonSize)
        buttonView.wantsLayer = true
        container.addSubview(buttonView)
        panel.contentView = container

        buttonView.onClick = { [weak self] in
            self?.toggleRadialMenu()
        }
    }

    private static func origin(for screenPoint: NSPoint) -> NSPoint {
        let padding = AskGizmateFloatingTargetPresentationPolicy.shadowPadding
        return NSPoint(x: screenPoint.x + 5 - padding,
                       y: screenPoint.y - AskGizmateFloatingTargetPresentationPolicy.buttonSize - 5 - padding)
    }

    func show() {
        panel.orderFrontRegardless()
        buttonView.enableHoverScaling()
    }

    /// The quick menu's hub from its last use, once it has faded out: moved, not built again.
    private static var hub: FloatingTranslateButtonController?
    private var isParked = false

    /// The hub the quick menu opens its ring from, at `screenPoint`.
    static func quickMenuHub(at screenPoint: NSPoint) -> FloatingTranslateButtonController {
        guard let hub, hub.isParked else {
            let made = FloatingTranslateButtonController(screenPoint: screenPoint, selectedText: "")
            hub = made
            return made
        }
        hub.isParked = false
        hub.panel.setFrameOrigin(origin(for: screenPoint))
        hub.panel.alphaValue = 1
        hub.panel.ignoresMouseEvents = false
        InvisibilityState.apply(to: hub.panel)
        return hub
    }

    private static var warmed = false

    /// Builds, a moment after launch, what the first ring of a session would
    /// otherwise build under the press: the ring itself, which is then the one
    /// every press moves to the pointer.
    static func warmUp() {
        guard !warmed else { return }
        warmed = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            RadialActionMenuController.warm(slots: WebGizmos.shared.ringSlots(warming: true, press: { _, _ in }, dismiss: {}))
        }
    }

    func close() {
        radialMenu?.close()
        radialMenu = nil
        panel.close()
    }

    private func toggleRadialMenu() {
        if let radialMenu {
            radialMenu.close()
            menuDidClose()
            return
        }
        // The armed text by value: the ring dismisses BEFORE it fires the picked
        // gizmo, and for the quick menu that teardown drops the app's only
        // reference to this controller.
        let text = selectedText
        RingDebug.mark("toggleRadialMenu")
        let slots = WebGizmos.shared.ringSlots(
            press: { gizmo, option in WebGizmos.shared.press(gizmo, option: option, armedText: text) },
            dismiss: { [weak self] in self?.menuDidClose() }
        )
        RingDebug.mark("slots built")
        let menu = RadialActionMenuController.ring(
            centeredOn: buttonCenterInScreen(),
            ignoring: panel,
            slots: slots,
            onDismiss: { [weak self] in
                guard let self else { return }
                self.menuDidClose()
            }
        )
        menu.onCenterHoverChange = { [weak self] hovered in
            self?.buttonView.setCloseHovered(hovered)
        }
        radialMenu = menu
        RingDebug.mark("controller built")
        menu.show()
        buttonView.setMenuOpen(true)
    }

    /// Bookkeeping shared by every ring-teardown path (pick, dismiss, toggle).
    private func menuDidClose() {
        radialMenu = nil
        if let onMenuClosed {
            // Transient quick-menu hub: it dies with the ring, so keep the
            // ✕ glyph while everything fades instead of flashing the mark
            // for a beat first.
            onMenuClosed()
        } else {
            buttonView.setMenuOpen(false)
        }
    }

    /// Programmatic ring control for the quick menu, which presents this
    /// button as a transient hub at the cursor instead of a persistent bar.
    func openMenu() {
        guard radialMenu == nil else { return }
        toggleRadialMenu()
    }

    func closeMenu() {
        guard let radialMenu else { return }
        radialMenu.close()
        menuDidClose()
    }

    /// Quick-menu teardown: fade out in lockstep with the ring's own
    /// dissolve — same duration, same curve, one synchronized exit.
    func fadeOutAndClose() {
        // The ring panel occluded this button's tracking area; when it
        // closes, the cursor (parked dead-center) re-enters and the hover
        // scale would balloon the fading button back to full size.
        buttonView.disableHoverScaling()
        panel.ignoresMouseEvents = true
        let panel = self.panel
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.15
            context.timingFunction = CAMediaTimingFunction(name: .easeIn)
            panel.animator().alphaValue = 0
        }, completionHandler: {
            MainActor.assumeIsolated {
                panel.orderOut(nil)
                self.onMenuClosed = nil
                self.buttonView.rest()
                self.isParked = true
            }
        })
    }

    private func buttonCenterInScreen() -> NSPoint {
        let frameInWindow = buttonView.convert(buttonView.bounds, to: nil)
        let screenRect = panel.convertToScreen(frameInWindow)
        return NSPoint(x: screenRect.midX, y: screenRect.midY)
    }
}

final class FirstMouseButton: NSButton {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        CursorTrackingView.attach(.pointingHand, to: self)
    }
}

@MainActor
final class FloatingTranslateButtonView: NSView {
    var onClick: (() -> Void)?

    private let actionButton = FirstMouseButton()
    private var glassView: GlassHostView!
    private var isMenuOpen = false
    private var isCloseHovered = false

    private var hoverTrackingArea: NSTrackingArea?
    private var hoverScalingEnabled = false
    /// The full-size frame the controller laid out; rest/hover scale around it.
    private var fullFrame: NSRect = .zero
    /// Resting scale for the idle floating button; springs up to 1.0 on hover.
    private static let restScale: CGFloat = 0.84

    init() {
        super.init(frame: NSRect(x: 0, y: 0, width: 30, height: 30))
        wantsLayer = true
        buildUI()
        applyModeVisuals()
    }

    required init?(coder: NSCoder) {
        nil
    }

    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {
        guard let layer = self.layer else { return }
        layer.shadowColor = NSColor.black.cgColor
        layer.shadowOpacity = 0.2
        layer.shadowRadius = 4
        layer.shadowOffset = CGSize(width: 0, height: -1)
        layer.shadowPath = CGPath(ellipseIn: bounds, transform: nil)
        layer.masksToBounds = false
    }

    /// Shrinks the idle button and starts tracking hover. Called only for the
    /// persistent floating button; the loading/target variants stay full-size.
    func enableHoverScaling() {
        hoverScalingEnabled = true
        fullFrame = frame
        // Let the glyph image ride the frame: it rescales with the button bounds.
        actionButton.imageScaling = .scaleProportionallyUpOrDown
        applyScale(Self.restScale, animated: false)
        updateTrackingAreas()
    }

    /// Back to how it was built, full size and with its own mark, for the next open.
    func rest() {
        hoverScalingEnabled = false
        isMenuOpen = false
        isCloseHovered = false
        if fullFrame.width > 0 {
            // Through the animator too: the spring that grew it may still be running, and would go on resizing it.
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0
                animator().frame = fullFrame
            }
            frame = fullFrame
        }
        applyModeVisuals()
    }

    /// Teardown freeze: stops hover from resizing the button while it fades.
    func disableHoverScaling() {
        hoverScalingEnabled = false
    }

    // Same rationale as GlassHostView.resizeSubviews: the rapid hover in/out
    // retargeting of `animator().frame` loses autoresizing deltas and the
    // inner glass/glyph shrink cumulatively. Lay the chain out absolutely.
    override func resizeSubviews(withOldSize oldSize: NSSize) {
        glassView.frame = bounds
        let content = glassView.contentView
        actionButton.frame = content.bounds
        // Re-run updateLayer so the shadow ellipse follows the new bounds.
        needsDisplay = true
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let hoverTrackingArea {
            removeTrackingArea(hoverTrackingArea)
            self.hoverTrackingArea = nil
        }
        guard hoverScalingEnabled else { return }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self
        )
        addTrackingArea(area)
        hoverTrackingArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        guard hoverScalingEnabled else { return }
        applyScale(1.0, animated: true)
    }

    override func mouseExited(with event: NSEvent) {
        // The ring panel covering the bar fires a synthetic exit the moment
        // it opens; keep the close button full-size while the ring is up.
        guard hoverScalingEnabled, !isMenuOpen else { return }
        applyScale(Self.restScale, animated: true)
    }

    /// Resizes the whole button via its frame — the only resize an
    /// `NSVisualEffectView` honors. The glyph is an `imageScaling` image, so it
    /// stretches with the animating button bounds: bar and icon scale as one.
    private func applyScale(_ scale: CGFloat, animated: Bool) {
        guard hoverScalingEnabled, fullFrame.width > 0 else { return }

        let targetFrame = NSRect(
            x: fullFrame.midX - fullFrame.width * scale / 2,
            y: fullFrame.midY - fullFrame.height * scale / 2,
            width: fullFrame.width * scale,
            height: fullFrame.height * scale
        )

        guard animated else {
            frame = targetFrame
            return
        }

        // Springy overshoot makes the grow feel lively rather than mechanical.
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.26
            context.timingFunction = CAMediaTimingFunction(controlPoints: 0.34, 1.45, 0.5, 1)
            animator().frame = targetFrame
        }
    }

    private func buildUI() {
        let glass = GlassHostView(
            frame: bounds,
            cornerRadius: bounds.width / 2
        )
        glass.autoresizingMask = [.width, .height]
        addSubview(glass)
        glassView = glass

        actionButton.target = self
        actionButton.action = #selector(buttonTapped)
        actionButton.frame = bounds
        actionButton.autoresizingMask = [.width, .height]
        actionButton.isBordered = false
        actionButton.contentTintColor = .white
        actionButton.font = NSFont.systemFont(ofSize: 17, weight: .semibold)
        actionButton.imageScaling = .scaleNone
        glass.contentView.addSubview(actionButton)
    }

    private func applyModeVisuals() {
        // Render every glyph as an image (not a title/fixed-point symbol) so the
        // hover frame animation can scale it — `imageScaling` stretches it to the
        // animating button bounds.
        actionButton.image = Self.gizmoGlyphImage()
        actionButton.title = ""
        actionButton.imagePosition = .imageOnly
        actionButton.toolTip = "Choose an action"
    }

    /// While the radial menu is open the bar is its close affordance — the
    /// glyph flips to an ✕ so the second click reads as "close", not "act",
    /// and hovering it turns the whole button red (destructive affordance).
    func setMenuOpen(_ open: Bool) {
        isMenuOpen = open
        if open {
            // The click that opened the menu happened on this button, so
            // the cursor starts on the ✕ — red right away. Full size while
            // the ring is up: the quick-menu hub opens with no preceding
            // hover, still at rest scale (a no-op for the hovered bar).
            isCloseHovered = true
            applyScale(1.0, animated: true)
            actionButton.image = Self.closeGlyphImage(hovered: true)
            actionButton.toolTip = "Close"
        } else {
            isCloseHovered = false
            applyScale(Self.restScale, animated: true)
            applyModeVisuals()
        }
    }

    /// Hover over the ring's center, reported by the menu overlay — its
    /// panel occludes this view's own tracking area while the ring is open,
    /// so the bar cannot see these hovers itself.
    func setCloseHovered(_ hovered: Bool) {
        guard isMenuOpen, isCloseHovered != hovered else { return }
        isCloseHovered = hovered
        actionButton.image = Self.closeGlyphImage(hovered: hovered)
    }

    /// Plain white ✕ at rest; a solid red disc with a dark ✕ on hover. The
    /// disc is drawn opaque, so the ✕ is tinted via a palette symbol config —
    /// the sourceAtop trick in `glyphImage(symbolName:)` only works on a
    /// transparent canvas.
    private static func closeGlyphImage(hovered: Bool) -> NSImage {
        guard hovered else { return glyphImage(symbolName: "xmark") }
        let side = AskGizmateFloatingTargetPresentationPolicy.buttonSize
        return NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
            // Translucent so the glass underneath shows through — a solid
            // red disc read too loud.
            NSColor.systemRed.withAlphaComponent(0.55).setFill()
            NSBezierPath(ovalIn: rect).fill()
            let config = NSImage.SymbolConfiguration(pointSize: 14, weight: .bold)
                .applying(.init(paletteColors: [NSColor.black.withAlphaComponent(0.8)]))
            guard let symbol = NSImage(systemSymbolName: "xmark", accessibilityDescription: nil)?
                .withSymbolConfiguration(config) else { return false }
            symbol.draw(in: NSRect(
                x: rect.midX - symbol.size.width / 2,
                y: rect.midY - symbol.size.height / 2,
                width: symbol.size.width,
                height: symbol.size.height
            ))
            return true
        }
    }

    /// The gizmo centered in a button-sized canvas, same baked-in padding
    /// contract as `glyphImage(symbolName:)` so frame animations scale it.
    ///
    /// The flat mark, tinted white here the same way a symbol glyph is.
    private static func gizmoGlyphImage() -> NSImage {
        let mark = BrandMark.templateImage(height: 18)
        let side = AskGizmateFloatingTargetPresentationPolicy.buttonSize
        return NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
            let target = NSRect(
                x: rect.midX - mark.size.width / 2,
                y: rect.midY - mark.size.height / 2,
                width: mark.size.width,
                height: mark.size.height
            )
            mark.draw(in: target)
            NSColor.white.set()
            target.fill(using: .sourceAtop)
            return true
        }
    }

    private static func glyphImage(symbolName: String) -> NSImage {
        let side = AskGizmateFloatingTargetPresentationPolicy.buttonSize
        return NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
            let config = NSImage.SymbolConfiguration(pointSize: 14, weight: .semibold)
            guard let symbol = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil)?
                .withSymbolConfiguration(config) else { return false }
            let target = NSRect(
                x: rect.midX - symbol.size.width / 2,
                y: rect.midY - symbol.size.height / 2,
                width: symbol.size.width,
                height: symbol.size.height
            )
            symbol.draw(in: target)
            // Template symbols draw as black; tint the drawn glyph white.
            NSColor.white.set()
            target.fill(using: .sourceAtop)
            return true
        }
    }

    @objc private func buttonTapped() {
        onClick?()
    }
}

