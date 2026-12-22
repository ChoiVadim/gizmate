import AppKit
import Foundation

/// How a tool's icon is drawn: on the ring, a dock's tab and the settings.
enum RingIconKind: Equatable {
    case symbol(String)
    /// A picture a gizmo package ships as its icon (a brand's logo as SVG),
    /// drawn in its own colours rather than tinted: an Instagram tab that is
    /// the Instagram mark, asked for on 2026-09-23.
    case file(URL)

    /// Whether the glyph takes the tint of where it sits. Only a package's
    /// own picture keeps its colours.
    var isTemplate: Bool {
        if case .file = self { return false }
        return true
    }

}

extension RingIconKind {
    /// The glyph at the ring's button size, or at `pointSize` for the settings diagram.
    func image(pointSize: CGFloat = 20, weight: NSFont.Weight = .semibold) -> NSImage {
        switch self {
        case .symbol(let name):
            return NSImage(systemSymbolName: name, accessibilityDescription: nil)?
                .withSymbolConfiguration(
                    NSImage.SymbolConfiguration(pointSize: pointSize, weight: weight)
                ) ?? NSImage()
        case .file(let url):
            let image = NSImage(contentsOf: url) ?? NSImage()
            image.size = NSSize(width: pointSize, height: pointSize)
            return image
        }
    }
}
