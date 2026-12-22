import AVFoundation
import XCTest
@testable import Gizmate

final class LocalTranscriptionTests: XCTestCase {
    func testTheKeyboardsLanguageTakesThePersonsOwnRegion() throws {
        guard #available(macOS 26.0, *) else { throw XCTSkip("macOS 26") }
        XCTAssertEqual(LocalTranscription.candidates(["en", "ko-KR"], preferred: ["ru-KR", "en-GB"]), ["en-GB", "en", "ko-KR"])
        XCTAssertEqual(LocalTranscription.candidates(["ru"], preferred: ["en-US"]), ["ru"])
    }

    func testThePickIsUsedWhileItCanAnswer() {
        let whisper = SpeechSource.model(SpeechModel.all[0])
        XCTAssertEqual(SpeechSource.choose(pick: whisper.id) { _ in true }, whisper)
        XCTAssertEqual(SpeechSource.choose(pick: whisper.id) { $0 == .mac }, .mac, "a deleted model gives way")
        XCTAssertEqual(SpeechSource.choose(pick: nil) { _ in true }, .openAI)
        XCTAssertEqual(SpeechSource.choose(pick: nil) { $0 != .openAI && $0 != .mac }, whisper)
        XCTAssertNil(SpeechSource.choose(pick: "openai") { _ in false })
        XCTAssertEqual(Set(SpeechSource.all.map(\.id)).count, SpeechSource.all.count)
    }

    /// Whisper makes words up over these, so they never reach a model.
    func testSilenceAndHissAreNotAVoice() {
        XCTAssertFalse(SpeechEngine.hasVoice([]))
        XCTAssertFalse(SpeechEngine.hasVoice([Float](repeating: 0, count: 48_000)))
        XCTAssertFalse(SpeechEngine.hasVoice((0..<48_000).map { _ in .random(in: -0.002...0.002) }))
        let word = (0..<4_800).map { 0.02 * sin(Float($0) * 0.08) }
        XCTAssertTrue(SpeechEngine.hasVoice([Float](repeating: 0, count: 40_000) + word))
    }

    /// Every model that is on this Mac hears a file and a dictation: put them in `SpeechModel.folder` to run it.
    func testDownloadedModelsHearWhatTheMacSays() async throws {
        let installed = SpeechModel.all.filter(\.isInstalled)
        guard !installed.isEmpty else { throw XCTSkip("no speech model downloaded") }
        let file = FileManager.default.temporaryDirectory.appending(path: "gizmate-\(UUID().uuidString).aiff")
        defer { try? FileManager.default.removeItem(at: file) }
        let say = Process()
        say.executableURL = URL(filePath: "/usr/bin/say")
        say.arguments = ["-v", "Samantha", "-o", file.path, "We have a meeting tomorrow morning."]
        try say.run()
        say.waitUntilExit()
        for model in installed {
            XCTAssertEqual(try SpeechModels.hash(model.url), model.sha256, model.id)
            let session = ModelTranscriptionSession(model)
            var heard = ""
            session.onPhrase = { heard += $0 }
            session.onFailed = { XCTFail("\(model.id): \($0)") }
            let sound = try AVAudioFile(forReading: file)
            while sound.framePosition < sound.length {
                let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: sound.processingFormat, frameCapacity: 2400))
                try sound.read(into: buffer, frameCount: 2400)
                session.append(buffer)
            }
            await session.finish()
            XCTAssertTrue(heard.lowercased().contains("meeting tomorrow"), "\(model.id): \(heard)")
        }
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

    /// The real download from Hugging Face, counted and checked: `LIVE=1 .claude/mini-test.sh LocalTranscriptionTests`.
    @MainActor func testAModelDownloadsAndIsUsed() async throws {
        guard ProcessInfo.processInfo.environment["GIZMATE_LIVE_CLI"] != nil else { throw XCTSkip("live") }
        let model = try XCTUnwrap(SpeechModel.all.first { $0.id == "gigaam" })
        guard !model.isInstalled else { throw XCTSkip("already here") }
        let pick = UserDefaults.standard.string(forKey: SpeechSource.pickKey)
        defer { UserDefaults.standard.set(pick, forKey: SpeechSource.pickKey) }
        SpeechModels.shared.use(.model(model))
        var parts: Set<Int> = []
        while let part = SpeechModels.shared.progress[model.id] {
            parts.insert(Int(part * 10))
            try await Task.sleep(for: .milliseconds(50))
        }
        XCTAssertNil(SpeechModels.shared.problems[model.id])
        XCTAssertGreaterThan(parts.count, 3, "the page shows how far it is")
        XCTAssertEqual(SpeechSource.current, .model(model))
        SpeechModels.shared.delete(model)
        XCTAssertNotEqual(SpeechSource.current, .model(model))
    }
}
