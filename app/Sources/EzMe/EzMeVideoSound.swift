// Sound choices for the Video Editor: keep the original sound, add music over it, replace it, or remove it.
import SwiftUI
import AVFoundation
import UniformTypeIdentifiers
import AppKit

enum VideoSoundMode: String, CaseIterable, Identifiable {
    case keep = "Keep original"
    case add = "Add music"
    case replace = "Replace sound"
    case mute = "No sound"
    var id: String { rawValue }
}

struct VideoSoundError: LocalizedError {
    let text: String
    var errorDescription: String? { text }
}

enum VideoSound {
    /// Rewrites `video` in place with the chosen sound. Music shorter than the video repeats; longer music stops with the video.
    static func apply(to video: URL, mode: VideoSoundMode, music: URL?, volume: Double) async throws {
        guard mode != .keep else { return }
        if (mode == .add || mode == .replace) && music == nil { throw VideoSoundError(text: "Choose the music or sound file first.") }
        let asset = AVURLAsset(url: video)
        let length = try await asset.load(.duration)
        guard length.seconds.isFinite, length.seconds > 0, let sourceVideo = try await asset.loadTracks(withMediaType: .video).first else {
            throw VideoSoundError(text: "This video could not be read.")
        }
        let composition = AVMutableComposition()
        guard let videoTrack = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) else {
            throw VideoSoundError(text: "This Mac could not start the new video.")
        }
        let whole = CMTimeRange(start: .zero, duration: length)
        try videoTrack.insertTimeRange(whole, of: sourceVideo, at: .zero)
        videoTrack.preferredTransform = try await sourceVideo.load(.preferredTransform)

        if mode == .add, let original = try await asset.loadTracks(withMediaType: .audio).first,
           let track = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) {
            try track.insertTimeRange(whole, of: original, at: .zero)
        }

        var parameters: [AVMutableAudioMixInputParameters] = []
        if mode == .add || mode == .replace, let music {
            let musicAsset = AVURLAsset(url: music)
            guard let source = try await musicAsset.loadTracks(withMediaType: .audio).first else {
                throw VideoSoundError(text: "That file has no sound in it.")
            }
            let musicLength = try await musicAsset.load(.duration)
            guard musicLength.seconds.isFinite, musicLength.seconds > 0,
                  let track = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) else {
                throw VideoSoundError(text: "That sound file could not be used.")
            }
            var cursor = CMTime.zero
            while cursor < length {
                let piece = CMTimeMinimum(musicLength, CMTimeSubtract(length, cursor))
                try track.insertTimeRange(CMTimeRange(start: .zero, duration: piece), of: source, at: cursor)
                cursor = CMTimeAdd(cursor, piece)
            }
            let setting = AVMutableAudioMixInputParameters(track: track)
            setting.setVolume(Float(max(0, min(1, volume))), at: .zero)
            parameters.append(setting)
        }

        guard let session = AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetHighestQuality) else {
            throw VideoSoundError(text: "The sound could not be changed on this Mac.")
        }
        if !parameters.isEmpty {
            let mix = AVMutableAudioMix()
            mix.inputParameters = parameters
            session.audioMix = mix
        }
        let temp = video.deletingLastPathComponent().appendingPathComponent("sound-" + UUID().uuidString.prefix(6) + ".mp4")
        session.outputURL = temp
        session.outputFileType = .mp4
        session.shouldOptimizeForNetworkUse = true
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            session.exportAsynchronously {
                if session.status == .completed { continuation.resume() }
                else { continuation.resume(throwing: session.error ?? VideoSoundError(text: "The sound could not be added.")) }
            }
        }
        try FileManager.default.removeItem(at: video)
        try FileManager.default.moveItem(at: temp, to: video)
    }
}

/// The small "Sound" box in the Cut and Join screens.
struct VideoSoundChoice: View {
    @Binding var mode: VideoSoundMode
    @Binding var music: URL?
    @Binding var volume: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text("Sound").font(ZervaFonts.text(11.5, .semibold)).foregroundStyle(Butter.inkMuted)
            Picker("", selection: $mode) { ForEach(VideoSoundMode.allCases) { Text($0.rawValue).tag($0) } }.labelsHidden().pickerStyle(.menu)
            if mode == .add || mode == .replace {
                HStack(spacing: 8) {
                    Button { choose() } label: { Label(music == nil ? "Choose music\u{2026}" : "Change", systemImage: "music.note") }.buttonStyle(.kdBordered).controlSize(.small)
                    Text(music?.lastPathComponent ?? "No file yet").font(ZervaFonts.text(11.5)).foregroundStyle(Butter.cocoa).lineLimit(1).truncationMode(.middle)
                }
                HStack(spacing: 8) {
                    Text("Music volume").font(ZervaFonts.text(11.5)).foregroundStyle(Butter.inkMuted)
                    Slider(value: $volume, in: 0.05...1).tint(Butter.coral)
                    Text("\(Int(volume * 100))%").font(ZervaFonts.text(11.5)).foregroundStyle(Butter.cocoa).frame(width: 40)
                }
                Text(mode == .add ? "The original sound stays. Music repeats or stops to fit the video." : "The original sound is removed. Music repeats or stops to fit the video.")
                    .font(ZervaFonts.text(11)).foregroundStyle(Butter.inkMuted)
            }
        }
    }

    private func choose() {
        let panel = NSOpenPanel()
        panel.title = "Choose music or any audio file (a video works too)"
        panel.allowedContentTypes = [.audio, .movie]
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK { music = panel.url }
    }
}
