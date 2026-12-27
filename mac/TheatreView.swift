import SwiftUI

struct TheatreView: View {
    @State private var selection: TheatreSelection?
    @State private var play: TheatrePlay?

    var body: some View {
        Group {
            if let selection {
                TheatreStage(selection: selection, backLabel: play?.title ?? "Theatre") {
                    self.selection = nil
                }
            } else if let play {
                TheatrePlayPage(play: play, back: { self.play = nil }) { selection = $0 }
            } else {
                TheatreGallery(openPlay: { play = $0 }) { selection = TheatreSelection(scene: $0) }
            }
        }
        .font(.system(size: 13))
        .foregroundStyle(Color.ink)
    }
}

private struct TheatreStage: View {
    @Environment(\.isEnabled) private var isEnabled
    @StateObject private var rehearsal: TheatreRehearsal
    @State private var credits = false
    @State private var showingPoster = false
    private let backLabel: String
    private let back: () -> Void
    private var scene: TheatreScene { rehearsal.scene }
    private var finished: Bool { rehearsal.phase == .finished }

    @MainActor init(selection: TheatreSelection, backLabel: String, back: @escaping () -> Void) {
        _rehearsal = StateObject(wrappedValue: TheatreRehearsal(selection))
        self.backLabel = backLabel
        self.back = back
    }

