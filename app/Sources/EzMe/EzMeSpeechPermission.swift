// The one place that asks macOS for speech and microphone access.
// macOS answers on a background queue, so this is deliberately not tied to the main actor: the answer is handed
// back on the main queue and nothing here touches the interface.
import Foundation
import AVFoundation
import Speech
import AppKit

enum SpeechPermission {
    enum Answer { case ready, speechDenied, micDenied }

    static func request(_ done: @escaping @Sendable (Answer) -> Void) {
        SFSpeechRecognizer.requestAuthorization { status in
            guard status == .authorized else {
                DispatchQueue.main.async { done(.speechDenied) }
                return
            }
            switch AVCaptureDevice.authorizationStatus(for: .audio) {
            case .authorized:
                DispatchQueue.main.async { done(.ready) }
            case .notDetermined:
                AVCaptureDevice.requestAccess(for: .audio) { granted in
                    DispatchQueue.main.async { done(granted ? .ready : .micDenied) }
                }
            default:
                DispatchQueue.main.async { done(.micDenied) }
            }
        }
    }

    private static let noticeKey = "keydoSpeechDeniedNoticeShown"

    /// Asks for Speech Recognition and Microphone access when the app starts, so every voice feature works the first time.
    /// Only asks while macOS has not been asked yet. If access was refused, explains once how to switch it on.
    @MainActor static func askAtLaunch() {
        // Voice asks by itself the first time it is used, so there is no need to stop somebody at launch.
        if KDQuiet.on { return }
        if UserDefaults.standard.string(forKey: "EzMeUpdateFeed") != nil { return }
        let speech = SFSpeechRecognizer.authorizationStatus()
        let mic = AVCaptureDevice.authorizationStatus(for: .audio)
        if speech == .authorized && mic == .authorized { return }
        if speech == .notDetermined || mic == .notDetermined {
            request { answer in
                if answer != .ready { Task { @MainActor in showDeniedNotice(speechOff: answer == .speechDenied) } }
            }
            return
        }
        showDeniedNotice(speechOff: speech != .authorized)
    }

    @MainActor private static func showDeniedNotice(speechOff: Bool) {
        if UserDefaults.standard.bool(forKey: noticeKey) { return }
        UserDefaults.standard.set(true, forKey: noticeKey)
        let alert = NSAlert()
        alert.messageText = "Turn on voice for KeyDo"
        alert.informativeText = "KeyDo needs Speech Recognition and Microphone access for dictation, \u{201C}open popup\u{201D} and every voice feature. Open System Settings \u{2192} Privacy & Security and switch both on for KeyDo."
        alert.addButton(withTitle: speechOff ? "Open Speech Recognition settings" : "Open Microphone settings")
        alert.addButton(withTitle: speechOff ? "Open Microphone settings" : "Open Speech Recognition settings")
        alert.addButton(withTitle: "Not now")
        NSApp.activate(ignoringOtherApps: true)
        let pane: (Bool) -> String = { speech in "x-apple.systempreferences:com.apple.preference.security?" + (speech ? "Privacy_SpeechRecognition" : "Privacy_Microphone") }
        switch alert.runModal() {
        case .alertFirstButtonReturn: if let url = URL(string: pane(speechOff)) { NSWorkspace.shared.open(url) }
        case .alertSecondButtonReturn: if let url = URL(string: pane(!speechOff)) { NSWorkspace.shared.open(url) }
        default: break
        }
    }
}
