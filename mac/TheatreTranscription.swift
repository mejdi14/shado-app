import AVFoundation
import os
import Speech

extension TheatreLanguage {
    var code: Locale.LanguageCode { self == .french ? .french : .english }

    func ranked(_ locales: [Locale]) -> [Locale] {
        let preferred = Locale.preferredLanguages.map { Locale(identifier: $0) } + [.current]
        let defaults = self == .french ? ["FR", "CA"] : ["US", "GB"]
        let regions = preferred.filter { $0.language.languageCode == code }
            .compactMap { $0.region?.identifier } + defaults
        func rank(_ locale: Locale) -> Int {
            regions.firstIndex(of: locale.region?.identifier ?? "") ?? regions.count
        }
        return locales.filter { $0.language.languageCode == code }.sorted {
            (rank($0), $0.identifier) < (rank($1), $1.identifier)
        }
    }
}

@MainActor final class TheatreTranscription {
    enum Availability { case ready, needsDownload, unsupported }

    private var submit: ((AVAudioPCMBuffer) -> Void)?
    private var finish: (@Sendable () -> Void)?
    private var task: Task<Void, Never>?
    private let update: (String, TimeInterval?) -> Void
    private let failed: () -> Void

    static func availability(for language: TheatreLanguage) async -> Availability {
        #if compiler(>=6.2)
        if #available(macOS 26, *) {
            return await TranscriptionModel.select(language)?.availability ?? .unsupported
        }
        #endif
        return .unsupported
    }

    static func install(for language: TheatreLanguage) async throws {
        #if compiler(>=6.2)
        if #available(macOS 26, *), let model = await TranscriptionModel.select(language) {
            if model.availability == .ready { return }
            try Task.checkCancellation()
            let modules = [model.transcriber]
            let request = try await AssetInventory.assetInstallationRequest(supporting: modules)
            try Task.checkCancellation()
            try await request?.downloadAndInstall()
            if await AssetInventory.status(forModules: modules) == .installed { return }
        }
        #endif
        throw CocoaError(.featureUnsupported)
    }

    init(language: TheatreLanguage, update: @escaping (String, TimeInterval?) -> Void, failed: @escaping () -> Void) {
        self.update = update
        self.failed = failed
        #if compiler(>=6.2)
        if #available(macOS 26, *) {
            // nextBlock hands us immutable 40 ms blocks. Allow five seconds for startup.
            // Dropping a block and continuing would shift subsequent word times.
            let (blocks, input) = AsyncStream<AnalyzerInput>.makeStream(bufferingPolicy: .bufferingOldest(125))
            finish = { input.finish() }
            submit = { [weak self] buffer in
                guard case .enqueued = input.yield(AnalyzerInput(buffer: buffer)) else {
                    self?.fail()
                    return
                }
            }
            task = Task { [weak self] in
                try? await TranscriptionModel.listen(to: blocks, language: language) { [weak self] text, end in
                    guard let self, self.task != nil else { return }
                    self.update(text, end)
                }
                // During a live take even a clean end of the results stream is unexpected.
                self?.fail()
            }
            return
        }
        #endif
        task = Task { [weak self] in self?.fail() }
    }

    func append(_ buffer: AVAudioPCMBuffer) {
        submit?(buffer)
    }

    private func fail() {
        guard task != nil else { return }
        cancel()
        failed()
    }

    func cancel() {
        submit = nil
        task?.cancel()
        task = nil
        finish?()
        finish = nil
    }

    deinit {
        task?.cancel()
        finish?()
    }
}

#if compiler(>=6.2)
@available(macOS 26, *)
private struct TranscriptionModel {
    let transcriber: SpeechTranscriber
    let availability: TheatreTranscription.Availability

