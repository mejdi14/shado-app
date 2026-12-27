import SwiftUI

struct MerchantStage: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private struct Player: Identifiable {
        let id: String
        let image: NSImage?
        var name: String {
            switch id {
            case "MusicianLute": return "Lute player"
            case "MusicianViolin": return "Violinist"
            default: return id
            }
        }

        private static let images = NSCache<NSString, NSImage>()

        init(_ role: String, costume: String?) {
            id = role
            image = costume.flatMap(Self.load) ?? Self.load(role)
        }

        private static func load(_ file: String) -> NSImage? {
            if let cached = images.object(forKey: file as NSString) { return cached }
            guard let url = Bundle.main.url(forResource: file, withExtension: "png",
                                            subdirectory: "Theatre/Cast/merchant"),
                  let art = NSImage(contentsOf: url), art.isValid,
                  art.size.width > 0, art.size.height > 0 else { return nil }
            images.setObject(art, forKey: file as NSString)
            return art
        }
    }

    private let blocking: MerchantBlocking
    private let cast: [Player]
    private let narrator: Player?
    private let names: String
    private let playing: Bool
    private let myTurn: Bool

    init?(blocking: MerchantBlocking, phase: TheatreRehearsal.Phase, myTurn: Bool) {
        let players = blocking.players.map { Player($0, costume: blocking.costume(for: $0)) }
        guard players.contains(where: { $0.image != nil }) else { return nil }
        self.blocking = blocking
        self.myTurn = myTurn
        playing = phase == .scene || phase == .model || phase == .take
        names = players.map(\.name).joined(separator: ", ")
        narrator = players.first { $0.id == "Narrator" }
        cast = players.filter { $0.id != "Narrator" }
    }

    var body: some View {
        GeometryReader { space in
            let width = min(space.size.width, space.size.height * 5)
            let height = space.size.height
            ZStack {
                MerchantScenery(setting: blocking.setting)
                company(width: width * 0.92, height: height * 0.94)
            }
            .frame(width: width, height: height)
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Color.line))
            .frame(maxWidth: .infinity)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("On stage: \(names).")
        .accessibilityValue(myTurn && !playing ? "Your cue as \(blocking.speaker)" : blocking.speaker)
    }

    // Leave room at the left for directions, so an aside never changes the actors' marks.
    private func company(width: CGFloat, height: CGFloat) -> some View {
        let wing = blocking.sceneID == "merchant" ? 0 : min(width * 0.16, height * 0.52)
        let available = width - wing
        let split = cast.count >= 5 && available < CGFloat(cast.count) * height * 0.28
        let columns = max(1, split ? (cast.count + 1) / 2 : cast.count)
        let rowHeight = split ? height / 2 : height
        let slot = min(available / CGFloat(columns), rowHeight * 0.72)
        let span = slot * CGFloat(columns)
        let shift = max(0, wing - (width - span) / 2)
        return ZStack {
            VStack(spacing: 0) {
                row(cast.prefix(columns), slot: slot, height: rowHeight)
                    .background(alignment: .bottom) {
                        if split {
                            let foot = Self.footRoom(slot, rowHeight)
                            RoundedRectangle(cornerRadius: 4)
                                .fill(Color.side)
                                .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color.line))
                                .frame(height: foot + 4)
                        }
                    }
                if split { row(cast.dropFirst(columns), slot: slot, height: rowHeight) }
            }
            .offset(x: shift)
            if let narrator {
                let solo = cast.isEmpty
                figure(narrator, width: solo ? width : wing, height: split ? rowHeight * 1.15 : height)
                    .frame(height: height, alignment: .bottom)
                    .offset(x: solo ? 0 : shift - (span + wing) / 2)
            }
        }
        .frame(width: width, height: height)
    }

    private static func footRoom(_ width: CGFloat, _ height: CGFloat) -> CGFloat {
        width >= 70 && height >= 130 ? 25 : 12
    }

    private func row(_ players: ArraySlice<Player>, slot: CGFloat, height: CGFloat) -> some View {
        HStack(spacing: 0) {
            ForEach(players) { player in
                figure(player, width: slot, height: height)
            }
        }
    }

    private func figure(_ player: Player, width: CGFloat, height: CGFloat) -> some View {
        let ensemble = blocking.speaker == "All"
        let active = ensemble || player.id == blocking.speaker
        let balcony = blocking.balcony && player.id == "Jessica"
        let foot = Self.footRoom(width, height)
        let lift = balcony ? height * 0.23 : 0
        let room = max(0, height - foot - lift)
        let shadowWidth = min(width * 0.78, room * 0.36)
        return ZStack(alignment: .bottom) {
            if balcony {
                VStack(spacing: 1) {
                    Capsule().fill(Color.ink.opacity(0.55)).frame(height: 3)
                    Rectangle().fill(Color.selected).frame(height: lift)
                }
                .frame(width: width * 0.94)
                .offset(y: -foot)
            }
            Ellipse().fill(Color.ink.opacity(active ? 0.26 : 0.13))
                .frame(width: shadowWidth, height: max(3, room * 0.035))
                .offset(y: -foot - lift + 2)
            Group {
                if let image = player.image {
                    let scale = min(width * 0.9 / image.size.width, room / image.size.height)
                    MerchantCutout(image: image, moving: active && playing && !reduceMotion,
                                   tempo: 1 + Double(player.id.count % 5) * 0.07)
                        .frame(width: image.size.width * scale, height: image.size.height * scale)
                } else {
                    VStack(spacing: 4) {
                        Image(systemName: "person.fill").resizable().scaledToFit()
                        Text(player.name).font(.system(size: 11)).lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .frame(maxHeight: room * 0.66)
                }
            }
            .frame(width: width * 0.9, height: room, alignment: .bottom)
            .saturation(active ? 1 : 0.65)
            .opacity(active ? 1 : 0.78)
            .offset(y: -foot - lift)
            if active {
                if foot >= 25 && !ensemble {
                    Text(myTurn && !playing ? "You" : player.id)
                        .font(.system(size: 11, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.85)
                        .foregroundStyle(Color.inkInverse)
                        .padding(.horizontal, 7).padding(.vertical, 3)
                        .background(Color.ink, in: Capsule())
                        .offset(y: -lift)
                } else {
                    Capsule().fill(Color.ink).frame(width: min(26, width * 0.65), height: 4)
                        .offset(y: -lift - foot / 2 + 2)
                }
            }
        }
        .frame(width: width, height: height, alignment: .bottom)
        .help(player.name)
    }
}

private struct MerchantCutout: View {
    @Environment(\.colorScheme) private var colorScheme
    let image: NSImage
    let moving: Bool
    let tempo: Double

    var body: some View {
        let figure = Image(nsImage: image).resizable().interpolation(.high).scaledToFit()
            .shadow(color: colorScheme == .dark ? Color.ink.opacity(0.55) : .clear, radius: 0.9)
        if moving {
            MerchantGesture(cutout: figure, tempo: tempo)
        } else {
            figure
        }
    }
}

// Only the speaking paper figure gets a clock. A fresh turn starts upright.
private struct MerchantGesture<Cutout: View>: View {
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
