import AVFoundation
import Speech
import SwiftUI

/// Keyboards cannot use the microphone, so the keyboard's Dictate button opens this screen.
/// The text is left for the keyboard, which inserts it when the person switches back.
final class Dictator: ObservableObject {
    @Published var transcript = ""
    @Published var isRecording = false
    @Published var message: String?

    private let engine = AVAudioEngine()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private let recognizer = SFSpeechRecognizer(locale: Locale.current) ?? SFSpeechRecognizer()

    func start() {
        message = nil
        SFSpeechRecognizer.requestAuthorization { status in
            DispatchQueue.main.async {
                guard status == .authorized else {
                    self.message = "Allow Speech Recognition for KeyDo in Settings."
                    return
                }
                AVAudioSession.sharedInstance().requestRecordPermission { granted in
                    DispatchQueue.main.async {
                        guard granted else {
                            self.message = "Allow the Microphone for KeyDo in Settings."
                            return
                        }
                        self.begin()
                    }
                }
            }
        }
    }

    private func begin() {
        guard !isRecording, let recognizer = recognizer, recognizer.isAvailable else {
            if !isRecording { message = "Speech recognition is not available right now." }
            return
        }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.record, mode: .measurement, options: .duckOthers)
            try session.setActive(true, options: .notifyOthersOnDeactivation)

            let request = SFSpeechAudioBufferRecognitionRequest()
            request.shouldReportPartialResults = true
            self.request = request

            let input = engine.inputNode
            let format = input.outputFormat(forBus: 0)
            input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
                request.append(buffer)
            }
            engine.prepare()
            try engine.start()

            task = recognizer.recognitionTask(with: request) { [weak self] result, error in
                DispatchQueue.main.async {
                    if let result = result { self?.transcript = result.bestTranscription.formattedString }
                    if error != nil || result?.isFinal == true { self?.stop() }
                }
            }
            isRecording = true
        } catch {
            message = "Could not start the microphone."
            stop()
        }
    }

    func stop() {
        guard isRecording else { return }
        isRecording = false
        engine.stop()
        engine.inputNode.removeTap(onBus: 0)
        request?.endAudio()
        task?.finish()
        request = nil
        task = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}

struct DictationView: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var dictator = Dictator()
    @State private var saved = false

    var body: some View {
        NavigationView {
            VStack(spacing: 20) {
                ScrollView {
                    Text(dictator.transcript.isEmpty ? "Tap the microphone and speak." : dictator.transcript)
                        .font(.title3)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding()
                }
                .background(Brand.cream)
                .foregroundColor(Brand.charcoal)
                .cornerRadius(12)

                if let message = dictator.message {
                    Text(message).font(.footnote)
                }

                Button {
                    dictator.isRecording ? dictator.stop() : dictator.start()
                } label: {
                    Image(systemName: dictator.isRecording ? "stop.fill" : "mic.fill")
                        .font(.system(size: 30))
                        .foregroundColor(Brand.charcoal)
                        .frame(width: 80, height: 80)
                        .background(Brand.coral)
                        .clipShape(Circle())
                }
                .accessibilityLabel(dictator.isRecording ? "Stop" : "Start dictating")

                if saved {
                    Text("Saved. Go back to your other app (tap its name at the top left of the screen), open the KeyDo keyboard, and your text is inserted.")
                        .font(.footnote)
                }

                Button("Use this text") {
                    dictator.stop()
                    SharedStore.savePendingDictation(dictator.transcript)
                    saved = true
                }
                .buttonStyle(.borderedProminent)
                .tint(Brand.coral)
                .foregroundColor(Brand.charcoal)
                .disabled(dictator.transcript.isEmpty)
            }
            .padding()
            .navigationTitle("Dictate")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") {
                        dictator.stop()
                        dismiss()
                    }
                }
            }
            .onAppear { dictator.start() }
            .onDisappear { dictator.stop() }
        }
    }
}
