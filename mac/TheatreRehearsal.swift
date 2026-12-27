import AppKit
import AVFoundation
import Combine

@MainActor final class TheatreRehearsal: ObservableObject {
    enum Phase { case idle, scene, model, take, requesting, starting, recording, finished }

    @Published private(set) var scene: TheatreScene
    private(set) var cast: TheatreCast
    static let limit = 34
    static let trailingSilence = 1.1
    static let speechTimeout = 10
    @Published private(set) var parts: Set<String>
    let play: TheatrePlay?
    @Published private(set) var scope: TheatreScope
    @Published private(set) var index = 0
    @Published private(set) var phase: Phase = .idle
    @Published private(set) var betweenCues = false
    @Published private(set) var seconds = 0
    @Published private(set) var liveTranscript: String?
    @Published private(set) var microphoneProblem: MicrophoneProblem?
    @Published private(set) var pauseNote: String?
    @Published private(set) var message: String?

    private var position = 0.0
    private var engine: AVAudioEngine?
    private var playbackID: UUID?
    private var player: AVAudioPlayer?
    private var recorder: TheatreRecorder?
    private var speech: TheatreSpeech?
    private var meter: SpeechMeter?
    private var takes: [Int: Data] = [:]
    private var timer: Task<Void, Never>?
    private var permission: Task<Void, Never>?

    private var autoplay: Bool

    init(_ selection: TheatreSelection) {
        scene = selection.scene
        cast = TheatreCast(selection.scene)
        play = selection.play
        index = selection.line
        parts = selection.parts
        scope = selection.scope
        autoplay = selection.autoplay
        position = index == 0 ? 0 : scene.recording?.lines[index].start ?? 0
    }

    private var sceneIndex: Int? { play?.scenes.firstIndex { $0.id == scene.id } }
    private var act: TheatrePlay.Act? {
        guard let play, let sceneIndex else { return nil }
        return play.acts.first { $0.id == play.scenes[sceneIndex].act }
    }
    var scopeTitle: String {
        switch scope {
        case .scene: return "Scene"
        case .act: return act?.title ?? "Act"
        case .play: return "Play"
        }
    }
    var selectedRoles: Set<Int> {
        parts.reduce(into: Set<Int>()) { roles, name in
            if let matches = cast.roles[name] { roles.formUnion(matches) }
        }
    }
    var line: TheatreScene.Line { scene.lines[index] }
    var canReplay: Bool { scene.recording?.lines[index].spoken == true }
    var myTurn: Bool {
        phase != .finished && (canReplay || scene.recording == nil) && selectedRoles.contains(line.role)
    }
    var learner: String? {
        guard myTurn else { return nil }
        let cue = scene.roles[line.role]
        if parts.contains(cue) { return cue }
        let members = TheatreCast.namedSpeakers(for: cue).filter(parts.contains)
        return members.count == 1 ? members.first : cue
    }
    var hasTake: Bool { takes[index] != nil }
    var locked: Bool { phase == .requesting || phase == .starting || phase == .recording }
    var last: Bool { index == scene.lines.count - 1 }

    func open(enabled: Bool) {
        guard autoplay else { return }
        autoplay = false
        if enabled { perform() }
    }

    func choose(_ parts: Set<String>) {
        guard !locked, parts != self.parts else { return }
        self.parts = parts
        move(to: 0)
    }

    func adjacent(_ offset: Int) -> TheatreScene? {
        guard let play, let sceneIndex, play.scenes.indices.contains(sceneIndex + offset) else { return nil }
        return play.scenes[sceneIndex + offset].content
    }

    func changeScene(_ offset: Int) {
        guard !locked, let target = adjacent(offset) else { return }
        let listening = parts.isEmpty && scope != .scene && phase == .scene
        if scope == .act, act?.scenes.contains(where: { $0.id == target.id }) != true { scope = .scene }
        switchTo(target)
        if listening { perform() }
    }

