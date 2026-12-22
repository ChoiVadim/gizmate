import AppKit

/// Gizmate's two pictures: the app icon in colour, and the flat mark, one shape
/// in one colour with nothing behind it, as Apple draws its own.
enum BrandMark {
    /// The artwork in full colour, for anywhere the brand should appear as a
    /// picture rather than a tinted glyph, such as alert icons.
    ///
    /// Loaded from resources rather than read back from `NSApp.applicationIconImage`,
    /// because that is the generic system placeholder in `swift run` builds, and
    /// AppKit happily renders the placeholder as a blue folder.
    static let appIcon: NSImage? = {
        guard let url = GizmateResources.bundle.url(forResource: "logo", withExtension: "png") else { return nil }
        return NSImage(contentsOf: url)
    }()

    /// The flat mark as a template: whoever draws it picks the colour, and the
    /// menu bar tints it for a light or a dark bar.
    static func templateImage(height: CGFloat) -> NSImage {
        let scale = height / box.height
        let image = NSImage(size: NSSize(width: box.width * scale, height: height), flipped: true) { _ in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            context.scaleBy(x: scale, y: scale)
            context.translateBy(x: -box.minX, y: -box.minY)
            context.addPath(outline)
            context.fillPath(using: .evenOdd)
            return true
        }
        image.isTemplate = true
        return image
    }

    private static let box = outline.boundingBoxOfPath

    /// The same shape as the site's `site/assets/mark.svg`, y down: a disc with
    /// two ears, and two eyes cut out of it.
    private static let outline: CGPath = {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: 160, y: 124.3))
        path.addCurve(to: CGPoint(x: 199, y: 146), control1: CGPoint(x: 178, y: 114), control2: CGPoint(x: 199, y: 125))
        path.addLine(to: CGPoint(x: 199, y: 172))
        path.addQuadCurve(to: CGPoint(x: 217, y: 190), control: CGPoint(x: 199, y: 190))
        path.addLine(to: CGPoint(x: 295, y: 190))
        path.addQuadCurve(to: CGPoint(x: 313, y: 172), control: CGPoint(x: 313, y: 190))
        path.addLine(to: CGPoint(x: 313, y: 146))
        path.addCurve(to: CGPoint(x: 352, y: 124.3), control1: CGPoint(x: 313, y: 125), control2: CGPoint(x: 334, y: 114))
        let ear = atan2(CGFloat(142.7), 96)
        path.addArc(center: CGPoint(x: 256, y: 267), radius: 172, startAngle: -ear, endAngle: .pi + ear, clockwise: false)
        path.closeSubpath()
        for x in [194, 280] as [CGFloat] {
            path.addRoundedRect(in: CGRect(x: x, y: 252, width: 38, height: 78), cornerWidth: 19, cornerHeight: 19)
        }
        return path
    }()
}
