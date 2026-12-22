import CryptoKit
import Foundation

/// A speech model a person can download: a file on Hugging Face, pinned to a revision and checked by its hash.
struct SpeechModel: Identifiable, Equatable {
    let id, name, about, repository, revision, file, sha256: String
    let bytes: Int64

    var page: URL { URL(string: "https://huggingface.co/\(repository)")! }
    var download: URL { URL(string: "https://huggingface.co/\(repository)/resolve/\(revision)/\(file)")! }
    var url: URL { Self.folder.appending(path: file) }
    var isInstalled: Bool { FileManager.default.fileExists(atPath: url.path) }

    static var folder: URL { GizmatePaths.root.appending(path: "SpeechModels", directoryHint: .isDirectory) }

    /// A short list, each here for something it is best at: measured on FLEURS recordings on an M4 (2026-12-22) and
    /// in the engine's own catalog. More are at huggingface.co/handy-computer.
    static let all: [SpeechModel] = [
        .init(id: "whisper-turbo", name: "Whisper Turbo", about: "Nearly 100 languages, found by itself",
              repository: "handy-computer/whisper-large-v3-turbo-gguf", revision: "18ada752005f5fddef499256f9a458d0b37a203a",
              file: "whisper-large-v3-turbo-Q4_K_M.gguf", sha256: "c6e172d0074f0fa9440b88247854b50643cd4bb58b8515c797bbed16d858c7df", bytes: 536_069_696),
        .init(id: "whisper-large", name: "Whisper Large", about: "Nearly 100 languages, more exact than Turbo and slower",
              repository: "handy-computer/whisper-large-v3-gguf", revision: "e3e29bee6389c7da4a141406f07bb80ddac5337c",
              file: "whisper-large-v3-Q5_K_M.gguf", sha256: "6053d0fd69a0fd48b8fea5ea7a52b9e0cde389343566fa30e453a1b2b258dc38", bytes: 1_161_143_008),
        .init(id: "parakeet", name: "Parakeet Ultra", about: "Very fast, 25 European languages, found by itself",
              repository: "handy-computer/parakeet-ultra-gguf", revision: "39eeb55181f0d354fd934f06e92fd8d5037fed8e",
              file: "parakeet-ultra-Q4_K_M.gguf", sha256: "c69b7a5f9071a7afd8a1818ef7ae542c386c4b01ed0cac380c19a99947646bf9", bytes: 486_280_096),
        .init(id: "gigaam", name: "GigaAM", about: "The best at Russian, and knows English",
              repository: "handy-computer/gigaam-v4-e2e-rnnt-gguf", revision: "442d9ac7b0e71f6db48ad8021600a51bf48509c8",
              file: "gigaam-v4-e2e-rnnt-Q8_0.gguf", sha256: "debd6179b9948beba5c60c0944285e577f732610dd50dee1233884e4b46e3e29", bytes: 255_076_352),
        .init(id: "cohere", name: "Cohere Transcribe", about: "The best at Korean, 14 languages, found by itself",
              repository: "handy-computer/cohere-transcribe-2.0-nano-gguf", revision: "e964315c3683c5c767418452ccce0819f455ac11",
              file: "cohere-transcribe-2.0-nano-Q8_0.gguf", sha256: "2afb16bce03e75f2c25aefc3dbc0eaba8734a98a6ddb3bba50147d6b6fcbcd89", bytes: 527_797_280),
    ]
}

/// Who turns speech into text, for Dictate and `gizmate.transcribe`.
enum SpeechSource: Equatable {
    /// macOS 26's own models.
    case mac
    case model(SpeechModel)
    /// The person's OpenAI key.
    case openAI

    static let all: [SpeechSource] = [.mac] + SpeechModel.all.map(SpeechSource.model) + [.openAI]

    var id: String {
        switch self {
        case .mac: "mac"
        case .model(let model): model.id
        case .openAI: "openai"
        }
    }

