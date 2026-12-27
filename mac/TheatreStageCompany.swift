import SwiftUI

struct TheatreStageCompany: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let blocking: TheatreStageBlocking
    private let cast: [TheatreStagePlayer]
    private let wing: [TheatreStagePlayer]
    private let learner: String?
    private let phase: TheatreRehearsal.Phase
    private let finished: Bool

    init(blocking: TheatreStageBlocking, phase: TheatreRehearsal.Phase, learner: String?) {
        self.blocking = blocking
        self.learner = learner
        cast = blocking.company.map { TheatreStagePlayer($0, blocking: blocking) }
        wing = blocking.wing.map { TheatreStagePlayer($0, blocking: blocking) }
        self.phase = phase
        finished = phase == .finished
    }

    var body: some View {
        GeometryReader { space in
            company(width: space.size.width, height: space.size.height)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("On stage: \((wing + cast).map(\.name).joined(separator: ", ")).")
        .accessibilityValue(finished ? "Complete" : learner.map { "Your cue as \($0)" } ?? blocking.cue)
    }

    // Reserve the same wing even when empty. Centre the rows whenever there's
    // enough margin to fit the narrator to their left.
    private func company(width: CGFloat, height: CGFloat) -> some View {
        let margin = blocking.excerpt ? 0 : min(width * 0.18, height * 0.62)
        let available = width - margin
        let split = cast.count >= 5 && available < CGFloat(cast.count) * height * 0.3
        let columns = max(1, split ? (cast.count + 1) / 2 : cast.count)
        let rowHeight = split ? height / 2 : height
        let slot = min(available / CGFloat(columns), rowHeight * 0.74)
        let span = slot * CGFloat(columns)
        let shift = max(0, margin - (width - span) / 2)
        return ZStack {
            VStack(spacing: 0) {
                row(cast.prefix(columns), slot: slot, height: rowHeight)
                if split { row(cast.dropFirst(columns), slot: slot, height: rowHeight) }
            }
            .offset(x: shift)
            if !wing.isEmpty {
                let solo = cast.isEmpty
                let room = solo ? width : margin
                let wingSlot = min(height * 0.74, room / CGFloat(wing.count))
                row(wing[...], slot: wingSlot, height: solo ? height : rowHeight)
                    .frame(height: height, alignment: .bottom)
                    .offset(x: solo ? 0 : shift - (span + margin) / 2)
            }
        }
        .frame(width: width, height: height)
    }

    private func row(_ players: ArraySlice<TheatreStagePlayer>, slot: CGFloat, height: CGFloat) -> some View {
        HStack(spacing: 0) {
            ForEach(players) { player in
                figure(player, width: slot, height: height)
            }
        }
    }

    private func figure(_ player: TheatreStagePlayer, width: CGFloat, height: CGFloat) -> some View {
        let active = !finished && blocking.speakers.contains(player.id)
        let mine = learner == player.id || learner == blocking.cue
        let playing = phase == .scene || phase == .model || (phase == .take && mine)
        let showName = width >= 68 && height >= 120
        let labelHeight: CGFloat = showName ? 23 : 15
        let lift = blocking.merchant?.balcony == true && player.id == "Jessica" ? height * 0.23 : 0
        let room = max(0, height - labelHeight - lift)
        return VStack(spacing: 0) {
            Group {
                if let image = player.image {
                    let scale = min(width * 0.9 / image.size.width, room * 0.97 / image.size.height)
                    let cutout = Image(nsImage: image).resizable().interpolation(.high)
                        .frame(width: image.size.width * scale, height: image.size.height * scale)
                    if active && playing && !reduceMotion {
                        TheatreStageGesture(cutout: cutout, tempo: 1 + Double(player.id.count % 5) * 0.07)
                    } else {
                        cutout
                    }
                } else {
                    VStack(spacing: 2) {
                        Image(systemName: "person.fill").resizable().scaledToFit()
                        Text(player.name).font(.system(size: 11)).lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .frame(maxHeight: room * 0.7)
                }
            }
            .frame(width: width * 0.9, height: room, alignment: .bottom)
            .saturation(active || finished ? 1 : 0.65)
            .opacity(active || finished ? 1 : 0.72)
            if active {
                HStack(spacing: 3) {
                    Image(systemName: mine ? "mic.fill" : "waveform")
                    if showName {
                        Text(mine ? "You" : player.name)
                            .lineLimit(1).minimumScaleFactor(0.85)
                    }
                }
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Color.ink)
                .frame(width: width * 0.96, height: labelHeight)
            } else {
                Color.clear.frame(height: labelHeight)
            }
        }
        .frame(width: width, height: height, alignment: .top)
        .help(player.name)
    }
}

// Only speaking figures get a clock. Their feet stay planted as the paper rocks.
private struct TheatreStageGesture<Cutout: View>: View {
    let cutout: Cutout
    let tempo: Double
    @State private var start = Date()

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30)) { tick in
            let t = tick.date.timeIntervalSince(start) * tempo
            let lean = 1.15 * sin(3.2 * t) + 0.48 * sin(7.7 * t) + 0.24 * sin(11 * t)
            cutout.rotationEffect(.degrees(lean), anchor: .bottom)
        }
    }
}