    private func switchTo(_ target: TheatreScene) {
        leave()
        index = 0
        position = 0
        scene = target
        cast = TheatreCast(target)
        savePosition()
        announcePracticeStatus("\(target.act). \(target.title)")
    }

    private func savePosition() {
        play?.remember(scene, line: index, parts: parts, scope: scope)
    }

    private func complete() {
        index = scene.lines.count - 1
        if let play, let sceneIndex {
            if let next = adjacent(1) {
                if scope == .play || (scope == .act && act?.scenes.last?.id != scene.id) {
                    switchTo(next)
                    perform()
                    return
                }
                play.remember(next, line: 0, parts: parts, scope: scope)
            } else if sceneIndex == play.scenes.indices.last {
                play.clearResume()
            } else {
                message = "The next scene is unavailable. Return to \(play.title) to choose another scene."
            }
        }
        phase = .finished
        announcePracticeStatus("\(scopeTitle) complete.")
    }

    func move(to target: Int) {
        guard !locked, scene.lines.indices.contains(target) else { return }
        stopAudio()
        index = target
        position = target == 0 ? 0 : scene.recording?.lines[target].start ?? 0
        savePosition()
    }

    func toggle() {
        switch phase {
        case .scene, .model, .take, .requesting, .starting, .recording:
            interrupt()
            return
        case .finished:
            switch scope {
            case .play:
                guard let first = play?.scenes.first?.content else { return }
                switchTo(first)
            case .act:
                guard let first = act?.scenes.first?.content else { return }
                switchTo(first)
            case .scene:
                move(to: 0)
            }
        case .idle:
            if scene.recording == nil { advance(); return }
        }
        perform()
    }

    func skip() {
        guard myTurn, !locked else { return }
        stopAudio()
        advance()
    }

    private func advance() {
        guard !last else { complete(); return }
        move(to: index + 1)
        if scene.recording != nil { perform() }
        else if myTurn { announceTurn() }
    }

    // Only an explicit play action or a continuing performance can start an automatic take.
    private func perform() {
        guard phase == .idle, NSApp.isActive, let recording = scene.recording else { return }
        // Silent directions can share a timestamp with the next speaker.
        guard let first = recording.lines.indices[index...].first(where: { recording.lines[$0].spoken }) else {
            complete()
            return
        }
        if first != index { move(to: first) }
        let roles = selectedRoles
        let cue = roles.isEmpty ? nil : recording.lines.indices[first...].first {
            recording.lines[$0].spoken && roles.contains(recording.lines[$0].role)
        }
        if cue == first {
            announceTurn()
            beginRecording(automatic: true)
            return
        }
        let end = cue.map { recording.lines[$0].start } ?? recording.lines[recording.lines.count - 1].end
        play(from: position, until: end, nextCue: cue, model: false)
    }

    func replay() {
        guard !locked, phase != .finished else { return }
        if phase == .model { stopAudio(); return }
        guard let line = scene.recording?.lines[index], line.spoken else { return }
        play(from: line.start, until: line.end, nextCue: nil, model: true)
    }

    private func announceTurn() {
        announcePracticeStatus("Your line as \(scene.roles[line.role]). \(line.text)")
    }

