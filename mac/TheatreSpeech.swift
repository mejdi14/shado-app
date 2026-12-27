import AVFoundation

@MainActor final class TheatreSpeech: NSObject, AVSpeechSynthesizerDelegate {
    private let voices: [AVSpeechSynthesisVoice]
    private let assignments: [String: Int]
    private var synthesizer: AVSpeechSynthesizer?
    private var current: AVSpeechUtterance?
    private var completion: ((Bool) -> Void)?

    init(play: TheatrePlay) {
        let installed = AVSpeechSynthesisVoice.speechVoices().filter { voice in
            guard voice.language.split(separator: "-").first == "en" else { return false }
            if #available(macOS 14, *) {
                return !voice.voiceTraits.contains(.isNoveltyVoice) && !voice.voiceTraits.contains(.isPersonalVoice)
            }
            return true
        }.sorted {
            if $0.quality != $1.quality { return $0.quality.rawValue > $1.quality.rawValue }
            return $0.identifier < $1.identifier
        }
        // Keep the best installed variant of each voice. Cast the most frequent speakers first.
        var names: Set<String> = []
        voices = installed.filter { names.insert($0.name).inserted }
        var counts: [String: Int] = [:]
        for item in play.scenes {
            guard let scene = item.content, scene.recording == nil else { continue }
            for line in scene.lines { counts[scene.roles[line.role], default: 0] += 1 }
        }
        let cast = counts.sorted { $0.value == $1.value ? $0.key < $1.key : $0.value > $1.value }
        assignments = Dictionary(uniqueKeysWithValues: cast.enumerated().map { ($1.key, $0) })
    }

    private func voice(for name: String) -> AVSpeechSynthesisVoice? {
        guard let index = assignments[name], !voices.isEmpty else { return nil }
        return voices[index % voices.count]
    }

    func voiceName(for name: String) -> String? { voice(for: name)?.name }

    func speak(_ text: String, as role: String, completion: @escaping (Bool) -> Void) -> Bool {
        guard let voice = voice(for: role), let index = assignments[role], current == nil else { return false }
        let phrase = AVSpeechUtterance(string: text)
        phrase.voice = voice
        // When the cast is larger than the voice library, distinguish repeated voices by register.
        let pitches: [Float] = [1, 0.9, 1.1, 0.83, 1.17]
        phrase.pitchMultiplier = pitches[(index / voices.count) % pitches.count]
        let output = synthesizer ?? AVSpeechSynthesizer()
        synthesizer = output
        output.delegate = self
        current = phrase
        self.completion = completion
        output.speak(phrase)
        return true
    }

    func pause() -> Bool { synthesizer?.pauseSpeaking(at: .immediate) == true }

    func resume() -> Bool {
        guard current != nil else { return false }
        return synthesizer?.continueSpeaking() == true
    }

    func cancel() {
        guard current != nil else { return }
        // Invalidate before stopping, including delegate events already waiting on the main actor.
        current = nil
        completion = nil
        synthesizer?.delegate = nil
        synthesizer?.stopSpeaking(at: .immediate)
        synthesizer = nil
    }

    private func finish(_ phrase: AVSpeechUtterance, completed: Bool) {
        guard phrase === current else { return }
        let callback = completion
        current = nil
        completion = nil
        callback?(completed)
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor [weak self] in self?.finish(utterance, completed: true) }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        Task { @MainActor [weak self] in self?.finish(utterance, completed: false) }
    }
}
