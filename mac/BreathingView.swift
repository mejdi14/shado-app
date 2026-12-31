import SwiftUI

private extension BreathingTechnique {
    var subtitle: String {
        switch self {
        case .resonance: return "deep calm, gentle rhythm"
        case .box: return "calm focus, steady rhythm"
        case .sigh: return "quick reset, calming exhale"
        case .alternate: return "balance, clarity"
        case .belly: return "slow belly breath, natural rhythm"
        case .meditation: return "breathe naturally, at your own pace"
        }
    }
}

@MainActor
struct BreathingView: View {
    private enum Panel { case instructions, settings }

    @StateObject private var session = BreathingSession()
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.controlActiveState) private var activity
    @State private var panel: Panel?
    @State private var lastGuided = BreathingTechnique.resonance
    @State private var forward = true

    private let guided = BreathingTechnique.guided
    private let ivory = Color(red: 223 / 255, green: 226 / 255, blue: 204 / 255)
    private var muted: Color { Color(white: contrast == .increased ? 0.8 : 0.58) }
    private var meditating: Bool { session.technique == .meditation }
    private var available: Bool { enabled && panel == nil }
    private var browsing: Bool { available && session.canEdit }
    private var transition: Animation? { reduceMotion ? nil : .easeInOut(duration: 0.3) }

    var body: some View {
        GeometryReader { space in
            // Keep the illustration and type at their original sizes. Compress the gaps first.
            let scale = min(1, max(0, (space.size.height - 500) / 180))
            VStack(spacing: 0) {
                HStack(spacing: 18) {
                    modeButton(meditation: false)
                    modeButton(meditation: true)
                }
                .frame(height: 40)
                .padding(.bottom, 33 * scale)

                infoButton
                    .frame(maxWidth: 382, alignment: .trailing)
                    .padding(.bottom, 41 * scale)

                VStack(spacing: 0) {
                    ZStack {
                        BreathingIllustration(session: session, technique: session.technique,
                                              reduceMotion: reduceMotion)
                            .id(session.technique)
                            .transition(.opacity)
                    }
                    .frame(width: 232, height: 232)
                    .animation(transition, value: session.technique)
                    .padding(.bottom, 12 + 47 * scale)

                    if session.status == .idle {
                        title
                    } else {
                        cue
                    }
                }
                .frame(maxWidth: 430)
                .contentShape(Rectangle())
                .background {
                    if browsing && !meditating && session.status == .idle {
                        BreathingSwipe(move: move).allowsHitTesting(false)
                    }
                }
                .gesture(DragGesture(minimumDistance: 24).onEnded { drag in
                    let delta = drag.translation
                    guard abs(delta.width) > max(36, abs(delta.height) * 1.5) else { return }
                    move(delta.width < 0 ? 1 : -1)
                })

                ZStack {
                    if session.status != .idle {
                        progress
                    } else if !meditating {
                        pages
                    }
                }
                .frame(height: 32)
                .padding(.top, 9)
                .padding(.bottom, 8 + 16 * scale)

                controls.frame(height: 40)
            }
            .frame(width: space.size.width, height: space.size.height)
        }
        .background(Color.black.ignoresSafeArea())
        .focusSection()
        .onChange(of: session.phaseCue) { cue in
            if session.status != .idle { announcePracticeStatus(cue) }
        }
        .onChange(of: session.technique) { announcePracticeStatus($0.title) }
        .onChange(of: enabled) { if !$0 { interrupt() } }
        .onChange(of: activity) { if $0 != .key { session.pause() } }
        .onDisappear {
            panel = nil
            session.stop()
        }
    }

    private func interrupt() {
        panel = nil
        session.pause()
    }

    private func modeButton(meditation: Bool) -> some View {
        let active = meditation == meditating
        let label = meditation ? "meditation" : "breathwork"
        return Button {
            select(meditation ? .meditation : lastGuided, forward: meditation)
        } label: {
            HStack(spacing: 9) {
                modeIcon(meditation: meditation).accessibilityHidden(true)
                Text(label).font(.system(size: 16, weight: active ? .medium : .regular))
            }
            .foregroundStyle(active ? ivory : muted)
            .padding(.vertical, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!session.canEdit)
        .accessibilityLabel(label)
        .accessibilityAddTraits(active ? .isSelected : [])
    }

    @ViewBuilder private func modeIcon(meditation: Bool) -> some View {
        if meditation {
            ZStack {
                ForEach(0..<3) { step in
                    Capsule().frame(width: 3, height: 19).rotationEffect(.degrees(Double(step) * 60))
                }
            }
        } else {
            VStack(spacing: 2) {
                Capsule().frame(width: 10, height: 3).rotationEffect(.degrees(6))
                Capsule().frame(width: 19, height: 3).rotationEffect(.degrees(-5))
                Capsule().frame(width: 10, height: 3).rotationEffect(.degrees(6))
            }
        }
    }

    private func showing(_ target: Panel) -> Binding<Bool> {
        Binding(get: { panel == target }, set: { shown in
            if !shown && panel == target { panel = nil }
        })
    }

    private var infoButton: some View {
        Button {
            guard available else { return }
            if session.isTiming { session.pause() }
            panel = .instructions
        } label: {
            Image(systemName: "info.circle").font(.system(size: 21, weight: .light))
        }
        .buttonStyle(RoundStyle(size: 42, fill: .white.opacity(0.08), fg: .white, border: false))
        .accessibilityLabel("How to practise \(session.technique.title)")
        .help(session.isTiming ? "Pause and show instructions" : "Show instructions")
        .popover(isPresented: showing(.instructions)) {
            BreathingInstructions(session: session)
        }
    }

    private func select(_ technique: BreathingTechnique, forward: Bool) {
        guard browsing, technique != session.technique else { return }
        self.forward = forward
        if technique != .meditation { lastGuided = technique }
        session.select(technique)
    }

    private func move(_ step: Int) {
        guard session.status == .idle, let index = guided.firstIndex(of: session.technique) else { return }
        select(guided[(index + step + guided.count) % guided.count], forward: step > 0)
    }

    private var title: some View {
        let travel: CGFloat = forward ? 34 : -34
        return ZStack {
            VStack(spacing: 4) {
                Text(session.technique.title)
                    .font(.system(size: 25)).foregroundStyle(.white).frame(height: 32)
                Text(session.technique.subtitle)
                    .font(.system(size: 12)).foregroundStyle(muted).frame(height: 18)
            }
            .accessibilityElement(children: .combine)
            .id(session.technique)
            .transition(.asymmetric(insertion: .offset(x: travel).combined(with: .opacity),
                                    removal: .offset(x: -travel).combined(with: .opacity)))
        }
        .animation(transition, value: session.technique)
    }

    private var pages: some View {
        HStack(spacing: 5) {
            arrow(previous: true)
            HStack(spacing: 0) {
                ForEach(guided.indices, id: \.self) { index in
                    let technique = guided[index]
                    let active = technique == session.technique
                    let size: CGFloat = active ? 8 : 4
                    Button {
                        select(technique, forward: index > (guided.firstIndex(of: session.technique) ?? 0))
                    } label: {
                        Circle().fill(active ? ivory : Color(white: contrast == .increased ? 0.72 : 0.38))
                            .frame(width: size, height: size)
                            .frame(width: 18, height: 32)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(technique.title)
                    .accessibilityValue("\(index + 1) of \(guided.count)")
                    .accessibilityAddTraits(active ? .isSelected : [])
                    .help(technique.title)
                }
            }
            .animation(transition, value: session.technique)
            arrow(previous: false)
        }
        .disabled(!browsing)
    }

    private func arrow(previous: Bool) -> some View {
        let label = previous ? "Previous technique" : "Next technique"
        return Button { move(previous ? -1 : 1) } label: {
            Image(systemName: previous ? "chevron.left" : "chevron.right")
                .font(.system(size: 11, weight: .medium))
        }
        .buttonStyle(RoundStyle(size: 32, fill: .clear, fg: muted, border: false))
        .keyboardShortcut(previous ? .leftArrow : .rightArrow, modifiers: [])
        .accessibilityLabel(label)
        .help(label + (previous ? " (←)" : " (→)"))
    }

    private var cue: some View {
        VStack(spacing: 4) {
            HStack(spacing: 10) {
                Text(session.phaseCue).foregroundStyle(.white)
                if session.status == .preparing || (session.status == .running && !meditating) {
                    Text("\(session.countdown)").foregroundStyle(ivory)
                        .accessibilityLabel("\(session.countdown) seconds")
                } else if session.status == .running {
                    Text(clock(session.remainingSeconds)).foregroundStyle(ivory)
                        .accessibilityLabel("\(session.remainingSeconds) seconds remaining")
                }
            }
            .font(.system(size: 25)).monospacedDigit().frame(height: 32)
            .accessibilityElement(children: .combine)

            Text(detail)
                .font(.system(size: 12)).monospacedDigit().foregroundStyle(muted).frame(height: 18)
        }
    }

    private var detail: String {
        if session.status == .completed {
            return "\(session.technique.title) · \(clock(session.totalSeconds))"
        }
        if meditating && session.status == .running { return "time remaining" }
        let remaining = "\(clock(session.remainingSeconds)) remaining"
        if meditating || session.currentCycle == 0 { return "\(session.technique.title) · \(remaining)" }
        return "round \(session.currentCycle) of \(session.totalCycles) · \(remaining)"
    }

    private var progress: some View {
        Capsule().fill(.white.opacity(contrast == .increased ? 0.42 : 0.23))
            .frame(width: 232, height: 4)
            .overlay(alignment: .leading) {
                Capsule().fill(ivory).frame(width: 232 * session.progress)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Session progress")
            .accessibilityValue(session.progress.formatted(.percent.precision(.fractionLength(0))))
    }

    private func clock(_ seconds: Int) -> String {
        String(format: "%d:%02d", seconds / 60, seconds % 60)
    }

    private var controls: some View {
        HStack(spacing: 14) {
            Button {
                guard available else { return }
                session.soundEnabled.toggle()
            } label: {
                Image(systemName: session.soundEnabled ? "speaker.wave.2" : "speaker.slash")
            }
            .buttonStyle(RoundStyle(size: 36, fill: .clear, fg: muted, border: false))
            .accessibilityLabel("Sound cues")
            .accessibilityValue(session.soundEnabled ? "On" : "Off")
            .help(session.soundEnabled ? "Mute sound cues" : "Enable sound cues")

            switch session.status {
            case .idle:
                action("start", icon: "play.fill", duration: clock(session.totalSeconds), perform: session.start)
                Button {
                    guard browsing, session.status == .idle else { return }
                    panel = .settings
                } label: {
                    Image(systemName: "slider.horizontal.3")
                }
                .buttonStyle(RoundStyle(size: 36, fill: .clear, fg: muted, border: false))
                .accessibilityLabel("Session settings")
                .help("Adjust \(session.technique.title)")
                .popover(isPresented: showing(.settings)) {
                    BreathingSettings(session: session)
                }
            case .completed:
                action("replay", icon: "arrow.counterclockwise", perform: session.replay)
                exitButton(done: true)
            case .paused:
                action("resume", icon: "play.fill", perform: session.resume)
                exitButton(done: false)
            case .preparing, .running:
                action("pause", icon: "pause.fill", perform: session.pause)
                exitButton(done: false)
            }
        }
    }

    private func action(_ label: String, icon: String, duration: String? = nil,
                        perform: @escaping () -> Void) -> some View {
        let expected = session.status
        return Button {
            guard available, session.status == expected else { return }
            // A second click or a held key must not activate the replacement button.
            if let event = NSApp.currentEvent {
                if (event.type == .leftMouseDown || event.type == .leftMouseUp) && event.clickCount > 1 { return }
                if event.type == .keyDown && event.isARepeat { return }
            }
            perform()
        } label: {
            HStack(spacing: 8) {
                Image(systemName: icon).font(.system(size: 10)).accessibilityHidden(true)
                Text(label)
                if let duration { Text(duration).monospacedDigit().foregroundStyle(.black.opacity(0.7)) }
            }
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(.black)
            .frame(width: 134, height: 36)
            .background(Capsule().fill(.white))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .keyboardShortcut(.space, modifiers: [])
        .disabled(panel != nil)
        .help(label + " (Space)")
        .accessibilityLabel(label)
        .accessibilityValue(duration == nil ? "" : "\(session.totalSeconds) seconds")
    }

    private func exitButton(done: Bool) -> some View {
        let label = done ? "Return to techniques" : "Stop session"
        return Button {
            guard available, session.status != .idle else { return }
            session.stop()
        } label: {
            Image(systemName: done ? "checkmark" : "stop.fill")
        }
        .buttonStyle(RoundStyle(size: 36, fill: .white.opacity(0.08), fg: .white, border: false))
        .keyboardShortcut(.cancelAction)
        .disabled(panel != nil)
        .accessibilityLabel(label)
        .help(label + " (Esc)")
    }
}

// Only this subtree updates between the session's whole-second ticks.
private struct BreathingIllustration: View {
    @ObservedObject var session: BreathingSession
    let technique: BreathingTechnique
    let reduceMotion: Bool
    @Environment(\.controlActiveState) private var activity
    @Environment(\.isEnabled) private var enabled
    @State private var idleStart = Date()

    var body: some View {
        let idle = session.status == .idle
        let moving = idle || (session.status == .running && !session.holding)
        let frozen = !enabled || activity == .inactive || !moving || reduceMotion
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: frozen)) { context in
            let sample = idle ? nil : session.sample()
            BreathingArtwork(figure: technique,
                             elapsed: sample?.elapsed ?? context.date.timeIntervalSince(idleStart),
                             fullness: technique == .meditation ? nil : sample?.fullness,
                             reduceMotion: reduceMotion)
        }
    }
}

// Observe only phased trackpad gestures that start over this carousel. Leave the
// event stream intact so AppKit continues to handle scrolling and click-drags.
private struct BreathingSwipe: NSViewRepresentable {
    let move: (Int) -> Void

    func makeNSView(context: Context) -> SwipeArea {
        let area = SwipeArea()
        area.monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak area] event in
            area?.track(event)
            return event
        }
        return area
    }

    func updateNSView(_ area: SwipeArea, context: Context) { area.move = move }

    static func dismantleNSView(_ area: SwipeArea, coordinator: ()) {
        if let monitor = area.monitor { NSEvent.removeMonitor(monitor) }
        area.monitor = nil
        area.move = nil
    }

    final class SwipeArea: NSView {
        var monitor: Any?
        var move: ((Int) -> Void)?
        private var displacement: CGPoint?

        func track(_ event: NSEvent) {
            guard let window, window.isKeyWindow, window === event.window, window.attachedSheet == nil,
                  event.hasPreciseScrollingDeltas, event.momentumPhase.isEmpty,
                  event.modifierFlags.intersection([.command, .option, .control, .shift]).isEmpty,
                  bounds.contains(convert(event.locationInWindow, from: nil)) else {
                displacement = nil
                return
            }
            if event.phase == .began { displacement = .zero }
            guard event.phase == .began || event.phase == .changed, var delta = displacement else {
                displacement = nil
                return
            }
            delta.x += event.scrollingDeltaX
            delta.y += event.scrollingDeltaY
            if abs(delta.y) >= 12 && abs(delta.y) >= abs(delta.x) {
                displacement = nil
            } else if abs(delta.x) >= max(40, 1.5 * abs(delta.y)) {
                displacement = nil
                move?(delta.x < 0 ? 1 : -1)
            } else {
                displacement = delta
            }
        }
    }
}