    var isReady: Bool {
        switch self {
        case .mac: DictationController.macOSHears
        case .model(let model): model.isInstalled
        case .openAI: KeychainStore.apiKey(for: .openAI)?.isEmpty == false
        }
    }

    /// The person's pick, while it can answer. Until they pick: their OpenAI key, this Mac, then anything downloaded.
    static func choose(pick: String?, ready: (SpeechSource) -> Bool) -> SpeechSource? {
        let order = all.filter { $0.id == pick } + [.openAI, .mac] + SpeechModel.all.map(SpeechSource.model)
        return order.first(where: ready)
    }

    static let pickKey = "speechModel"
    static var current: SpeechSource? { choose(pick: UserDefaults.standard.string(forKey: pickKey), ready: \.isReady) }
}

/// The downloads, for the Models page and settings.json.
@MainActor
final class SpeechModels: ObservableObject {
    static let shared = SpeechModels()

    /// How far each download is, 0 to 1.
    @Published private(set) var progress: [String: Double] = [:]
    @Published private(set) var problems: [String: String] = [:]
    private var tasks: [String: Task<Void, Never>] = [:]

    /// Chosen once it can answer: a model that is not here yet is downloaded first.
    func use(_ source: SpeechSource) {
        if case .model(let model) = source, !model.isInstalled { return download(model) }
        UserDefaults.standard.set(source.id, forKey: SpeechSource.pickKey)
        objectWillChange.send()
    }

    func cancel(_ model: SpeechModel) { tasks[model.id]?.cancel() }

    func delete(_ model: SpeechModel) {
        try? FileManager.default.removeItem(at: model.url)
        objectWillChange.send()
    }

    private func download(_ model: SpeechModel) {
        guard tasks[model.id] == nil else { return }
        problems[model.id] = nil
        progress[model.id] = 0
        tasks[model.id] = Task {
            do {
                try await Self.fetch(model) { [weak self] part in
                    Task { @MainActor in if self?.progress[model.id] != nil { self?.progress[model.id] = part } }
                }
                use(.model(model))
            } catch {
                if !Task.isCancelled { problems[model.id] = error.localizedDescription }
            }
            progress[model.id] = nil
            tasks[model.id] = nil
        }
    }

    // ponytail: an interrupted download starts over; keep URLSession's resume data if people complain.
    private nonisolated static func fetch(_ model: SpeechModel, progress: @escaping @Sendable (Double) -> Void) async throws {
        let watcher = Watcher(progress)
        let (file, response) = try await URLSession.shared.download(from: model.download, delegate: watcher)
        defer { try? FileManager.default.removeItem(at: file) }
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            throw SpeechEngine.Problem(errorDescription: "Hugging Face did not send the model. Try again later.")
        }
        guard try hash(file) == model.sha256 else {
            throw SpeechEngine.Problem(errorDescription: "The download came broken. Try again.")
        }
        try Task.checkCancellation()
        try FileManager.default.createDirectory(at: SpeechModel.folder, withIntermediateDirectories: true)
        try? FileManager.default.removeItem(at: model.url)
        try FileManager.default.moveItem(at: file, to: model.url)
    }

    nonisolated static func hash(_ file: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: file)
        defer { try? handle.close() }
        var sha = SHA256()
        while let data = try handle.read(upToCount: 4 << 20), !data.isEmpty { sha.update(data: data) }
        return sha.finalize().map { String(format: "%02x", $0) }.joined()
    }

    /// The async download reports nothing by itself, so its task's own progress is watched.
    private final class Watcher: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
        private let report: @Sendable (Double) -> Void
        private var observation: NSKeyValueObservation?
        private var last = 0.0
        init(_ report: @escaping @Sendable (Double) -> Void) { self.report = report }
        func urlSession(_ session: URLSession, didCreateTask task: URLSessionTask) {
            observation = task.progress.observe(\.fractionCompleted) { [weak self] progress, _ in
                guard let self, progress.fractionCompleted - self.last >= 0.01 else { return }
                self.last = progress.fractionCompleted
                self.report(self.last)
            }
        }
    }
}
