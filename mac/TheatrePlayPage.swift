import SwiftUI

struct TheatrePlayPage: View {
    let play: TheatrePlay
    let back: () -> Void
    let open: (TheatreSelection) -> Void

    var body: some View {
        GeometryReader { space in
            ScrollViewReader { reader in
                contents(reader, narrow: space.size.width < 510)
            }
        }
    }

    private func contents(_ reader: ScrollViewProxy, narrow: Bool) -> some View {
        let resume = play.resume
        return ScrollView {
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
                        if let author = play.excerpt.scene?.author { Text(author).foregroundStyle(.secondary) }
                        if play.available {
                            Text("\(play.acts.count) acts · \(play.scenes.count) scenes · \(play.acts.reduce(0) { $0 + $1.cueCount }) cues")
                                .monospacedDigit().foregroundStyle(.secondary)
                        }
                    }
                }
                if !play.acts.isEmpty {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 12) { actions(resume) }.fixedSize()
                        VStack(alignment: .leading, spacing: 10) { actions(resume) }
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
                        Text("Open a scene to take a role. Recorded performances pause for your lines.")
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
                                    open(TheatreSelection(scene: first, play: play, scope: .act, autoplay: true))
                                }
                            } label: {
                                Label("Listen through \(act.title)", systemImage: "play.fill")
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

    @ViewBuilder private func actions(_ resume: TheatreSelection?) -> some View {
        Button {
            if let first = play.scenes.first?.content {
                open(TheatreSelection(scene: first, play: play, scope: .play, autoplay: true))
            }
        } label: {
            Label("Listen to whole play", systemImage: "play.fill")
        }
        .buttonStyle(PillStyle(primary: true))
        .disabled(!play.canListen)
        if let resume {
            Button {
                open(resume)
            } label: {
                Label("Resume · \(resume.scene.act) · Cue \(resume.line + 1)", systemImage: "bookmark")
            }
            .buttonStyle(PillStyle())
            .help(resume.part.map { "Continue as \($0)" } ?? "Return to this cue")
        }
    }

    private func heading(_ title: String) -> some View {
        Text(title).font(.system(size: 20, weight: .semibold)).accessibilityAddTraits(.isHeader)
    }

    private func row(_ scene: TheatreScene?, label: String,
                     narrow: Bool, bookmarked: Bool = false) -> some View {
        Button {
            if let scene {
                open(TheatreSelection(scene: scene, play: scene.id == play.id ? nil : play))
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
