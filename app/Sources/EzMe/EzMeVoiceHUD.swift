// A small live strip while the mic is on, in the spirit of real-time voice control: you see what KeyDo hears as you speak,
// what it is about to do, and what it just did, and you can stop it with one click or by saying "stop". It never takes
// keyboard focus and it is not part of the key tap.
import SwiftUI

struct KeyDoVoiceHUD: View {
    @ObservedObject private var voice = KeyDoVoice.shared
    @AppStorage(KeyDoVoiceWindows.key) private var newWindows = true
    @AppStorage(VoiceNearGate.key) private var listenMode = VoiceNearGate.defaultMode
    @AppStorage(KeyDoCompanion.enabledKey) private var companionOn = true

    private var line: String {
        if !voice.feedback.isEmpty { return voice.feedback }
        if !voice.partial.isEmpty { return voice.partial }
        if !voice.phrase.isEmpty { return voice.phrase }
        return "Listening… say “open WishStudio”, or a shortcut"
    }

    var body: some View {
        Group {
            if voice.phase == .listening && !voice.wakeOnly {
                HStack(spacing: 10) {
                    Image(systemName: "waveform").font(ZervaFonts.text(14, .semibold)).foregroundStyle(Butter.coral)
                        .symbolEffect(.variableColor.iterative, isActive: true)
                    if voice.ignoringFar { Image(systemName: "speaker.slash").font(ZervaFonts.text(12)).foregroundStyle(Butter.inkMuted).help("Ignoring distant sound") }
                    Capsule().fill(Butter.coral).frame(width: 4 + voice.level * 30, height: 5).frame(width: 36, alignment: .leading).help("What the microphone hears")
                    Text(line).font(ZervaFonts.text(13, .medium)).foregroundStyle(Butter.cocoa).lineLimit(1).truncationMode(.head)
                        .frame(maxWidth: 380, alignment: .leading)
                    Button { voice.cancelPending() } label: { Text("Undo").font(ZervaFonts.text(11, .semibold)).foregroundStyle(Butter.inkMuted) }
                        .buttonStyle(.kdPress).help("Drop what was just heard")
                    Button { voice.userStop() } label: {
                        Image(systemName: "stop.fill").font(ZervaFonts.text(10, .bold)).foregroundStyle(Butter.cocoa)
                            .frame(width: 22, height: 22).background(Butter.honey, in: Circle())
                    }.buttonStyle(.kdPress).help("Stop listening (or say “stop”)")
                }
                .padding(.horizontal, 14).padding(.vertical, 9)
                .background(Butter.cream, in: Capsule())
                .overlay(Capsule().stroke(Butter.coral.opacity(0.35), lineWidth: 1))
                .shadow(color: .black.opacity(0.12), radius: 10, y: 3)
                .environment(\.colorScheme, .light)
                .contextMenu {
                    Picker("Listen to", selection: $listenMode) {
                        Text("Normal (recommended)").tag("normal")
                        Text("Only me, near the mic").tag("near")
                        Text("Everything").tag("all")
                    }
                    Toggle("Open apps in a new window", isOn: $newWindows)
                    Toggle("Let KeyDo click and type in other apps", isOn: $companionOn)
                    Button("What can I say?") { KeyDoLive.shared.showHelp = true }
                }
                .onChange(of: listenMode) { value in VoiceNearGate.shared.setMode(value) }
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .padding(.bottom, 18)
            }
        }
        .animation(.easeOut(duration: 0.2), value: voice.phase == .listening && !voice.wakeOnly)
    }
}


/// One mic button for the whole app: the top bar of the KeyDo window and the browser window use it, so voice looks and behaves the same
/// everywhere and nothing floats over the page. The strip above (KeyDoVoiceHUD) shows what is heard.
struct KeyDoMicButton: View {
    @ObservedObject private var voice = KeyDoVoice.shared
    var yielding = true
    private var on: Bool { voice.phase == .listening && !voice.wakeOnly }

    var body: some View {
        Button {
            if voice.phase == .off || voice.wakeOnly { voice.start(.app, yielding: yielding) } else { voice.stop() }
        } label: {
            ZStack {
                Circle().fill(on ? Butter.coral.opacity(0.16) : Color.clear)
                    .frame(width: 34 + CGFloat(on ? voice.level : 0) * 8, height: 34 + CGFloat(on ? voice.level : 0) * 8)
                Circle().stroke(on ? Butter.coral : Butter.honey, lineWidth: 1.5).frame(width: 34, height: 34)
                Image(systemName: on ? "mic.fill" : "mic").font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(on ? Butter.coral : Butter.cocoa)
            }
            .frame(width: 42, height: 42)
        }
        .buttonStyle(.kdPress)
        .help(on ? "Listening. Click to stop." : "Voice commands. Click, then speak.")
        .accessibilityLabel("Voice commands")
    }
}
