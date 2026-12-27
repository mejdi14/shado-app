import SwiftUI

struct TheatreScene: Decodable, Identifiable {
    struct Line: Decodable {
        let role: Int
        let start, end: Double
        let text: String
    }

    let id, title, play, author, act: String
    let roles, readers: [String]
    let sourceURL, sourceRange, textURL: String
    let duration: Double
    let lines: [Line]

    private static func resource(_ name: String, _ ext: String, in id: String) -> URL? {
        Bundle.main.url(forResource: name, withExtension: ext, subdirectory: "Theatre/Scenes/\(id)")
    }

    var audioURL: URL? { Self.resource("audio", "mp3", in: id) }
    var isCafe: Bool { id == "cafe" }

    static func load(_ id: String) -> TheatreScene? {
        guard let url = resource("scene", "json", in: id),
              let data = try? Data(contentsOf: url),
              let scene = try? JSONDecoder().decode(Self.self, from: data),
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
        return scene
    }

    static func artwork(_ id: String) -> NSImage? {
        resource("scene", "png", in: id).flatMap(NSImage.init(contentsOf:))
    }

    static func time(_ seconds: Double) -> String {
        let whole = Int(seconds.rounded(.down))
        return String(format: "%d:%02d", whole / 60, whole % 60)
    }
}

// A shared cue has one recording, but belongs to each performer as well as the group.
struct TheatreCast {
    private(set) var parts: [String] = []
    private(set) var roles: [String: Set<Int>] = [:]

    init(_ scene: TheatreScene) {
        let speakers = Set(scene.lines.map(\.role))
        for index in scene.roles.indices where speakers.contains(index) {
            let name = scene.roles[index]
            let members = name.replacingOccurrences(of: " and ", with: " & ")
                .components(separatedBy: CharacterSet(charactersIn: ",&"))
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            for part in [name] + members where !part.isEmpty {
                if roles[part] == nil { parts.append(part) }
                roles[part, default: []].insert(index)
            }
        }
    }
}

struct TheatreArtwork: View {
    let scene: TheatreScene?
    let image: NSImage?

    var body: some View {
        Group {
            if let image, scene?.isCafe == true {
                // The middle 341 rows of the 736 × 1097 poster sit between the title and caption.
                Color.clear.aspectRatio(736.0 / 341, contentMode: .fit)
                    .overlay {
                        Image(nsImage: image).resizable().interpolation(.high).scaledToFill()
                    }
                    .clipped()
                    .accessibilityHidden(true)
            } else if let image {
                Image(nsImage: image).resizable().interpolation(.high).scaledToFit()
                    .accessibilityHidden(true)
            } else if let scene, scene.roles.count == 2 {
                TheatrePlaybill(scene: scene)
            } else {
                Image(systemName: "theatermasks").font(.system(size: 48, weight: .light))
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct TheatreGallery: View {
    struct Entry: Identifiable {
        let id, fallback: String
        let scene: TheatreScene?
        let art: NSImage?
        var available: TheatreScene? { scene?.audioURL == nil ? nil : scene }

        init(_ id: String, _ fallback: String) {
            self.id = id
            self.fallback = fallback
            scene = TheatreScene.load(id)
            art = TheatreScene.artwork(id)
        }
    }

    private static let plays = [
        Entry("asyoulike", "As You Like It"),
        Entry("cherry", "The Cherry Orchard"),
        Entry("cyrano", "Cyrano de Bergerac"),
        Entry("doll", "A Doll’s House"),
        Hamlet.excerpt,
        Entry("ideal", "An Ideal Husband"),
        Entry("earnest", "The Importance of Being Earnest"),
        Entry("caesar", "Julius Caesar"),
        Entry("windermere", "Lady Windermere’s Fan"),
        Entry("macbeth", "Macbeth"),
        Entry("merchant", "The Merchant of Venice"),
        Entry("dream", "A Midsummer Night’s Dream"),
        Entry("ado", "Much Ado About Nothing"),
        Entry("pygmalion", "Pygmalion"),
        Entry("romeo", "Romeo and Juliet"),
        Entry("cafe", "Scenes of Café Life"),
        Entry("scandal", "The School for Scandal"),
        Entry("seagull", "The Seagull"),
        Entry("stoops", "She Stoops to Conquer"),
        Entry("tempest", "The Tempest"),
        Entry("twelfth", "Twelfth Night")
    ]

    let openHamlet: () -> Void
    let open: (TheatreScene) -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Theatre").font(.system(size: 28, weight: .semibold)).accessibilityAddTraits(.isHeader)
                    Text("Listen to a scene or take a role. The other actors will wait for your lines.")
                        .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 232), spacing: 16)], spacing: 16) {
                    ForEach(Self.plays) { entry in
                        card(entry)
                    }
                }
            }
            .padding(32)
            .frame(maxWidth: 1400, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
    }

    private func card(_ entry: Entry) -> some View {
        let scene = entry.scene
        let isHamlet = entry.id == Hamlet.excerpt.id
        let art = isHamlet ? Hamlet.scenes.first?.art ?? entry.art : entry.art
        let ready = isHamlet || entry.available != nil
        return Button {
            if isHamlet { openHamlet() }
            else if let scene, ready { open(scene) }
        } label: {
            VStack(alignment: .leading, spacing: 7) {
                TheatreArtwork(scene: scene, image: art)
                    .aspectRatio(16.0 / 9, contentMode: .fit).padding(.bottom, 6)
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(scene?.play ?? entry.fallback).font(.system(size: 16, weight: .semibold))
                        if isHamlet {
                            Text("Act I · Five scenes")
                        } else if let scene, ready {
                            Text(scene.title)
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(minHeight: 58, alignment: .topLeading)
                    Spacer(minLength: 0)
                    Image(systemName: "arrow.up.right").font(.system(size: 12)).foregroundStyle(.secondary)
                }
                if ready {
                    HStack {
                        Text(scene?.author ?? "William Shakespeare")
                        Spacer(minLength: 4)
                        if let duration = isHamlet ? Hamlet.duration : scene?.duration {
                            Label(TheatreScene.time(duration), systemImage: "clock").monospacedDigit()
                        }
                    }.font(.system(size: 12)).foregroundStyle(.secondary)
                } else {
                    Text("Scene unavailable. Rebuild the app with its Theatre files.")
                        .font(.system(size: 12)).fixedSize(horizontal: false, vertical: true)
                }
            }
            .multilineTextAlignment(.leading)
            .padding(18)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .buttonStyle(TileStyle())
        .disabled(!ready)
        .accessibilityElement(children: .combine)
    }
}