    var body: some View {
        GeometryReader { space in
            let compact = space.size.height < 720
            VStack(spacing: compact ? 14 : 22) {
                header(stageHeight: space.size.height).fixedSize(horizontal: false, vertical: true)
                TheatreArtwork(scene: scene, image: rehearsal.artwork)
                    .frame(minHeight: 108, maxHeight: space.size.height * 0.51)
                    .layoutPriority(-1)
                caption(compact: compact)
                    .frame(minHeight: compact ? 84 : 100, maxHeight: compact ? 174 : 220)
                controls.fixedSize()
                feedback.fixedSize(horizontal: false, vertical: true)
                navigation.fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, space.size.width < 740 ? 16 : 28)
            .padding(.vertical, compact ? 18 : 26)
            .frame(width: space.size.width, height: space.size.height)
        }
        .background(Color.surface.ignoresSafeArea())
        .onAppear { rehearsal.open(enabled: isEnabled) }
        .onDisappear { rehearsal.leave() }
        .onChange(of: isEnabled) { enabled in
            if !enabled { rehearsal.interrupt() }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.willBeginSheetNotification)) { _ in
            rehearsal.interrupt()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { _ in
            rehearsal.interrupt()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in
            rehearsal.leave()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)) { _ in
            rehearsal.interrupt()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didMiniaturizeNotification)) { _ in
            rehearsal.interrupt()
        }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.willSleepNotification)) { _ in
            rehearsal.interrupt()
        }
    }

    private func header(stageHeight: CGFloat) -> some View {
        HStack(spacing: 12) {
            Button {
                rehearsal.leave()
                back()
            } label: {
                Image(systemName: "arrow.left")
            }
            .buttonStyle(RoundStyle(size: 36, border: false))
            .keyboardShortcut(.cancelAction)
            .help("Back to \(backLabel) (Esc)")
            .accessibilityLabel("Back to \(backLabel)")
            VStack(alignment: .leading, spacing: 3) {
                if rehearsal.play != nil {
                    Text("\(scene.play) · \(scene.act)").font(.system(size: 12)).foregroundStyle(.secondary)
                        .lineLimit(1).truncationMode(.middle)
                }
                Text(scene.title).font(.system(size: 20, weight: .semibold)).accessibilityAddTraits(.isHeader)
                    .lineLimit(2).help(scene.title)
            }
            Spacer(minLength: 4)
            if scene.isCafe, let artwork = rehearsal.artwork {
                Button {
                    rehearsal.interrupt()
                    showingPoster = true
                } label: {
                    Label("View poster", systemImage: "photo")
                }
                .buttonStyle(PillStyle())
                .disabled(rehearsal.locked)
                .sheet(isPresented: $showingPoster) {
                    let height = min(stageHeight - 144, artwork.size.height)
                    VStack(spacing: 16) {
                        Image(nsImage: artwork).resizable().interpolation(.high).scaledToFit()
                            .frame(width: height * artwork.size.width / artwork.size.height, height: height)
                            .accessibilityLabel("Scenes of Café Life poster. A dog and five people, including a seated newspaper reader, drawn in ink and watercolor.")
                        Button("Done") { showingPoster = false }
                            .buttonStyle(PillStyle(primary: true))
                            .keyboardShortcut(.cancelAction)
                    }
                    .padding(20)
                    .background(Color.surface)
                }
            }
            Menu {
                Button("Listen to full cast") { rehearsal.choose(nil) }
                Divider()
                ForEach(rehearsal.cast.parts, id: \.self) { name in
                    Button("Play \(name)") { rehearsal.choose(name) }
                }
            } label: {
                Label(rehearsal.part.map { "You · \($0)" } ?? "Choose a role", systemImage: "person.2")
                    .font(.system(size: 13, weight: .medium))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .id(scene.id)
            .menuStyle(.borderlessButton)
            .fixedSize()
            .disabled(rehearsal.locked)
            .help("Changing roles restarts the scene")
            Button {
                rehearsal.interrupt()
                credits = true
            } label: {
                Image(systemName: "info.circle")
            }
            .buttonStyle(RoundStyle(size: 36, border: false))
            .disabled(rehearsal.locked)
            .accessibilityLabel("Scene credits")
            .help("Scene credits")
            .popover(isPresented: $credits, arrowEdge: .bottom) {
                TheatreCredits(scene: scene, play: rehearsal.play, speech: scene.recording == nil ? rehearsal.speech : nil)
            }
        }
    }

    @ViewBuilder private func caption(compact: Bool) -> some View {
        if finished {
            VStack(spacing: 8) {
                Text("\(rehearsal.scopeTitle) complete")
                    .font(.system(size: 26, weight: .semibold))
                Text(rehearsal.adjacent(1) != nil ? "Continue to the next scene or start again." :
                        "Start again or choose a different role.").foregroundStyle(.secondary)
            }
        } else {
            let name = scene.roles[rehearsal.line.role]
            let text = Text(rehearsal.line.text)
                .font(.system(size: rehearsal.line.text.count > 150 ? 20 : compact ? 24 : 28, weight: .semibold))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            VStack(spacing: 10) {
                HStack(spacing: 8) {
                    Orb(seed: name, size: 22).accessibilityHidden(true)
                    Text(rehearsal.myTurn ? "\(name) · You" : name)
                        .font(.system(size: 14, weight: .medium)).foregroundStyle(.secondary)
                        .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                }
                ViewThatFits(in: .vertical) {
                    text
                    ScrollView { text.frame(maxWidth: .infinity) }.id("\(scene.id)-\(rehearsal.index)")
                }
            }
            .frame(maxWidth: 760)
        }
    }

    private var controls: some View {
        HStack(spacing: 12) {
            if !finished {
                Button(action: rehearsal.replay) {
                    Label(rehearsal.phase == .model ? "Stop model" : "Replay line",
                          systemImage: rehearsal.phase == .model ? "stop.fill" : "arrow.counterclockwise")
                }
                .buttonStyle(PillStyle())
                .keyboardShortcut("m", modifiers: [])
                .disabled(rehearsal.locked)
                .accessibilityLabel(rehearsal.phase == .model ? "Stop model" : "Replay model")
                .help("Replay the original line (M)")
            }
            if rehearsal.myTurn {
                Button(action: rehearsal.record) {
                    switch rehearsal.phase {
                    case .recording:
                        HStack(spacing: 7) {
                            Circle().fill(Color.rec).frame(width: 8, height: 8)
                            Text("Stop · \(rehearsal.seconds)s").monospacedDigit()
                        }
                    case .requesting:
                        Text("Checking microphone…")
                    default:
                        Label(rehearsal.hasTake ? "Record again" : "Record", systemImage: "mic")
                    }
                }
                .buttonStyle(PillStyle(primary: true))
                .keyboardShortcut("r", modifiers: [])
                .disabled(rehearsal.phase != .idle && rehearsal.phase != .recording)
                .help("Start or stop recording (R)")
            } else {
                transport
            }
            if !finished && (rehearsal.myTurn || rehearsal.hasTake) {
                Button(action: rehearsal.listenBack) {
                    Label(rehearsal.phase == .take ? "Stop take" : "Listen back",
                          systemImage: rehearsal.phase == .take ? "stop.fill" : "waveform")
                }
                .buttonStyle(PillStyle())
                .keyboardShortcut("l", modifiers: [])
                .disabled(rehearsal.locked || !rehearsal.hasTake)
                .accessibilityLabel(rehearsal.phase == .take ? "Stop take" : "Listen back")
                .help("Listen to your take (L)")
            }
        }
    }

    private var restartTitle: String {
        switch rehearsal.scope {
        case .scene: return "Start again"
        case .act: return "Restart \(rehearsal.scopeTitle)"
        case .play: return "Restart play"
        }
    }

    private var transport: some View {
        Button(action: rehearsal.toggle) {
            switch rehearsal.phase {
            case .scene: Label("Pause", systemImage: "pause.fill")
            case .model, .take: Label("Stop", systemImage: "stop.fill")
            case .finished:
                Label(restartTitle, systemImage: "arrow.counterclockwise")
            default:
                if rehearsal.myTurn {
                    Label(rehearsal.last ? "Finish" : "Continue", systemImage: rehearsal.last ? "checkmark" : "arrow.right")
                } else {
                    Label(rehearsal.selectedRoles.isEmpty ? "Listen" : "Play", systemImage: "play.fill")
                }
            }
        }
        .buttonStyle(PillStyle(primary: !rehearsal.myTurn))
        .keyboardShortcut(.space, modifiers: [])
        .disabled(rehearsal.locked)
        .help("Play, pause or continue (Space)")
    }

    @ViewBuilder private var feedback: some View {
        if let problem = rehearsal.microphoneProblem {
            MicrophoneRecoveryView(problem: problem).frame(maxWidth: 540)
        } else if let message = rehearsal.message {
            Label(message, systemImage: "exclamationmark.circle").fixedSize(horizontal: false, vertical: true)
        } else if rehearsal.myTurn {
            Text("Takes stay on this Mac. Leaving the scene clears them. Up to \(rehearsal.limit) seconds per take.")
                .font(.system(size: 12)).foregroundStyle(.secondary).multilineTextAlignment(.center)
        } else if !finished {
            Group {
                if let part = rehearsal.part, rehearsal.selectedRoles.isEmpty {
                    Text("\(part) has no lines in this scene. You’ll hear the full cast.")
                } else if rehearsal.scope == .play {
                    Text("Listening to the whole play. Choose a role to rehearse this scene from the start.")
                } else if rehearsal.scope == .act {
                    Text("Listening through \(rehearsal.scopeTitle). Choose a role to rehearse this scene from the start.")
                } else {
                    Text(rehearsal.selectedRoles.isEmpty ? "Choose a role to rehearse your lines." : "Playback pauses for your lines.")
                }
            }
            .font(.system(size: 12)).foregroundStyle(.secondary)
        }
    }

    private var navigation: some View {
        HStack {
            if rehearsal.play != nil {
                sceneButton(-1, title: "Previous scene", icon: "backward.end.fill")
                Spacer()
            }
            lineControls
            if rehearsal.play != nil {
                Spacer()
                sceneButton(1, title: "Next scene", icon: "forward.end.fill")
            }
        }
        .disabled(rehearsal.locked)
    }

    private func sceneButton(_ offset: Int, title: String, icon: String) -> some View {
        let target = rehearsal.adjacent(offset)
        return Button {
            rehearsal.changeScene(offset)
        } label: {
            Label(title, systemImage: icon)
        }
        .buttonStyle(PillStyle(compact: true))
        .disabled(target == nil)
        .help(target.map { "\($0.title) · Changing scenes clears your takes" } ?? "No available scene")
    }

    private var lineControls: some View {
        HStack(spacing: 12) {
            Button {
                rehearsal.move(to: finished ? rehearsal.index : rehearsal.index - 1)
            } label: {
                Image(systemName: "chevron.left")
            }
            .keyboardShortcut(.leftArrow, modifiers: [])
            .disabled(!finished && rehearsal.index == 0)
            .help("Previous line (←)")
            .accessibilityLabel("Previous line")
            Text("Cue \(rehearsal.index + 1) of \(scene.lines.count)")
                .font(.system(size: 12)).monospacedDigit().foregroundStyle(.secondary)
            Button {
                rehearsal.move(to: rehearsal.index + 1)
            } label: {
                Image(systemName: "chevron.right")
            }
            .keyboardShortcut(.rightArrow, modifiers: [])
            .disabled(rehearsal.last)
            .help("Next line (→)")
            .accessibilityLabel("Next line")
            if rehearsal.myTurn { transport }
        }
        .buttonStyle(RoundStyle(size: 30))
    }
}

