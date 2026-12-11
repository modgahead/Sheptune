import Foundation
import WhisperKit

/// Local speech-to-text. The model is downloaded once, then loaded and kept in memory.
actor Transcriber {
    private var pipeline: WhisperKit?

    static var modelsDirectory: URL {
        Preferences.supportDirectory.appendingPathComponent("Models", isDirectory: true)
    }

    var isReady: Bool { pipeline != nil }

    /// Whether the model files are already on this Mac, so loading needs no download.
    static func isDownloaded(_ model: String) -> Bool {
        FileManager.default.fileExists(
            atPath: localFolder(for: model).appendingPathComponent("AudioEncoder.mlmodelc").path)
    }

    /// Downloads the model if it is missing (reporting 0...1 progress), then loads it.
    func load(model: String, onDownloadProgress: @escaping @Sendable (Double) -> Void) async throws {
        guard pipeline == nil else { return }
        let loaded: WhisperKit
        let local = Self.localFolder(for: model)
        if Self.isDownloaded(model),
           let fromDisk = try? await Self.open(local, onDownloadProgress: onDownloadProgress) {
            // Already downloaded: no network needed, so dictation works offline.
            loaded = fromDisk
        } else {
            // Missing or incomplete: download (resumes partial files), then load.
            let folder = try await WhisperKit.download(
                variant: model,
                downloadBase: Self.modelsDirectory,
                progressCallback: { onDownloadProgress($0.fractionCompleted) })
            loaded = try await Self.open(folder, onDownloadProgress: onDownloadProgress)
        }
        // The first transcription after a load is slow (minutes on the very first run, while
        // macOS optimises the model for this Mac), so spend it on silence, not on the user.
        _ = try? await loaded.transcribe(
            audioArray: [Float](repeating: 0, count: Int(Recorder.sampleRate)),
            decodeOptions: DecodingOptions(language: "en", withoutTimestamps: true))
        pipeline = loaded
    }

    /// Where WhisperKit's downloader places a model variant under `modelsDirectory`.
    private static func localFolder(for model: String) -> URL {
        modelsDirectory.appendingPathComponent("models/argmaxinc/whisperkit-coreml/openai_whisper-\(model)")
    }

    private static func open(
        _ folder: URL, onDownloadProgress: @escaping @Sendable (Double) -> Void
    ) async throws -> WhisperKit {
        onDownloadProgress(1)
        return try await WhisperKit(WhisperKitConfig(
            modelFolder: folder.path,
            // Keep the tokenizer beside the model instead of WhisperKit's default in ~/Documents.
            tokenizerFolder: modelsDirectory,
            download: false))
    }

    /// - Parameters:
    ///   - language: Whisper language code, or nil to detect it from the audio.
    ///   - vocabulary: Names and terms that bias recognition towards their spelling.
    func transcribe(_ samples: [Float], language: String?, vocabulary: String) async throws -> String {
        guard let pipeline else {
            throw NSError(domain: "Sheptune", code: 2, userInfo: [
                NSLocalizedDescriptionKey: "The speech model is not loaded yet.",
            ])
        }
        var promptTokens: [Int]?
        let terms = vocabulary.trimmingCharacters(in: .whitespacesAndNewlines)
        if !terms.isEmpty, let tokenizer = pipeline.tokenizer {
            promptTokens = tokenizer.encode(text: " " + terms)
                .filter { $0 < tokenizer.specialTokens.specialTokenBegin }
        }
        let options = DecodingOptions(
            language: language,
            detectLanguage: language == nil,
            skipSpecialTokens: true,
            withoutTimestamps: true,
            promptTokens: promptTokens)
        let results = try await pipeline.transcribe(audioArray: samples, decodeOptions: options)
        return results.map(\.text).joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
