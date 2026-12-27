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
    @State private var choosingRole = false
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
                header(size: space.size).fixedSize(horizontal: false, vertical: true)
                artwork
                    .frame(minHeight: 108, maxHeight: space.size.height * 0.51)
                    .layoutPriority(-1)
                caption(compact: compact)
                    .frame(minHeight: compact ? 84 : 100, maxHeight: compact ? 174 : 220)
                controls(narrow: space.size.width < 510).fixedSize()
                feedback.fixedSize(horizontal: false, vertical: true)
                navigation(width: space.size.width).fixedSize(horizontal: false, vertical: true)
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

    private var artwork: some View {
        TheatreStageCompany(blocking: TheatreStageBlocking(scene: scene, index: rehearsal.index),
                            phase: rehearsal.betweenCues ? .idle : rehearsal.phase,
                            learner: rehearsal.myTurn ? rehearsal.part : nil)
    }

    private func header(size: CGSize) -> some View {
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
            if scene.isCafe {
                Button {
                    rehearsal.interrupt()
                    showingPoster = true
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "photo")
                        if size.width >= 560 { Text("View poster") }
                    }
                }
                .buttonStyle(PillStyle())
                .accessibilityLabel("View poster")
                .help("View poster")
                .disabled(rehearsal.locked)
                .sheet(isPresented: $showingPoster) {
                    let width = max(160, min(520, size.width - 80, size.height - 230))
                    VStack(spacing: 16) {
                        Text(scene.play).font(.system(size: 24, weight: .semibold)).accessibilityAddTraits(.isHeader)
                        TheatreCover(scene: scene, fullLength: true)
                            .frame(width: width)
                            .accessibilityLabel("Sam in a striped shirt and apron beside Jo in a red checked coat.")
                        Text(scene.title).font(.system(size: 16, weight: .medium))
                        Button("Done") { showingPoster = false }
                            .buttonStyle(PillStyle(primary: true))
                            .keyboardShortcut(.cancelAction)
                    }
                    .padding(20)
                    .background(Color.surface)
                }
            }
            let role = rehearsal.part.map { "You · \($0)" } ?? "Choose a role"
            Button {
                rehearsal.interrupt()
                choosingRole = true
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "person.2")
                    if size.width >= 560 { Text(role).lineLimit(1).truncationMode(.tail) }
                    Image(systemName: "chevron.down").font(.system(size: 10, weight: .medium))
                }
            }
            .buttonStyle(PillStyle())
            .frame(maxWidth: size.width >= 560 ? 230 : 74, alignment: .trailing)
            .disabled(rehearsal.locked)
            .help("\(role) · Changing roles restarts the scene")
            .accessibilityLabel(role)
            .popover(isPresented: $choosingRole, arrowEdge: .bottom) {
                TheatreRolePicker(cast: rehearsal.cast, selected: rehearsal.part, recorded: scene.recording != nil) { role in
                    choosingRole = false
                    rehearsal.choose(role)
                }
            }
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
                TheatreCredits(scene: scene, play: rehearsal.play)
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

    private func controls(narrow: Bool) -> some View {
        HStack(spacing: 12) {
            if !finished {
                Button(action: rehearsal.replay) {
                    controlLabel(rehearsal.phase == .model ? "Stop model" : "Replay line",
                                 icon: rehearsal.phase == .model ? "stop.fill" : "arrow.counterclockwise", narrow: narrow)
                }
                .buttonStyle(PillStyle())
                .keyboardShortcut("m", modifiers: [])
                .disabled(rehearsal.locked || !rehearsal.canReplay)
                .accessibilityLabel(rehearsal.phase == .model ? "Stop model" : "Replay model")
                .help(rehearsal.canReplay ? "Replay the original line (M)" : "No recording for this cue")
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
                    controlLabel(rehearsal.phase == .take ? "Stop take" : "Listen back",
                                 icon: rehearsal.phase == .take ? "stop.fill" : "waveform", narrow: narrow)
                }
                .buttonStyle(PillStyle())
                .keyboardShortcut("l", modifiers: [])
                .disabled(rehearsal.locked || !rehearsal.hasTake)
                .accessibilityLabel(rehearsal.phase == .take ? "Stop take" : "Listen back")
                .help("Listen to your take (L)")
            }
        }
    }

    @ViewBuilder private func controlLabel(_ title: String, icon: String, narrow: Bool) -> some View {
        if narrow { Label(title, systemImage: icon).labelStyle(.iconOnly) }
        else { Label(title, systemImage: icon) }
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
                if rehearsal.myTurn || !rehearsal.canReplay {
                    Label(rehearsal.last ? "Finish" : "Continue", systemImage: rehearsal.last ? "checkmark" : "arrow.right")
                } else {
                    Label(rehearsal.selectedRoles.isEmpty ? "Listen" : "Play", systemImage: "play.fill")
                }
            }
        }
        .buttonStyle(PillStyle(primary: !rehearsal.myTurn))
        .keyboardShortcut(.space, modifiers: [])
        .disabled(rehearsal.locked)
        .help(scene.recording == nil ? "Continue reading (Space)" : "Play, pause or continue (Space)")
    }

    @ViewBuilder private var feedback: some View {
        if let problem = rehearsal.microphoneProblem {
            MicrophoneRecoveryView(problem: problem).frame(maxWidth: 540)
        } else if let message = rehearsal.message {
            Label(message, systemImage: "exclamationmark.circle").fixedSize(horizontal: false, vertical: true)
        } else if rehearsal.myTurn {
            let hint = rehearsal.canReplay ? "" : "No recording for this cue. "
            Text("\(hint)Takes stay on this Mac. Leaving the scene clears them. Up to \(rehearsal.limit) seconds per take.")
                .font(.system(size: 12)).foregroundStyle(.secondary).multilineTextAlignment(.center)
        } else if !finished {
            Group {
                if scene.recording == nil {
                    Text("Text only. Use the arrow keys to read or choose a role to record your lines.")
                } else if !rehearsal.canReplay {
                    Text("This cue is unspoken. Playback skips it.")
                } else if let part = rehearsal.part, rehearsal.selectedRoles.isEmpty {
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

    private func navigation(width: CGFloat) -> some View {
        HStack {
            if rehearsal.play != nil {
                sceneButton(-1, title: "Previous scene", icon: "backward.end.fill", narrow: width < 670)
                Spacer()
            }
            if width < 470 && rehearsal.myTurn {
                VStack(spacing: 8) { lineControls; transport }
            } else {
                HStack(spacing: 12) {
                    lineControls
                    if rehearsal.myTurn { transport }
                }
            }
            if rehearsal.play != nil {
                Spacer()
                sceneButton(1, title: "Next scene", icon: "forward.end.fill", narrow: width < 670)
            }
        }
        .disabled(rehearsal.locked)
    }

    private func sceneButton(_ offset: Int, title: String, icon: String, narrow: Bool) -> some View {
        let target = rehearsal.adjacent(offset)
        return Button {
            rehearsal.changeScene(offset)
        } label: {
            controlLabel(title, icon: icon, narrow: narrow)
        }
        .buttonStyle(PillStyle(compact: true))
        .keyboardShortcut(offset < 0 ? .leftArrow : .rightArrow, modifiers: .option)
        .accessibilityLabel(title)
        .disabled(target == nil)
        .help(target.map { "\(title) (⌥\(offset < 0 ? "←" : "→")) · \($0.title) · Changing scenes clears your takes" }
              ?? "No available scene")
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
        }
        .buttonStyle(RoundStyle(size: 30))
    }
}

private struct TheatreRolePicker: View {
    let cast: TheatreCast
    let selected: String?
    let recorded: Bool
    let choose: (String?) -> Void
    @State private var search = ""

    var body: some View {
        let matches = cast.parts.filter { search.isEmpty || $0.localizedCaseInsensitiveContains(search) }
        VStack(alignment: .leading, spacing: 10) {
            Text("Choose a role").font(.system(size: 20, weight: .semibold)).accessibilityAddTraits(.isHeader)
            Text("Changing roles restarts this scene.").foregroundStyle(.secondary)
            if cast.parts.count > 10 {
                TextField("Find a role", text: $search)
                    .textFieldStyle(.roundedBorder)
            }
            option(nil)
            Divider()
            ScrollView {
                VStack(spacing: 2) {
                    if matches.isEmpty { Text("No matching roles").foregroundStyle(.secondary).padding(.top, 6) }
                    ForEach(matches, id: \.self) { part in option(part) }
                }
            }
            .frame(height: min(280, CGFloat(cast.parts.count) * 38))
        }
        .font(.system(size: 13))
        .padding(16)
        .frame(width: 320)
        .background(Color.surface)
    }

    private func option(_ part: String?) -> some View {
        Button {
            choose(part)
        } label: {
            HStack(spacing: 8) {
                Text(part ?? (recorded ? "Listen to full cast" : "Read all parts"))
                    .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                if let part, let count = cast.counts[part] {
                    Text(count == 1 ? "1 cue" : "\(count) cues")
                        .font(.system(size: 12)).monospacedDigit().foregroundStyle(.secondary).fixedSize()
                }
                if selected == part { Image(systemName: "checkmark").accessibilityLabel("Selected") }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(RowStyle(active: selected == part, pad: 8))
    }
}

private struct TheatreCredits: View {
    let scene: TheatreScene
    let play: TheatrePlay?

    private func credit(for role: Int) -> String {
        guard let recording = scene.recording,
              recording.lines.contains(where: { $0.role == role && $0.spoken }) else { return "Text only" }
        let reader = recording.readers[role].trimmingCharacters(in: .whitespacesAndNewlines)
        return reader.isEmpty ? "Reader unknown" : reader
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(scene.play).font(.system(size: 20, weight: .semibold)).accessibilityAddTraits(.isHeader)
                Text([scene.author, scene.act, scene.cueCount].filter { !$0.isEmpty }.joined(separator: " · "))
                    .foregroundStyle(.secondary)
                Divider()
                ForEach(scene.roles.indices, id: \.self) { part in
                    let name = scene.roles[part]
                    let credit = credit(for: part)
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
                    } else {
                        Text("LibriVox recording · \(TheatreScene.time(recording.duration))").fontWeight(.semibold)
                        Text(verbatim: recording.sourceRange)
                        Text(verbatim: recording.sourceURL).foregroundStyle(.secondary)
                        let skipped = recording.lines.filter { !$0.spoken }.count
                        if skipped > 0 {
                            Text(skipped == 1 ? "One cue is unspoken." : "\(skipped) cues are unspoken.")
                        }
                    }
                } else {
                    Text("Recording unavailable. You can still read and rehearse this scene.")
                }
                if scene.id != scene.artworkID, let source = play?.source {
                    Divider()
                    Text("Play text").fontWeight(.semibold)
                    Text(verbatim: source)
                    if let textURL = play?.textURL { Text(verbatim: textURL).foregroundStyle(.secondary) }
                } else if let textURL = scene.recording?.textURL, !textURL.isEmpty {
                    Text("Play text").fontWeight(.semibold)
                    Text(verbatim: textURL).foregroundStyle(.secondary)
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
