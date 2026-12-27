import SwiftUI

struct TheatreView: View {
    @State private var selection: TheatreScene?

    var body: some View {
        Group {
            if let selection {
                TheatreStage(scene: selection) { self.selection = nil }
            } else {
                TheatreGallery { selection = $0 }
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
    private let back: () -> Void
    private var scene: TheatreScene { rehearsal.scene }
    private var finished: Bool { rehearsal.phase == .finished }

    @MainActor init(scene: TheatreScene, back: @escaping () -> Void) {
        _rehearsal = StateObject(wrappedValue: TheatreRehearsal(scene: scene))
        self.back = back
    }

    var body: some View {
        GeometryReader { space in
            let compact = space.size.height < 720
            VStack(spacing: compact ? 14 : 22) {
                header.fixedSize(horizontal: false, vertical: true)
                TheatreArtwork(scene: scene, image: rehearsal.artwork)
                    .frame(minHeight: 108, maxHeight: space.size.height * 0.51)
                    .layoutPriority(-1)
                caption(compact: compact)
                    .frame(minHeight: compact ? 76 : 94)
                controls.fixedSize()
                feedback.fixedSize(horizontal: false, vertical: true)
                navigation.fixedSize()
            }
            .padding(.horizontal, space.size.width < 740 ? 16 : 28)
            .padding(.vertical, compact ? 18 : 26)
            .frame(width: space.size.width, height: space.size.height)
        }
        .background(Color.surface.ignoresSafeArea())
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

    private var header: some View {
        HStack(spacing: 12) {
            Button {
                rehearsal.leave()
                back()
            } label: {
                Image(systemName: "arrow.left")
            }
            .buttonStyle(RoundStyle(size: 36, border: false))
            .keyboardShortcut(.cancelAction)
            .help("Back to Theatre (Esc)")
            .accessibilityLabel("Back to Theatre")
            Text(scene.title).font(.system(size: 20, weight: .semibold)).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 4)
            Menu {
                Button("Listen to both roles") { rehearsal.choose(nil) }
                Divider()
                ForEach(scene.roles.indices, id: \.self) { part in
                    Button("Play \(scene.roles[part])") { rehearsal.choose(part) }
                }
            } label: {
                Label(rehearsal.role.map { "You · \(scene.roles[$0])" } ?? "Choose a role", systemImage: "person.2")
                    .font(.system(size: 13, weight: .medium))
            }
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
                TheatreCredits(scene: scene)
            }
        }
    }

    @ViewBuilder private func caption(compact: Bool) -> some View {
        if finished {
            VStack(spacing: 8) {
                Text("Scene complete").font(.system(size: 26, weight: .semibold))
                Text("Start again or choose a different role.").foregroundStyle(.secondary)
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
                }
                ViewThatFits(in: .vertical) {
                    text
                    ScrollView { text.frame(maxWidth: .infinity) }.id(rehearsal.index)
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

    private var transport: some View {
        Button(action: rehearsal.toggle) {
            switch rehearsal.phase {
            case .scene: Label("Pause", systemImage: "pause.fill")
            case .model, .take: Label("Stop", systemImage: "stop.fill")
            case .finished: Label("Start again", systemImage: "arrow.counterclockwise")
            default:
                if rehearsal.myTurn {
                    Label(rehearsal.last ? "Finish" : "Continue", systemImage: rehearsal.last ? "checkmark" : "arrow.right")
                } else {
                    Label(rehearsal.role == nil ? "Listen" : "Play", systemImage: "play.fill")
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
            Text(rehearsal.role == nil ? "Choose a role to rehearse your lines." : "Playback pauses for your lines.")
                .font(.system(size: 12)).foregroundStyle(.secondary)
        }
    }

    private var navigation: some View {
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
            Text("Line \(rehearsal.index + 1) of \(scene.lines.count)")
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
        .disabled(rehearsal.locked)
    }
}

private struct TheatreCredits: View {
    let scene: TheatreScene

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(scene.play).font(.system(size: 20, weight: .semibold)).accessibilityAddTraits(.isHeader)
                Text("\(scene.author) · \(scene.act)").foregroundStyle(.secondary)
                Divider()
                ForEach(scene.roles.indices, id: \.self) { part in
                    LabeledContent(scene.roles[part], value: scene.readers[part])
                }
                Divider()
                Text("LibriVox recording · \(TheatreScene.time(scene.duration))").fontWeight(.semibold)
                Text(verbatim: scene.sourceRange)
                Text(verbatim: scene.sourceURL).foregroundStyle(.secondary)
                Text("Play text").fontWeight(.semibold)
                Text(verbatim: scene.textURL).foregroundStyle(.secondary)
            }
            .font(.system(size: 13))
            .fixedSize(horizontal: false, vertical: true)
            .textSelection(.enabled)
            .padding(22)
        }
        .frame(width: 400, height: 380)
    }
}
