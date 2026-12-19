// "Listen to me, not the TV". A noise gate in front of the speech recogniser: sound that is clearly quieter than the person
// at the microphone (a TV across the room, other people talking far away) is replaced with silence before it is recognised,
// so it never turns into a command. The gate adapts: it learns the room's background level and how loud you normally are at
// the mic. The chosen mode is "near" (only voices near the mic), "normal" (cuts only quiet background) or "all" (no gate).
// Limits: a TV that is louder at the microphone than you are cannot be told apart by loudness alone; speak close to the mic
// or turn the TV down. It only reads the loudness of the audio; it never records or stores sound and never touches the key tap.
import AVFoundation

final class VoiceNearGate: @unchecked Sendable {
    static let shared = VoiceNearGate()
    static let key = "keydoVoiceListen"

    private let lock = NSLock()
    private var floorLevel: Float = 0.004
    private var nearRef: Float = 0
    private var hold = 0
    private var filteredNow = false
    private var mode = "near"

    func setMode(_ value: String) {
        lock.lock(); defer { lock.unlock() }
        mode = ["near", "normal", "all"].contains(value) ? value : "near"
        hold = 0
    }

    /// True while the gate is cutting something that is audible but too far or too quiet.
    var isFiltering: Bool {
        lock.lock(); defer { lock.unlock() }
        return filteredNow
    }

    /// True when this piece of audio should be heard; false when it should be silenced.
    func pass(rms: Float) -> Bool {
        lock.lock(); defer { lock.unlock() }
        if mode == "all" { filteredNow = false; return true }
        if rms < floorLevel { floorLevel = floorLevel * 0.9 + rms * 0.1 }
        else if rms < floorLevel * 2 { floorLevel = floorLevel * 0.998 + rms * 0.002 }
        floorLevel = max(floorLevel, 0.0005)
        let threshold: Float = mode == "near" ? max(0.010, floorLevel * 4, nearRef * 0.35) : max(0.006, floorLevel * 2.5)
        if rms >= threshold {
            hold = 16
            filteredNow = false
            nearRef = nearRef == 0 ? rms : min(0.3, nearRef * 0.98 + rms * 0.02)
            return true
        }
        if hold > 0 { hold -= 1; filteredNow = false; return true }
        filteredNow = rms > floorLevel * 2.5
        return false
    }

    /// Replaces the sound in the buffer with silence (the timing stays, so the recogniser is not confused).
    static func silence(_ buffer: AVAudioPCMBuffer) {
        guard let channels = buffer.floatChannelData else { return }
        let frames = Int(buffer.frameLength)
        for channel in 0..<Int(buffer.format.channelCount) { memset(channels[channel], 0, frames * MemoryLayout<Float>.size) }
    }
}
