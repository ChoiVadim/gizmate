import AVFoundation
import Carbon.HIToolbox
import Foundation
import Speech

/// Speech to text on this Mac, free and with no account: the models behind macOS's own dictation (macOS 26).
/// Their languages include Russian and Korean, which `SpeechTranscriber` lacks in part, and macOS downloads
/// each one once. OpenAI's hears any language by itself; these are told one, so it follows the keyboard, as
/// macOS's own dictation does.
@available(macOS 26.0, *)
enum LocalTranscription {
    struct Unavailable: LocalizedError {
        let errorDescription: String?
    }

    /// The first language that can be heard here: the one asked for, or the keyboard's, then the person's own.
    static func locale(_ language: String? = nil) async -> Locale? {
        let keyboard = await keyboardLanguage()
        let wanted = language.map { [$0] } ?? [keyboard].compactMap { $0 } + Locale.preferredLanguages
        for one in candidates(wanted, preferred: Locale.preferredLanguages) {
            if let found = await DictationTranscriber.supportedLocale(equivalentTo: Locale(identifier: one)) { return found }
        }
        return nil
    }

    /// A keyboard says "en" and the person's own list says which English, so theirs goes first.
    static func candidates(_ wanted: [String], preferred: [String]) -> [String] {
        func code(_ id: String) -> String? { Locale(identifier: id).language.languageCode?.identifier }
        return wanted.flatMap { one in (one.contains("-") ? [] : preferred.filter { code($0) == code(one) }) + [one] }
    }

    @MainActor private static func keyboardLanguage() -> String? {
        guard let source = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue(),
              let raw = TISGetInputSourceProperty(source, kTISPropertyInputSourceLanguages) else { return nil }
        return (Unmanaged<CFArray>.fromOpaque(raw).takeUnretainedValue() as? [String])?.first
    }

    /// "Russian", for what Gizmate says about it.
    static func name(_ locale: Locale) -> String {
        locale.language.languageCode.flatMap { Locale(identifier: "en").localizedString(forLanguageCode: $0.identifier) } ?? locale.identifier
    }

    /// `downloading` is called only when macOS has to fetch the language first.
    static func transcriber(_ locale: Locale, downloading: () async -> Void = {}) async throws -> DictationTranscriber {
        let transcriber = DictationTranscriber(locale: locale, contentHints: [], transcriptionOptions: [.punctuation],
                                               reportingOptions: [], attributeOptions: [])
        if let request = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) {
            await downloading()
            try await request.downloadAndInstall()
        }
        return transcriber
    }

    /// A whole audio file. The phrases come with their times.
    static func transcribe(_ file: URL, language: String?) async throws -> [(start: Double, end: Double, text: String)] {
        guard let locale = await locale(language) else {
            throw Unavailable(errorDescription: "this Mac cannot hear \(language ?? "this language") by itself")
        }
        let transcriber = try await transcriber(locale)
        let analyzer = SpeechAnalyzer(modules: [transcriber])
        async let heard = transcriber.results.reduce(into: [(start: Double, end: Double, text: String)]()) {
            let text = String($1.text.characters).trimmingCharacters(in: .whitespacesAndNewlines)
            if !text.isEmpty { $0.append(($1.range.start.seconds, $1.range.end.seconds, text)) }
        }
        do {
            _ = try await analyzer.analyzeSequence(from: AVAudioFile(forReading: file))
            try await analyzer.finalizeAndFinishThroughEndOfInput()
        } catch {
            await analyzer.cancelAndFinishNow()
            throw error
        }
        return try await heard
    }
}

/// One dictation heard on this Mac: sound in, words out, most of them when it finishes.
protocol LocalSpeechSession: AnyObject, Sendable {
    var onPhrase: (@MainActor (String) -> Void)? { get set }
    var onFailed: (@MainActor (String) -> Void)? { get set }
    func start()
    func append(_ buffer: AVAudioPCMBuffer)
    /// What was said last is still being heard when the person stops, so this returns once it has come out.
    func finish() async
    func cancel()
}

/// A downloaded model, which hears the whole recording at once. The file opens while the person is still talking.
final class ModelTranscriptionSession: LocalSpeechSession, @unchecked Sendable {
    var onPhrase: (@MainActor (String) -> Void)?
    var onFailed: (@MainActor (String) -> Void)?

    static let sound = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 16_000, channels: 1, interleaved: false)!
    private let engine: Task<SpeechEngine, Error>
    private let converter = PCM16Downsampler(target: sound)
    private let lock = NSLock()
    private var samples: [Float] = []

    init(_ model: SpeechModel) {
        let file = model.url
        engine = Task.detached(priority: .userInitiated) { try SpeechEngine(file) }
    }

    func start() {}

    func append(_ buffer: AVAudioPCMBuffer) {
        guard let converted = try? converter.convert(buffer), let channel = converted.floatChannelData?[0] else { return }
        lock.withLock { samples.append(contentsOf: UnsafeBufferPointer(start: channel, count: Int(converted.frameLength))) }
    }

    func finish() async {
        do {
            let heard = try await engine.value.transcribe(lock.withLock { samples })
            for piece in heard { await onPhrase?(piece.text) }
        } catch {
            await onFailed?(error.localizedDescription)
        }
    }

    func cancel() {
        Task { [engine] in try? await engine.value.cancel() }
    }
}

/// macOS's own models. Asking for them at every pause
/// (`finalize(through:)`, tried 2026-12-22) costs the full stops and capitals between sentences.
@available(macOS 26.0, *)
final class LocalTranscriptionSession: LocalSpeechSession, @unchecked Sendable {
    var onPhrase: (@MainActor (String) -> Void)?
    var onFailed: (@MainActor (String) -> Void)?

    private let analyzer: SpeechAnalyzer
    private let converter: PCM16Downsampler
    private let input: AsyncStream<AnalyzerInput>.Continuation
    private var results: Task<Void, Never>?
    private let transcriber: DictationTranscriber
    private let sound: AsyncStream<AnalyzerInput>

    init(_ transcriber: DictationTranscriber) async throws {
        guard let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber]) else {
            throw LocalTranscription.Unavailable(errorDescription: "The speech model is not ready yet. Try again in a moment.")
        }
        self.transcriber = transcriber
        analyzer = SpeechAnalyzer(modules: [transcriber])
        converter = PCM16Downsampler(target: format)
        (sound, input) = AsyncStream.makeStream()
    }

    func start() {
        results = Task { [weak self, transcriber, analyzer, sound] in
            do {
                try await analyzer.start(inputSequence: sound)
                for try await result in transcriber.results {
                    await self?.onPhrase?(String(result.text.characters))
                }
            } catch {
                guard !Task.isCancelled else { return }
                await self?.onFailed?(error.localizedDescription)
            }
        }
    }

    /// The microphone's own buffers, from its one callback queue.
    func append(_ buffer: AVAudioPCMBuffer) {
        guard let converted = try? converter.convert(buffer) else { return }
        input.yield(AnalyzerInput(buffer: converted))
    }

    func finish() async {
        input.finish()
        try? await analyzer.finalizeAndFinishThroughEndOfInput()
        await results?.value
    }

    func cancel() {
        results?.cancel()
        input.finish()
        Task { [analyzer] in await analyzer.cancelAndFinishNow() }
    }
}
