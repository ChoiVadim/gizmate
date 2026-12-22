import Foundation
import XCTest

/// Text is set in macOS's own sizes (DESIGN.md §3), never a point and a half between two of them: a dozen such
/// sizes had grown across the settings pages and the sign-in windows, each too close to its neighbour to notice.
/// Symbols are drawn to fit their place and take any size. The chat reads long answers at 14.
final class TypeScaleTests: XCTestCase {
    private static let scale: Set<Double> = [10, 11, 12, 13, 15, 17, 22, 26]
    private static let chat: Set<String> = ["AgentChatView.swift", "AskPrompt.swift"]

    func testEveryTextIsOnTheScale() throws {
        let sources = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "Sources/Gizmate")
        let size = try NSRegularExpression(pattern: #"(?:\.system\(size: *|ystemFont\(ofSize: *)([0-9.]+)"#)
        let files = try FileManager.default.subpathsOfDirectory(atPath: sources.path).filter { $0.hasSuffix(".swift") }
        XCTAssertGreaterThan(files.count, 50)
        var off: [String] = []
        for file in files {
            let source = try String(contentsOf: sources.appending(path: file), encoding: .utf8)
            for match in size.matches(in: source, range: NSRange(source.startIndex..., in: source)) {
                let found = Range(match.range, in: source)!, points = Double(source[Range(match.range(at: 1), in: source)!])!
                if Self.scale.contains(points) || points == 14 && Self.chat.contains((file as NSString).lastPathComponent) { continue }
                // What the font is for: the nearest view before it.
                let before = source[..<found.lowerBound].suffix(400)
                let image = before.range(of: "Image(", options: .backwards)?.lowerBound, text = before.range(of: "Text(", options: .backwards)?.lowerBound
                if let image, text.map({ $0 < image }) ?? true { continue }
                off.append("\(file):\(source[..<found.lowerBound].filter { $0 == "\n" }.count + 1) \(points)")
            }
        }
        XCTAssertEqual(off, [], "Not a macOS text size. Use \(Self.scale.sorted().map { Int($0) }).")
    }
}
