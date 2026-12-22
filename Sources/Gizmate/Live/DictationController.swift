import AppKit
import Carbon.HIToolbox
import Foundation

/// Plain dictation: mic → speech to text → the words are typed into
/// whatever field holds the caret (⌘V paste, like the rewrite/replace flow).
/// With an OpenAI key its realtime model hears any language and types phrase by
/// phrase. Otherwise a model on this Mac does it free: macOS's own or a
/// downloaded one (`SpeechSource`).
/// A small floating REC pill shows elapsed time; clicking it stops. The
/// user's clipboard is snapshotted once at start and restored after stop.
@MainActor
final class DictationController: NSObject {
    private(set) var isRunning = false

    var onNoModel: (() -> Void)?
    var onMicrophonePermissionDenied: (() -> Void)?

    private var mic: MicrophoneCapture?
    private var session: RealtimeTranscriptionSession?
    private var pill: NSPanel?
    private var indicator: RecordIndicatorView?
    private var elapsedTimer: Timer?
    private var startedAt: Date?
    private var clipboardSnapshot: PasteboardSnapshot?
    private var lastPasteChangeCount: Int?
    /// Set while a `.dictation` gizmo is waiting on its input: phrases are
    /// collected instead of typed, and handed over when the run ends.
    private var collect: ((String?) -> Void)?
    private var heard: [String] = []
    // Cancellation may arrive off the main actor while permission completes.
    // Mark it immediately, before the main-actor cleanup task can run.
    private final class CancellationFlag: @unchecked Sendable {
        private let lock = NSLock()
        private var value = false
        func cancel() { lock.lock(); defer { lock.unlock() }; value = true }
        var isCancelled: Bool { lock.lock(); defer { lock.unlock() }; return value }
    }

    private var generation: UUID?
    private var permissionTask: Task<Void, Never>?
    private var recordingCleanup: (@MainActor () -> Void)?
    /// Waits for the words still being heard when the person stops.
    var drain: (@MainActor () async -> Void)?
    private var isDraining = false

    typealias RecordingStarter = @MainActor (
        String?, @escaping @MainActor (String) -> Void, @escaping @MainActor () -> Void
    ) -> (@MainActor () -> Void)

    private let requestAuthorization: @MainActor () async -> Bool
    private let recordingStarter: RecordingStarter?
    private let hearsHere: () -> Bool

