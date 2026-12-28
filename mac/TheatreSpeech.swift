import AVFoundation
import Combine
import CoreAudio
import os
import Speech

@MainActor final class TheatreSpeech: ObservableObject {
    enum Status {
        case checking, ready, needsAccess, requesting, denied, restricted, missingPurpose
        case needsDownload, installing, installed, installFailed, unsupported, unavailable, failed, failedWithDownload
    }

    @Published private(set) var status: Status = .checking
    private var setup: Task<Void, Never>?
    private var take: Take?

    // Keep the original time base across startup and a switch to the legacy
    // recognizer. These are the recorder's immutable blocks, at most 34 seconds.
    @MainActor private final class Take {
        let update: (String, TimeInterval?) -> Void
        var blocks: [AVAudioPCMBuffer] = []
        var analyzer: TheatreEnglish?
        var recognizer: SFSpeechRecognizer?
        var request: SFSpeechAudioBufferRecognitionRequest?
        var task: SFSpeechRecognitionTask?
        var wordCount = 0

        init(update: @escaping (String, TimeInterval?) -> Void) {
            self.update = update
        }
    }

    private static var accessIssue: Status? {
        let purpose = Bundle.main.object(forInfoDictionaryKey: "NSSpeechRecognitionUsageDescription") as? String
        guard purpose?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false else { return .missingPurpose }
        switch SFSpeechRecognizer.authorizationStatus() {
        case .authorized: return nil
        case .notDetermined: return .needsAccess
        case .denied: return .denied
        case .restricted: return .restricted
        @unknown default: return .unavailable
        }
    }

    // Only the setup button may prompt for access or request an asset download.
    func resolve() {
        guard setup == nil else { return }
        if status == .needsAccess, Self.accessIssue == .needsAccess {
            status = .requesting
            setup = Task { [weak self] in
                await withCheckedContinuation { continuation in
                    SFSpeechRecognizer.requestAuthorization { _ in continuation.resume() }
                }
                self?.setup = nil
                self?.prepare()
            }
        } else if status == .needsDownload || status == .failedWithDownload || status == .installFailed {
            if let issue = Self.accessIssue { status = issue; return }
            status = .installing
            setup = Task { [weak self] in
                do {
                    if await TheatreEnglish.availability() == .needsDownload {
                        try await TheatreEnglish.install()
                    }
                    guard await TheatreEnglish.availability() == .ready else {
                        self?.finishSetup(.installFailed)
                        return
                    }
                    self?.finishSetup(.installed)
                } catch {
                    self?.finishSetup(.installFailed)
                }
            }
        } else {
            prepare()
        }
    }

    // Availability belongs to the rehearsal. It can finish after a timeout,
    // but only the current take can receive audio or recognition callbacks.
    func prepare(forRecording: Bool = false) {
        guard setup == nil, take == nil else { return }
        if let issue = Self.accessIssue { status = issue; return }
        if !forRecording {
            switch status {
            case .installed, .installFailed, .failed, .failedWithDownload: return
            default: break
            }
        }
        status = .checking
        setup = Task { [weak self] in
            let availability = await TheatreEnglish.availability()
            guard let self else { return }
            if availability == .ready {
                self.finishSetup(.ready)
            } else {
                self.useLegacy(availability)
            }
        }
    }

    private func finishSetup(_ result: Status) {
        setup = nil
        status = Self.accessIssue ?? result
        guard let take else { return }
        guard status == .ready || status == .installed else { cancel(); return }
        status = .ready
        let analyzer = TheatreEnglish { [weak self, weak take] text, wordEnd in
            guard let take, self?.take === take, take.analyzer != nil else { return }
            take.update(text, wordEnd)
        } failed: { [weak self, weak take] in
            guard let self, let take, self.take === take, let analyzer = take.analyzer else { return }
            take.analyzer = nil
            analyzer.cancel()
            self.useLegacy(.ready)
        }
        take.analyzer = analyzer
        for block in take.blocks { analyzer.append(block) }
    }

