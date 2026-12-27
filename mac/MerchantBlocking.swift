import Foundation

/// A snapshot depends only on the destination cue, including for bookmarks and backwards jumps.
struct MerchantBlocking {
    enum Setting { case venice, belmont, court, moonlight }

    let setting: Setting
    let players: [String]
    let speaker: String
    let balcony: Bool
    let sceneID: String

    func costume(for role: String) -> String? {
        switch (sceneID, role) {
        case ("merchant-4-1", "Portia"), ("merchant-4-2", "Portia"): return "PortiaLawyer"
        case ("merchant-4-1", "Nerissa"), ("merchant-4-2", "Nerissa"): return "NerissaClerk"
        case ("merchant-2-6", "Jessica"): return "JessicaDisguised"
        default: return nil
        }
    }

    init?(scene: TheatreScene, index: Int) {
        guard scene.artworkID == "merchant", scene.lines.indices.contains(index) else { return nil }

        // Left to right. Ranges include the entrance direction and exclude the exit direction.
        // Every scripted scene ends with a spoken exit, unlike the two-reader recording.
        let curtain = scene.lines.count - 1
        var cast: [String] = []
        func place(_ name: String, from entrance: Int = 0, until exit: Int? = nil) {
            if index >= entrance && index < (exit ?? curtain) { cast.append(name) }
        }

        sceneID = scene.id
        switch sceneID {
        case "merchant":
            setting = .belmont
            cast = ["Portia", "Nerissa"]
        case "merchant-1-1":
            setting = .venice
            place("Salarino", until: 22)
            place("Antonio")
            place("Salanio", until: 22)
            place("Bassanio", from: 15)
            place("Gratiano", from: 15, until: 36)
            place("Lorenzo", from: 15, until: 36)
        case "merchant-1-2":
            setting = .belmont
            place("Portia")
            place("Nerissa")
            place("Servant", from: 38)
        case "merchant-1-3":
            setting = .venice
            place("Bassanio")
            place("Shylock", until: 61)
            place("Antonio", from: 19)
        case "merchant-2-1":
            setting = .belmont
            place("Nerissa")
            place("Portia")
            place("Morocco")
        case "merchant-2-2":
            setting = .venice
            place("Gobbo", from: 7, until: 63)
            place("Launcelot", until: 63)
            place("Bassanio", from: 40)
            place("Leonardo", from: 40, until: 69)
            place("Servant", from: 40, until: 42)
            place("Gratiano", from: 66)
        case "merchant-2-3":
            setting = .venice
            place("Jessica")
            place("Launcelot", until: 5)
        case "merchant-2-4":
            setting = .venice
            place("Salarino", until: 21)
            place("Gratiano")
            place("Lorenzo")
            place("Launcelot", from: 6, until: 15)
            place("Salanio", until: 21)
        case "merchant-2-5":
            setting = .venice
            place("Launcelot", until: 15)
            place("Shylock", until: 20)
            place("Jessica", from: 5)
        case "merchant-2-6":
            setting = .venice
            place("Gratiano")
            place("Salarino", until: 26)
            place("Lorenzo", from: 8, until: 26)
            place("Jessica", from: 10, until: 21)
            place("Jessica", from: 24, until: 26)
            place("Antonio", from: 26)
        case "merchant-2-7":
            setting = .belmont
            place("Portia")
            place("Morocco", until: 20)
        case "merchant-2-8":
            setting = .venice
            place("Salarino")
            place("Salanio")
        case "merchant-2-9":
            setting = .belmont
            place("Nerissa")
            place("Portia", from: 2)
            place("Arragon", from: 2, until: 22)
            // The curtain servitor gives way to the prince's train.
            place("Servant", until: 2)
            place("Servant", from: 26)
        case "merchant-3-1":
            setting = .venice
            place("Salanio", until: 33)
            place("Salarino", until: 33)
            place("Shylock", from: 10)
            place("Servant", from: 28, until: 33)
            place("Tubal", from: 31)
        case "merchant-3-2":
            setting = .belmont
            place("Nerissa")
            place("Gratiano")
            place("Portia")
            place("Singer", from: 18, until: 21)
            place("Bassanio")
            place("Salerio", from: 59)
            place("Lorenzo", from: 59)
            place("Jessica", from: 59)
        case "merchant-3-3":
            setting = .venice
            place("Salarino")
            place("Shylock", until: 7)
            place("Antonio")
            place("Gaoler")
        case "merchant-3-4":
            setting = .belmont
            place("Jessica", until: 12)
            place("Lorenzo", until: 12)
            place("Portia")
            place("Nerissa")
            place("Balthasar", until: 16)
        case "merchant-3-5":
            setting = .belmont
            place("Launcelot", until: 23)
            place("Jessica")
            place("Lorenzo", from: 9)
        case "merchant-4-1":
            setting = .court
            place("Salerio", until: 159)
            place("Shylock", from: 8, until: 155)
            place("Clerk", until: 159)
            place("Duke", until: 159)
            place("Portia", from: 56, until: 175)
            place("Nerissa", from: 37, until: 175)
            place("Antonio")
            place("Bassanio")
            place("Gratiano", until: 178)
        case "merchant-4-2":
            setting = .venice
            place("Portia")
            place("Nerissa")
            place("Gratiano", from: 2)
        case "merchant-5-1":
            setting = .moonlight
            place("MusicianLute", from: 30, until: 46)
            place("MusicianViolin", from: 30, until: 46)
            place("Lorenzo")
            place("Jessica")
            place("Stephano", from: 9, until: 27)
            place("Launcelot", from: 17, until: 25)
            place("Portia", from: 37)
            place("Bassanio", from: 56)
            place("Antonio", from: 56)
            place("Nerissa", from: 37)
            place("Gratiano", from: 56)
        default:
            return nil
        }

        speaker = scene.roles[scene.lines[index].role]
        // The narrator addresses the audience from the wing. “All” belongs to the ensemble.
        if speaker == "Narrator" { cast.insert(speaker, at: 0) }
        guard !cast.isEmpty, speaker == "All" || cast.contains(speaker) else { return nil }
        players = cast
        balcony = scene.id == "merchant-2-6" && (10..<21).contains(index)
    }
}
