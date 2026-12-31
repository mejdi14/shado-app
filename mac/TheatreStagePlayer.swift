import AppKit

struct TheatreStagePlayer: Identifiable {
    let id: String
    let image: NSImage?

    var name: String {
        switch id {
        case "MusicianLute": return "Lute player"
        case "MusicianViolin": return "Violinist"
        default: return id
        }
    }

    private static let casting: [String: [String: String]] = {
        guard let url = Bundle.main.url(forResource: "casting", withExtension: "json",
                                        subdirectory: "Theatre/Cast"),
              let data = try? Data(contentsOf: url),
              let entries = try? JSONDecoder().decode([String: [String: String]].self, from: data)
        else { return [:] }
        return entries
    }()

    private static let images: NSCache<NSString, NSImage> = {
        let cache = NSCache<NSString, NSImage>()
        cache.countLimit = 48
        cache.totalCostLimit = 96 * 1024 * 1024
        return cache
    }()

    init(_ role: String, blocking: TheatreStageBlocking) {
        id = role
        // The narrator belongs to the recording, even when Merchant supplies its own costumes.
        if TheatreCast.isNarrator(role) {
            let stem = blocking.narratorReader.flatMap { Self.casting["narrators"]?[$0] }
            image = stem.flatMap(Self.load) ?? Self.casting[blocking.playID]?[role].flatMap(Self.load)
                ?? Self.load("company/NarratorBook")
        } else if let merchant = blocking.merchant {
            image = merchant.costume(for: role).flatMap { Self.load("merchant/\($0)") }
                ?? Self.load("merchant/\(role)")
        } else {
            let play = Self.casting[blocking.playID]
            // Recordings sometimes credit both the character and the assumed
            // identity, e.g. “Viola (Cesario)”. Prefer an explicit costume.
            let plain = role.components(separatedBy: " (")[0]
            let stem = play?[role] ?? play?[plain]
            image = stem.flatMap(Self.load)
        }
    }

    private static func load(_ stem: String) -> NSImage? {
        let key = stem as NSString
        if let cached = images.object(forKey: key) { return cached }
        guard let url = Bundle.main.url(forResource: key.lastPathComponent, withExtension: "png",
                                        subdirectory: "Theatre/Cast/\(key.deletingLastPathComponent)"),
              let art = NSImage(contentsOf: url), art.isValid,
              art.size.width > 0, art.size.height > 0 else { return nil }
        images.setObject(art, forKey: key, cost: Int(art.size.width * art.size.height * 4))
        return art
    }
}