    private func useLegacy(_ availability: TheatreEnglish.Availability) {
        setup = nil
        if let issue = Self.accessIssue { status = issue; cancel(); return }
        let preferred = Locale.preferredLanguages.map { Locale(identifier: $0) }
        let regions = SFSpeechRecognizer.supportedLocales().sorted { $0.identifier < $1.identifier }
        var seen = Set<String>()
        var unavailable = false
        for locale in preferred + [Locale(identifier: "en-US"), Locale(identifier: "en-GB")] + regions {
            guard locale.language.languageCode == .english,
                  seen.insert(locale.identifier.replacingOccurrences(of: "_", with: "-")).inserted,
                  let recognizer = SFSpeechRecognizer(locale: locale),
                  recognizer.locale.language.languageCode == .english,
                  recognizer.supportsOnDeviceRecognition else { continue }
            guard recognizer.isAvailable else { unavailable = true; continue }
            status = .ready
            if let take { recognize(take, with: recognizer, canInstall: availability == .needsDownload) }
            return
        }
        switch availability {
        case .ready: status = .failed // The installed analyzer stopped.
        case .needsDownload: status = .needsDownload
        case .unsupported: status = unavailable ? .unavailable : .unsupported
        }
        cancel()
    }

    private func recognize(_ take: Take, with recognizer: SFSpeechRecognizer, canInstall: Bool) {
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.requiresOnDeviceRecognition = true
        request.shouldReportPartialResults = true
        request.taskHint = .dictation
        take.recognizer = recognizer
        take.request = request
        take.task = recognizer.recognitionTask(with: request) { [weak self, weak take] result, error in
            DispatchQueue.main.async {
                guard let self, let take, self.take === take else { return }
                guard error == nil, let result else {
                    self.status = Self.accessIssue ?? (canInstall ? .failedWithDownload : .failed)
                    self.cancel()
                    return
                }
                let transcript = result.bestTranscription
                let words = transcript.segments.filter { $0.substring.rangeOfCharacter(from: .alphanumerics) != nil }
                // Revisions still update highlighting. Only a new word can extend a take.
                var wordEnd: TimeInterval?
                if words.count > take.wordCount, let last = words.last {
                    take.wordCount = words.count
                    wordEnd = last.timestamp + last.duration
                }
                take.update(transcript.formattedString, wordEnd)
                if result.isFinal {
                    // A final result ends the stream even if the mic is still open.
                    if take.wordCount == 0 {
                        self.status = Self.accessIssue ?? (canInstall ? .failedWithDownload : .failed)
                    }
                    self.cancel()
                }
            }
        }
        for block in take.blocks { request.append(block) }
        take.blocks.removeAll()
    }

    func start(update: @escaping (String, TimeInterval?) -> Void) {
        cancel()
        // Never buffer speech for a permission decision. The next take can
        // use newly granted access even if the prompt interrupts rehearsal.
        guard status != .requesting else { return }
        prepare(forRecording: true)
        if setup != nil, Self.accessIssue == nil { take = Take(update: update) }
    }

    func append(_ buffer: AVAudioPCMBuffer) {
        guard let take else { return }
        if let request = take.request {
            request.append(buffer)
        } else {
            take.blocks.append(buffer)
            take.analyzer?.append(buffer)
        }
    }

    func cancel() {
        let previous = take
        take = nil
        previous?.analyzer?.cancel()
        previous?.request?.endAudio()
        previous?.task?.cancel()
    }
}

// The rehearsal owns engine lifetime and reads. Tap callbacks only share
// Delivery with the rehearsal, never the recorder itself.
final class TheatreRecorder {
    private static let rate = 16000
    private static let block = AVAudioFrameCount(rate / 25) // 40 ms per meter reading

    private final class Delivery {
        let lock = NSLock()
        let take: AVAudioPCMBuffer
        private let scratch: AVAudioPCMBuffer
        private let pending = OSAllocatedUnfairLock<AVAudioPCMBuffer?>(uncheckedState: nil)
        var generation = 0
        var lastFrame: DispatchTime?
        var failed = false
        private var converter: AVAudioConverter?

