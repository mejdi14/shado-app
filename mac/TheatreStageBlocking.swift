import Foundation

/// A destination cue is sufficient to reconstruct the stage, including after a jump.
struct TheatreStageBlocking {
    let playID: String
    let excerpt: Bool
    let company: [String]
    let wing: [String]
    let cue: String
    let speakers: Set<String>
    let merchant: MerchantBlocking?
    let narratorReader: String?

    init(scene: TheatreScene, index: Int) {
        playID = scene.id.hasPrefix("hamlet-1-") ? "hamlet" : scene.artworkID
        excerpt = scene.id == playID
        cue = scene.roles[scene.lines[index].role]
        if let recording = scene.recording,
           let narrator = recording.roles.firstIndex(where: TheatreCast.isNarrator),
           recording.readers.indices.contains(narrator) {
            narratorReader = recording.readers[narrator].trimmingCharacters(in: .whitespacesAndNewlines)
        } else {
            narratorReader = nil
        }
        merchant = MerchantBlocking(scene: scene, index: index)
        if let merchant {
            company = merchant.players
        } else if excerpt {
            // Keep the entire excerpt cast on stage together.
            company = scene.roles
        } else if scene.language == .french {
            // French scripts have no hand-authored entrances. Give the first
            // eight characters stable places and let other speakers use the wing.
            var seen = Set<String>()
            let actors = scene.roles.flatMap(TheatreCast.namedSpeakers).filter {
                !TheatreCast.isNarrator($0) && !["Tous", "Toutes"].contains($0) && seen.insert($0).inserted
            }
            company = Array(actors.prefix(8))
        } else {
            company = TheatreStageMarks(sceneID: scene.id, index: index).roles
        }
        let speaking = Self.members(of: cue, in: scene.id, onStage: company)
        speakers = Set(speaking)
        // The narrator, offstage calls and individual voices from the crowd share
        // a separate space. A short interjection never shifts the rest of the cast.
        let present = Set(company)
        wing = speaking.filter { !present.contains($0) }
    }

    private static func members(of cue: String, in scene: String, onStage cast: [String]) -> [String] {
        let group: [String]
        switch (scene, cue) {
        case ("caesar-3-2", "All"), ("caesar-3-2", "Citizens"), ("caesar-3-2", "Several Citizens"):
            group = cast.filter { $0.hasSuffix(" Citizen") }
        case ("dream-3-1", "All"):
            group = ["Peaseblossom", "Cobweb", "Moth", "Mustardseed"]
        case ("macbeth-4-1", "All"):
            group = cast.filter { $0.hasSuffix(" Witch") }
        case ("macbeth-5-8", "All"):
            group = cast.filter { $0 != "Malcolm" }
        case ("hamlet-5-1", "All"):
            group = cast.filter { $0 != "Laertes" && $0 != "Hamlet" }
        case ("hamlet-5-2", "All"):
            group = cast.filter { $0 != "Claudius" && $0 != "Hamlet" }
        case ("stoops-1-2", "All"):
            group = cast.filter { $0.hasSuffix(" Fellow") }
        case ("stoops-2-1", "All"):
            group = cast.filter { $0 != "Mr. Hardcastle" }
        case ("cyrano-2-9", "All"), ("cyrano-4-2", "All"), ("cyrano-4-6", "All"),
             (_, "Cadets"), (_, "Several Gascons"):
            group = cast.filter { $0.hasSuffix("Cadet") }
        case (_, "All"), (_, "Cries from All"), (_, "Tous"), (_, "Toutes"):
            group = cast
        case (_, "All the Women"):
            group = cast.filter { $0.hasSuffix("Actress") }
        case (_, "Pages"):
            group = cast.filter { $0.hasSuffix(" Page") }
        case (_, "Poets"):
            group = cast.filter { $0.hasSuffix(" Poet") }
        case (_, "Sisters"):
            group = cast.filter { $0.hasPrefix("Sister ") }
        default:
            group = TheatreCast.namedSpeakers(for: cue)
        }
        return group.isEmpty ? [cue] : group
    }
}