    private func play(from start: Double, until end: Double, nextCue: Int?, model: Bool) {
        stopAudio()
        guard let recording = scene.recording, let url = scene.audioURL else {
            message = "This scene’s audio is missing. Rebuild the app with its Theatre files."
            return
        }
        do {
            let file = try AVAudioFile(forReading: url)
            let format = file.processingFormat
            let rate = format.sampleRate
            guard let finalLine = recording.lines.last, rate > 0, rate <= 384000, file.length > 0,
                  Double(file.length) / rate >= finalLine.end - 0.15 else {
                message = "The audio is incomplete. Rebuild the app with the full scene."
                return
            }
            // Bound the scheduled audio itself so a busy UI can never play through a learner cue.
            let first = AVAudioFramePosition((start * rate).rounded())
            let last = min(file.length, AVAudioFramePosition((end * rate).rounded()))
            guard last > first, let count = AVAudioFrameCount(exactly: last - first) else {
                message = "This line couldn’t play. Select a line and try again."
                return
            }
            let output = AVAudioEngine()
            guard output.outputNode.outputFormat(forBus: 0).channelCount > 0 else {
                message = "Select a sound output in System Settings, then try again."
                return
            }
            let node = AVAudioPlayerNode()
            output.attach(node)
            output.connect(node, to: output.mainMixerNode, format: format)
            try output.start()
            let id = UUID()
            playbackID = id
            engine = output
            phase = model ? .model : .scene
            savePosition()
            node.scheduleSegment(file, startingFrame: first, frameCount: count, at: nil,
                                 completionCallbackType: .dataPlayedBack) { [weak self] _ in
                Task { @MainActor in
                    guard let self, self.playbackID == id else { return }
                    guard self.engine?.isRunning == true, NSApp.isActive else {
                        self.interrupt()
                        return
                    }
                    if model { self.stopAudio(); return }
                    if let nextCue {
                        self.move(to: nextCue)
                        self.perform()
                    } else {
                        self.stopAudio()
                        self.complete()
                    }
                }
            }
            node.play()
            let boundary = nextCue ?? scene.lines.count
            var next = index + 1
            watch { session in
                guard output.isRunning, node.isPlaying else {
                    session.stopAudio()
                    session.message = "Playback stopped. Check your sound output and try again."
                    return
                }
                guard !model, let render = node.lastRenderTime,
                      let time = node.playerTime(forNodeTime: render), time.sampleRate > 0 else { return }
                let elapsed = Double(time.sampleTime) / time.sampleRate
                session.position = start + min(max(0, elapsed), Double(count - 1) / rate)
                var current = session.index
                while next < boundary, recording.lines[next].start <= session.position {
                    if recording.lines[next].spoken { current = next }
                    next += 1
                }
                let inGap = session.position >= recording.lines[current].end
                if session.betweenCues != inGap { session.betweenCues = inGap }
                if session.index != current {
                    session.index = current
                    session.savePosition()
                }
            }
        } catch {
            stopAudio()
            message = "The scene couldn’t play. Check the audio file and your sound output."
        }
    }

