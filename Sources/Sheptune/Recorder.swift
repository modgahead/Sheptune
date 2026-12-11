import AVFoundation

/// Captures the microphone as 16 kHz mono samples, the format Whisper expects.
final class Recorder: @unchecked Sendable {
    static let sampleRate: Double = 16_000

    private var engine: AVAudioEngine?
    private let lock = NSLock()
    private var samples: [Float] = []
    private var peak: Float = 0
    /// Called on the main queue with the current loudness, 0...1.
    var onLevel: (Float) -> Void = { _ in }

    func start() throws {
        // A fresh engine each time picks up whichever input device is current.
        let engine = AVAudioEngine()
        let input = engine.inputNode
        let inputFormat = input.outputFormat(forBus: 0)
        guard inputFormat.sampleRate > 0, inputFormat.channelCount > 0,
              let outputFormat = AVAudioFormat(
                commonFormat: .pcmFormatFloat32, sampleRate: Self.sampleRate, channels: 1, interleaved: false),
              let converter = AVAudioConverter(from: inputFormat, to: outputFormat)
        else {
            throw NSError(domain: "Sheptune", code: 1, userInfo: [
                NSLocalizedDescriptionKey: "No microphone is available.",
            ])
        }

        lock.withLock {
            samples.removeAll(keepingCapacity: true)
            peak = 0
        }

        input.installTap(onBus: 0, bufferSize: 2048, format: inputFormat) { [weak self] buffer, _ in
            self?.consume(buffer, converter: converter, outputFormat: outputFormat)
        }
        engine.prepare()
        try engine.start()
        self.engine = engine
    }

    /// Stops capturing and returns everything recorded since `start()`.
    @discardableResult
    func stop() -> (samples: [Float], peakLevel: Float) {
        engine?.inputNode.removeTap(onBus: 0)
        engine?.stop()
        engine = nil
        return lock.withLock { (samples, peak) }
    }

    private func consume(_ buffer: AVAudioPCMBuffer, converter: AVAudioConverter, outputFormat: AVAudioFormat) {
        let ratio = outputFormat.sampleRate / buffer.format.sampleRate
        let capacity = AVAudioFrameCount(Double(buffer.frameLength) * ratio) + 16
        guard let output = AVAudioPCMBuffer(pcmFormat: outputFormat, frameCapacity: capacity) else { return }

        var supplied = false
        var error: NSError?
        converter.convert(to: output, error: &error) { _, status in
            if supplied {
                status.pointee = .noDataNow
                return nil
            }
            supplied = true
            status.pointee = .haveData
            return buffer
        }
        guard error == nil, output.frameLength > 0, let channel = output.floatChannelData?[0] else { return }

        let chunk = UnsafeBufferPointer(start: channel, count: Int(output.frameLength))
        let rms = (chunk.reduce(0) { $0 + $1 * $1 } / Float(chunk.count)).squareRoot()
        // The built-in microphone delivers speech at roughly 0.005-0.05 RMS; scale so
        // normal talking fills most of the meter.
        let level = min(1, rms * 20)
        lock.withLock {
            samples.append(contentsOf: chunk)
            peak = max(peak, level)
        }
        DispatchQueue.main.async { [weak self] in self?.onLevel(level) }
    }
}
