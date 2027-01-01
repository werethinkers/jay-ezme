import SwiftUI

/// Speak, then the words wait for the keyboard. Keyboards cannot use the microphone, so the keyboard's Dictate opens this.
struct VoiceView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var model: AppModel
    @StateObject private var dictator = Dictator()

    var body: some View {
        KDScreen {
            VStack(spacing: 20) {
                HStack {
                    Text("Speak").font(ZervaFonts.text(28, .bold))
                    Spacer()
                    KDChip(title: "Done") { dictator.stop(); dismiss() }
                }
                ScrollView {
                    Text(dictator.transcript.isEmpty ? "Tap the mic and talk." : dictator.transcript)
                        .font(ZervaFonts.text(20, .medium))
                        .foregroundColor(dictator.transcript.isEmpty ? Butter.inkMuted : Butter.cocoa)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .kdCard()
                }
                if let message = dictator.message {
                    Text(message).font(ZervaFonts.text(15, .semibold)).foregroundColor(Butter.cocoa)
                }
                Button {
                    if dictator.isRecording { dictator.stop() } else { dictator.start() }
                } label: {
                    Image(systemName: dictator.isRecording ? "stop.fill" : "mic.fill")
                        .font(.system(size: 30, weight: .bold)).foregroundColor(Butter.onCoral)
                        .frame(width: 84, height: 84)
                        .background(Circle().fill(Butter.coral))
                }
                .buttonStyle(KDPressStyle(scale: 0.9))
                .accessibilityLabel(dictator.isRecording ? "Stop" : "Start speaking")
                HStack(spacing: 10) {
                    Button("Keep for keyboard") {
                        dictator.stop()
                        SharedStore.savePendingDictation(dictator.transcript)
                        model.say("Ready. Switch back and the keyboard types it")
                        dismiss()
                    }
                    .buttonStyle(KDProminentStyle())
                    .disabled(dictator.transcript.isEmpty)
                    KDChip(title: "Copy", symbol: "doc.on.doc") {
                        UIPasteboard.general.string = dictator.transcript
                        model.say("Copied")
                    }
                }
            }
            .padding(20)
        }
        .onAppear { dictator.start() }
        .onDisappear { dictator.stop() }
    }
}
