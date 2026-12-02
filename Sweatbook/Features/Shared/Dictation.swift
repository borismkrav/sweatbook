import AVFoundation
import Observation
import Speech

/// On-device dictation into a text field, with the Speech framework's `SpeechAnalyzer`.
///
/// Start it with the field's current text; while listening, `text` is that text plus what has
/// been heard so far, so the view can mirror it into its field. Nothing leaves the device.
@Observable
final class Dictation {
    enum State: Equatable {
        case idle
        case preparing
        case listening
        /// Microphone access was refused; only the Settings app can grant it now.
        case microphoneDenied
        /// Why dictation can't run (unsupported language, audio error).
        case unavailable(String)
    }

    private(set) var state: State = .idle
    /// The field's text at start plus everything recognized since.
    private(set) var text = ""

    var isListening: Bool { state == .listening || state == .preparing }

    @ObservationIgnored private var prefix = ""
    @ObservationIgnored private var finalized = ""
    @ObservationIgnored private var microphone: MicrophoneStream?
    @ObservationIgnored private var analyzer: SpeechAnalyzer?
    @ObservationIgnored private var resultsTask: Task<Void, Never>?

    /// Starts listening, or stops if already listening.
    func toggle(appendingTo current: String) async {
        if isListening {
            await stop()
        } else {
            await start(appendingTo: current)
        }
    }

    func start(appendingTo current: String) async {
        guard !isListening else { return }
        state = .preparing
        prefix = current
        finalized = ""
        text = current

        guard await AVAudioApplication.requestRecordPermission() else {
            state = .microphoneDenied
            return
        }
        var microphone: MicrophoneStream?
        do {
            guard let locale = await DictationTranscriber.supportedLocale(equivalentTo: .current) else {
                state = .unavailable(String(localized: "Dictation isn’t available in your language yet."))
                return
            }
            let transcriber = DictationTranscriber(locale: locale, preset: .progressiveShortDictation)
            if let installation = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) {
                try await installation.downloadAndInstall()
            }
            // Stopped while the language assets were loading: don't start listening afterwards.
            guard state == .preparing else { return }

            let analyzer = SpeechAnalyzer(modules: [transcriber])
            let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber])
            guard state == .preparing else { return }
            let stream = MicrophoneStream()
            microphone = stream
            let input = try stream.start(convertingTo: format)
            try await analyzer.start(inputSequence: input)
            guard state == .preparing else {
                stream.stop()
                await analyzer.cancelAndFinishNow()
                return
            }

            self.analyzer = analyzer
            self.microphone = stream
            resultsTask = Task { [weak self] in
                do {
                    for try await result in transcriber.results {
                        self?.receive(String(result.text.characters), isFinal: result.isFinal)
                    }
                } catch {
                    self?.state = .unavailable(error.localizedDescription)
                }
            }
            state = .listening
        } catch {
            // The local stream, not `self.microphone`, which isn't set until the analyzer runs.
            microphone?.stop()
            state = .unavailable(error.localizedDescription)
        }
    }

    func stop() async {
        microphone?.stop()
        microphone = nil
        try? await analyzer?.finalizeAndFinishThroughEndOfInput()
        analyzer = nil
        resultsTask?.cancel()
        resultsTask = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        if isListening { state = .idle }
    }

    /// Stops without handing over the words still being finalized, for when the text was just
    /// sent: going idle first means the field no longer mirrors `text`, so they can't refill it.
    func cancel() async {
        if isListening { state = .idle }
        await stop()
    }

    private func receive(_ recognized: String, isFinal: Bool) {
        if isFinal {
            finalized += recognized
            text = Self.join(prefix, finalized)
        } else {
            text = Self.join(prefix, finalized + recognized)
        }
    }

    private static func join(_ prefix: String, _ addition: String) -> String {
        let addition = addition.trimmingCharacters(in: .whitespaces)
        guard !prefix.isEmpty, !addition.isEmpty else { return prefix + addition }
        return prefix.hasSuffix(" ") || prefix.hasSuffix("\n") ? prefix + addition : prefix + " " + addition
    }
}

// MARK: - Microphone

/// Streams microphone audio to the analyzer in the format it wants.
///
/// Nonisolated because AVAudioEngine calls the tap on its own audio thread; a main-actor
/// closure there would trap. `@unchecked Sendable`: the engine is only started and stopped from
/// the main actor, and the converter is only used inside the tap, which the engine serializes.
nonisolated final class MicrophoneStream: @unchecked Sendable {
    private let engine = AVAudioEngine()
    private var continuation: AsyncStream<AnalyzerInput>.Continuation?

    func start(convertingTo targetFormat: AVAudioFormat?) throws -> AsyncStream<AnalyzerInput> {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.record, mode: .measurement, options: .duckOthers)
        try session.setActive(true, options: .notifyOthersOnDeactivation)

        let input = engine.inputNode
        let inputFormat = input.outputFormat(forBus: 0)
        let outputFormat = targetFormat ?? inputFormat
        let converter = AVAudioConverter(from: inputFormat, to: outputFormat)
        let (stream, continuation) = AsyncStream<AnalyzerInput>.makeStream()
        self.continuation = continuation

        // iOS 27 replaced `installTap(onBus:bufferSize:format:block:)` with a version that reports
        // errors; its Swift-refined name isn't in this SDK yet, so this calls the raw throwing form.
        try input.__installTap(onBus: 0, bufferSize: 4096, format: inputFormat, error: ()) { buffer, _ in
            guard let converter else {
                continuation.yield(AnalyzerInput(buffer: buffer))
                return
            }
            let ratio = outputFormat.sampleRate / inputFormat.sampleRate
            let capacity = AVAudioFrameCount(Double(buffer.frameLength) * ratio) + 1 // token-exempt: audio buffer math
            guard let converted = AVAudioPCMBuffer(pcmFormat: outputFormat, frameCapacity: capacity) else { return }
            var delivered = false
            var error: NSError?
            converter.convert(to: converted, error: &error) { _, status in
                if delivered {
                    status.pointee = .noDataNow
                    return nil
                }
                delivered = true
                status.pointee = .haveData
                return buffer
            }
            if error == nil, converted.frameLength > 0 {
                continuation.yield(AnalyzerInput(buffer: converted))
            }
        }
        engine.prepare()
        try engine.start()
        return stream
    }

    func stop() {
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        continuation?.finish()
        continuation = nil
    }
}
