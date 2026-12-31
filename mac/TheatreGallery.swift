import SwiftUI

// A shared cue belongs to each performer as well as the group.
struct TheatreCast {
    private(set) var parts: [String] = []
    private(set) var roles: [String: Set<Int>] = [:]
    private(set) var counts: [String: Int] = [:]

    init(_ scene: TheatreScene, includeUnspoken: Bool = false) {
        var countsByRole = Array(repeating: 0, count: scene.roles.count)
        // Recorded rehearsals skip silent cues. Paper covers and text-only scenes use the full script.
        if let recording = scene.recording, !includeUnspoken {
            for cue in recording.lines where cue.spoken { countsByRole[cue.role] += 1 }
        } else {
            for cue in scene.lines { countsByRole[cue.role] += 1 }
        }
        for index in scene.roles.indices where countsByRole[index] > 0 {
            let name = scene.roles[index]
            let members = Self.namedSpeakers(for: name)
            for part in [name] + members where !part.isEmpty {
                if roles[part] == nil { parts.append(part) }
                if roles[part, default: []].insert(index).inserted {
                    counts[part, default: 0] += countsByRole[index]
                }
            }
        }
    }

    // Role indices belong to a single scene. Only names carry across scenes.
    static func cueCounts(in scenes: [TheatreScene]) -> [String: Int] {
        scenes.reduce(into: [:]) { counts, scene in
            counts.merge(TheatreCast(scene).counts, uniquingKeysWith: +)
        }
    }

    static func isNarrator(_ role: String) -> Bool {
        ["Narrator", "Narrateur", "Narratrice"].contains(role)
    }

    // Rehearsal and staging must agree even if a speaker only has a shared line.
    static func namedSpeakers(for cue: String) -> [String] {
        switch cue {
        case "All the Marquises":
            return ["First Marquis", "Second Marquis"]
        case "Both Murderers":
            return ["First Murderer", "Second Murderer"]
        case "Cyrano and Roxane", "Gwendolen and Cecily", "Jack and Algernon":
            return cue.components(separatedBy: " and ")
        default:
            // Collective labels such as “Laughter and Cries” stay intact.
            return cue.split(whereSeparator: { $0 == "," || $0 == "&" })
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        }
    }
}

struct TheatreGallery: View {
    struct Entry: Identifiable {
        let id, title: String
        let author: String?
        let scene: TheatreScene?

        init(_ id: String, _ fallback: String) {
            self.id = id
            scene = TheatreScene.load(id)
            // A missing excerpt must not prevent opening the full script.
            let first = scene == nil && id.hasPrefix("fr") ? TheatreScene.transcript("\(id)-1-1") : nil
            title = scene?.play ?? first?.play ?? fallback
            author = scene?.author ?? first?.author
        }
    }

    private static let english = [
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
        Entry("cafe", "Scenes of Café Life"),
        Entry("scandal", "The School for Scandal"),
        Entry("seagull", "The Seagull"),
        Entry("stoops", "She Stoops to Conquer"),
        Entry("tempest", "The Tempest"),
        Entry("twelfth", "Twelfth Night")
    ]

    private static let french: [Entry] = {
        guard let root = Bundle.main.resourceURL?.appendingPathComponent("Theatre") else { return [] }
        func files(_ folder: String) -> [String] {
            (try? FileManager.default.contentsOfDirectory(atPath: root.appendingPathComponent(folder).path)) ?? []
        }

        // Include surviving excerpts from incomplete bundles. Numbered scene
        // directories (fr…-1-1) must never appear as additional plays.
        let scripts = files("Plays").filter { $0.hasSuffix(".json") }.map { String($0.dropLast(5)) }
        let ids = Set(scripts + files("Scenes")).filter { $0.wholeMatch(of: #/fr[a-z]+/#) != nil }
        let entries = ids.map { Entry($0, String($0.dropFirst(2)).capitalized) }
        let locale = Locale(identifier: "fr")
        func sortTitle(_ entry: Entry) -> String {
            entry.title.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: locale)
                .replacing(#/^(?:(?:la|le|les|un|une|des) |l['’])/#, with: "")
        }
        return entries.sorted { (sortTitle($0), $0.id) < (sortTitle($1), $1.id) }
    }()

    @AppStorage("shadow-theatre-language") private var language: TheatreLanguage = .english
    let openPlay: (TheatrePlay) -> Void
    let open: (TheatreScene) -> Void

    var body: some View {
        let plays = language == .english ? Self.english : Self.french
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Theatre").font(.system(size: 28, weight: .semibold)).accessibilityAddTraits(.isHeader)
                    Text("Listen to the full cast or choose one or more roles to rehearse. Your mic records your lines during playback.")
                        .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                Picker("Play language", selection: $language) {
                    ForEach(TheatreLanguage.allCases, id: \.self) { option in
                        Text(option.rawValue).tag(option)
                    }
                }
                .labelsHidden().pickerStyle(.segmented).fixedSize()
                if plays.isEmpty {
                    Label("No French plays are available. Rebuild Shadow Studio with the French Theatre files.",
                          systemImage: "theatermasks")
                        .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 232), spacing: 16)], spacing: 16) {
                        ForEach(plays) { entry in
                            card(entry)
                        }
                    }
                }
            }
            .padding(32)
            .frame(maxWidth: 1400, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .id(language)
    }

    private func card(_ entry: Entry) -> some View {
        let scene = entry.scene
        let cafe = entry.id == "cafe"
        let scripted = !cafe && TheatrePlay.scriptURL(entry.id) != nil
        let ready = scene != nil || scripted || entry.id == "hamlet"
        let excerpt = scene?.recording == nil ? "Text excerpt" : "Recorded excerpt"
        return Button {
            if cafe {
                if let scene { open(scene) }
            } else {
                openPlay(TheatrePlay(entry))
            }
        } label: {
            VStack(alignment: .leading, spacing: 7) {
                TheatreCover(play: entry).padding(.bottom, 6)
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(entry.title).font(.system(size: 16, weight: .semibold))
                        if cafe, let scene {
                            Text(scene.title)
                        } else if scripted {
                            Text(scene == nil ? "Full play" : "Full play · \(excerpt)")
                        } else if entry.id == "hamlet" {
                            Text(scene == nil ? "Act I" : "Act I · \(excerpt)")
                        } else if ready {
                            Text(excerpt)
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(minHeight: 58, alignment: .topLeading)
                    Spacer(minLength: 0)
                    Image(systemName: "arrow.up.right").font(.system(size: 12)).foregroundStyle(.secondary)
                }
                if ready {
                    HStack {
                        Text(entry.author ?? "Theatre")
                        Spacer(minLength: 4)
                        if cafe {
                            if let duration = scene?.recording?.duration {
                                Label(TheatreScene.time(duration), systemImage: "clock").monospacedDigit()
                            } else {
                                Text("Text only")
                            }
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
