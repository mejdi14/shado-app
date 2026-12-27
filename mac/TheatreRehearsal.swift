import AppKit
import AVFoundation
import Combine

@MainActor final class TheatreRehearsal: ObservableObject {
    enum Phase { case idle, scene, model, take, requesting, recording, finished }

    let scene: TheatreScene
    let artwork: NSImage?
    let limit = 34
    @Published private(set) var role: Int?
    @Published private(set) var index = 0
    @Published private(set) var phase: Phase = .idle
    @Published private(set) var seconds = 0
    @Published private(set) var microphoneProblem: MicrophoneProblem?
    @Published private(set) var message: String?

    private var position = 0.0
    private var engine: AVAudioEngine?
    private var playbackID: UUID?
    private var player: AVAudioPlayer?
    private var recorder: AVAudioRecorder?
    private var takes: [Int: Data] = [:]
    private var timer: Task<Void, Never>?
    private var permission: Task<Void, Never>?

    init(scene: TheatreScene) {
        self.scene = scene
        artwork = TheatreScene.artwork(scene.id)
    }

    var line: TheatreScene.Line { scene.lines[index] }
    var myTurn: Bool { role == line.role && phase != .finished }
    var hasTake: Bool { takes[index] != nil }
    var locked: Bool { phase == .requesting || phase == .recording }
    var last: Bool { index == scene.lines.count - 1 }

    func choose(_ part: Int?) {
        guard !locked, part != role else { return }
        role = part
        move(to: 0)
    }

    func move(to target: Int) {
        guard !locked, scene.lines.indices.contains(target) else { return }
        stopAudio()
        index = target
        position = target == 0 ? 0 : line.start
    }

    func toggle() {
        guard !locked else { return }
        switch phase {
        case .scene, .model, .take:
            stopAudio()
            return
        case .finished:
            move(to: 0)
            if myTurn { return }
        case .idle:
            if myTurn {
                guard !last else { phase = .finished; return }
                move(to: index + 1)
                if myTurn { return }
            }
        default: return
        }
        let cue = scene.lines.indices.dropFirst(index).first { scene.lines[$0].role == role }
        play(from: position, until: cue.map { scene.lines[$0].start }, nextCue: cue, model: false)
    }

    func replay() {
        guard !locked, phase != .finished else { return }
        if phase == .model { stopAudio(); return }
        play(from: line.start, until: line.end, nextCue: nil, model: true)
    }

    private func play(from start: Double, until end: Double?, nextCue: Int?, model: Bool) {
        stopAudio()
        guard let url = scene.audioURL else {
            message = "This scene’s audio is missing. Rebuild the app with its Theatre files."
            return
        }
        do {
            let file = try AVAudioFile(forReading: url)
            let format = file.processingFormat
            let rate = format.sampleRate
            guard let finalLine = scene.lines.last, rate > 0, rate <= 384000, file.length > 0,
                  Double(file.length) / rate >= finalLine.end - 0.15 else {
                message = "The audio is incomplete. Rebuild the app with the full scene."
                return
            }
            // Bound the scheduled audio itself so a busy UI can never play through a learner cue.
            let first = AVAudioFramePosition((start * rate).rounded())
            let last = min(file.length, end.map { AVAudioFramePosition(($0 * rate).rounded()) } ?? file.length)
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
            node.scheduleSegment(file, startingFrame: first, frameCount: count, at: nil,
                                 completionCallbackType: .dataPlayedBack) { [weak self] _ in
                Task { @MainActor in
                    guard let self, self.playbackID == id else { return }
                    self.stopAudio()
                    if model { return }
                    if let nextCue {
                        self.move(to: nextCue)
                        announcePracticeStatus("Your line as \(self.scene.roles[self.line.role]). \(self.line.text)")
                    } else {
                        self.index = self.scene.lines.count - 1
                        self.phase = .finished
                        announcePracticeStatus("Scene complete.")
                    }
                }
            }
            node.play()
            let boundary = nextCue ?? scene.lines.count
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
                while session.index + 1 < boundary,
                      session.scene.lines[session.index + 1].start <= session.position {
                    session.index += 1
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
                update(self)
            }
        }
    }

    private func stopAudio() {
        timer?.cancel()
        timer = nil
        playbackID = nil
        engine?.stop()
        engine = nil
        player?.stop()
        player = nil
        phase = .idle
        message = nil
        microphoneProblem = nil
    }

    func record() {
        if phase == .recording { finishRecording(); return }
        guard phase == .idle, myTurn else { return }
        stopAudio()
        phase = .requesting
        permission = Task { [weak self] in
            do {
                try await MicrophoneProblem.checkInput()
                guard !Task.isCancelled, let self, self.phase == .requesting else { return }
                guard NSApp.isActive else {
                    self.phase = .idle
                    self.message = "Press Record again when you’re ready."
                    return
                }
                try self.startRecording()
            } catch {
                guard !Task.isCancelled, let self else { return }
                self.phase = .idle
                self.microphoneProblem = error as? MicrophoneProblem ?? .failed
            }
        }
    }

    private func startRecording() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("theatre-\(UUID().uuidString).wav")
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 16000,
            AVNumberOfChannelsKey: 1, AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false
        ]
        do {
            let mic = try AVAudioRecorder(url: url, settings: settings)
            guard mic.record(forDuration: Double(limit)) else { throw MicrophoneProblem.failed }
            recorder = mic
            seconds = 0
            phase = .recording
            watch { session in
                guard mic.isRecording else { session.finishRecording(); return }
                let time = Int(mic.currentTime)
                if time != session.seconds { session.seconds = time }
            }
        } catch {
            try? FileManager.default.removeItem(at: url)
            throw error
        }
    }

    private func finishRecording(discard: Bool = false) {
        guard let mic = recorder else { return }
        mic.stop()
        recorder = nil
        stopAudio()
        defer { try? FileManager.default.removeItem(at: mic.url) }
        guard !discard else { return }
        // Keep only the most recent usable take for each line, in this scene’s memory.
        guard let data = try? Data(contentsOf: mic.url), let audio = try? AVAudioPlayer(data: data),
              audio.duration > 0.1 else {
            message = "The microphone didn’t capture a line. Try recording again."
            return
        }
        takes[index] = data
        announcePracticeStatus("Take ready. Press L to listen back.")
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
        if phase == .requesting {
            permission?.cancel()
            permission = nil
            phase = .idle
            message = "Press Record again when you’re ready."
        } else if phase == .recording {
            finishRecording()
        } else if phase == .scene || phase == .model || phase == .take {
            stopAudio()
        }
    }

    func leave() {
        permission?.cancel()
        permission = nil
        finishRecording(discard: true)
        stopAudio()
        takes.removeAll()
    }
}