    /// Whether this macOS has speech models of its own to offer.
    nonisolated static var macOSHears: Bool { if #available(macOS 26.0, *) { true } else { false } }

    init(requestAuthorization: @escaping @MainActor () async -> Bool = { await MicrophoneCapture.requestAuthorization() },
         recordingStarter: RecordingStarter? = nil, hearsHere: @escaping () -> Bool = { ![nil, .openAI].contains(SpeechSource.current) }) {
        self.hearsHere = hearsHere
        self.requestAuthorization = requestAuthorization
        self.recordingStarter = recordingStarter
        super.init()
    }

    func toggle(apiKey: String?) {
        if generation != nil { stop() } else { start(apiKey: apiKey) }
    }

    /// Collects phrases until the user stops. Cancellation also covers a pending
    /// permission prompt, and belongs only to this invocation's generation.
    func dictate(apiKey: String?) async -> String? {
        guard !Task.isCancelled, generation == nil, collect == nil else { return nil }
        let requestID = UUID()
        let cancellation = CancellationFlag()
        return await withTaskCancellationHandler {
            await withCheckedContinuation { (cont: CheckedContinuation<String?, Never>) in
                guard !Task.isCancelled else { cont.resume(returning: nil); return }
                heard = []
                collect = { cont.resume(returning: $0) }
                start(apiKey: apiKey, requestID: requestID, cancellation: cancellation)
            }
        } onCancel: {
            cancellation.cancel()
            Task { @MainActor [weak self] in
                self?.finish(requestID: requestID, cancelled: true)
            }
        }
    }

    func start(apiKey: String?) {
        guard generation == nil else { return }
        start(apiKey: apiKey, requestID: UUID())
    }

    private func start(apiKey: String?, requestID: UUID, cancellation: CancellationFlag? = nil) {
        generation = requestID
        let apiKey = apiKey?.isEmpty == false ? apiKey : nil
        guard apiKey != nil || hearsHere() else {
            onNoModel?()
            finish(requestID: requestID, cancelled: true)
            return
        }
        permissionTask = Task { @MainActor [weak self, requestAuthorization] in
            let authorized = await requestAuthorization()
            guard !Task.isCancelled, cancellation?.isCancelled != true, let self, self.generation == requestID else { return }
            self.permissionTask = nil
            guard authorized else {
                self.onMicrophonePermissionDenied?()
                self.finish(requestID: requestID, cancelled: true)
                return
            }
            self.isRunning = true
            self.clipboardSnapshot = self.collect == nil ? PasteboardSnapshot.capture(from: .general) : nil
            self.lastPasteChangeCount = nil
            let onPhrase: @MainActor (String) -> Void = { [weak self] phrase in
                guard let self, self.generation == requestID else { return }
                self.insert(phrase)
            }
            let onFailure: @MainActor () -> Void = { [weak self] in
                self?.finish(requestID: requestID, cancelled: true)
            }
            if let recordingStarter = self.recordingStarter {
                let cleanup = recordingStarter(apiKey, onPhrase, onFailure)
                // A starter may synchronously fail before returning its cleanup.
                if self.generation == requestID { self.recordingCleanup = cleanup }
                else { cleanup() }
            } else if apiKey == nil {
                self.startLocalRecording(requestID: requestID, onPhrase: onPhrase, onFailure: onFailure)
            } else if let apiKey {
                self.startNativeRecording(apiKey: apiKey, requestID: requestID, cancellation: cancellation, onPhrase: onPhrase, onFailure: onFailure)
            }
        }
    }

    private func startNativeRecording(apiKey: String, requestID: UUID, cancellation: CancellationFlag?,
                                      onPhrase: @escaping @MainActor (String) -> Void,
                                      onFailure: @escaping @MainActor () -> Void) {
        let session = RealtimeTranscriptionSession(apiKey: apiKey, safetyIdentifier: Self.safetyIdentifier())
        session.onPhrase = { phrase in Task { @MainActor in onPhrase(phrase) } }
        session.onFailed = { _ in Task { @MainActor in onFailure() } }
        self.session = session
        session.connect()
        guard generation == requestID, cancellation?.isCancelled != true else { return }
        let mic = MicrophoneCapture()
        mic.onPCM = { [weak session] pcm in session?.append(pcm: pcm) }
        mic.onError = { _ in Task { @MainActor in onFailure() } }
        self.mic = mic
        mic.start()
        guard generation == requestID, cancellation?.isCancelled != true else { return }
        showRecording(requestID)
    }

    private func startLocalRecording(requestID: UUID, onPhrase: @escaping @MainActor (String) -> Void,
                                     onFailure: @escaping @MainActor () -> Void) {
        recordingCleanup = { ToastHUD.shared.release() }
        Task { @MainActor [weak self] in
            do {
                guard let (session, hearing) = try await Self.openLocalSession() else {
                    guard self?.generation == requestID else { return }
                    self?.onNoModel?()
                    return onFailure()
                }
                // Pressed again while the language was on its way.
                guard let self, self.generation == requestID else { return session.cancel() }
                session.onPhrase = onPhrase
                session.onFailed = { ToastHUD.shared.show(text: $0); onFailure() }
                session.start()
                self.recordingCleanup = { session.cancel(); ToastHUD.shared.release() }
                self.drain = { await session.finish() }
                let mic = MicrophoneCapture()
                mic.onBuffer = { session.append($0) }
                mic.onError = { message in Task { @MainActor in ToastHUD.shared.show(text: message); onFailure() } }
                self.mic = mic
                mic.start()
                guard self.generation == requestID else { return }
                self.showRecording(requestID)
                if let hearing { ToastHUD.shared.show(text: hearing) }
            } catch {
                guard self?.generation == requestID else { return }
                ToastHUD.shared.show(text: "Dictation is not ready: \(error.localizedDescription)")
                onFailure()
            }
        }
    }

    /// The model picked in Settings, or macOS's own, with what to say about it. nil when neither can hear this person.
    private static func openLocalSession() async throws -> (LocalSpeechSession, String?)? {
        if case .model(let model) = SpeechSource.current { return (ModelTranscriptionSession(model), nil) }
        guard #available(macOS 26.0, *), let locale = await LocalTranscription.locale() else { return nil }
        let language = LocalTranscription.name(locale)
        let session = try await LocalTranscriptionSession(LocalTranscription.transcriber(locale) {
            ToastHUD.shared.show(text: "Getting \(language) ready, the first time only…", held: true)
        })
        // It hears one language, so it says which.
        return (session, "Dictating in \(language)")
    }

    private func showRecording(_ requestID: UUID) {
        showPill()
        startedAt = Date()
        elapsedTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.generation == requestID else { return }
                self.tickElapsed()
            }
        }
    }

    func stop() {
        guard let generation, !isDraining else { return }
        guard let drain else { return finish(requestID: generation, cancelled: false) }
        isDraining = true
        mic?.stop()
        pill?.orderOut(nil)
        Task { await drain(); finish(requestID: generation, cancelled: false) }
        // A long recording takes a big model a while, so it says so.
        let recorded = startedAt.map { Date().timeIntervalSince($0) } ?? 0
        Task {
            try? await Task.sleep(for: .seconds(0.6))
            if self.generation == generation { ToastHUD.shared.show(text: "Writing it down…", held: true) }
            // One that never answers must not hold the tool that is waiting.
            try? await Task.sleep(for: .seconds(30 + 3 * recorded))
            finish(requestID: generation, cancelled: false)
        }
    }

    /// Unlike user stop, cancellation discards any partial transcript.
    func cancel() {
        guard let generation else { return }
        finish(requestID: generation, cancelled: true)
    }

    private func finish(requestID: UUID, cancelled: Bool) {
        guard generation == requestID else { return }
        generation = nil
        permissionTask?.cancel()
        permissionTask = nil
        isRunning = false
        isDraining = false
        drain = nil
        let cleanup = recordingCleanup
        recordingCleanup = nil
        cleanup?()
        mic?.stop()
        mic = nil
        session?.close()
        session = nil
        elapsedTimer?.invalidate()
        elapsedTimer = nil
        startedAt = nil
        pill?.orderOut(nil)
        pill = nil
        indicator = nil

        // Give the last ⌘V time to land in the target app, then put the
        // user's clipboard back — unless something else claimed it since.
        if let snapshot = clipboardSnapshot, let lastPaste = lastPasteChangeCount {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                if NSPasteboard.general.changeCount == lastPaste {
                    snapshot.restore(to: NSPasteboard.general)
                }
            }
        }
        clipboardSnapshot = nil
        lastPasteChangeCount = nil
        finishCollecting(cancelled: cancelled)
    }

    /// Hands the transcript to whoever called `dictate`. Called from every exit
    /// `start` has as well as from `stop`, because a continuation nobody resumes
    /// is a gizmo that never runs and a ring that never comes back.
    private func finishCollecting(cancelled: Bool) {
        guard let collect else { return }
        self.collect = nil
        let text = heard.joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
        heard = []
        collect(cancelled || text.isEmpty ? nil : text)
    }

    private func insert(_ phrase: String) {
        guard isRunning else { return }
        let text = phrase.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        guard collect == nil else { heard.append(text); return }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        // ponytail: naive spacing — every phrase gets one trailing space;
        // smart spacing around punctuation if it ever grates.
        pasteboard.setString(text + " ", forType: .string)
        lastPasteChangeCount = pasteboard.changeCount
        KeyboardShortcutPoster.postCommandShortcut(keyCode: CGKeyCode(kVK_ANSI_V))
    }

    private func tickElapsed() {
        guard let startedAt else { return }
        let seconds = Int(Date().timeIntervalSince(startedAt))
        indicator?.setTime(String(format: "%02d:%02d", seconds / 60, seconds % 60))
    }

    /// Same glass pill the live captions collapse into, bottom-right of the
    /// main screen; any click on it stops the dictation.
    private func showPill() {
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 148, height: 40),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered, defer: false
        )
        panel.level = .floating
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.isMovableByWindowBackground = false

        let root = NSView(frame: NSRect(origin: .zero, size: panel.frame.size))
        root.autoresizingMask = [.width, .height]
        let glass = GlassHostView(frame: root.bounds, cornerRadius: 20)
        glass.autoresizingMask = [.width, .height]
        root.addSubview(glass)
        let chrome = GlassChromeOverlayView(frame: root.bounds)
        chrome.cornerRadius = 20
        chrome.autoresizingMask = [.width, .height]
        root.addSubview(chrome)
        panel.contentView = root

        let indicator = RecordIndicatorView(frame: glass.contentView.bounds)
        indicator.autoresizingMask = [.width, .height]
        indicator.onClick = { [weak self] in self?.stop() }
        indicator.onToggleRecord = { [weak self] in self?.stop() }
        glass.contentView.addSubview(indicator)

        let visible = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let inset: CGFloat = 20
        panel.setFrameOrigin(NSPoint(
            x: visible.maxX - panel.frame.width - inset,
            y: visible.minY + inset + 56   // above the live pill's default spot
        ))
        panel.orderFrontRegardless()
        self.pill = panel
        self.indicator = indicator
        indicator.setTime("00:00")
    }

    /// Same per-install id (and UserDefaults key) the live captions use.
    private static func safetyIdentifier() -> String {
        let key = "liveTranslationSafetyID"
        if let existing = UserDefaults.standard.string(forKey: key) { return existing }
        let new = UUID().uuidString
        UserDefaults.standard.set(new, forKey: key)
        return new
    }
}
