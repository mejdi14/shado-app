import Foundation

enum BreathingTechnique: String, CaseIterable, Identifiable {
    case resonance, box, sigh, alternate, belly, meditation

    static let guided = allCases.filter { $0 != .meditation }
    var id: String { rawValue }

    var title: String {
        switch self {
        case .resonance: return "resonance breathing"
        case .box: return "box breathing"
        case .sigh: return "physiological sigh"
        case .alternate: return "alternate nostril"
        case .belly: return "belly breathing"
        case .meditation: return "meditation"
        }
    }

    var instructions: String {
        switch self {
        case .resonance:
            return "breathe in and out gently for the same length of time. let one breath flow into the next."
        case .box:
            return "breathe in, pause, breathe out, then pause again. skip either hold whenever you need to."
        case .sigh:
            return "breathe in through your nose. take a smaller second sip of air through your nose, then exhale slowly through your mouth."
        case .alternate:
            return "gently close the opposite nostril. breathe in on the starting side, switch sides to breathe out and in, then switch back to breathe out."
        case .belly:
            return "rest a hand on your belly. feel it rise gently as you breathe in and settle as you breathe out."
        case .meditation:
            return "settle into a comfortable position. notice your natural breath and gently return to it when your attention wanders."
        }
    }
}

struct BreathingParameter: Identifiable {
    let id: String
    let title: String
    let value: Int
    let range: ClosedRange<Int>
    let unit: String
    let choices: [String]

    var displayValue: String {
        choices.isEmpty ? "\(value)\(unit)" : choices[value]
    }
}

struct BreathingPlan {
    struct Phase {
        let cue: String
        let seconds: Int
        let from: Double
        let to: Double

        init(_ cue: String, _ seconds: Int, _ from: Double, _ to: Double) {
            self.cue = cue
            self.seconds = seconds
            self.from = from
            self.to = to
        }
    }

    let technique: BreathingTechnique
    let parameters: [BreathingParameter]
    let phases: [Phase]
    let rounds: Int
    let cycleSeconds: Int
    var totalSeconds: Int { cycleSeconds * max(1, rounds) }

    var values: [String: Int] {
        Dictionary(uniqueKeysWithValues: parameters.map { ($0.id, $0.value) })
    }

    init(_ technique: BreathingTechnique, values: [String: Int] = [:]) {
        self.technique = technique
        var controls = [BreathingParameter]()
        func setting(_ id: String, _ title: String, _ initial: Int, _ range: ClosedRange<Int>,
                     unit: String = " s", choices: [String] = []) -> Int {
            let value = values[id].flatMap { range.contains($0) ? $0 : nil } ?? initial
            controls.append(BreathingParameter(id: id, title: title, value: value, range: range,
                                               unit: choices.isEmpty ? unit : "", choices: choices))
            return value
        }

        switch technique {
        case .resonance:
            let pace = setting("pace", "inhale and exhale", 5, 3...7)
            phases = [Phase("breathe in", pace, 0, 1), Phase("breathe out", pace, 1, 0)]
        case .box:
            let pace = setting("pace", "each side", 4, 2...6)
            let holds = setting("holds", "holds", 1, 0...1, choices: ["skip", "include"])
            phases = [
                Phase("breathe in", pace, 0, 1), Phase("hold", pace * holds, 1, 1),
                Phase("breathe out", pace, 1, 0), Phase("hold", pace * holds, 0, 0)
            ].filter { $0.seconds > 0 }
        case .sigh:
            let first = setting("inhale", "first inhale", 2, 2...3)
            let second = setting("sip", "second inhale", 1, 1...2)
            let out = setting("exhale", "exhale", 6, 6...9)
            phases = [
                Phase("breathe in", first, 0, 0.8), Phase("sip in", second, 0.8, 1),
                Phase("breathe out", out, 1, 0)
            ]
        case .alternate:
            let pace = setting("pace", "inhale and exhale", 4, 3...6)
            let side = setting("side", "start on", 0, 0...1, choices: ["left", "right"])
            let (first, other) = side == 0 ? ("left", "right") : ("right", "left")
            phases = [
                Phase("inhale \(first)", pace, 0, 1), Phase("exhale \(other)", pace, 1, 0),
                Phase("inhale \(other)", pace, 0, 1), Phase("exhale \(first)", pace, 1, 0)
            ]
        case .belly:
            let breath = setting("inhale", "inhale", 4, 3...6)
            let out = setting("exhale", "exhale", 5, 3...8)
            phases = [Phase("breathe in", breath, 0, 1), Phase("breathe out", out, 1, 0)]
        case .meditation:
            let minutes = setting("minutes", "duration", 5, 1...60, unit: " min")
            phases = [Phase("breathe naturally", minutes * 60, 0, 0)]
        }

        switch technique {
        case .meditation: rounds = 0
        case .sigh: rounds = setting("rounds", "rounds", 3, 1...5, unit: "")
        case .box, .alternate: rounds = setting("rounds", "rounds", 4, 1...20, unit: "")
        case .resonance, .belly: rounds = setting("rounds", "rounds", 6, 1...30, unit: "")
        }
        parameters = controls
        cycleSeconds = phases.reduce(0) { $0 + $1.seconds }
    }

    // The countdown and animation share half-open intervals, even when a tick skips phases.
    func position(at second: Int) -> (phase: Phase, offset: Int) {
        var offset = second % cycleSeconds
        for phase in phases {
            if offset < phase.seconds { return (phase, offset) }
            offset -= phase.seconds
        }
        return (phases[0], 0)
    }
}