    private func watch(_ update: @escaping (TheatreRehearsal) -> Void) {
        timer?.cancel()
        timer = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 40_000_000)
                guard !Task.isCancelled, let self else { return }
                guard NSApp.isActive else { self.interrupt(); return }
                update(self)
            }
        }
    }

    private func stopAudio() {
        autoplay = false
        permission?.cancel()
        permission = nil
        timer?.cancel()
        timer = nil
        speech?.cancel()
        speech = nil
        if liveTranscript != nil { liveTranscript = nil }
        playbackID = nil
        if betweenCues { betweenCues = false }
        engine?.stop()
        engine = nil
        player?.stop()
        player = nil
        phase = .idle
        message = nil
        pauseNote = nil
        microphoneProblem = nil
    }

    func record() {
        if phase == .starting || phase == .recording { interrupt(); return }
        beginRecording(automatic: false)
    }

    private func beginRecording(automatic: Bool) {
        guard phase == .idle, myTurn, NSApp.isActive else { return }
        stopAudio()
        savePosition()
        phase = .requesting
        permission = Task { [weak self] in
            guard !Task.isCancelled, self?.phase == .requesting else { return }
            guard NSApp.isActive else { self?.interrupt(); return }
            do {
                try await MicrophoneProblem.checkInput()
                guard !Task.isCancelled, self?.phase == .requesting else { return }
                guard NSApp.isActive else {
                    self?.interrupt()
                    return
                }
                await TheatreSpeech.requestAccess()
                guard !Task.isCancelled, let self, self.phase == .requesting else { return }
                guard NSApp.isActive else {
                    self.interrupt()
                    return
                }
                try self.startRecording(automatic: automatic)
            } catch {
                guard !Task.isCancelled, let self, self.phase == .requesting else { return }
                self.permission = nil
                self.phase = .idle
                self.microphoneProblem = error as? MicrophoneProblem ?? .failed
            }
        }
    }

    private func startRecording(automatic: Bool) throws {
        let mic = try TheatreRecorder(limit: Self.limit)
        guard !Task.isCancelled, phase == .requesting else { mic.stop(); return }
        permission = nil
        guard NSApp.isActive else {
            mic.stop()
            interrupt()
            return
        }
        recorder = mic
        meter = automatic ? SpeechMeter() : nil
        seconds = 0
        phase = .starting
        watch { session in
            guard session.recorder === mic else { return }
            guard !mic.deliveryFailed else {
                let problem: MicrophoneProblem = session.phase == .starting ? .noAudio : .inputLost
                session.finishRecording(.discard)
                session.microphoneProblem = problem
                return
            }
            while let buffer = mic.nextBlock(), buffer.frameLength > 0 {
                if session.phase == .starting {
                    session.phase = .recording
                    session.startHighlighting(mic)
                }
                session.speech?.append(buffer)
                let time = mic.currentTime
                if Int(time) != session.seconds { session.seconds = Int(time) }
                switch session.meter?.update(buffer, at: time) {
                case .finished:
                    session.finishRecording(.resume)
                    return
                case .silent:
                    session.finishRecording(.discard)
                    session.message = "No speech detected in \(Self.speechTimeout) seconds. Press Play to retry or choose \(session.hasTake ? "Continue" : "Skip line")."
                    return
                case .waiting, nil:
                    break
                }
            }
            if mic.reachedLimit {
                session.finishRecording(automatic ? .resume : .review)
            }
        }
    }

    private func startHighlighting(_ mic: TheatreRecorder) {
        speech = TheatreSpeech { [weak self, weak mic] text, wordEnd in
            guard let self, let mic, self.recorder === mic, self.phase == .recording else { return }
            self.liveTranscript = text
            if text?.rangeOfCharacter(from: .alphanumerics) != nil {
                self.meter?.confirmSpeech(wordEnd: wordEnd)
            }
        }
        if speech != nil { liveTranscript = "" }
    }

    private enum TakeAction { case discard, review, resume }

    private func finishRecording(_ action: TakeAction) {
        guard let mic = recorder else { return }
        let interrupted = action != .discard && !mic.canFinish
        mic.stop()
        // A stop between polls can leave the end of a short reply unread.
        if action == .review, meter?.heardSpeech == false {
            while let buffer = mic.nextBlock() {
                _ = meter?.update(buffer, at: mic.currentTime)
            }
        }
        let usable = meter?.heardSpeech ?? true
        recorder = nil
        meter = nil
        stopAudio()
        guard action != .discard else { return }
        guard !interrupted else {
            microphoneProblem = .inputLost
            return
        }
        guard usable else {
            message = "No speech detected. Press Play to retry or R to record manually."
            return
        }
        // Keep only the most recent usable take for each line, in this scene’s memory.
        guard let data = try? mic.savedTake(), let audio = try? AVAudioPlayer(data: data),
              audio.duration > 0.1 else {
            message = "No usable audio captured. Check the microphone input level and press R to retry."
            return
        }
        takes[index] = data
        if action == .resume { advance() }
        else { announcePracticeStatus("Take ready. Press L to listen back.") }
    }

    func listenBack() {
        guard !locked, phase != .finished, let data = takes[index] else { return }
        if phase == .take { stopAudio(); return }
        stopAudio()
        guard let audio = try? AVAudioPlayer(data: data), audio.play() else {
            message = "Your take couldn’t play. Check your sound output or record again."
            return
        }
        player = audio
        phase = .take
        watch { session in
            if !audio.isPlaying { session.stopAudio() }
        }
    }

    func interrupt() {
        autoplay = false
        if phase == .requesting || phase == .starting {
            let reason = phase == .requesting ? "Paused during the access check." : "Stopped before the mic was ready."
            if phase == .starting { finishRecording(.discard) }
            else { stopAudio() }
            pauseNote = reason + (scene.recording == nil ? " Press R to retry." :
                " Press Play to retry or R for a manual take.")
        } else if phase == .recording {
            finishRecording(.review)
        } else if phase == .scene || phase == .model || phase == .take {
            stopAudio()
        }
    }

    func leave() {
        if recorder != nil { finishRecording(.discard) }
        else { stopAudio() }
        takes.removeAll()
    }
}

