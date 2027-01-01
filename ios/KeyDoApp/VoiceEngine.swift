import AVFoundation
import Speech
import SwiftUI

/// Listens and writes down what is said, on the phone where the language allows it.
/// A start that fails cleans up after itself, so the next one works.
@MainActor final class Dictator: ObservableObject {
    @Published var transcript = ""
    @Published var isRecording = false
    @Published var message: String?
    @Published var level: CGFloat = 0
    /// Called once when the person stopped talking.
    var finished: ((String) -> Void)?

    private let engine = AVAudioEngine()
    private var tapped = false
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var watch: Task<Void, Never>?
    private var changed = Date()
    private let recognizer = SFSpeechRecognizer(locale: Locale.current) ?? SFSpeechRecognizer()

    func start() {
        guard !isRecording else { return }
        message = nil
        transcript = ""
        // KeyDo never listens to its own voice.
        Speaker.shared.stop()
        Task {
            let speech = await withCheckedContinuation { (next: CheckedContinuation<SFSpeechRecognizerAuthorizationStatus, Never>) in SFSpeechRecognizer.requestAuthorization { next.resume(returning: $0) } }
            guard speech == .authorized else { message = "Allow Speech Recognition for KeyDo in Settings."; return }
            guard await AVAudioApplication.requestRecordPermission() else { message = "Allow the Microphone for KeyDo in Settings."; return }
            begin()
        }
    }

    private func begin() {
        guard !isRecording else { return }
        guard let recognizer, recognizer.isAvailable else { message = "Speech recognition is not available right now."; return }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.record, mode: .measurement, options: .duckOthers)
            try session.setActive(true, options: .notifyOthersOnDeactivation)
            let request = SFSpeechAudioBufferRecognitionRequest()
            request.shouldReportPartialResults = true
            request.addsPunctuation = true
            if recognizer.supportsOnDeviceRecognition { request.requiresOnDeviceRecognition = true }
            self.request = request
            let input = engine.inputNode, format = input.outputFormat(forBus: 0)
            // During a call, or without a microphone, the format is empty; a tap on it would end the app.
            guard format.sampleRate > 0, format.channelCount > 0 else { clean(); message = "The microphone is in use by another app."; return }
            if tapped { input.removeTap(onBus: 0) }
            input.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, _ in
                request.append(buffer)
                let loud = Self.loudness(buffer)
                Task { @MainActor in self?.level = loud }
            }
            tapped = true
            engine.prepare()
            try engine.start()
            task = recognizer.recognitionTask(with: request) { [weak self] result, error in
                let text = result?.bestTranscription.formattedString, over = error != nil || result?.isFinal == true
                Task { @MainActor in
                    guard let self, self.request === request else { return }
                    if let text, text != self.transcript { self.transcript = text; self.changed = Date() }
                    if over { self.stop() }
                }
            }
            isRecording = true
            changed = Date()
            watch = Task { [weak self] in
                while !Task.isCancelled {
                    try? await Task.sleep(nanoseconds: 200_000_000)
                    guard let self, self.isRecording else { return }
                    let quiet = Date().timeIntervalSince(self.changed)
                    if self.transcript.isEmpty ? quiet > 8 : quiet > 1.6 { self.stop(); return }
                }
            }
        } catch {
            clean()
            message = "Could not start the microphone."
        }
    }

    func stop() {
        guard isRecording else { return }
        let words = transcript
        clean()
        finished?(words)
    }
    func cancel() { finished = nil; clean() }

    private func clean() {
        isRecording = false
        level = 0
        watch?.cancel(); watch = nil
        if engine.isRunning { engine.stop() }
        if tapped { engine.inputNode.removeTap(onBus: 0); tapped = false }
        request?.endAudio()
        task?.cancel()
        request = nil
        task = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    nonisolated private static func loudness(_ buffer: AVAudioPCMBuffer) -> CGFloat {
        guard let data = buffer.floatChannelData?[0], buffer.frameLength > 0 else { return 0 }
        var sum: Float = 0
        for index in 0..<Int(buffer.frameLength) { sum += data[index] * data[index] }
        return CGFloat(min(1, sqrt(sum / Float(buffer.frameLength)) * 9))
    }
}
