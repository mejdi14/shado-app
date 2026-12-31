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
                controls(narrow: space.size.width < 610).fixedSize()
                VStack(spacing: 6) {
                    feedback
                    if rehearsal.myTurn {
                        TheatreHighlightSetup(speech: rehearsal.speech)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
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
                            learner: rehearsal.learner)
    }

    private var roleCounts: [String: Int] {
        guard let play = rehearsal.play, rehearsal.scope != .scene else { return rehearsal.cast.counts }
        if rehearsal.scope == .act, let act = play.acts.first(where: { $0.scenes.contains { $0.id == scene.id } }) {
            return TheatreCast.cueCounts(in: act.scenes.compactMap(\.content))
        }
        return TheatreCast.cueCounts(in: play.scenes.compactMap(\.content))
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
            let roles = rehearsal.parts.sorted()
            let role = roles.isEmpty ? "Choose roles" : roles.count == 1 ? "You · \(roles[0])" : "Your roles · \(roles.count)"
            Button {
                rehearsal.interrupt()
                choosingRole = true
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "person.2")
                    if size.width >= 560 {
                        Text(role).lineLimit(1).truncationMode(.tail)
                        Image(systemName: "chevron.down").font(.system(size: 10, weight: .medium))
                    } else if !roles.isEmpty {
                        Text("\(roles.count)").monospacedDigit()
                    }
                }
            }
            .buttonStyle(PillStyle())
            .frame(maxWidth: size.width >= 560 ? 230 : 74, alignment: .trailing)
            .disabled(rehearsal.locked)
            .help(roles.isEmpty ? role : roles.joined(separator: ", "))
            .accessibilityLabel("Choose roles")
            .accessibilityValue(roles.isEmpty ? "No roles selected" : roles.joined(separator: ", "))
            .popover(isPresented: $choosingRole, arrowEdge: .bottom) {
                TheatreRolePicker(counts: roleCounts, selected: rehearsal.parts, recorded: scene.recording != nil,
                                  onStage: true) { parts in
                    choosingRole = false
                    rehearsal.choose(parts)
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
                        "Start again or choose different roles.").foregroundStyle(.secondary)
            }
        } else {
            let name = scene.roles[rehearsal.line.role]
            let line = rehearsal.line.text
            let myTurn = rehearsal.myTurn
            let transcript = rehearsal.phase == .recording ? rehearsal.liveTranscript : nil
            let cue = myTurn ? Text(TheatreWordProgress.caption(line, transcript: transcript, language: scene.language)) : Text(line)
            let text = cue
                .font(.system(size: line.count > 150 ? 20 : compact ? 24 : 28, weight: .semibold))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityLabel(Text(verbatim: line))
            VStack(spacing: 10) {
                HStack(spacing: 8) {
                    Orb(seed: name, size: 22).accessibilityHidden(true)
                    Text(myTurn ? "\(name) · You" : name)
                        .font(.system(size: 14, weight: .medium)).foregroundStyle(.secondary)
                        .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                }
                ViewThatFits(in: .vertical) {
                    text
                    ScrollView { text.frame(maxWidth: .infinity) }.id("\(scene.id)-\(rehearsal.index)")
                }
                .padding(.horizontal, myTurn ? 14 : 0)
                .padding(.vertical, myTurn ? 8 : 0)
                .background {
                    if myTurn { RoundedRectangle(cornerRadius: 12).fill(Color(white: 0.1)) }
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
            transport
            if rehearsal.myTurn {
                Button(action: rehearsal.record) {
                    switch rehearsal.phase {
                    case .recording:
                        controlLabel("Stop recording", icon: "stop.circle", narrow: narrow)
                    case .starting:
                        controlLabel("Cancel", icon: "stop.circle", narrow: narrow)
                    case .requesting:
                        controlLabel("Checking access…", icon: "mic", narrow: narrow)
                    default:
                        controlLabel(rehearsal.hasTake ? "Record again" : "Record", icon: "mic", narrow: narrow)
                    }
                }
                .buttonStyle(PillStyle())
                .keyboardShortcut("r", modifiers: [])
                .disabled(rehearsal.phase != .idle && rehearsal.phase != .starting && rehearsal.phase != .recording)
                .help(rehearsal.phase == .starting ? "Cancel microphone startup (R)" : "Start or stop recording (R)")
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
            case .scene, .requesting, .starting, .recording: Label("Pause", systemImage: "pause.fill")
            case .model, .take: Label("Stop", systemImage: "stop.fill")
            case .finished:
                Label(restartTitle, systemImage: "arrow.counterclockwise")
            default:
                if scene.recording == nil {
                    Label(rehearsal.last ? "Finish" : "Continue", systemImage: rehearsal.last ? "checkmark" : "arrow.right")
                } else {
                    Label(rehearsal.parts.isEmpty ? "Listen" : "Play", systemImage: "play.fill")
                }
            }
        }
        .buttonStyle(PillStyle(primary: true))
        .keyboardShortcut(.space, modifiers: [])
        .disabled(choosingRole || credits || showingPoster)
        .help(rehearsal.locked ? "Pause recording (Space)" :
              scene.recording == nil ? "Continue reading (Space)" : "Play or pause (Space)")
    }

    @ViewBuilder private var feedback: some View {
        if let problem = rehearsal.microphoneProblem {
            MicrophoneRecoveryView(problem: problem).frame(maxWidth: 540)
        } else if let message = rehearsal.message {
            Label(message, systemImage: "exclamationmark.circle").fixedSize(horizontal: false, vertical: true)
        } else if !finished {
            Group {
                if rehearsal.phase == .recording {
                    HStack(spacing: 6) {
                        Image(systemName: "mic.fill").foregroundStyle(Color.rec)
                        Text("Recording · \(rehearsal.seconds) of \(TheatreRehearsal.limit)s · Space to pause").monospacedDigit()
                    }
                } else if rehearsal.phase == .starting {
                    Label("Starting microphone… Wait for “Recording” before speaking.", systemImage: "mic")
                } else if rehearsal.phase == .requesting {
                    Text("Checking microphone access…")
                } else if let note = rehearsal.pauseNote {
                    Text(note)
                } else if scene.recording == nil {
                    Text(rehearsal.myTurn ? "Text only. Press R to record your line or Space to continue." :
                         "Text only. Use the arrow keys to read or choose roles to record your lines.")
                } else if !rehearsal.parts.isEmpty && rehearsal.selectedRoles.isEmpty {
                    Text("Your roles have no spoken lines in this scene. You’ll hear the full cast.")
                } else if rehearsal.myTurn {
                    Text("Play records your line automatically. Press R for a manual take or L to listen back. Takes clear when you leave this scene.")
                } else if !rehearsal.canReplay {
                    Text("This cue is unspoken. Playback skips it.")
                } else if rehearsal.parts.isEmpty {
                    switch rehearsal.scope {
                    case .play: Text("Listening to the whole play. Choose roles to rehearse.")
                    case .act: Text("Listening through \(rehearsal.scopeTitle). Choose roles to rehearse.")
                    case .scene: Text("Listen to the full cast or choose roles to rehearse.")
                    }
                } else {
                    Text("Your mic records your lines automatically during playback. Press Space to pause.")
                }
            }
            .font(.system(size: 12)).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
    }

    private var skip: some View {
        Button(action: rehearsal.skip) {
            Label(rehearsal.hasTake ? "Continue" : "Skip line", systemImage: "arrow.right")
        }
        .buttonStyle(PillStyle(compact: true))
        .help("Skip this line and continue")
    }

    private func navigation(width: CGFloat) -> some View {
        HStack {
            if rehearsal.play != nil {
                sceneButton(-1, title: "Previous scene", icon: "backward.end.fill", narrow: width < 670)
                Spacer()
            }
            let showSkip = rehearsal.myTurn && scene.recording != nil
            if width < 470 && showSkip {
                VStack(spacing: 8) { lineControls; skip }
            } else {
                HStack(spacing: 12) {
                    lineControls
                    if showSkip { skip }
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

private struct TheatreHighlightSetup: View {
    @ObservedObject var speech: TheatreSpeech

    var body: some View {
        let language = speech.language.rawValue
        VStack(spacing: 0) {
            switch speech.status {
            case .ready: EmptyView()
            case .checking: Text("Checking \(language) highlighting…")
            case .needsAccess:
                action("Allow speech recognition for highlights on your next take.", "Allow speech")
            case .requesting:
                Text("Waiting for speech recognition permission…")
            case .denied:
                Text("For highlights, allow Shadow Studio in System Settings → Privacy & Security → Speech Recognition.")
            case .restricted:
                Text("macOS restricts speech recognition. Check Screen Time or device management.")
            case .missingPurpose:
                Text("Speech permission is missing from this build. Rebuild Shadow Studio to enable highlights.")
            case .needsDownload:
                action("Download on-device \(language) for live highlighting.", "Install \(language)")
            case .installing:
                Text("Installing \(language) for live highlighting… You can keep rehearsing.")
            case .installed:
                Text("\(language) is ready. Highlights start on your next take.")
            case .installFailed:
                action("\(language) installation failed. Check your connection and free space.", "Retry install")
            case .unsupported:
                Text("No on-device \(language) found. Check \(language) under System Settings → Keyboard → Dictation, then retry.")
            case .unavailable:
                Text("\(language) recognition is temporarily unavailable. Try recording again later.")
            case .failed:
                Text("\(language) recognition stopped. Record again to retry highlighting.")
            case .failedWithDownload:
                action("\(language) recognition stopped. Retry the take or download on-device \(language).", "Install \(language)")
            }
        }
        .font(.system(size: 12))
        .foregroundStyle(.secondary)
        .multilineTextAlignment(.center)
        .onAppear { speech.prepare() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            speech.prepare()
        }
    }

    private func action(_ message: String, _ title: String) -> some View {
        HStack(spacing: 8) {
            Text(message).fixedSize(horizontal: false, vertical: true)
            Button(title, action: speech.resolve).buttonStyle(PillStyle(compact: true)).fixedSize()
        }
    }
}

struct TheatreRolePicker: View {
    private let counts: [String: Int]
    private let parts: [String]
    private let recorded: Bool
    private let onStage: Bool
    private let choose: (Set<String>) -> Void
    @State private var selected: Set<String>
    @State private var search = ""

    init(counts: [String: Int], selected: Set<String>, recorded: Bool, onStage: Bool = false,
         choose: @escaping (Set<String>) -> Void) {
        self.counts = counts
        self.recorded = recorded
        self.onStage = onStage
        self.choose = choose
        _selected = State(initialValue: selected)
        // Keep absent selections visible and removable after a scene change.
        parts = selected.sorted() + counts.keys.filter { !selected.contains($0) }.sorted()
    }

    var body: some View {
        let query = search.replacingOccurrences(of: "’", with: "'")
        let matches = parts.filter {
            query.isEmpty || $0.replacingOccurrences(of: "’", with: "'").localizedStandardContains(query)
        }
        VStack(alignment: .leading, spacing: 10) {
            Text("Choose roles").font(.system(size: 20, weight: .semibold)).accessibilityAddTraits(.isHeader)
            if onStage {
                Text("Changing roles resets this scene to the first cue.")
                    .font(.system(size: 12)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Text(recorded
                 ? "Choose one or more roles. During playback, your mic automatically records your lines on this Mac. Unspoken cues are skipped."
                 : "Press R on your lines to record a take on this Mac. Press Space to continue reading.")
                .font(.system(size: 12)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            if recorded {
                Text("Your turn ends after \(TheatreRehearsal.trailingSilence, specifier: "%.1f") seconds of quiet. If you don’t start within \(TheatreRehearsal.speechTimeout) seconds, playback pauses. Takes last up to \(TheatreRehearsal.limit) seconds.")
                    .font(.system(size: 12)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            TextField("Find a role", text: $search)
                .textFieldStyle(.roundedBorder)
            ScrollView {
                VStack(spacing: 2) {
                    if matches.isEmpty { Text("No matching roles").foregroundStyle(.secondary).padding(.top, 6) }
                    ForEach(matches, id: \.self) { part in option(part) }
                }
            }
            .frame(height: min(250, CGFloat(parts.count) * 38))
            Divider()
            HStack {
                Button(recorded ? "Clear · Listen only" : "Clear · Read only") { choose([]) }
                    .buttonStyle(PillStyle(compact: true))
                Spacer()
                Button("Done · \(selected.count)") { choose(selected) }
                    .buttonStyle(PillStyle(primary: true, compact: true))
                    .accessibilityLabel("Done, \(selected.count) roles selected")
                    .keyboardShortcut(.defaultAction)
            }
        }
        .font(.system(size: 13))
        .padding(16)
        .frame(width: 320)
        .background(Color.surface)
    }

    private func option(_ part: String) -> some View {
        let active = selected.contains(part)
        let count = counts[part] ?? 0
        let cues = count == 1 ? "1 cue" : "\(count) cues"
        return Button {
            if active { selected.remove(part) } else { selected.insert(part) }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: active ? "checkmark.square.fill" : "square")
                Text(part).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Text(cues).font(.system(size: 12)).monospacedDigit().foregroundStyle(.secondary).fixedSize()
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(RowStyle(active: active, pad: 8))
        .accessibilityLabel("\(part), \(cues)")
        .accessibilityValue(active ? "Selected" : "Not selected")
        .accessibilityAddTraits(active ? .isSelected : [])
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
                        let label = scene.language == .french ? "Recording" : "LibriVox recording"
                        Text("\(label) · \(TheatreScene.time(recording.duration))").fontWeight(.semibold)
                        if !recording.sourceRange.isEmpty { Text(verbatim: recording.sourceRange) }
                        if !recording.sourceURL.isEmpty { Text(verbatim: recording.sourceURL).foregroundStyle(.secondary) }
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
