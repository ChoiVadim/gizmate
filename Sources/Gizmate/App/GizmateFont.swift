import AppKit
import CoreText

/// The Pixelify Sans face used by Gizmate's wordmark. The font ships in the
/// SwiftPM resource bundle, so it has to be registered with CoreText once per
/// process before `NSFont(name:)` can resolve it. SwiftPM flattens Resources, so
/// it is looked up by name alone, without the Fonts folder it has in the repo.
enum GizmateFont {
    private static let didRegisterPixelifySans: Bool = {
        guard let url = GizmateResources.bundle.url(
            forResource: "PixelifySans",
            withExtension: "ttf"
        ) else {
            return false
        }
        return CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
    }()

    static func pixelPrompt(size: CGFloat) -> NSFont {
        _ = didRegisterPixelifySans
        return NSFont(name: "PixelifySans-Regular_SemiBold", size: size)
            ?? NSFont(name: "Pixelify Sans", size: size)
            ?? NSFont.monospacedSystemFont(ofSize: size, weight: .semibold)
    }
}