    static func select(_ language: TheatreLanguage) async -> TranscriptionModel? {
        guard !Task.isCancelled, SpeechTranscriber.isAvailable else { return nil }
        // Prefer an installed variant of the script language over downloading a closer regional match.
        for locale in language.ranked(await SpeechTranscriber.installedLocales) {
            guard !Task.isCancelled else { return nil }
            let module = SpeechTranscriber(locale: locale, preset: .timeIndexedProgressiveTranscription)
            if await AssetInventory.status(forModules: [module]) == .installed {
                return TranscriptionModel(transcriber: module, availability: .ready)
            }
        }
        guard !Task.isCancelled else { return nil }
        for locale in language.ranked(await SpeechTranscriber.supportedLocales) {
            guard !Task.isCancelled else { return nil }
            let module = SpeechTranscriber(locale: locale, preset: .timeIndexedProgressiveTranscription)
            switch await AssetInventory.status(forModules: [module]) {
            case .installed: return TranscriptionModel(transcriber: module, availability: .ready)
            case .supported, .downloading: return TranscriptionModel(transcriber: module, availability: .needsDownload)
            default: continue
            }
        }
        return nil
    }

    static func listen(to blocks: AsyncStream<AnalyzerInput>, language: TheatreLanguage,
                       update: @MainActor @Sendable (String, TimeInterval?) -> Void) async throws {
        guard let model = await select(language), model.availability == .ready else { return }
        let module = model.transcriber
        let source = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 16_000,
                                   channels: 1, interleaved: true)
        guard let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [module],
                                                                        considering: source) else { return }
        try Task.checkCancellation()
        let converter = InputConverter(format: format)
        let analyzer = SpeechAnalyzer(modules: [module])
        try await withTaskCancellationHandler {
            try Task.checkCancellation()
            // Contiguous AnalyzerInputs start at zero on this take's audio timeline.
            let inputs = blocks.compactMap { try await converter.convert($0) }
            try await analyzer.start(inputSequence: inputs)
            var transcript = Transcript()
            for try await result in module.results {
                try Task.checkCancellation()
                let (text, end) = transcript.receive(result)
                await update(text, end)
            }
        } onCancel: {
            Task { await analyzer.cancelAndFinishNow() }
        }
    }

    private struct Transcript {
        var finalized = ""
        var wordCount = 0
        var latestEnd: TimeInterval = 0

        mutating func receive(_ result: SpeechTranscriber.Result) -> (String, TimeInterval?) {
            // Each volatile result replaces the current phrase. Only final phrases accumulate.
            let phrase = String(result.text.characters).trimmingCharacters(in: .whitespacesAndNewlines)
            let text = [finalized, phrase].filter { !$0.isEmpty }.joined(separator: " ")
            if result.isFinal { finalized = text }
            let count = text.matches(of: #/[\p{L}\p{N}]+(?:['’‘][\p{L}\p{N}]+)*/#).count
            guard count > wordCount else { return (text, nil) }
            wordCount = count
            // Ignore punctuation, untimed words and revisions of audio already credited.
            for run in result.text.runs.reversed() {
                let part = String(result.text[run.range].characters)
                guard part.rangeOfCharacter(from: .alphanumerics) != nil else { continue }
                if let end = run.audioTimeRange?.end.seconds, end.isFinite, end > latestEnd {
                    latestEnd = end
                    return (text, end)
                }
                break
            }
            return (text, nil)
        }
    }

    private actor InputConverter {
        let format: AVAudioFormat
        var converter: AVAudioConverter?

        init(format: AVAudioFormat) { self.format = format }

        func convert(_ input: AnalyzerInput) throws -> AnalyzerInput? {
            try Task.checkCancellation()
            let buffer = input.buffer
            if buffer.format == format { return input }
            if converter == nil {
                converter = AVAudioConverter(from: buffer.format, to: format)
                converter?.primeMethod = .none
            }
            let frames = ceil(Double(buffer.frameLength) * format.sampleRate / buffer.format.sampleRate)
            guard let converter,
                  let output = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(frames) + 256)
            else { throw CocoaError(.featureUnsupported) }
            let pending = OSAllocatedUnfairLock(initialState: true)
            let status = converter.convert(to: output, error: nil) { _, status in
                let available = pending.withLock { value in
                    defer { value = false }
                    return value
                }
                status.pointee = available ? .haveData : .noDataNow
                return available ? input.buffer : nil
            }
            guard status != .error else { throw CocoaError(.featureUnsupported) }
            return output.frameLength > 0 ? AnalyzerInput(buffer: output) : nil
        }
    }
}
#endif
