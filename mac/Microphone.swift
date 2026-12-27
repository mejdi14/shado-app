import AppKit
import AVFoundation
import SwiftUI

enum MicrophoneProblem: Error {
    case denied, restricted, unavailable, failed, noAudio, inputLost

    static var status: String {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .notDetermined: return "Permission requested when you first record"
        case .authorized: return "Allowed"
        case .denied: return "Denied"
        case .restricted: return "Restricted by macOS"
        @unknown default: return "Unknown"
        }
    }

    // Let each recorder open the system input even if AVFoundation can't discover a default capture device.
    @MainActor static func checkInput() async throws {
        if AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined {
            guard await AVCaptureDevice.requestAccess(for: .audio) else {
                throw AVCaptureDevice.authorizationStatus(for: .audio) == .restricted ? Self.restricted : Self.denied
            }
        }
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized: return
        case .denied: throw Self.denied
        case .restricted: throw Self.restricted
        default: throw Self.failed
        }
    }

    var message: String {
        switch self {
        case .denied: return "Allow Shadow Studio in System Settings → Privacy & Security → Microphone, then retry recording."
        case .restricted: return "macOS restricts microphone access. Check Screen Time or device management restrictions, then retry recording."
        case .unavailable: return "Shadow Studio couldn’t get audio from the selected input. Check System Settings → Sound → Input, then try again."
        case .failed: return "Recording couldn’t start. Check System Settings → Sound → Input, then try again."
        case .noAudio: return "No audio arrived from the selected microphone. Check the input level in Sound Settings, then try again."
        case .inputLost: return "The microphone stopped sending audio during this take. Check its connection and record the line again."
        }
    }
}

struct MicrophoneSettingsButton: View {
    var showSound = false

    var body: some View {
        Button(showSound ? "Open Sound Settings" : "Open Microphone Settings") {
            let pane = showSound ? "com.apple.Sound-Settings.extension?input" : "com.apple.preference.security?Privacy_Microphone"
            guard let url = URL(string: "x-apple.systempreferences:\(pane)") else { return }
            if !NSWorkspace.shared.open(url),
               let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.systempreferences") {
                NSWorkspace.shared.open(app)
            }
        }
    }
}

struct MicrophoneRecoveryView: View {
    let problem: MicrophoneProblem

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(problem.message, systemImage: "exclamationmark.circle")
                .font(.callout).foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
            if problem != .restricted {
                MicrophoneSettingsButton(showSound: problem != .denied)
                    .buttonStyle(PillStyle(compact: true))
            }
        }
    }
}
