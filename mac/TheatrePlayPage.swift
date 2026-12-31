import SwiftUI

struct TheatrePlayPage: View {
    let play: TheatrePlay
    let back: () -> Void
    let open: (TheatreSelection) -> Void

    private let resume: TheatreSelection?
    @State private var parts: Set<String>
    @State private var choosingRoles = false

    init(play: TheatrePlay, back: @escaping () -> Void, open: @escaping (TheatreSelection) -> Void) {
        self.play = play
        self.back = back
        self.open = open
        let saved = play.resume
        resume = saved
        _parts = State(initialValue: saved?.parts ?? [])
    }

    var body: some View {
        GeometryReader { space in
            ScrollViewReader { reader in
                contents(reader, narrow: space.size.width < 510)
            }
        }
    }

    private func contents(_ reader: ScrollViewProxy, narrow: Bool) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                HStack {
                    Button(action: back) {
                        Label("Theatre", systemImage: "chevron.left")
                    }
                    .buttonStyle(PillStyle(compact: true))
                    .keyboardShortcut(.cancelAction)
                    Spacer()
                    if play.acts.count > 1 {
                        Menu("Go to act") {
                            ForEach(play.acts) { act in
                                Button(act.title) { reader.scrollTo(act.id, anchor: .top) }
                            }
                        }
                        .menuStyle(.borderlessButton)
                        .fixedSize()
                    }
                }

