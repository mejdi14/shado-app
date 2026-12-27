import AVFoundation
import AudioToolbox
import CoreAudio
import Speech

@MainActor final class TheatreSpeech {
    private let recognizer: SFSpeechRecognizer
    private let request = SFSpeechAudioBufferRecognitionRequest()
    private var task: SFSpeechRecognitionTask?

    private static var hasUsageDescription: Bool {
        let purpose = Bundle.main.object(forInfoDictionaryKey: "NSSpeechRecognitionUsageDescription") as? String
        return purpose?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
    }

    static func requestAccess() async {
        guard hasUsageDescription, SFSpeechRecognizer.authorizationStatus() == .notDetermined else { return }
        await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { _ in continuation.resume() }
        }
    }

    private static func localEnglish() -> SFSpeechRecognizer? {
        let preferred = Locale.preferredLanguages.map { Locale(identifier: $0) }
        for locale in preferred + [Locale(identifier: "en-US"), Locale(identifier: "en-GB")] {
            guard locale.language.languageCode == .english,
                  let recognizer = SFSpeechRecognizer(locale: locale),
                  recognizer.locale.language.languageCode == .english,
                  recognizer.supportsOnDeviceRecognition, recognizer.isAvailable else { continue }
            return recognizer
        }
        return nil
    }

    init?(update: @escaping (String?) -> Void) {
        guard Self.hasUsageDescription, SFSpeechRecognizer.authorizationStatus() == .authorized,
              let english = Self.localEnglish() else { return nil }
        recognizer = english
        request.requiresOnDeviceRecognition = true
        request.shouldReportPartialResults = true
        request.taskHint = .dictation
        task = recognizer.recognitionTask(with: request) { [weak self] result, error in
            DispatchQueue.main.async {
                guard let self, self.task != nil else { return }
                guard error == nil, let result else {
                    self.cancel()
                    update(nil)
                    return
                }
                update(result.bestTranscription.formattedString)
                if result.isFinal { self.cancel() }
            }
        }
    }

    func append(_ buffer: AVAudioPCMBuffer) {
        if task != nil { request.append(buffer) }
    }

    func cancel() {
        guard let task else { return }
        self.task = nil
        request.endAudio()
        task.cancel()
    }
}

// One input queue supplies both the saved take and live recognition. Only the
// callback writes samples, and it never waits on Speech, file I/O or the UI.
final class TheatreRecorder {
    private static let rate = 16000
    private static let block = AVAudioFrameCount(rate / 25) // 40 ms per meter reading

    // Confined to the callback queue, which retains this state instead of the recorder.
    private final class Delivery {
        var lastFrame: DispatchTime?
        var failed = false
    }

    private let delivery = Delivery()
    private let startupDeadline: DispatchTime
    private let callbacks = DispatchQueue(label: "theatre.microphone", qos: .userInitiated)
    private let take: AVAudioPCMBuffer
    private var input: AudioQueueRef?
    private var read: AVAudioFrameCount = 0

