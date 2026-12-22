import AVFoundation
import XCTest
@testable import Gizmate

final class LocalTranscriptionTests: XCTestCase {
    func testTheKeyboardsLanguageTakesThePersonsOwnRegion() throws {
        guard #available(macOS 26.0, *) else { throw XCTSkip("macOS 26") }
        XCTAssertEqual(LocalTranscription.candidates(["en", "ko-KR"], preferred: ["ru-KR", "en-GB"]), ["en-GB", "en", "ko-KR"])
        XCTAssertEqual(LocalTranscription.candidates(["ru"], preferred: ["en-US"]), ["ru"])
    }

    /// The Mac's own voice read back by the Mac's own ears: a file whole, and a dictation fed a buffer at a time.
    func testItHearsWhatTheMacSays() async throws {
        guard #available(macOS 26.0, *) else { throw XCTSkip("macOS 26") }
        let file = FileManager.default.temporaryDirectory.appending(path: "gizmate-\(UUID().uuidString).aiff")
        defer { try? FileManager.default.removeItem(at: file) }
        let say = Process()
        say.executableURL = URL(filePath: "/usr/bin/say")
        say.arguments = ["-v", "Samantha", "-o", file.path, "We have a meeting tomorrow morning."]
        try say.run()
        say.waitUntilExit()
        let locale = await LocalTranscription.locale("en")
        guard say.terminationStatus == 0, let locale else { throw XCTSkip("no voice or no English here") }

        let whole = try await LocalTranscription.transcribe(file, language: "en")
        XCTAssertTrue(whole.map(\.text).joined(separator: " ").lowercased().contains("meeting tomorrow"), "\(whole)")

        let session = try await LocalTranscriptionSession(LocalTranscription.transcriber(locale))
        var heard = ""
        session.onPhrase = { heard += $0 }
        session.onFailed = { XCTFail($0) }
        session.start()
        let sound = try AVAudioFile(forReading: file)
        while sound.framePosition < sound.length {
            let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: sound.processingFormat, frameCapacity: 2400))
            try sound.read(into: buffer, frameCount: 2400)
            session.append(buffer)
        }
        await session.finish()
        XCTAssertTrue(heard.lowercased().contains("meeting tomorrow"), heard)
    }
}