                let header = narrow ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
                                    : AnyLayout(HStackLayout(spacing: 18))
                header {
                    TheatreCover(play: play.excerpt).frame(width: 192)
                    VStack(alignment: .leading, spacing: 5) {
                        Text(play.title).font(.system(size: 28, weight: .semibold)).accessibilityAddTraits(.isHeader)
                        if let author = play.excerpt.author { Text(author).foregroundStyle(.secondary) }
                        if play.available {
                            let acts = play.acts.count == 1 ? "1 act" : "\(play.acts.count) acts"
                            let scenes = play.scenes.count == 1 ? "1 scene" : "\(play.scenes.count) scenes"
                            Text("\(acts) · \(scenes) · \(play.acts.reduce(0) { $0 + $1.cueCount }) cues")
                                .monospacedDigit().foregroundStyle(.secondary)
                        }
                    }
                }
                if !play.acts.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        roleSelection
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: 12) { actions }.fixedSize()
                            VStack(alignment: .leading, spacing: 10) { actions }
                        }
                    }
                }
                VStack(alignment: .leading, spacing: 5) {
                    if !play.available {
                        Label("The full play is unavailable. Rebuild with all its Theatre files to restore missing scenes.",
                              systemImage: "exclamationmark.circle")
                    }
                    if play.scenes.contains(where: { $0.content != nil && $0.content?.recording == nil }) {
                        Label("Some scenes have no usable recording. You can still read them and record your lines.",
                              systemImage: "text.book.closed")
                    }
                    if let source = play.source {
                        Text(verbatim: source).font(.system(size: 12)).foregroundStyle(.secondary).textSelection(.enabled)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)

                VStack(alignment: .leading, spacing: 10) {
                    heading(play.excerpt.scene?.recording == nil ? "Excerpt" : "Recorded excerpt")
                    row(play.excerpt.scene, label: play.excerpt.scene?.act ?? "Excerpt", narrow: narrow)
                        .padding(6).panel()
                }

                ForEach(play.acts) { act in
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 3) {
                                heading(act.title)
                                let count = act.scenes.count == 1 ? "1 scene" : "\(act.scenes.count) scenes"
                                let time = act.duration.map { " · \(TheatreScene.time($0))" } ?? ""
                                Text(act.available ? "\(count) · \(act.cueCount) cues\(time)" : "\(count) · Incomplete")
                                    .font(.system(size: 12)).monospacedDigit().foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 0)
                            Button {
                                if let first = act.scenes.first?.content {
                                    open(TheatreSelection(scene: first, play: play, parts: parts, scope: .act, autoplay: true))
                                }
                            } label: {
                                Label(parts.isEmpty ? "Listen through \(act.title)" : "Rehearse \(act.title)", systemImage: "play.fill")
                            }
                            .buttonStyle(PillStyle(compact: true))
                            .disabled(!act.canListen)
                        }
                        VStack(spacing: 0) {
                            ForEach(act.scenes) { item in
                                if item.id != act.scenes.first?.id { Divider().padding(.horizontal, 10) }
                                row(item.content, label: item.label, narrow: narrow,
                                    bookmarked: item.id == resume?.scene.id)
                            }
                        }
                        .padding(6).panel()
                    }
                    .id(act.id)
                }
            }
            .padding(narrow ? 16 : 28)
            .frame(maxWidth: 960, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
    }

    @ViewBuilder private var roleSelection: some View {
        let names = parts.sorted().joined(separator: ", ")
        HStack(spacing: 10) {
            Button {
                choosingRoles = true
            } label: {
                Label(parts.isEmpty ? "Choose roles" : "Your roles · \(parts.count)", systemImage: "person.2")
            }
            .buttonStyle(PillStyle(compact: true))
            .fixedSize()
            .popover(isPresented: $choosingRoles) {
                let scenes = play.scenes.compactMap(\.content)
                TheatreRolePicker(counts: TheatreCast.cueCounts(in: scenes), selected: parts,
                                  recorded: scenes.contains { $0.recording != nil }) {
                    parts = $0
                    choosingRoles = false
                }
            }
            if !parts.isEmpty {
                Text(names).fontWeight(.medium).lineLimit(2).help(names)
            }
        }
        Text(parts.isEmpty
             ? "Listen to the full cast or choose roles for the play, an act or a scene."
             : "Starting or resuming playback automatically records your lines. Clear roles to listen only.")
            .font(.system(size: 12)).foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private var actions: some View {
        Button {
            if let first = play.scenes.first?.content {
                open(TheatreSelection(scene: first, play: play, parts: parts, scope: .play, autoplay: true))
            }
        } label: {
            Label(parts.isEmpty ? "Listen to whole play" : "Rehearse whole play", systemImage: "play.fill")
        }
        .buttonStyle(PillStyle(primary: true))
        .disabled(!play.canListen)
        if let resume {
            Button {
                var selection = resume
                selection.parts = parts
                open(selection)
            } label: {
                Label("Resume · \(resume.scene.act) · Cue \(resume.line + 1)", systemImage: "bookmark")
            }
            .buttonStyle(PillStyle())
            .help(parts.isEmpty ? "Return to this cue" : "Resume with automatic recording for your roles")
        }
    }

    private func heading(_ title: String) -> some View {
        Text(title).font(.system(size: 20, weight: .semibold)).accessibilityAddTraits(.isHeader)
    }

    private func row(_ scene: TheatreScene?, label: String,
                     narrow: Bool, bookmarked: Bool = false) -> some View {
        Button {
            if let scene {
                let excerpt = scene.id == play.id
                let selected = excerpt ? parts.intersection(TheatreCast(scene).parts) : parts
                open(TheatreSelection(scene: scene, play: excerpt ? nil : play, parts: selected))
            }
        } label: {
            HStack(spacing: narrow ? 8 : 12) {
                TheatreCover(scene: scene).frame(width: narrow ? 80 : 112)
                VStack(alignment: .leading, spacing: 4) {
                    Text(label).font(.system(size: 12)).foregroundStyle(.secondary)
                    Text(scene?.title ?? "Scene unavailable").font(.system(size: 15, weight: .semibold))
                        .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                    if narrow, let scene {
                        Text("\(scene.cueCount) · \(scene.recording.map { TheatreScene.time($0.duration) } ?? "Text only")")
                            .font(.system(size: 12)).monospacedDigit().foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 0)
                if let scene {
                    if bookmarked { Image(systemName: "bookmark.fill").accessibilityLabel("Last position") }
                    if !narrow {
                        VStack(alignment: .trailing, spacing: 3) {
                            Text(scene.cueCount)
                            if let recording = scene.recording { Text(TheatreScene.time(recording.duration)) }
                            else { Text("Text only") }
                        }
                        .font(.system(size: 12)).monospacedDigit().foregroundStyle(.secondary).fixedSize()
                    }
                    Image(systemName: "chevron.right").font(.system(size: 12)).foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(RowStyle(pad: 9))
        .disabled(scene == nil)
        .accessibilityElement(children: .combine)
    }
}
