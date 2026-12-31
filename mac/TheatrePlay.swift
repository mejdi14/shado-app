import Foundation
import AVFoundation

enum TheatreLanguage: String, CaseIterable {
    case english = "English"
    case french = "French"
}

struct TheatreScene: Identifiable {
    struct Line {
        let role: Int
        let text: String
    }

    struct Recording: Decodable {
        struct Cue: Decodable {
            let role: Int
            let start, end: Double
            let text: String
            var spoken: Bool { end > start }
        }

        let id, title, play, author, act: String
        let roles, readers: [String]
        let sourceURL, sourceRange, textURL: String
        let duration: Double
        let lines: [Cue]

        func matches(roles: [String], lines: [Line]) -> Bool {
            self.roles == roles && self.lines.count == lines.count &&
                zip(self.lines, lines).allSatisfy { $0.role == $1.role && $0.text == $1.text }
        }

        // Check the file header before offering continuous playback. The script remains
        // usable when the recording is absent, incomplete or has no spoken cues.
        var playable: Bool {
            guard readers.count == roles.count, duration > 0, duration < 86400,
                  let url = resource("audio", "mp3", in: id),
                  let file = try? AVAudioFile(forReading: url) else { return false }
            let rate = file.processingFormat.sampleRate
            let frames = Double(file.length)
            guard rate > 0, rate <= 384000, frames > 0,
                  frames / rate >= duration - 0.15 else { return false }
            var previousEnd = 0.0
            var hasSpeech = false
            for cue in lines {
                guard cue.start >= previousEnd, cue.end >= cue.start, cue.end <= duration + 0.1 else { return false }
                previousEnd = cue.end
                if cue.spoken {
                    guard (cue.start * rate).rounded() < min((cue.end * rate).rounded(), frames) else { return false }
                    hasSpeech = true
                }
            }
            return hasSpeech && frames / rate >= previousEnd - 0.15
        }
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
    var language: TheatreLanguage { artworkID.hasPrefix("fr") ? .french : .english }
    var isCafe: Bool { id == "cafe" }
    var cueCount: String { lines.count == 1 ? "1 cue" : "\(lines.count) cues" }

    static func transcript(_ id: String) -> Recording? {
        guard let url = resource("scene", "json", in: id),
              let data = try? Data(contentsOf: url),
              let scene = try? JSONDecoder().decode(Recording.self, from: data),
              scene.id == id, !scene.roles.isEmpty, !scene.lines.isEmpty,
              scene.roles.allSatisfy({ !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }),
              scene.lines.allSatisfy({ scene.roles.indices.contains($0.role) &&
                  !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) else { return nil }
        return scene
    }

    static func load(_ id: String) -> TheatreScene? {
        guard let scene = transcript(id) else { return nil }
        return TheatreScene(id: id, title: scene.title, play: scene.play, author: scene.author, act: scene.act,
                            roles: scene.roles, lines: scene.lines.map { Line(role: $0.role, text: $0.text) },
                            recording: scene.playable ? scene : nil, artworkID: id)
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
        var canListen: Bool { scenes.allSatisfy { $0.content?.recording != nil } }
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
    var canListen: Bool { available && acts.allSatisfy(\.canListen) }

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
                items.append(Scene(id: id, act: 1, number: number, content: TheatreScene.load(id)))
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
                let recording = TheatreScene.transcript(id).flatMap {
                    $0.matches(roles: roles, lines: lines) && $0.playable ? $0 : nil
                }
                let content = TheatreScene(id: id, title: title, play: entry.scene?.play ?? entry.fallback,
                                           author: entry.scene?.author ?? "", act: Scene.label(section.act, section.scene),
                                           roles: roles, lines: lines, recording: recording, artworkID: entry.id)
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
