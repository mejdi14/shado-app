import Foundation

enum TheatreScope: String, Codable {
    case scene, act, play
}

struct TheatreSelection {
    let scene: TheatreScene
    var play: TheatrePlay?
    var line = 0
    var part: String?
    var scope: TheatreScope = .scene
    var autoplay = false
}

extension TheatrePlay {
    private var bookmarkKey: String {
        id == "hamlet" ? "shadow-theatre-hamlet-act-1" : "shadow-theatre-\(id)"
    }

    private struct Bookmark: Codable {
        let id: String
        let line: Int
        let start: Double?
        let role, text, part: String?
        let scope: TheatreScope?
        // The original Hamlet Act I bookmark predates whole-play listening.
        var continuous: Bool?
    }

    var resume: TheatreSelection? {
        guard let data = UserDefaults.standard.data(forKey: bookmarkKey),
              let saved = try? JSONDecoder().decode(Bookmark.self, from: data),
              let item = scenes.first(where: { $0.id == saved.id }), let scene = item.content,
              scene.lines.indices.contains(saved.line) else { return nil }
        let cue = scene.lines[saved.line]
        // A script bookmark survives adding, replacing or losing the recording.
        // Only early Hamlet bookmarks need to identify the cue by timestamp.
        if saved.text != nil || saved.role != nil {
            guard saved.text == cue.text, saved.role == scene.roles[cue.role] else { return nil }
        } else {
            guard let start = saved.start, scene.recording?.lines[saved.line].start == start else { return nil }
        }
        let part = saved.part.flatMap { name in
            scenes.compactMap(\.content).contains { TheatreCast($0).roles[name] != nil } ? name : nil
        }
        var scope = saved.scope ?? (saved.continuous == true ? .act : .scene)
        if part != nil || (scope == .play && !canListen) ||
            (scope == .act && !acts.contains { $0.id == item.act && $0.canListen }) {
            scope = .scene
        }
        let autoplay = scope != .scene || scene.recording?.lines[saved.line].spoken == true
        return TheatreSelection(scene: scene, play: self, line: saved.line, part: part, scope: scope, autoplay: autoplay)
    }

    func remember(_ scene: TheatreScene, line: Int, part: String?, scope: TheatreScope) {
        let cue = scene.lines[line]
        let bookmark = Bookmark(id: scene.id, line: line, start: scene.recording?.lines[line].start,
                                role: scene.roles[cue.role], text: cue.text, part: part, scope: scope)
        if let data = try? JSONEncoder().encode(bookmark) {
            UserDefaults.standard.set(data, forKey: bookmarkKey)
        }
    }

    func clearResume() {
        UserDefaults.standard.removeObject(forKey: bookmarkKey)
    }
}
