import AVFoundation
import Foundation

/// `gizmate.transcribe`: an audio or video file, any length, as text, on the
/// speech model Dictate uses (`SpeechSource`), or on this Mac when `local`
/// asks for it. For OpenAI the file is cut into 20-minute M4A pieces so each
/// stays under the upload limit.
enum WebTranscription {
    static let piece: Double = 20 * 60

    static func transcribe(_ url: URL, language: String?, timestamps: Bool, local: Bool = false) async throws -> [String: Any] {
        let source = local && SpeechSource.current == .openAI
            ? SpeechSource.choose(pick: nil) { $0 != .openAI && $0.isReady } : SpeechSource.current
        guard let source else {
            throw WebGizmo.Problem("transcribe needs a speech model: download a free one in Settings › Dictation")
        }
        let asset = AVURLAsset(url: url)
        let seconds = (try? await asset.load(.duration).seconds) ?? 0
        let folder = FileManager.default.temporaryDirectory.appending(path: "gizmate-transcribe-\(UUID().uuidString.prefix(8))")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }

        if source != .openAI {
            let heard: [(start: Double, end: Double, text: String)]
            do {
                if case .model(let model) = source {
                    let samples = try await samples(asset)
                    heard = try await Task.detached { try SpeechEngine(model.url) }.value.transcribe(samples, language: language, times: timestamps)
                } else if #available(macOS 26.0, *) {
                    let file = folder.appending(path: "sound.m4a")
                    try await export(asset, to: file, from: 0, length: seconds)
                    heard = try await LocalTranscription.transcribe(file, language: language)
                } else { heard = [] }
            } catch let problem as WebGizmo.Problem { throw problem } catch {
                throw WebGizmo.Problem("transcribe: \(error.localizedDescription)")
            }
            var out: [String: Any] = ["text": heard.map(\.text).joined(separator: " "), "seconds": seconds]
            if timestamps { out["segments"] = heard.map { ["start": $0.start, "end": $0.end, "text": $0.text] } }
            return out
        }

        let key = KeychainStore.apiKey(for: .openAI) ?? ""
        var parts: [(file: URL, offset: Double)] = []
        if seconds.isFinite, seconds > 0, (try? await asset.loadTracks(withMediaType: .audio).isEmpty) == false {
            var start = 0.0
            while start < seconds {
                let file = folder.appending(path: "\(parts.count).m4a")
                try await export(asset, to: file, from: start, length: min(piece, seconds - start))
                parts.append((file, start))
                start += piece
            }
        } else {
            // AVFoundation cannot open it (WebM, OGG): send it as it is, which works under 25 MB.
            parts = [(url, 0)]
        }

        var text: [String] = [], segments: [[String: Any]] = []
        for part in parts {
            let result = try await upload(part.file, key: key, language: language, timestamps: timestamps)
            text.append(result["text"] as? String ?? "")
            for segment in result["segments"] as? [[String: Any]] ?? [] {
                segments.append(["start": (segment["start"] as? Double ?? 0) + part.offset, "end": (segment["end"] as? Double ?? 0) + part.offset,
                                 "text": (segment["text"] as? String ?? "").trimmingCharacters(in: .whitespaces)])
            }
        }
        var out: [String: Any] = ["text": text.joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines), "seconds": seconds]
        if timestamps { out["segments"] = segments }
        return out
    }

    /// The whole sound as a downloaded model takes it. About 4 MB a minute.
    private static func samples(_ asset: AVAsset) async throws -> [Float] {
        guard let track = try? await asset.loadTracks(withMediaType: .audio).first, let reader = try? AVAssetReader(asset: asset) else {
            throw WebGizmo.Problem("transcribe: this file's sound cannot be read")
        }
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 16_000, AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 32, AVLinearPCMIsFloatKey: true, AVLinearPCMIsNonInterleaved: false, AVLinearPCMIsBigEndianKey: false,
        ])
        reader.add(output)
        reader.startReading()
        var samples: [Float] = []
        while let buffer = output.copyNextSampleBuffer() {
            guard let block = CMSampleBufferGetDataBuffer(buffer) else { continue }
            var chunk = [Float](repeating: 0, count: CMBlockBufferGetDataLength(block) / MemoryLayout<Float>.size)
            CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: chunk.count * MemoryLayout<Float>.size, destination: &chunk)
            samples += chunk
        }
        if let error = reader.error { throw WebGizmo.Problem("transcribe: \(error.localizedDescription)") }
        return samples
    }

    private static func export(_ asset: AVAsset, to file: URL, from start: Double, length: Double) async throws {
        guard let session = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetAppleM4A) else {
            throw WebGizmo.Problem("transcribe: this file's sound cannot be read")
        }
        session.outputURL = file
        session.outputFileType = .m4a
        session.timeRange = CMTimeRange(start: CMTime(seconds: start, preferredTimescale: 600), duration: CMTime(seconds: length, preferredTimescale: 600))
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in session.exportAsynchronously { done.resume() } }
        if session.status != .completed {
            throw WebGizmo.Problem("transcribe: taking out the sound failed: \(session.error?.localizedDescription ?? "unknown")")
        }
    }

    /// whisper-1 when times are wanted (it is the one that gives segments), gpt-4o-transcribe otherwise.
    private static func upload(_ file: URL, key: String, language: String?, timestamps: Bool) async throws -> [String: Any] {
        var request = URLRequest(url: URL(string: "https://api.openai.com/v1/audio/transcriptions")!, timeoutInterval: 600)
        request.httpMethod = "POST"
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        let boundary = "gizmate-\(UUID().uuidString)"
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        var fields = ["model": timestamps ? "whisper-1" : "gpt-4o-transcribe", "response_format": timestamps ? "verbose_json" : "json"]
        if timestamps { fields["timestamp_granularities[]"] = "segment" }
        if let language, !language.isEmpty { fields["language"] = language }
        var body = Data()
        for (name, value) in fields {
            body.append(Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"\(name)\"\r\n\r\n\(value)\r\n".utf8))
        }
        body.append(Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"file\"; filename=\"\(file.lastPathComponent)\"\r\nContent-Type: application/octet-stream\r\n\r\n".utf8))
        body.append(try Data(contentsOf: file))
        body.append(Data("\r\n--\(boundary)--\r\n".utf8))
        let (data, response) = try await URLSession.shared.upload(for: request, from: body)
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            let message = (json["error"] as? [String: Any])?["message"] as? String ?? String(decoding: data.prefix(300), as: UTF8.self)
            throw WebGizmo.Problem("transcribe: OpenAI said \(message)")
        }
        return json
    }
}
