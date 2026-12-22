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
    /// The glyph at the ring's button size, or at `pointSize` for the settings diagram. The same glyph
    /// is the same image: the ring asks for some fifty each time it opens, and a view handed the
    /// image it already shows has nothing to draw again. A file edited since is read again.
    func image(pointSize: CGFloat = 20, weight: NSFont.Weight = .semibold) -> NSImage {
        var key = "\(pointSize) \(weight.rawValue) "
        switch self {
        case .symbol(let name): key += name
        case .file(let url):
            let changed = (try? FileManager.default.attributesOfItem(atPath: url.path)[.modificationDate] as? Date) ?? .distantPast
            key += "\(url.path) \(changed.timeIntervalSince1970)"
        }
        if let known = Self.images.object(forKey: key as NSString) { return known }
        let made = makeImage(pointSize: pointSize, weight: weight)
        Self.images.setObject(made, forKey: key as NSString)
        return made
    }

    /// Safe from any thread, as NSCache is.
    nonisolated(unsafe) private static let images = NSCache<NSString, NSImage>()

    private func makeImage(pointSize: CGFloat, weight: NSFont.Weight) -> NSImage {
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