    // Pin each take to the selected macOS input. Following the default would let
    // a headset disconnect silently move an in-progress take to another mic.
    private static func selectInput(for queue: AudioQueueRef) throws {
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultInputDevice,
                                                 mScope: kAudioObjectPropertyScopeGlobal,
                                                 mElement: kAudioObjectPropertyElementMain)
        var device = AudioDeviceID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout.size(ofValue: device))
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil,
                                         &size, &device) == noErr, device != kAudioObjectUnknown else {
            throw MicrophoneProblem.failed
        }
        address.mSelector = kAudioDevicePropertyDeviceUID
        var uid: Unmanaged<CFString>?
        size = UInt32(MemoryLayout.size(ofValue: uid))
        guard AudioObjectGetPropertyData(device, &address, 0, nil, &size, &uid) == noErr,
              uid != nil else { throw MicrophoneProblem.failed }
        defer { uid?.release() }
        guard AudioQueueSetProperty(queue, kAudioQueueProperty_CurrentDevice, &uid, size) == noErr else {
            throw MicrophoneProblem.failed
        }
    }

    init(limit: Int) throws {
        guard let format = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: Double(Self.rate),
                                         channels: 1, interleaved: true),
              let audio = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(limit * Self.rate)),
              let samples = audio.int16ChannelData?[0] else { throw MicrophoneProblem.failed }
        take = audio
        let bytesPerFrame = format.streamDescription.pointee.mBytesPerFrame
        var queue: AudioQueueRef?
        let status = AudioQueueNewInputWithDispatchQueue(&queue, format.streamDescription, 0, callbacks) {
            [delivery] queue, buffer, _, _, _ in
            guard !delivery.failed else { return }
            let frames = min(buffer.pointee.mAudioDataByteSize / bytesPerFrame, audio.frameCapacity - audio.frameLength)
            if frames > 0 {
                memcpy(samples + Int(audio.frameLength), buffer.pointee.mAudioData, Int(frames * bytesPerFrame))
                audio.frameLength += frames
                delivery.lastFrame = .now()
            }
            if audio.frameLength < audio.frameCapacity, AudioQueueEnqueueBuffer(queue, buffer, 0, nil) != noErr {
                delivery.failed = true
            }
        }
        guard status == noErr, let input = queue else { throw MicrophoneProblem.failed }
        defer { if let queue { AudioQueueDispose(queue, true) } }
        try Self.selectInput(for: input)
        for _ in 0..<4 {
            var buffer: AudioQueueBufferRef?
            guard AudioQueueAllocateBuffer(input, Self.block * bytesPerFrame, &buffer) == noErr, let buffer,
                  AudioQueueEnqueueBuffer(input, buffer, 0, nil) == noErr else { throw MicrophoneProblem.failed }
        }
        guard AudioQueueStart(input, nil) == noErr else { throw MicrophoneProblem.failed }
        self.input = input
        queue = nil
        startupDeadline = .now() + .seconds(8)
    }

    deinit { stop() }

    var currentTime: TimeInterval { Double(read) / Double(Self.rate) }
    var reachedLimit: Bool { read == take.frameCapacity }

    var deliveryFailed: Bool {
        // Bluetooth can take several seconds to enter input mode. Once frames
        // arrive, detect stalls even if the device still reports running.
        callbacks.sync {
            if delivery.failed { return true }
            if take.frameLength == take.frameCapacity { return false }
            let deadline = delivery.lastFrame.map { $0 + .seconds(2) } ?? startupDeadline
            return DispatchTime.now() >= deadline
        }
    }

    // Check once before saving, in case the device stopped before the stall
    // timeout. A completed take can drain its queue normally at the limit.
    var canFinish: Bool {
        guard let input, !deliveryFailed else { return false }
        if callbacks.sync(execute: { take.frameLength == take.frameCapacity }) { return true }
        var running: UInt32 = 0
        var size = UInt32(MemoryLayout.size(ofValue: running))
        return AudioQueueGetProperty(input, kAudioQueueProperty_IsRunning, &size, &running) == noErr && running != 0
    }

    func nextBlock() -> AVAudioPCMBuffer? {
        // The published prefix is immutable. Copy only complete meter windows,
        // even if the UI wakes up late or a device returns a short buffer.
        let (available, source) = callbacks.sync { (take.frameLength, take.int16ChannelData?[0]) }
        guard available - read >= Self.block, let source,
              let buffer = AVAudioPCMBuffer(pcmFormat: take.format, frameCapacity: Self.block),
              let destination = buffer.int16ChannelData?[0] else { return nil }
        destination.update(from: source + Int(read), count: Int(Self.block))
        buffer.frameLength = Self.block
        read += Self.block
        return buffer
    }

    func stop() {
        guard let input else { return }
        AudioQueueDispose(input, true)
        self.input = nil
    }

    func savedTake() throws -> Data {
        guard input == nil, take.frameLength > 0 else { throw MicrophoneProblem.failed }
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
