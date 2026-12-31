import AppKit
import AVFoundation
import Combine

@MainActor final class BreathingSession: ObservableObject {
    enum Status { case idle, preparing, running, paused, completed }

    struct Sample {
        let elapsed: Double
        let fullness: Double
        let phaseProgress: Double
        let progress: Double
    }

    private static let preparation = 3
    private static let soundKey = "shadow-breathing-sound"
    private static func key(_ technique: BreathingTechnique) -> String {
        "shadow-breathing-\(technique.rawValue)"
    }

    @Published private var plan = BreathingPlan(.resonance)
    @Published private var second = 0
    @Published private(set) var status = Status.idle
    @Published var soundEnabled = UserDefaults.standard.object(forKey: soundKey) as? Bool ?? false {
        didSet {
            if !soundEnabled { silence() }
            UserDefaults.standard.set(soundEnabled, forKey: Self.soundKey)
        }
    }

    private let clock = SuspendingClock()
    private var origin: SuspendingClock.Instant?
    private var frozen = Duration.zero
    private var ticker: Task<Void, Never>?
    private var player: AVAudioPlayer?
    private var interruptions: AnyCancellable?

    init() {
        plan = Self.load(.resonance)
        let workspace = NSWorkspace.shared.notificationCenter
        interruptions = workspace.publisher(for: NSWorkspace.willSleepNotification)
            .merge(with: workspace.publisher(for: NSWorkspace.sessionDidResignActiveNotification),
                   NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification),
                   NotificationCenter.default.publisher(for: NSApplication.didHideNotification))
            .sink { [weak self] _ in self?.pause() }
    }

    deinit {
        ticker?.cancel()
        player?.stop()
    }

    var technique: BreathingTechnique { plan.technique }
    var instructions: String {
        if technique == .box && plan.phases.count == 2 {
            return "breathe in and out for the same count, moving straight from one to the other without holding."
        }
        return technique.instructions
    }
    let safetyNote = "keep it comfortable. never force a hold. if you feel dizzy or uncomfortable, stop and return to normal breathing."
    var parameters: [BreathingParameter] { plan.parameters }
    var canEdit: Bool { status == .idle || status == .completed }
    var isTiming: Bool { status == .preparing || status == .running }
    var totalSeconds: Int { plan.totalSeconds }
    var totalCycles: Int { plan.rounds }
    var elapsedSeconds: Int { max(0, second - Self.preparation) }
    var remainingSeconds: Int { totalSeconds - elapsedSeconds }
    var progress: Double { Double(elapsedSeconds) / Double(totalSeconds) }
    var currentCycle: Int {
        guard second >= Self.preparation else { return 0 }
        return min(totalCycles, elapsedSeconds / plan.cycleSeconds + 1)
    }

    var phaseCue: String {
        switch status {
        case .idle: return "ready"
        case .preparing: return "get ready"
        case .running: return plan.position(at: elapsedSeconds).phase.cue
        case .paused: return "paused"
        case .completed: return "complete"
        }
    }

    var holding: Bool {
        guard technique != .meditation, status == .running else { return false }
        let phase = plan.position(at: elapsedSeconds).phase
        return phase.from == phase.to
    }

    var countdown: Int {
        guard status != .idle && status != .completed else { return 0 }
        if second < Self.preparation { return Self.preparation - second }
        let (phase, offset) = plan.position(at: elapsedSeconds)
        return phase.seconds - offset
    }

    private static func load(_ technique: BreathingTechnique) -> BreathingPlan {
        let data = UserDefaults.standard.data(forKey: key(technique))
        let values = data.flatMap { try? JSONDecoder().decode([String: Int].self, from: $0) }
        return BreathingPlan(technique, values: values ?? [:])
    }

    func select(_ technique: BreathingTechnique) {
        guard self.technique != technique else { return }
        stop()
        plan = Self.load(technique)
    }

    func setValue(_ value: Int, for parameter: BreathingParameter) {
        guard canEdit, let current = parameters.first(where: { $0.id == parameter.id }),
              current.range.contains(value), current.value != value else { return }
        stop()
        var values = plan.values
        values[parameter.id] = value
        plan = BreathingPlan(technique, values: values)
        if let data = try? JSONEncoder().encode(values) {
            UserDefaults.standard.set(data, forKey: Self.key(technique))
        }
    }

    func resetDefaults() {
        guard canEdit else { return }
        stop()
        UserDefaults.standard.removeObject(forKey: Self.key(technique))
        plan = BreathingPlan(technique)
    }

    func start() {
        guard canEdit else { return }
        stop()
        run()
    }

    func pause() {
        silence()
        guard let origin else { return }
        let duration = origin.duration(to: clock.now)
        cancelTimer()
        update(duration, playSound: false)
        if status != .completed {
            frozen = duration
            status = .paused
        }
    }

    func resume() {
        guard status == .paused else { return }
        run()
    }

    /// Call on disappearance or navigation. Only preferences survive.
    func stop() {
        cancelTimer()
        silence()
        frozen = .zero
        second = 0
        status = .idle
    }

    func replay() {
        stop()
        run()
    }

    /// Read from a TimelineView. The clock excludes preparation, paused time and sleep.
    func sample() -> Sample {
        let duration = origin?.duration(to: clock.now) ?? frozen
        let active = max(.zero, duration - .seconds(Self.preparation))
        let (whole, attoseconds) = active.components
        guard whole < totalSeconds else {
            return Sample(elapsed: Double(totalSeconds), fullness: 0, phaseProgress: 1, progress: 1)
        }
        let fraction = Double(attoseconds) / 1e18
        let elapsed = Double(whole) + fraction
        let (phase, offset) = plan.position(at: Int(whole))
        let t = (Double(offset) + fraction) / Double(phase.seconds)
        let eased = min(1, t * t * (3 - 2 * t))
        return Sample(elapsed: elapsed, fullness: phase.from + (phase.to - phase.from) * eased,
                      phaseProgress: t, progress: elapsed / Double(totalSeconds))
    }

    private func run() {
        let start = clock.now.advanced(by: .zero - frozen)
        origin = start
        update(frozen, playSound: false)
        // Wake on absolute second boundaries. Late wakeups jump directly to the current cue.
        ticker = Task { [weak self, clock] in
            while !Task.isCancelled, let second = self?.second {
                let deadline = start.advanced(by: .seconds(second + 1))
                do {
                    try await clock.sleep(until: deadline, tolerance: .milliseconds(5))
                } catch { return }
                guard !Task.isCancelled else { return }
                self?.update(start.duration(to: clock.now), playSound: true)
            }
        }
    }

    private func cancelTimer() {
        ticker?.cancel()
        ticker = nil
        origin = nil
    }

    private func update(_ duration: Duration, playSound: Bool) {
        let end = Self.preparation + totalSeconds
        second = min(end, Int(duration.components.seconds))
        let onTime = playSound && soundEnabled && duration - .seconds(second) < .milliseconds(250)
        if second == end {
            cancelTimer()
            frozen = .seconds(end)
            status = .completed
            if onTime { cue("Tink") }
        } else if second < Self.preparation {
            status = .preparing
        } else {
            status = .running
            let (phase, offset) = plan.position(at: elapsedSeconds)
            if onTime && offset == 0 {
                cue(phase.to > phase.from ? "Tink" : phase.to < phase.from ? "Pop" : "Morse")
            }
        }
    }

    private func silence() {
        player?.stop()
        player = nil
    }

    private func cue(_ name: String) {
        silence()
        let url = URL(fileURLWithPath: "/System/Library/Sounds/\(name).aiff")
        player = try? AVAudioPlayer(contentsOf: url)
        player?.volume = 0.18
        player?.play()
    }
}