        init(limit: Int) throws {
            guard limit > 0,
                  let format = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: Double(rate),
                                             channels: 1, interleaved: true),
                  let take = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(min(limit, 34) * rate)),
                  let scratch = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 4096) else {
                throw MicrophoneProblem.failed
            }
            self.take = take
            self.scratch = scratch
        }

        func receive(_ buffer: AVAudioPCMBuffer, generation: Int, onDevice: Bool) {
            lock.withLock {
                guard self.generation == generation, !failed, take.frameLength < take.frameCapacity else { return }
                guard onDevice else {
                    // The unit may still be binding at startup. Never mix devices.
                    if lastFrame != nil { failed = true }
                    return
                }
                let format = buffer.format
                guard buffer.frameLength > 0, format.sampleRate > 0, format.channelCount > 0 else { return }
                // A Bluetooth profile change can alter the actual tap format.
                // Keep one resampler across buffers of the same format.
                if converter?.inputFormat != format {
                    finishConversion()
                    guard let next = AVAudioConverter(from: format, to: take.format) else {
                        failed = true
                        return
                    }
                    next.downmix = format.channelCount > 1
                    converter = next
                }
                convert(buffer)
            }
        }

        // Consume each borrowed tap buffer once, synchronously. A full scratch
        // buffer can leave more output in the converter, even after input runs dry.
        private func convert(_ buffer: AVAudioPCMBuffer?) {
            guard let converter, let source = scratch.int16ChannelData?[0],
                  let destination = take.int16ChannelData?[0] else { failed = true; return }
            let exhausted: AVAudioConverterInputStatus = buffer == nil ? .endOfStream : .noDataNow
            pending.withLockUnchecked { $0 = buffer }
            defer { pending.withLockUnchecked { $0 = nil } }
            while !failed && take.frameLength < take.frameCapacity {
                scratch.frameLength = 0
                let status = converter.convert(to: scratch, error: nil) { [pending] _, status in
                    pending.withLockUnchecked { input in
                        status.pointee = input == nil ? exhausted : .haveData
                        defer { input = nil }
                        return input
                    }
                }
                guard status != .error else { failed = true; return }
                let count = min(scratch.frameLength, take.frameCapacity - take.frameLength)
                if count > 0 {
                    (destination + Int(take.frameLength)).update(from: source, count: Int(count))
                    take.frameLength += count
                    lastFrame = .now()
                }
                guard status == .haveData && count > 0 else { return }
            }
        }

        private func finishConversion() {
            if converter != nil { convert(nil) }
            converter = nil
        }

        func closeTap(onlyIfEmpty: Bool) -> Bool {
            lock.withLock {
                // Claim the retry under the same lock as receive(). Even before
                // the first output sample, the converter can hold real input.
                if onlyIfEmpty && (failed || take.frameLength > 0 || converter != nil) { return false }
                generation += 1
                finishConversion()
                return true
            }
        }
    }

    private let delivery: Delivery
    private let device: AudioDeviceID
    private let startupDeadline: DispatchTime
    private var engine: AVAudioEngine?
    private var retryAfter = DispatchTime.now()
    private var reopenedRunningInput = false
    private var stopped = false
    private var read: AVAudioFrameCount = 0

    // Resolve the selection once, including across Bluetooth startup retries.
    private static func selectedInput() throws -> AudioDeviceID {
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultInputDevice,
                                                 mScope: kAudioObjectPropertyScopeGlobal,
                                                 mElement: kAudioObjectPropertyElementMain)
        var device = AudioDeviceID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout.size(ofValue: device))
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil,
                                         &size, &device) == noErr, device != kAudioObjectUnknown else {
            throw MicrophoneProblem.unavailable
        }
        return device
    }

    init(limit: Int) throws {
        delivery = try Delivery(limit: limit)
        device = try Self.selectedInput()
        startupDeadline = .now() + .seconds(8)
        startInput()
    }

    private func startInput() {
        defer { retryAfter = .now() + .milliseconds(400) }
        let engine = AVAudioEngine()
        let input = engine.inputNode
        let unit = input.auAudioUnit
        do { try unit.setDeviceID(device) } catch { return }
        let hardware = input.inputFormat(forBus: 0)
        let format = input.outputFormat(forBus: 0)
        guard unit.deviceID == device, hardware.sampleRate > 0, hardware.sampleRate <= 384000,
              hardware.channelCount > 0, format.sampleRate == hardware.sampleRate,
              format.channelCount == hardware.channelCount else { return }

        // nil leaves the hardware format in place, even if it changes between
        // the format check and tap installation. The tap delivers ~100 ms at a time.
        let generation = delivery.lock.withLock { delivery.generation }
        input.installTap(onBus: 0, bufferSize: AVAudioFrameCount(format.sampleRate / 10), format: nil) {
            [delivery, device, unit] buffer, _ in
            delivery.receive(buffer, generation: generation, onDevice: unit.deviceID == device)
        }
        self.engine = engine
        do {
            try engine.start()
            if unit.deviceID != device { closeInput() }
        } catch {
            closeInput()
        }
    }

    @discardableResult
    private func closeInput(onlyIfEmpty: Bool = false) -> Bool {
        guard let engine, delivery.closeTap(onlyIfEmpty: onlyIfEmpty) else { return false }
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        self.engine = nil
        return true
    }

    deinit { stop() }

    var currentTime: TimeInterval { Double(read) / Double(Self.rate) }
    var reachedLimit: Bool { read == delivery.take.frameCapacity }

    var deliveryFailed: Bool {
        let (failed, frames, lastFrame) = delivery.lock.withLock {
            (delivery.failed, delivery.take.frameLength, delivery.lastFrame)
        }
        if failed || stopped { return true }
        if frames == delivery.take.frameCapacity { return false }
        let now = DispatchTime.now()
        if frames >= Self.block, let lastFrame {
            if now >= lastFrame + .seconds(2) { return true }
        } else if now >= startupDeadline { return true }

        // A hardware rate change can stop the engine as a headset opens.
        // Retry on the existing rehearsal poll without sleeping or queuing work.
        let stalled = lastFrame.map { now >= $0 + .milliseconds(400) } ?? true
        if stalled, now >= retryAfter, now < startupDeadline, frames < Self.rate {
            if engine?.isRunning == true {
                // A Bluetooth route can report running without calling the tap.
                // Reopen once, halfway through the original eight-second window.
                guard frames == 0, !reopenedRunningInput, now >= startupDeadline - .seconds(4),
                      closeInput(onlyIfEmpty: true) else { return false }
                reopenedRunningInput = true
            } else {
                closeInput()
            }
            if DispatchTime.now() < startupDeadline { startInput() }
        }
        return false
    }

    var canFinish: Bool {
        // Judge a take by delivered audio, even if the engine is between states.
        guard !stopped else { return false }
        return delivery.lock.withLock {
            guard !delivery.failed, let lastFrame = delivery.lastFrame else { return false }
            return delivery.take.frameLength == delivery.take.frameCapacity || .now() < lastFrame + .seconds(2)
        }
    }

    func nextBlock() -> AVAudioPCMBuffer? {
        // Only the immutable prefix escapes the lock. Speech and metering use
        // exactly the samples that will be written to the WAV.
        let take = delivery.take
        let (available, source) = delivery.lock.withLock { (take.frameLength, take.int16ChannelData?[0]) }
        guard available - read >= Self.block, let source,
              let buffer = AVAudioPCMBuffer(pcmFormat: take.format, frameCapacity: Self.block),
              let destination = buffer.int16ChannelData?[0] else { return nil }
        destination.update(from: source + Int(read), count: Int(Self.block))
        buffer.frameLength = Self.block
        read += Self.block
        return buffer
    }

    func stop() {
        guard !stopped else { return }
        stopped = true
        closeInput()
    }

    func savedTake() throws -> Data {
        let take = delivery.take
        guard stopped, !delivery.failed, take.frameLength > 0, let samples = take.int16ChannelData?[0],
              UnsafeBufferPointer(start: samples, count: Int(take.frameLength)).contains(where: { $0 != 0 })
        else { throw MicrophoneProblem.failed }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("theatre-\(UUID().uuidString).wav")
        defer { try? FileManager.default.removeItem(at: url) }
        try autoreleasepool {
            let file = try AVAudioFile(forWriting: url, settings: take.format.settings,
                                       commonFormat: .pcmFormatInt16, interleaved: true)
            try file.write(from: take)
        }
        return try Data(contentsOf: url)
    }
}
