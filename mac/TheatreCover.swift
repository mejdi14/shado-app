import SwiftUI

/// A paper portrait, arranged from left to right. The gallery and play header
/// share the same ensemble. Inside a play the speaking parts choose the cast.
struct TheatreCover: View {
    private static let ensembles = [
        "asyoulike": ["Touchstone", "Celia", "Rosalind", "Orlando", "Jaques"],
        "cherry": ["Gaev", "Anya", "Ranevskaya", "Lopakhin", "Varya"],
        "cyrano": ["Christian", "Cyrano", "Roxane", "De Guiche"],
        "doll": ["Mrs Linde", "Krogstad", "Nora", "Torvald", "Doctor Rank"],
        "hamlet": ["Ghost", "Gertrude", "Hamlet", "Ophelia", "Claudius"],
        "ideal": ["Mrs. Cheveley", "Lady Chiltern", "Sir Robert Chiltern", "Lord Goring", "Mabel Chiltern"],
        "earnest": ["Algernon", "Cecily", "Lady Bracknell", "Gwendolen", "Jack"],
        "caesar": ["Antony", "Cassius", "Caesar", "Brutus", "Calpurnia"],
        "windermere": ["Lord Darlington", "Mrs. Erlynne", "Lady Windermere", "Lord Windermere", "Lord Augustus"],
        "macbeth": ["First Witch", "Macbeth", "Lady Macbeth", "Second Witch", "Third Witch"],
        "merchant": ["Jessica", "Bassanio", "Antonio", "Portia", "Shylock"],
        "dream": ["Oberon", "Titania", "Puck", "Bottom", "Hermia"],
        "ado": ["Claudio", "Hero", "Beatrice", "Benedick"],
        "pygmalion": ["Doolittle", "Pickering", "Eliza", "Higgins", "Mrs. Higgins"],
        "romeo": ["Mercutio", "Romeo", "Juliet", "Nurse"],
        "scandal": ["Lady Sneerwell", "Charles Surface", "Lady Teazle", "Sir Peter Teazle", "Joseph Surface"],
        "seagull": ["Arkadina", "Treplev", "Nina", "Trigorin", "Masha"],
        "stoops": ["Tony Lumpkin", "Marlow", "Kate Hardcastle", "Miss Neville", "Hastings"],
        "tempest": ["Caliban", "Miranda", "Prospero", "Ariel", "Ferdinand"],
        "twelfth": ["Feste", "Olivia", "Viola", "Orsino", "Malvolio"]
    ]

    private let scene: TheatreScene?
    private let ensemble: [String]?
    private let fullLength: Bool

    init(play: TheatreGallery.Entry) {
        scene = play.scene
        ensemble = Self.ensembles[play.id]
        fullLength = false
    }

    init(scene: TheatreScene?, fullLength: Bool = false) {
        self.scene = scene
        ensemble = nil
        self.fullLength = fullLength
    }

    private func leads(_ scene: TheatreScene) -> [String] {
        let cast = TheatreCast(scene, includeUnspoken: true)
        // Shared lines already count for each performer. Don't also draw the
        // group label, which can resolve to the same image as its first member.
        let ranked = cast.parts.filter { part in
            !TheatreCast.isNarrator(part) && !["All", "Chorus", "Cadets", "Tous", "Toutes"].contains(part) &&
                TheatreCast.namedSpeakers(for: part) == [part]
        }.sorted { cast.counts[$0, default: 0] > cast.counts[$1, default: 0] }
        guard ranked.count >= 3 else { return ranked }
        return [ranked[1], ranked[0], ranked[2]]
    }

    private var players: [TheatreStagePlayer] {
        guard let scene else { return [] }
        let blocking = TheatreStageBlocking(scene: scene, index: 0)
        let roles = ensemble ?? (blocking.excerpt ? scene.roles : leads(scene))
        return roles.prefix(5).map { TheatreStagePlayer($0, blocking: blocking) }.filter { $0.image != nil }
    }

    // Positions on a 160 × 90 sheet. The café poster extends the same
    // composition to 160 × 160 to show both figures down to their shoes.
    private typealias Mark = (x: CGFloat, top: CGFloat, height: CGFloat, depth: Double)
    private func marks(_ count: Int) -> [Mark] {
        switch count {
        case 1: return [(80, 2, 175, 0)]
        case 2: return [(53, 2, 156, 0), (107, 9, 149, 1)]
        case 3: return [(36, 10, 124, 0), (80, 1, 142, 2), (124, 6, 130, 1)]
        case 4: return [(28, 10, 110, 0), (62, 1, 122, 2), (97, 6, 119, 3), (131, 3, 113, 1)]
        default: return [(21, 6, 105, 2), (50, 11, 99, 0), (80, 1, 115, 3), (110, 8, 102, 0), (139, 4, 108, 1)]
        }
    }

    var body: some View {
        let cast = players
        let layout = marks(cast.count)
        GeometryReader { space in
            let scale = space.size.width / 160
            ZStack {
                if cast.isEmpty {
                    Image(systemName: "theatermasks").resizable().scaledToFit()
                        .foregroundStyle(.secondary).padding(10 * scale)
                }
                ForEach(cast.indices, id: \.self) { i in
                    if let image = cast[i].image {
                        let mark = layout[i]
                        let height = mark.height * scale
                        Image(nsImage: image).resizable().interpolation(.high)
                            .frame(width: height * image.size.width / image.size.height, height: height)
                            .position(x: mark.x * scale, y: mark.top * scale + height / 2)
                            .zIndex(mark.depth)
                    }
                }
            }
            .frame(width: space.size.width, height: space.size.height)
            .clipped()
        }
        .aspectRatio(fullLength ? 1 : 16.0 / 9, contentMode: .fit)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(cast.map(\.name).joined(separator: ", "))
    }
}
