import AppKit
import ApplicationServices
import Foundation

/// Where a ring button's hover bubble sits relative to its circle. Also
/// names the bubble edge (or corner, for diagonals) carrying the tail via
/// `opposite`.
enum RadialMenuLabelPlacement {
    case top
    case left
    case right
    case bottom
    case topLeft
    case topRight
    case bottomLeft
    case bottomRight

    /// The facing edge — a bubble ABOVE the circle points its tail DOWN,
    /// a bubble to the TOP-RIGHT points its tail from its BOTTOM-LEFT corner.
    var opposite: RadialMenuLabelPlacement {
        switch self {
        case .top: return .bottom
        case .bottom: return .top
        case .left: return .right
        case .right: return .left
        case .topLeft: return .bottomRight
        case .topRight: return .bottomLeft
        case .bottomLeft: return .topRight
        case .bottomRight: return .topLeft
        }
    }
}

/// One button on the radial menu that opens around the floating bar:
/// an image (SF Symbol or, for contextual entries, an app icon), a hover
/// label, and the action to run when picked. Labels avoid "translate"
/// wording deliberately — house copy rule.
struct RingItem {
    let label: String
    let image: NSImage
    let handler: () -> Void
    /// When any entry is non-nil, this button is a hover-expandable parent:
    /// hovering (or clicking) it reveals these buttons as a further orbit while
    /// the ring stays, and the parent's own `handler` goes unused.
    var subItems: [RingItem?] = []
    /// A parent that still runs its own `handler` when clicked, instead of only
    /// opening its orbit. Off for a folder or the Summarize button — neither
    /// has anything to do on its own — and on for Note, where clicking means
    /// "file it under the fallback tag, don't make me choose". Hover opens the
    /// orbit either way, so the choices stay one gesture away.
    var firesOnClick: Bool = false

    /// An orbit with nothing in it is not worth opening — the button behaves
    /// like any other and runs its own handler.
    var expandsOnHover: Bool { subItems.contains { $0 != nil } }

    /// The same button with nothing behind it to run.
    var hollow: RingItem {
        RingItem(label: label, image: image, handler: {}, subItems: subItems.map { $0?.hollow }, firesOnClick: firesOnClick)
    }

    /// Whether a ring built for `a` can show `b`: the same buttons, by label, in the same places,
    /// with the same fans behind them. Pictures and handlers are swapped in place.
    static func sameShape(_ a: [RingItem?], _ b: [RingItem?]) -> Bool {
        guard a.count == b.count else { return false }
        return zip(a, b).allSatisfy { a, b in
            guard let a, let b else { return a == nil && b == nil }
            return a.label == b.label && sameShape(a.subItems, b.subItems)
        }
    }

    /// Builds a ring item from an SF Symbol, applying the same fixed
    /// size/weight the ring has always rendered its glyphs at.
    static func symbol(_ name: String, label: String, handler: @escaping () -> Void) -> RingItem {
        let img = NSImage(systemSymbolName: name, accessibilityDescription: label)?
            .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 20, weight: .semibold))
            ?? NSImage()
        return RingItem(label: label, image: img, handler: handler)
    }
}

/// Renders a short word badge ("Today", "Week", "Month") as an `NSImage` for
/// the time-range ring buttons, which otherwise expect an SF Symbol image.
/// Auto-fits the font so the word fills the circle without clipping.
@MainActor
enum RingTextBadge {
    private static let images = NSCache<NSString, NSImage>()

    static func image(_ text: String) -> NSImage {
        if let known = images.object(forKey: text as NSString) { return known }
        let made = draw(text)
        images.setObject(made, forKey: text as NSString)
        return made
    }

    private static func draw(_ text: String) -> NSImage {
        let d = RadialMenuLayoutPolicy.buttonDiameter
        let size = NSSize(width: d, height: d)
        let maxWidth: CGFloat = d - 14
        var fontSize: CGFloat = d * 0.31
        var attrs: [NSAttributedString.Key: Any] = [:]
        var r = CGRect.zero
        repeat {
            attrs = [
                .font: NSFont.systemFont(ofSize: fontSize, weight: .semibold),
                .foregroundColor: NSColor.labelColor
            ]
            r = (text as NSString).boundingRect(with: NSSize(width: 200, height: 40), options: [], attributes: attrs)
            fontSize -= 1
        } while r.width > maxWidth && fontSize > 8
        let img = NSImage(size: size)
        img.lockFocus()
        (text as NSString).draw(
            at: NSPoint(x: (size.width - r.width) / 2, y: (size.height - r.height) / 2),
            withAttributes: attrs
        )
        img.unlockFocus()
        // Template so the button's contentTintColor flips the word black/white
        // to contrast with the glass (same as the SF-symbol buttons).
        img.isTemplate = true
        return img
    }
}

