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

    static func load(_ id: String) -> TheatreScene? {
        guard let url = resource("scene", "json", in: id),
              let data = try? Data(contentsOf: url),
              let scene = try? JSONDecoder().decode(Self.self, from: data),
              scene.id == id, scene.roles.count == 2, scene.readers.count == 2,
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

struct TheatreArtwork: View {
    let scene: TheatreScene?
    let image: NSImage?

    var body: some View {
        Group {
            if let image {
                Image(nsImage: image).resizable().interpolation(.high).scaledToFit()
                    .accessibilityHidden(true)
            } else if let scene {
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
    private struct Entry: Identifiable {
        let id, fallback: String
        let scene: TheatreScene?
        let art: NSImage?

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
        Entry("hamlet", "Hamlet"),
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
        Entry("scandal", "The School for Scandal"),
        Entry("seagull", "The Seagull"),
        Entry("stoops", "She Stoops to Conquer"),
        Entry("tempest", "The Tempest"),
        Entry("twelfth", "Twelfth Night")
    ]

    let open: (TheatreScene) -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Theatre").font(.system(size: 28, weight: .semibold)).accessibilityAddTraits(.isHeader)
                    Text("Listen to a scene, then take either part. The other actor will wait for your lines.")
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
        let ready = scene?.audioURL != nil
        return Button {
            if let scene, ready { open(scene) }
        } label: {
            VStack(alignment: .leading, spacing: 7) {
                TheatreArtwork(scene: scene, image: entry.art)
                    .aspectRatio(16.0 / 9, contentMode: .fit).padding(.bottom, 6)
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(scene?.play ?? entry.fallback).font(.system(size: 16, weight: .semibold))
                        if let scene, ready { Text(scene.title).font(.system(size: 13)) }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(minHeight: 58, alignment: .topLeading)
                    Spacer(minLength: 0)
                    Image(systemName: "arrow.up.right").font(.system(size: 12)).foregroundStyle(.secondary)
                }
                if let scene, ready {
                    HStack {
                        Text(scene.author)
                        Spacer(minLength: 4)
                        Label(TheatreScene.time(scene.duration), systemImage: "clock").monospacedDigit()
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
