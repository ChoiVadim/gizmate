import CTranscribe
import Foundation

/// One speech model file, open: 16 kHz mono sound in, text out. transcribe.cpp (MIT, the engine Handy is built on)
/// runs Whisper, Parakeet, GigaAM and Cohere through this one call, on Apple silicon and Intel. It is opened for a
/// dictation and closed after it, so no half gigabyte waits in memory. An actor, since a session is for one thread
/// at a time.
actor SpeechEngine {
    struct Problem: LocalizedError { let errorDescription: String? }

    private let session: OpaquePointer
    private let stop = Flag()

    private final class Flag: @unchecked Sendable {
        private let lock = NSLock()
        private var value = 0
        func add(_ n: Int) { lock.withLock { value += n } }
        var isOn: Bool { lock.withLock { value > 0 } }
    }

    private static let open = Flag()
    /// The engine aborts the process if it exits with a model open, which would be a crash report on every quit in
    /// mid-dictation.
    private static let leavesQuietly: Void = {
        transcribe_log_set({ _, _, _ in }, nil)
        atexit { if SpeechEngine.open.isOn { _exit(0) } }
    }()

    /// Reads the file, up to a second or so: never on the main thread.
    init(_ file: URL) throws {
        _ = Self.leavesQuietly
        var opened: OpaquePointer?
        try Self.check(transcribe_open(file.path, nil, nil, &opened))
        guard let opened else { throw Problem(errorDescription: "The speech model did not open.") }
        session = opened
        Self.open.add(1)
        transcribe_set_abort_callback(opened, { Unmanaged<Flag>.fromOpaque($0!).takeUnretainedValue().isOn },
                                      Unmanaged.passUnretained(stop).toOpaque())
    }

    deinit {
        transcribe_close(session)
        Self.open.add(-1)
    }

    /// The language is found by the model itself unless one is named. `times` splits the text into timed pieces, as
    /// finely as the model can.
    func transcribe(_ samples: [Float], language: String? = nil, times: Bool = false) throws -> [(start: Double, end: Double, text: String)] {
        guard Self.hasVoice(samples) else { return [] }
        var params = transcribe_run_params()
        transcribe_run_params_init(&params)
        params.timestamps = times ? TRANSCRIBE_TIMESTAMPS_AUTO : TRANSCRIBE_TIMESTAMPS_NONE
        let run = { transcribe_run(self.session, samples, Int32(samples.count), &params) }
        let status = language?.withCString { params.language = $0; return run() } ?? run()
        // Stopped at a repetition or a limit, what it heard before that still counts.
        if status != TRANSCRIBE_ERR_OUTPUT_REPETITION, status != TRANSCRIBE_ERR_OUTPUT_TRUNCATED { try Self.check(status) }
        let pieces = (0..<(times ? transcribe_n_segments(session) : 0)).compactMap { i -> (start: Double, end: Double, text: String)? in
            var segment = transcribe_segment()
            transcribe_segment_init(&segment)
            guard transcribe_get_segment(session, i, &segment) == TRANSCRIBE_OK, let text = segment.text else { return nil }
            return (Double(segment.t0_ms) / 1000, Double(segment.t1_ms) / 1000, String(cString: text).trimmingCharacters(in: .whitespacesAndNewlines))
        }
        guard pieces.isEmpty else { return pieces }
        let text = String(cString: transcribe_full_text(session)).trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? [] : [(0, Double(samples.count) / 16_000, text)]
    }

    nonisolated func cancel() { stop.add(1) }

    /// Whisper writes words of its own over silence and hiss ("you", "Lincoln University"), so a recording with no
    /// tenth of a second as loud as a quiet voice is not given to a model at all.
    static func hasVoice(_ samples: [Float]) -> Bool {
        stride(from: 0, to: samples.count, by: 1600).contains { start in
            let window = samples[start..<min(start + 1600, samples.count)]
            return window.reduce(0) { $0 + $1 * $1 } / Float(window.count) > 0.004 * 0.004
        }
    }

    private static func check(_ status: transcribe_status) throws {
        guard status != TRANSCRIBE_OK else { return }
        throw Problem(errorDescription: String(cString: transcribe_status_string(Int32(status.rawValue))))
    }
}
