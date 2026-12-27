import AppKit

struct TheatreScene: Identifiable {
    struct Line {
        let role: Int
        let text: String
    }

    // Only the original recordings have reader credits, time ranges and audio files.
    struct Recording: Decodable {
        struct Cue: Decodable {
            let role: Int
            let start, end: Double
            let text: String
        }

        let id, title, play, author, act: String
        let roles, readers: [String]
        let sourceURL, sourceRange, textURL: String
        let duration: Double
        let lines: [Cue]
    }

    let id, title, play, author, act: String
    let roles: [String]
    let lines: [Line]
    let recording: Recording?
    let artworkID: String

    private static func resource(_ name: String, _ ext: String, in id: String) -> URL? {
        Bundle.main.url(forResource: name, withExtension: ext, subdirectory: "Theatre/Scenes/\(id)")
    }

    var audioURL: URL? { Self.resource("audio", "mp3", in: id) }
    var isCafe: Bool { id == "cafe" }
    var cueCount: String { lines.count == 1 ? "1 cue" : "\(lines.count) cues" }

    static func load(_ id: String) -> TheatreScene? {
        guard let url = resource("scene", "json", in: id),
              let data = try? Data(contentsOf: url),
              let scene = try? JSONDecoder().decode(Recording.self, from: data),
              scene.id == id, !scene.roles.isEmpty, scene.readers.count == scene.roles.count,
              scene.roles.allSatisfy({ !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }),
              scene.duration > 0, scene.duration < 86400, !scene.lines.isEmpty else { return nil }
        var previousEnd = 0.0
        for line in scene.lines {
            guard scene.roles.indices.contains(line.role), line.start >= previousEnd,
                  line.end > line.start, line.end <= scene.duration + 0.1,
                  !line.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
            previousEnd = line.end
        }
        return TheatreScene(id: id, title: scene.title, play: scene.play, author: scene.author, act: scene.act,
                            roles: scene.roles, lines: scene.lines.map { Line(role: $0.role, text: $0.text) },
                            recording: scene, artworkID: id)
    }

    static func artwork(_ id: String) -> NSImage? {
        resource("scene", "png", in: id).flatMap(NSImage.init(contentsOf:))
    }

    static func time(_ seconds: Double) -> String {
        let whole = Int(seconds.rounded(.down))
        return String(format: "%d:%02d", whole / 60, whole % 60)
    }
}

struct TheatrePlay {
    struct Scene: Identifiable {
        let id: String
        let act, number: Int
        let content: TheatreScene?
        var label: String { Self.label(act, number) }

        static func label(_ act: Int, _ number: Int) -> String {
            "Act \(numeral(act)), Scene \(numeral(number))"
        }
    }

    struct Act: Identifiable {
        let id: Int
        let scenes: [Scene]
        var title: String { "Act \(numeral(id))" }
        var available: Bool { scenes.allSatisfy { $0.content != nil } }
        var cueCount: Int { scenes.reduce(0) { $0 + ($1.content?.lines.count ?? 0) } }
        var duration: Double? {
            let durations = scenes.compactMap { $0.content?.recording?.duration }
            return durations.count == scenes.count ? durations.reduce(0, +) : nil
        }
    }

    let excerpt: TheatreGallery.Entry
    let source, textURL: String?
    let acts: [Act]
    let scenes: [Scene]
    var id: String { excerpt.id }
    var title: String { excerpt.scene?.play ?? excerpt.fallback }
    var available: Bool { source != nil && acts.allSatisfy(\.available) }

    init(_ entry: TheatreGallery.Entry) {
        excerpt = entry
        let script = Script.load(entry)
        source = script?.source
        textURL = script?.textURL
        var items: [Scene] = []
        if entry.id == "hamlet" {
            // Preserve each slot, even if a recording is missing. Never skip a gap during playback.
            for number in 1...5 {
                let id = "hamlet-1-\(number)"
                let scene = TheatreScene.load(id)
                items.append(Scene(id: id, act: 1, number: number, content: scene?.audioURL == nil ? nil : scene))
            }
        }
        items += script?.scenes ?? []
        scenes = items
        acts = Dictionary(grouping: items, by: \.act).map { Act(id: $0.key, scenes: $0.value) }.sorted { $0.id < $1.id }
    }

    static func scriptURL(_ id: String) -> URL? {
        Bundle.main.url(forResource: id, withExtension: "json", subdirectory: "Theatre/Plays")
    }

    private struct Script {
        struct File: Decodable {
            struct Section: Decodable {
                let act, scene: Int
                let title: String
                let lines: [[String]]
            }

            let source, textURL: String
            let scenes: [Section]
        }

        let source, textURL: String
        let scenes: [Scene]

        static func load(_ entry: TheatreGallery.Entry) -> Script? {
            guard let url = scriptURL(entry.id), let data = try? Data(contentsOf: url),
                  let file = try? JSONDecoder().decode(File.self, from: data),
                  !file.source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  let link = URL(string: file.textURL), link.scheme == "https", link.host != nil,
                  !file.scenes.isEmpty else { return nil }
            var scenes: [Scene] = []
            let hamlet = entry.id == "hamlet"
            var act = hamlet ? 2 : 1
            var number = 0
            for section in file.scenes {
                let title = section.title.trimmingCharacters(in: .whitespacesAndNewlines)
                if number > 0, section.act == act + 1 {
                    act += 1
                    number = 0
                }
                number += 1
                guard section.act == act, section.scene == number, !title.isEmpty, !section.lines.isEmpty else { return nil }
                var roles: [String] = []
                var indices: [String: Int] = [:]
                var lines: [TheatreScene.Line] = []
                for pair in section.lines {
                    guard pair.count == 2 else { return nil }
                    let name = pair[0].trimmingCharacters(in: .whitespacesAndNewlines)
                    let text = pair[1].trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !name.isEmpty, !text.isEmpty else { return nil }
                    let role = indices[name] ?? roles.count
                    if role == roles.count {
                        indices[name] = role
                        roles.append(name)
                    }
                    lines.append(.init(role: role, text: text))
                }
                let id = "\(entry.id)-\(section.act)-\(section.scene)"
                let content = TheatreScene(id: id, title: title, play: entry.scene?.play ?? entry.fallback,
                                           author: entry.scene?.author ?? "", act: Scene.label(section.act, section.scene),
                                           roles: roles, lines: lines, recording: nil, artworkID: entry.id)
                scenes.append(Scene(id: id, act: section.act, number: section.scene, content: content))
            }
            if hamlet && Set(scenes.map(\.act)) != Set(2...5) { return nil }
            return Script(source: file.source, textURL: file.textURL, scenes: scenes)
        }
    }

    static func numeral(_ value: Int) -> String {
        guard (1...3999).contains(value) else { return String(value) }
        var n = value
        var result = ""
        for (unit, symbol) in [(1000, "M"), (900, "CM"), (500, "D"), (400, "CD"), (100, "C"),
                               (90, "XC"), (50, "L"), (40, "XL"), (10, "X"), (9, "IX"),
                               (5, "V"), (4, "IV"), (1, "I")] {
            while n >= unit {
                result += symbol
                n -= unit
            }
        }
        return result
    }
}