@MainActor private struct SpeechMeter {
    enum Result { case waiting, finished, silent }

    private var recentLevels: [Float] = []
    private var previous: Float = -100
    private var earlier: Float = -100
    private var sustainedPeak: Float = -100
    private var lastSignal: TimeInterval?
    private var lastVoice: TimeInterval?
    var heardSpeech: Bool { lastVoice != nil }

    // Partials without timing can establish onset once. For ongoing quiet speech
    // use the end of the spoken word, never the arrival time of a revision.
    mutating func confirmSpeech(wordEnd: TimeInterval?) {
        guard let lastSignal else { return }
        if let wordEnd, wordEnd.isFinite, wordEnd > 0 {
            lastVoice = max(lastVoice ?? 0, min(wordEnd, lastSignal))
        } else if !heardSpeech {
            lastVoice = lastSignal
        }
    }

    mutating func update(_ buffer: AVAudioPCMBuffer, at time: TimeInterval) -> Result {
        // Split each 40 ms block so a short word can span three windows, but
        // an isolated click straddling a window boundary cannot.
        let count = Int(buffer.frameLength) / 2
        guard count > 0, let samples = buffer.int16ChannelData?[0] else { return .waiting }
        for half in 0...1 {
            let window = UnsafeBufferPointer(start: samples + half * count, count: count)
            let energy = window.reduce(Float.zero) {
                let sample = Float($1) / 32768
                return $0 + sample * sample
            }
            let level = 10 * log10(max(1e-10, energy / Float(count)))
            observe(level, at: half == 0 ? time - 0.02 : time)
        }
        if let lastVoice, time - lastVoice >= TheatreRehearsal.trailingSilence { return .finished }
        if !heardSpeech && time >= Double(TheatreRehearsal.speechTimeout) { return .silent }
        return .waiting
    }

    private mutating func observe(_ level: Float, at time: TimeInterval) {
        defer { earlier = previous; previous = level }
        let pair = min(previous, level)
        if pair > -100 { lastSignal = time }
        let quietPair = max(previous, level)
        // Compare with the quietest pair in the last 300 ms. Exclude headset
        // startup and digital padding from the baseline, but still listen for
        // a word falling into quiet from the very first window.
        recentLevels.append(time > 0.2 && pair > -80 ? quietPair : 0)
        if recentLevels.count > 15 { recentLevels.removeFirst() }
        let noiseFloor = recentLevels.min() ?? 0
        if heardSpeech {
            if pair > max(-66, noiseFloor + 4) { lastVoice = time }
            return
        }

        // Contrast can arrive in either order. If the first sound is a word,
        // its fall into room tone confirms it without a calibration delay.
        let sustained = min(earlier, previous, level)
        sustainedPeak = max(sustainedPeak, sustained)
        if sustained >= -56, sustained >= noiseFloor + 7 {
            lastVoice = time
        } else if sustainedPeak >= -56, quietPair <= sustainedPeak - 7 {
            lastVoice = time - 0.04
        }
    }
}