private struct TheatreCredits: View {
    let scene: TheatreScene
    let play: TheatrePlay?
    let speech: TheatreSpeech?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(scene.play).font(.system(size: 20, weight: .semibold)).accessibilityAddTraits(.isHeader)
                Text([scene.author, scene.act, scene.cueCount].filter { !$0.isEmpty }.joined(separator: " · "))
                    .foregroundStyle(.secondary)
                Divider()
                if scene.recording == nil {
                    Text("English voices on this Mac").fontWeight(.semibold)
                    if let source = play?.source { Text(verbatim: source) }
                    if let textURL = play?.textURL { Text(verbatim: textURL).foregroundStyle(.secondary) }
                    Divider()
                }
                ForEach(scene.roles.indices, id: \.self) { part in
                    let name = scene.roles[part]
                    let credit = scene.recording?.readers[part] ?? speech?.voiceName(for: name) ?? "Voice unavailable"
                    ViewThatFits(in: .horizontal) {
                        HStack {
                            Text(name).fixedSize()
                            Spacer(minLength: 12)
                            Text(credit).foregroundStyle(.secondary).fixedSize()
                        }
                        VStack(alignment: .leading, spacing: 3) {
                            Text(name)
                            Text(credit).foregroundStyle(.secondary)
                        }
                    }
                }
                if let recording = scene.recording {
                    Divider()
                    if scene.isCafe {
                        Text("Synthetic voices · \(TheatreScene.time(recording.duration))").fontWeight(.semibold)
                        Text("Artwork supplied with the play.")
                    } else {
                        Text("LibriVox recording · \(TheatreScene.time(recording.duration))").fontWeight(.semibold)
                        Text(verbatim: recording.sourceRange)
                        Text(verbatim: recording.sourceURL).foregroundStyle(.secondary)
                        Text("Play text").fontWeight(.semibold)
                        Text(verbatim: recording.textURL).foregroundStyle(.secondary)
                    }
                }
            }
            .font(.system(size: 13))
            .fixedSize(horizontal: false, vertical: true)
            .textSelection(.enabled)
            .padding(22)
        }
        .frame(width: 400, height: 380)
    }
}
