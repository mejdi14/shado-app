import AppKit
import AVFoundation
import Combine

@MainActor final class TheatreRehearsal: ObservableObject {
    enum Phase { case idle, scene, model, take, requesting, recording, finished }

    @Published private(set) var scene: TheatreScene
    private(set) var artwork: NSImage?
    private(set) var cast: TheatreCast
    let limit = 34
    @Published private(set) var part: String?
    let play: TheatrePlay?
    @Published private(set) var scope: TheatreScope
    @Published private(set) var index = 0
    @Published private(set) var phase: Phase = .idle
    @Published private(set) var betweenCues = false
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

    private var autoplay: Bool

    init(_ selection: TheatreSelection) {
        scene = selection.scene
        cast = TheatreCast(selection.scene)
        play = selection.play
        artwork = TheatreScene.artwork(selection.scene.artworkID)
        index = selection.line
        part = selection.part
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
    var selectedRoles: Set<Int> { part.flatMap { cast.roles[$0] } ?? [] }
    var line: TheatreScene.Line { scene.lines[index] }
    var canReplay: Bool { scene.recording?.lines[index].spoken == true }
    var myTurn: Bool { selectedRoles.contains(line.role) && phase != .finished }
    var hasTake: Bool { takes[index] != nil }
    var locked: Bool { phase == .requesting || phase == .recording }
    var last: Bool { index == scene.lines.count - 1 }

    func open(enabled: Bool) {
        guard autoplay else { return }
        autoplay = false
        if enabled, NSApp.isActive, !myTurn { toggle() }
    }

    func choose(_ name: String?) {
        guard !locked, name != part else { return }
        if let name, cast.roles[name] == nil { return }
        part = name
        // Rehearsal uses explicit scene changes so the learner can review the final take.
        scope = .scene
        move(to: 0)
    }

    func adjacent(_ offset: Int) -> TheatreScene? {
        guard let play, let sceneIndex, play.scenes.indices.contains(sceneIndex + offset) else { return nil }
        return play.scenes[sceneIndex + offset].content
    }

    func changeScene(_ offset: Int) {
        guard !locked, let target = adjacent(offset) else { return }
        let playing = scope != .scene && phase == .scene
        if scope == .act, act?.scenes.contains(where: { $0.id == target.id }) != true { scope = .scene }
        switchTo(target)
        if playing { toggle() }
    }

    private func switchTo(_ target: TheatreScene) {
        leave()
        index = 0
        position = 0
        if scene.artworkID != target.artworkID { artwork = TheatreScene.artwork(target.artworkID) }
        scene = target
        cast = TheatreCast(target)
        savePosition()
        announcePracticeStatus("\(target.act). \(target.title)")
    }

    private func savePosition() {
        play?.remember(scene, line: index, part: part, scope: scope)
    }

    private func complete() {
        index = scene.lines.count - 1
        if let play, let sceneIndex {
            if let next = adjacent(1) {
                if scope == .play || (scope == .act && act?.scenes.last?.id != scene.id) {
                    switchTo(next)
                    if NSApp.isActive { toggle() }
                    return
                }
                play.remember(next, line: 0, part: part, scope: scope)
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
        guard !locked else { return }
        switch phase {
        case .scene, .model, .take:
            stopAudio()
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
            if myTurn || scene.recording == nil { return }
        case .idle:
            if myTurn || scene.recording == nil {
                guard !last else { complete(); return }
                move(to: index + 1)
                if myTurn { announceTurn(); return }
            }
        default: return
        }
        guard let recording = scene.recording else { return }
        let roles = selectedRoles
        let cue = roles.isEmpty ? nil : scene.lines.indices[index...].first {
            roles.contains(scene.lines[$0].role)
        }
        // A run of unspoken directions can share a timestamp with the next reader
        // or with the learner. Never schedule an empty segment to reach that turn.
        let boundary = cue ?? scene.lines.count
        guard let first = (index..<boundary).first(where: { recording.lines[$0].spoken }) else {
            if let cue {
                move(to: cue)
                announceTurn()
            } else {
                complete()
            }
            return
        }
        if first != index { move(to: first) }
        let end = cue.map { recording.lines[$0].start } ?? recording.lines[boundary - 1].end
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
                    guard self.engine?.isRunning == true else {
                        self.interrupt()
                        return
                    }
                    self.stopAudio()
                    if model { return }
                    if let nextCue {
                        self.move(to: nextCue)
                        self.announceTurn()
                    } else {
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
                update(self)
            }
        }
    }

    private func stopAudio() {
        timer?.cancel()
        timer = nil
        playbackID = nil
        if betweenCues { betweenCues = false }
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
        savePosition()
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
