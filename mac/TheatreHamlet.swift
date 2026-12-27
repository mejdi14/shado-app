import SwiftUI

enum Hamlet {
    static let excerpt = TheatreGallery.Entry("hamlet", "Hamlet")
    static let scenes = ["I", "II", "III", "IV", "V"].enumerated().map { index, numeral in
        TheatreGallery.Entry("hamlet-1-\(index + 1)", "Act I, Scene \(numeral)")
    }

    static let duration: Double? = {
        let playable = scenes.compactMap(\.available)
        guard playable.count == scenes.count else { return nil }
        return playable.compactMap { $0.recording?.duration }.reduce(0, +)
    }()

    static func index(of scene: TheatreScene) -> Int? {
        scenes.firstIndex { $0.id == scene.id }
    }

    // Only the Act I cue and listening choices persist. The excerpt has its own independent stage.
    private static let key = "shadow-theatre-hamlet-act-1"
    private struct Bookmark: Codable {
        let id: String
        let line: Int
        let start: Double
        let part: String?
        let continuous: Bool
    }

    static var resume: TheatreSelection? {
        guard let data = UserDefaults.standard.data(forKey: key),
              let saved = try? JSONDecoder().decode(Bookmark.self, from: data),
              let scene = scenes.first(where: { $0.id == saved.id })?.available,
              scene.lines.indices.contains(saved.line), scene.recording?.lines[saved.line].start == saved.start else { return nil }
        let part = saved.part.flatMap { name in
            scenes.compactMap(\.scene).contains { TheatreCast($0).roles[name] != nil } ? name : nil
        }
        return TheatreSelection(scene: scene, line: saved.line, part: part,
                                continuous: saved.continuous && part == nil && duration != nil, autoplay: true)
    }

    static func remember(_ scene: TheatreScene, line: Int, part: String?, continuous: Bool) {
        guard let start = scene.recording?.lines[line].start else { return }
        let bookmark = Bookmark(id: scene.id, line: line, start: start,
                                part: part, continuous: continuous)
        if let data = try? JSONEncoder().encode(bookmark) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }

    static func clearResume() {
        UserDefaults.standard.removeObject(forKey: key)
    }
}

struct TheatreSelection {
    let scene: TheatreScene
    var line = 0
    var part: String?
    var continuous = false
    var autoplay = false
}

struct HamletPage: View {
    let back: () -> Void
    let open: (TheatreSelection) -> Void
    private let resume = Hamlet.resume

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                Button(action: back) {
                    Label("Theatre", systemImage: "chevron.left")
                }
                .buttonStyle(PillStyle(compact: true))
                .keyboardShortcut(.cancelAction)
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("Hamlet").font(.system(size: 28, weight: .semibold)).accessibilityAddTraits(.isHeader)
                        Text("William Shakespeare").foregroundStyle(.secondary)
                    }
                    Spacer()
                    if let resume {
                        Button {
                            open(resume)
                        } label: {
                            Label("Resume · \(resume.scene.act) · Line \(resume.line + 1)", systemImage: "bookmark")
                        }
                        .buttonStyle(PillStyle())
                        .help(resume.part.map { "Continue as \($0)" } ?? "Continue listening from this line")
                    }
                    Button {
                        if let first = Hamlet.scenes.first?.available {
                            open(TheatreSelection(scene: first, continuous: true, autoplay: true))
                        }
                    } label: {
                        Label("Listen through Act I", systemImage: "play.fill")
                    }
                    .buttonStyle(PillStyle(primary: true))
                    .disabled(Hamlet.duration == nil)
                }
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text("Act I").font(.system(size: 20, weight: .semibold)).accessibilityAddTraits(.isHeader)
                        if let duration = Hamlet.duration {
                            Text("5 scenes · \(TheatreScene.time(duration))").monospacedDigit().foregroundStyle(.secondary)
                        }
                    }
                    Text(Hamlet.duration == nil
                         ? "Rebuild with all five scene files to listen through Act I. Available scenes can still be opened."
                         : "Open a scene to listen or choose a role. Playback pauses for your lines.")
                        .foregroundStyle(.secondary)
                    VStack(spacing: 0) {
                        ForEach(Hamlet.scenes) { entry in
                            if entry.id != Hamlet.scenes.first?.id { Divider().padding(.horizontal, 10) }
                            row(entry)
                        }
                    }
                    .padding(6).panel()
                }
                VStack(alignment: .leading, spacing: 10) {
                    Text("Excerpt").font(.system(size: 20, weight: .semibold)).accessibilityAddTraits(.isHeader)
                    row(Hamlet.excerpt).padding(6).panel()
                }
            }
            .padding(32)
            .frame(maxWidth: 960, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
    }

    private func row(_ entry: TheatreGallery.Entry) -> some View {
        let scene = entry.scene
        let isResume = entry.id == resume?.scene.id
        return Button {
            if let scene = entry.available { open(TheatreSelection(scene: scene)) }
        } label: {
            HStack(spacing: 18) {
                TheatreArtwork(scene: scene, image: entry.art)
                    .frame(width: 128, height: 72)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                VStack(alignment: .leading, spacing: 5) {
                    Text(scene?.act ?? entry.fallback).font(.system(size: 12)).foregroundStyle(.secondary)
                    Text(scene?.title ?? (entry.id == Hamlet.excerpt.id ? "Rich Gifts" : "Scene unavailable"))
                        .font(.system(size: 16, weight: .semibold))
                }
                Spacer()
                if entry.available == nil {
                    Text("Unavailable · Check the scene files").foregroundStyle(.secondary)
                } else if let scene {
                    if isResume {
                        Image(systemName: "bookmark.fill").accessibilityLabel("Last position")
                    }
                    if let recording = scene.recording { Text(TheatreScene.time(recording.duration)).monospacedDigit() }
                    Image(systemName: "chevron.right").font(.system(size: 12)).foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(RowStyle(pad: 8))
        .disabled(entry.available == nil)
        .accessibilityElement(children: .combine)
    }
}
