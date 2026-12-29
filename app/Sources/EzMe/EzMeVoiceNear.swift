// "Listen to me, not the TV". A noise gate in front of the speech recogniser: sound that is clearly quieter than the person
// at the microphone (a TV across the room, other people talking far away) is replaced with silence before it is recognised,
// so it never turns into a command. The gate adapts: it learns the room's background level and how loud you normally are at
// the mic. The chosen mode is "all" (default: no gate, so a soft voice is never lost), "normal" (cuts only quiet background) or "near" (only voices near the mic). The gate only compares loudness with what it has learned, never with a fixed level, so a quiet microphone is not cut off; for the first few seconds it lets everything through while it learns.
// Limits: a TV that is louder at the microphone than you are cannot be told apart by loudness alone; speak close to the mic
// or turn the TV down. It only reads the loudness of the audio; it never records or stores sound and never touches the key tap.
import AVFoundation

final class VoiceNearGate: @unchecked Sendable {
    static let shared = VoiceNearGate()
    static let key = "keydoVoiceListen"
    static let defaultMode = "all"

    private let lock = NSLock()
    private var floorLevel: Float = 0.004
    private var voiceLevel: Float = 0
    private var hold = 0
    private var learning = 160
    private var filteredNow = false
    private var mode = VoiceNearGate.defaultMode

    func setMode(_ value: String) {
        lock.lock(); defer { lock.unlock() }
        mode = ["near", "normal", "all"].contains(value) ? value : VoiceNearGate.defaultMode
        hold = 0
        learning = 160
    }

    /// True while far or quiet sound is being cut.
    var isFiltering: Bool {
        lock.lock(); defer { lock.unlock() }
        return filteredNow
    }

    /// True when this piece of audio should be heard; false when it should be silenced.
    func pass(rms: Float) -> Bool {
        lock.lock(); defer { lock.unlock() }
        // The quiet level of the room: follows the quietest sound down quickly and drifts up slowly.
        if rms < floorLevel { floorLevel = floorLevel * 0.9 + rms * 0.1 }
        else if rms < floorLevel * 1.6 { floorLevel = floorLevel * 0.999 + rms * 0.001 }
        floorLevel = max(floorLevel, 0.0003)
        // How loud you are: learned from clearly louder-than-room sound.
        if rms > floorLevel * 3 { voiceLevel = voiceLevel == 0 ? rms : min(0.3, voiceLevel * 0.97 + rms * 0.03) }
        if mode == "all" { filteredNow = false; return true }
        if learning > 0 { learning -= 1; filteredNow = false; return true }
        let threshold: Float = mode == "near" ? max(floorLevel * 3, voiceLevel * 0.30) : max(floorLevel * 2.2, voiceLevel * 0.10)
        if rms >= threshold {
            hold = 28
            filteredNow = false
            return true
        }
        if hold > 0 { hold -= 1; filteredNow = false; return true }
        filteredNow = rms > floorLevel * 2
        return false
    }

    /// Replaces the sound in the buffer with silence (the timing stays, so the recogniser is not confused).
    static func silence(_ buffer: AVAudioPCMBuffer) {
        guard let channels = buffer.floatChannelData else { return }
        let frames = Int(buffer.frameLength)
        for channel in 0..<Int(buffer.format.channelCount) { memset(channels[channel], 0, frames * MemoryLayout<Float>.size) }
    }
}
