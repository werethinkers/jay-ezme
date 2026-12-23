import SwiftUI
import AppKit
import Foundation
import CryptoKit
import Security

// In-app updater.
// The website publishes update/latest.json. The app compares its build number with the feed,
// downloads the new zip, checks its SHA-256 and code signature, swaps the app bundle in place
// and relaunches. User data lives outside the app bundle, so nothing is lost on update.

struct EzMeUpdateManifest: Codable, Equatable {
    var version: String
    var build: Int
    var url: String
    var sha256: String
    var notes: String?
    var published: String?
    var minimumSystemVersion: String?
}

@MainActor
final class EzMeUpdater: ObservableObject {
    static let shared = EzMeUpdater()
    nonisolated static let feedURL = URL(string: "https://ezme.ezyourlife.com/update/latest.json")!
    // Lovable Cloud (Supabase) project "EzMe Marketing Backend". The publishable key is public by design:
    // it can only read app_releases and add rows to app_events (row level security).
    nonisolated static let supabaseURL = "https://cmwnjexfpcfpoeyemxhb.supabase.co"
    nonisolated static let supabaseKey = "sb_publishable_0d1Osr0mqhLIlJHUW-nJqQ_g65tRdbr"

    enum Phase: Equatable {
        case idle
        case checking
        case upToDate
        case available(EzMeUpdateManifest)
        case downloading(Double)
        case installing
        case failed(String)
    }

    @Published var phase: Phase = .idle
    @Published var showSheet = false
    @Published private(set) var latest: EzMeUpdateManifest?

    private var progressObservation: NSKeyValueObservation?
    private var installTask: Task<Void, Never>?
    private var activity: NSObjectProtocol?
    private(set) var downloadStarted = Date()
    private(set) var lastProgressAt = Date()
    private(set) var downloadFraction = 0.0
    private let lastCheckKey = "ezmeUpdateLastCheck"
    private let skippedBuildKey = "ezmeUpdateSkippedBuild"

    var currentVersion: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0" }
    var currentBuild: Int { Int(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "0") ?? 0 }
    var updateAvailable: Bool { if let latest { return latest.build > currentBuild } else { return false } }

    /// Quiet check at launch, at most every six hours. Shows the sheet only when a new build exists
    /// and the person has not chosen to skip that build.
    func checkOnLaunch() {
        if keydoIslandDemo { return }
        let last = UserDefaults.standard.double(forKey: lastCheckKey)
        guard Self.testFeedURL != nil || Date().timeIntervalSince1970 - last > 6 * 3600 else { return }
        Task { await check(userInitiated: false) }
    }

    func checkFromMenu() {
        showSheet = true
        Task { await check(userInitiated: true) }
    }

    func check(userInitiated: Bool) async {
        if keydoIslandDemo { phase = .upToDate; return }
        if case .downloading = phase { return }
        if phase == .installing { return }
        phase = .checking
        do {
            // Ask the database and the website feed together and take the newest build either one knows.
            let candidates: [EzMeUpdateManifest]
            if let testFeed = Self.testFeedURL {
                candidates = [await Self.fetchFromWebsite(testFeed)].compactMap { $0 }
            } else {
                async let fromDatabase = Self.fetchFromDatabase()
                async let fromWebsite = Self.fetchFromWebsite(Self.feedURL)
                candidates = [await fromDatabase, await fromWebsite].compactMap { $0 }
            }
            guard let manifest = candidates.max(by: { $0.build < $1.build }) else {
                throw EzMeUpdateError.message("The update server did not answer. Check your connection and try again.")
            }
            Self.logEvent("update_check", targetBuild: manifest.build)
            UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: lastCheckKey)
            latest = manifest
            if manifest.build > currentBuild && Self.systemSupports(manifest.minimumSystemVersion) {
                phase = .available(manifest)
                let skipped = UserDefaults.standard.integer(forKey: skippedBuildKey)
                if userInitiated || skipped != manifest.build { showSheet = true }
                if Self.testFeedURL != nil && UserDefaults.standard.bool(forKey: "EzMeAutoInstallUpdate") { install() }
            } else {
                phase = .upToDate
            }
        } catch {
            phase = userInitiated ? .failed(Self.describe(error)) : .idle
        }
    }

    /// Test hook used by the Mac smoke test: a feed on this Mac only (http://127.0.0.1 or localhost),
    /// set with `defaults write com.ezme.mac EzMeUpdateFeed <url>`. Ignored for any other host.
    nonisolated static var testFeedURL: URL? {
        guard let value = UserDefaults.standard.string(forKey: "EzMeUpdateFeed"), let url = URL(string: value),
              isLocalTestURL(url) else { return nil }
        return url
    }

    nonisolated static func isLocalTestURL(_ url: URL) -> Bool {
        url.scheme == "http" && (url.host == "127.0.0.1" || url.host == "localhost")
    }

    nonisolated static var userAgent: String {
        let info = Bundle.main.infoDictionary ?? [:]
        return "EzMe/\(info["CFBundleShortVersionString"] as? String ?? "0") (\(info["CFBundleVersion"] as? String ?? "0"))"
    }

    /// Newest stable row in app_releases.
    nonisolated static func fetchFromDatabase() async -> EzMeUpdateManifest? {
        struct Row: Decodable {
            var version: String; var build: Int; var url: String; var sha256: String
            var notes: String?; var minimum_system_version: String?; var published_at: String?
        }
        guard let url = URL(string: supabaseURL + "/rest/v1/app_releases?select=version,build,url,sha256,notes,minimum_system_version,published_at&channel=eq.stable&order=build.desc&limit=1") else { return nil }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalAndRemoteCacheData, timeoutInterval: 8)
        request.setValue(supabaseKey, forHTTPHeaderField: "apikey")
        request.setValue("Bearer " + supabaseKey, forHTTPHeaderField: "Authorization")
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        guard let result = try? await fastSession.data(for: request),
              (result.1 as? HTTPURLResponse)?.statusCode == 200,
              let row = (try? JSONDecoder().decode([Row].self, from: result.0))?.first else { return nil }
        return EzMeUpdateManifest(version: row.version, build: row.build, url: row.url, sha256: row.sha256,
                                  notes: row.notes, published: row.published_at, minimumSystemVersion: row.minimum_system_version)
    }

    /// update/latest.json on the website (fallback when the database can't be reached).
    nonisolated static func fetchFromWebsite(_ feed: URL) async -> EzMeUpdateManifest? {
        var request = URLRequest(url: feed, cachePolicy: .reloadIgnoringLocalAndRemoteCacheData, timeoutInterval: 8)
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        guard let result = try? await fastSession.data(for: request),
              (result.1 as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return try? JSONDecoder().decode(EzMeUpdateManifest.self, from: result.0)
    }

    /// Anonymous update event (version, build, macOS version). Fire and forget; failures are ignored.
    nonisolated static func logEvent(_ event: String, targetBuild: Int? = nil, detail: String? = nil) {
        guard let url = URL(string: supabaseURL + "/rest/v1/app_events") else { return }
        let info = Bundle.main.infoDictionary ?? [:]
        var row: [String: Any] = [
            "event": event,
            "version": info["CFBundleShortVersionString"] as? String ?? "0",
            "build": Int(info["CFBundleVersion"] as? String ?? "0") ?? 0,
            "os_version": String(ProcessInfo.processInfo.operatingSystemVersionString.prefix(40)),
        ]
        if let targetBuild { row["target_build"] = targetBuild }
        if let detail { row["detail"] = String(detail.prefix(300)) }
        var request = URLRequest(url: url, timeoutInterval: 15)
        request.httpMethod = "POST"
        request.setValue(supabaseKey, forHTTPHeaderField: "apikey")
        request.setValue("Bearer " + supabaseKey, forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("return=minimal", forHTTPHeaderField: "Prefer")
        request.httpBody = try? JSONSerialization.data(withJSONObject: row)
        URLSession.shared.dataTask(with: request).resume()
    }

    func skipThisVersion() {
        if let latest { UserDefaults.standard.set(latest.build, forKey: skippedBuildKey) }
        showSheet = false
    }

    func install() {
        guard case .available(let manifest) = phase else { return }
        installTask = Task { await performInstall(manifest) }
    }

    /// Stops the download. Closing the window does not stop it; only this does.
    func cancelInstall() {
        installTask?.cancel()
    }

    /// "42% · about 1 min 10 s left", or a waiting message when nothing has arrived for a while.
    func downloadSummary(now: Date = Date()) -> String {
        let percent = Int((downloadFraction * 100).rounded())
        var text = "\(percent)%"
        if now.timeIntervalSince(lastProgressAt) > 20 {
            return text + " · Waiting for the connection. KeyDo keeps trying and carries on by itself."
        }
        let elapsed = now.timeIntervalSince(downloadStarted)
        if downloadFraction > 0.02 && elapsed > 3 {
            let left = Int((elapsed * (1 - downloadFraction) / downloadFraction).rounded())
            if left < 10 { text += " · less than 10 seconds left" }
            else if left < 60 { text += " · about \(left) seconds left" }
            else { text += " · about \(left / 60) min \(left % 60) s left" }
        } else {
            text += " · working out the time left"
        }
        return text
    }

    // MARK: - Install

    private func performInstall(_ manifest: EzMeUpdateManifest) async {
        let fm = FileManager.default
        let work = fm.temporaryDirectory.appendingPathComponent("EzMeUpdate-\(UUID().uuidString)", isDirectory: true)
        do {
            guard let url = URL(string: manifest.url), url.scheme == "https" || (Self.testFeedURL != nil && Self.isLocalTestURL(url)) else {
                throw EzMeUpdateError.message("The update link is not secure.")
            }
            try fm.createDirectory(at: work, withIntermediateDirectories: true)
            Self.logEvent("update_started", targetBuild: manifest.build)
            phase = .downloading(0)
            downloadStarted = Date(); lastProgressAt = Date(); downloadFraction = 0
            // Keep the Mac awake and KeyDo out of App Nap while the update downloads, so it does not stall when nobody is touching the mouse.
            activity = ProcessInfo.processInfo.beginActivity(options: [.userInitiated, .idleSystemSleepDisabled], reason: "Downloading the KeyDo update")
            defer { if let held = activity { ProcessInfo.processInfo.endActivity(held); activity = nil } }
            let zip = work.appendingPathComponent("EzMe.zip")
            try await download(url, to: zip)
            try Task.checkCancellation()

            phase = .installing
            // Checking, unpacking and verifying are heavy: do them off the main thread so the window stays smooth.
            let build = currentBuild
            let newApp: URL = try await Task.detached(priority: .userInitiated) {
                let digest = SHA256.hash(data: try Data(contentsOf: zip, options: .mappedIfSafe)).map { String(format: "%02x", $0) }.joined()
                guard digest.caseInsensitiveCompare(manifest.sha256.trimmingCharacters(in: .whitespacesAndNewlines)) == .orderedSame else {
                    throw EzMeUpdateError.message("The download was damaged (checksum mismatch). Nothing was changed.")
                }
                let extracted = work.appendingPathComponent("extracted", isDirectory: true)
                try FileManager.default.createDirectory(at: extracted, withIntermediateDirectories: true)
                try Self.run("/usr/bin/ditto", ["-x", "-k", zip.path, extracted.path])
                guard let app = try FileManager.default.contentsOfDirectory(at: extracted, includingPropertiesForKeys: nil).first(where: { $0.pathExtension == "app" }) else {
                    throw EzMeUpdateError.message("The download did not contain the KeyDo app.")
                }
                try Self.verify(newApp: app, manifest: manifest, currentBuild: build)
                return app
            }.value

            let current = Bundle.main.bundleURL
            let parent = current.deletingLastPathComponent()
            var destination = parent.appendingPathComponent("EzMe.app")
            var currentArgument = current.path
            if Self.needsRelocation(current) || !fm.isWritableFile(atPath: parent.path) {
                // Running from a temporary or read-only place (a download, a disk image, a folder we cannot write to):
                // install into Applications instead, and leave the old copy where it is.
                guard let target = Self.applicationsTarget() else {
                    NSWorkspace.shared.activateFileViewerSelecting([newApp])
                    throw EzMeUpdateError.message("The new version is ready and open in Finder. Drag it into Applications to finish.")
                }
                destination = target
                currentArgument = "-"
            } else if destination.standardizedFileURL != current.standardizedFileURL && fm.fileExists(atPath: destination.path) {
                // Use a clean "EzMe.app" name when possible, so "EzMe 3.38.app" does not keep an old version in its name.
                destination = current
            }

            let script = work.appendingPathComponent("install.sh")
            try Self.installScript.write(to: script, atomically: true, encoding: .utf8)
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/bin/sh")
            process.arguments = [script.path, String(ProcessInfo.processInfo.processIdentifier), newApp.path, currentArgument, destination.path, work.path]
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
            try process.run()
            // Close the sheet, then quit. If AppKit doesn't quit within a few seconds (seen on macOS 15
            // with a sheet open), exit anyway so the installer can swap the bundle and relaunch.
            showSheet = false
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { NSApp.terminate(nil) }
            DispatchQueue.main.asyncAfter(deadline: .now() + 4) { exit(0) }
        } catch {
            try? fm.removeItem(at: work)
            if Task.isCancelled || error is CancellationError || (error as? URLError)?.code == .cancelled {
                phase = .available(manifest)
                return
            }
            Self.logEvent("update_failed", targetBuild: manifest.build, detail: Self.describe(error))
            phase = .failed(Self.describe(error))
        }
    }

    /// One session for every update request: no waiting for connectivity, no cache, several connections.
    nonisolated static let fastSession: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpMaximumConnectionsPerHost = 6
        configuration.waitsForConnectivity = false
        configuration.timeoutIntervalForRequest = 20
        configuration.timeoutIntervalForResource = 900
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.httpAdditionalHeaders = ["User-Agent": userAgent]
        return URLSession(configuration: configuration)
    }()

    /// A second session for the big download: it waits for the network to come back instead of failing,
    /// and gives a slow connection plenty of time. Only Cancel stops it.
    nonisolated static let downloadSession: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpMaximumConnectionsPerHost = 6
        configuration.waitsForConnectivity = true
        configuration.timeoutIntervalForRequest = 120
        configuration.timeoutIntervalForResource = 6 * 3600
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.httpAdditionalHeaders = ["User-Agent": userAgent]
        return URLSession(configuration: configuration)
    }()

    private func setProgress(_ value: Double) {
        guard case .downloading = phase else { return }
        let next = max(downloadFraction, min(1, max(0, value)))   // never goes backwards, even when a piece is retried
        if next > downloadFraction { lastProgressAt = Date() }
        downloadFraction = next
        phase = .downloading(next)
    }

    /// Downloads in four pieces at once when the server allows it, which is much faster than one connection.
    /// Falls back to a single download if anything about that fails.
    private func download(_ url: URL, to destination: URL) async throws {
        let report: @Sendable (Double) -> Void = { [weak self] value in
            Task { @MainActor in self?.setProgress(value) }
        }
        if !Self.isLocalTestURL(url), let total = await Self.contentLength(of: url), total > 1_500_000 {
            do {
                try await Self.downloadInParts(url, total: total, to: destination, report: report)
                return
            } catch {
                try? FileManager.default.removeItem(at: destination)
                if Self.wasCancelled(error) { throw error }
            }
        }
        var attempt = 0
        while true {
            do {
                try await Self.downloadWhole(url, to: destination, report: report)
                return
            } catch {
                attempt += 1
                if Self.wasCancelled(error) || attempt >= 4 { throw error }
                try await Task.sleep(nanoseconds: UInt64(attempt) * 3_000_000_000)
            }
        }
    }

    /// The size of the file, read with a one-byte range request (works with signed download links).
    nonisolated private static func contentLength(of url: URL) async -> Int64? {
        var request = URLRequest(url: url, timeoutInterval: 10)
        request.setValue("bytes=0-0", forHTTPHeaderField: "Range")
        guard let result = try? await fastSession.data(for: request),
              let http = result.1 as? HTTPURLResponse, http.statusCode == 206,
              let range = http.value(forHTTPHeaderField: "Content-Range"),
              let size = range.split(separator: "/").last.flatMap({ Int64($0) }), size > 0 else { return nil }
        return size
    }

    private final class PartProgress: @unchecked Sendable {
        private let lock = NSLock()
        private var done: [Double]
        private let sizes: [Double]
        init(sizes: [Int64]) { self.sizes = sizes.map { Double($0) }; done = Array(repeating: 0, count: sizes.count) }
        func set(_ index: Int, _ fraction: Double) -> Double {
            lock.lock(); defer { lock.unlock() }
            done[index] = fraction
            let finished = zip(done, sizes).reduce(0) { $0 + $1.0 * $1.1 }
            return finished / max(1, sizes.reduce(0, +))
        }
    }

    private final class ObservationBox: @unchecked Sendable { var value: NSKeyValueObservation?; var task: URLSessionTask? }

    nonisolated private static func wasCancelled(_ error: Error) -> Bool {
        Task.isCancelled || error is CancellationError || (error as? URLError)?.code == .cancelled
    }

    /// One piece, tried again a few times if the connection drops.
    nonisolated private static func fetchPartWithRetry(_ url: URL, range: ClosedRange<Int64>, index: Int, progress: PartProgress, report: @escaping @Sendable (Double) -> Void) async throws -> URL {
        var attempt = 0
        while true {
            do {
                return try await fetchPart(url, range: range, index: index, progress: progress, report: report)
            } catch {
                attempt += 1
                if wasCancelled(error) || attempt >= 5 { throw error }
                try await Task.sleep(nanoseconds: UInt64(attempt) * 3_000_000_000)
            }
        }
    }

    nonisolated private static func downloadInParts(_ url: URL, total: Int64, to destination: URL, report: @escaping @Sendable (Double) -> Void) async throws {
        let pieces: Int64 = 4
        let size = (total + pieces - 1) / pieces
        var ranges: [ClosedRange<Int64>] = []
        var start: Int64 = 0
        while start < total { ranges.append(start...min(total - 1, start + size - 1)); start += size }
        let progress = PartProgress(sizes: ranges.map { $0.upperBound - $0.lowerBound + 1 })
        var parts = [URL?](repeating: nil, count: ranges.count)
        try await withThrowingTaskGroup(of: (Int, URL).self) { group in
            for (index, range) in ranges.enumerated() {
                group.addTask { (index, try await fetchPartWithRetry(url, range: range, index: index, progress: progress, report: report)) }
            }
            for try await (index, part) in group { parts[index] = part }
        }
        let manager = FileManager.default
        manager.createFile(atPath: destination.path, contents: nil)
        let handle = try FileHandle(forWritingTo: destination)
        defer { try? handle.close() }
        for part in parts {
            guard let part else { throw EzMeUpdateError.message("The download failed. Try again later.") }
            try handle.write(contentsOf: Data(contentsOf: part, options: .mappedIfSafe))
            try? manager.removeItem(at: part)
        }
    }

    nonisolated private static func fetchPart(_ url: URL, range: ClosedRange<Int64>, index: Int, progress: PartProgress, report: @escaping @Sendable (Double) -> Void) async throws -> URL {
        var request = URLRequest(url: url)
        request.setValue("bytes=\(range.lowerBound)-\(range.upperBound)", forHTTPHeaderField: "Range")
        let box = ObservationBox()
        defer { box.value = nil }
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<URL, Error>) in
            let task = downloadSession.downloadTask(with: request) { location, response, error in
                if let error { continuation.resume(throwing: error); return }
                guard let location, let http = response as? HTTPURLResponse, http.statusCode == 206 else {
                    continuation.resume(throwing: EzMeUpdateError.message("The download failed. Try again later."))
                    return
                }
                let part = FileManager.default.temporaryDirectory.appendingPathComponent("EzMePart-\(UUID().uuidString)")
                do {
                    try FileManager.default.moveItem(at: location, to: part)
                    continuation.resume(returning: part)
                } catch {
                    continuation.resume(throwing: error)
                }
            }
            box.value = task.progress.observe(\.fractionCompleted) { value, _ in
                report(progress.set(index, value.fractionCompleted))
            }
            box.task = task
            task.resume()
            }
        } onCancel: {
            box.task?.cancel()
        }
    }

    nonisolated private static func downloadWhole(_ url: URL, to destination: URL, report: @escaping @Sendable (Double) -> Void) async throws {
        let box = ObservationBox()
        defer { box.value = nil }
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            let session = isLocalTestURL(url) ? URLSession.shared : downloadSession
            let task = session.downloadTask(with: url) { location, response, error in
                if let error { continuation.resume(throwing: error); return }
                guard let location, let http = response as? HTTPURLResponse, http.statusCode == 200 else {
                    continuation.resume(throwing: EzMeUpdateError.message("The download failed. Try again later."))
                    return
                }
                do {
                    try? FileManager.default.removeItem(at: destination)
                    try FileManager.default.moveItem(at: location, to: destination)
                    continuation.resume()
                } catch {
                    continuation.resume(throwing: error)
                }
            }
            box.value = task.progress.observe(\.fractionCompleted) { value, _ in report(value.fractionCompleted) }
            box.task = task
            task.resume()
            }
        } onCancel: {
            box.task?.cancel()
        }
    }

    /// Checks the new bundle is EzMe, is newer, has a valid signature, and (when this copy is signed
    /// with a real identity) is signed by the same identity.
    nonisolated private static func verify(newApp: URL, manifest: EzMeUpdateManifest, currentBuild: Int) throws {
        guard let info = NSDictionary(contentsOf: newApp.appendingPathComponent("Contents/Info.plist")),
              let bundleID = info["CFBundleIdentifier"] as? String,
              bundleID == Bundle.main.bundleIdentifier else {
            throw EzMeUpdateError.message("The download is not a KeyDo build.")
        }
        let newBuild = Int(info["CFBundleVersion"] as? String ?? "0") ?? 0
        guard newBuild > currentBuild else {
            throw EzMeUpdateError.message("The download is not newer than this copy.")
        }

        var newCode: SecStaticCode?
        guard SecStaticCodeCreateWithPath(newApp as CFURL, [], &newCode) == errSecSuccess, let newCode else {
            throw EzMeUpdateError.message("Could not read the new app's signature.")
        }
        let strict = SecCSFlags(rawValue: UInt32(kSecCSCheckAllArchitectures) | UInt32(kSecCSStrictValidate))
        guard SecStaticCodeCheckValidity(newCode, strict, nil) == errSecSuccess else {
            throw EzMeUpdateError.message("The new app's signature is not valid. Nothing was changed.")
        }

        var selfCode: SecCode?
        var selfStatic: SecStaticCode?
        guard SecCodeCopySelf([], &selfCode) == errSecSuccess, let selfCode,
              SecCodeCopyStaticCode(selfCode, [], &selfStatic) == errSecSuccess, let selfStatic else { return }
        var signingInfo: CFDictionary?
        guard SecCodeCopySigningInformation(selfStatic, SecCSFlags(rawValue: UInt32(kSecCSSigningInformation)), &signingInfo) == errSecSuccess,
              let dict = signingInfo as? [String: Any] else { return }
        let flags = (dict[kSecCodeInfoFlags as String] as? NSNumber)?.uint32Value ?? 0
        let isAdhoc = flags & SecCodeSignatureFlags.adhoc.rawValue != 0
        if isAdhoc { return } // An ad-hoc copy has no identity to compare against.

        var requirement: SecRequirement?
        guard SecCodeCopyDesignatedRequirement(selfStatic, [], &requirement) == errSecSuccess, let requirement else { return }
        guard SecStaticCodeCheckValidity(newCode, strict, requirement) == errSecSuccess else {
            throw EzMeUpdateError.message("The new app is not signed by the KeyDo publisher. Nothing was changed.")
        }
    }

    // Waits for EzMe to quit, swaps the bundle (restoring the old one if the copy fails), and relaunches.
    // Arguments: pid, new app, current app, destination app, work dir.
    private static let installScript = """
    #!/bin/sh
    PID="$1"; NEW="$2"; CURRENT="$3"; DEST="$4"; WORK="$5"
    i=0
    while kill -0 "$PID" 2>/dev/null && [ $i -lt 75 ]; do sleep 0.2; i=$((i+1)); done
    if kill -0 "$PID" 2>/dev/null; then kill -TERM "$PID" 2>/dev/null; sleep 3; fi
    if kill -0 "$PID" 2>/dev/null; then kill -KILL "$PID" 2>/dev/null; sleep 1; fi
    BACKUP="$WORK/EzMe-previous.app"
    OLD="$CURRENT"
    if [ "$CURRENT" = "-" ]; then OLD="$DEST"; fi
    if [ -e "$OLD" ]; then
      if ! mv "$OLD" "$BACKUP"; then open "$OLD"; exit 1; fi
    fi
    if ditto "$NEW" "$DEST"; then
      xattr -dr com.apple.quarantine "$DEST" 2>/dev/null
      open "$DEST"
      sleep 5
      rm -rf "$WORK"
    else
      rm -rf "$DEST"
      if [ -e "$BACKUP" ]; then mv "$BACKUP" "$OLD"; open "$OLD"; else open "$NEW"; fi
    fi
    """

    // MARK: - Helpers

    /// True when the running copy sits somewhere temporary or read-only: macOS App Translocation (opened straight from
    /// Downloads or a zip) or a mounted disk image.
    private static func needsRelocation(_ app: URL) -> Bool {
        let path = app.standardizedFileURL.path
        return path.contains("/AppTranslocation/") || path.hasPrefix("/Volumes/")
    }

    /// Where to install when the running copy cannot be replaced: /Applications, or ~/Applications when that is not writable.
    private static func applicationsTarget() -> URL? {
        let fm = FileManager.default
        if fm.isWritableFile(atPath: "/Applications") { return URL(fileURLWithPath: "/Applications/EzMe.app") }
        let home = fm.homeDirectoryForCurrentUser.appendingPathComponent("Applications", isDirectory: true)
        try? fm.createDirectory(at: home, withIntermediateDirectories: true)
        return fm.isWritableFile(atPath: home.path) ? home.appendingPathComponent("EzMe.app") : nil
    }

    nonisolated private static func run(_ tool: String, _ arguments: [String]) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: tool)
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw EzMeUpdateError.message("Could not unpack the update.")
        }
    }

    private static func systemSupports(_ minimum: String?) -> Bool {
        guard let minimum, !minimum.isEmpty else { return true }
        let parts = minimum.split(separator: ".").compactMap { Int($0) }
        let required = OperatingSystemVersion(majorVersion: parts.count > 0 ? parts[0] : 0,
                                              minorVersion: parts.count > 1 ? parts[1] : 0,
                                              patchVersion: parts.count > 2 ? parts[2] : 0)
        return ProcessInfo.processInfo.isOperatingSystemAtLeast(required)
    }

    private static func describe(_ error: Error) -> String {
        if let error = error as? EzMeUpdateError, case .message(let text) = error { return text }
        return error.localizedDescription
    }
}

enum EzMeUpdateError: Error {
    case message(String)
}

// MARK: - UI

/// Sidebar button: "Check for updates", or "Update available" with a dot when a new build is out.
struct EzMeUpdateSidebarButton: View {
    @ObservedObject var updater: EzMeUpdater
    var collapsed: Bool

    var body: some View {
        Button {
            updater.checkFromMenu()
        } label: {
            HStack(spacing: 8) {
                Image(systemName: updater.updateAvailable ? "arrow.down.circle.fill" : "arrow.triangle.2.circlepath")
                if !collapsed {
                    Text(updater.updateAvailable ? "Update available" : "Check for updates")
                    Spacer(minLength: 0)
                }
            }
            .font(ZervaFonts.text(13, .bold))
            .padding(10)
            .frame(maxWidth: .infinity, alignment: collapsed ? .center : .leading)
            .background(updater.updateAvailable ? Color(red: 1, green: 0.80, blue: 0.38).opacity(0.28) : Color.white.opacity(0.08),
                        in: RoundedRectangle(cornerRadius: 9))
        }
        .buttonStyle(.kdPress)
        .foregroundStyle(.white)
        .help("Version \(updater.currentVersion) (build \(updater.currentBuild))")
    }
}

struct EzMeUpdateSheet: View {
    @ObservedObject var updater: EzMeUpdater

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            KeyDoBrandMark(height: 26)
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("KeyDo updates").font(ZervaFonts.display(26)).tracking(-0.6).foregroundStyle(Butter.cocoa)
                    Text("This Mac has version \(updater.currentVersion) (build \(String(updater.currentBuild))).")
                        .font(ZervaFonts.text(13)).foregroundStyle(Butter.inkMuted)
                }
                Spacer(minLength: 8)
                KeyDoArt(scene: .update, height: 84)
            }
            content.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            Divider()
            HStack {
                if case .available = updater.phase {
                    Button("Skip this version") { updater.skipThisVersion() }
                }
                Spacer()
                if case .downloading = updater.phase {
                    Button("Cancel download") { updater.cancelInstall() }
                }
                Button(closeTitle) { updater.showSheet = false }
                    .keyboardShortcut(.cancelAction)
                    .disabled(updater.phase == .installing)
                if case .available = updater.phase {
                    Button("Update now") { updater.install() }
                        .keyboardShortcut(.defaultAction)
                        .buttonStyle(.kdProminent)
                } else if case .failed = updater.phase {
                    Button("Try again") { Task { await updater.check(userInitiated: true) } }
                }
            }
        }
        .padding(24)
        // A fixed size, so the window is the same while checking, downloading and showing the notes (it was cut off before).
        .frame(width: 600, height: 560)
        .background(Butter.cream)
        .keyDoThemed()
    }

    private var closeTitle: String {
        if case .available = updater.phase { return "Later" }
        return "Close"
    }

    @ViewBuilder private var content: some View {
        switch updater.phase {
        case .idle, .checking:
            HStack(spacing: 10) { ProgressView().controlSize(.small); Text("Checking ezme.ezyourlife.com for a new version...") }
        case .upToDate:
            Label("You have the latest version.", systemImage: "checkmark.seal.fill").foregroundStyle(Butter.leaf)
        case .available(let manifest):
            VStack(alignment: .leading, spacing: 8) {
                Text("Version \(manifest.version) (build \(String(manifest.build))) is ready.").font(ZervaFonts.text(14, .semibold))
                if let notes = manifest.notes, !notes.isEmpty {
                    ScrollView { KeyDoNotesView(markdown: notes) }
                        .frame(maxHeight: .infinity)
                        .padding(10)
                        .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
                }
                Text("KeyDo will download the update, replace itself and reopen. Your shortcuts, media and settings stay as they are.")
                    .font(ZervaFonts.text(11.5)).foregroundStyle(Butter.inkMuted)
            }
        case .downloading(let value):
            VStack(alignment: .leading, spacing: 8) {
                Text("Downloading update...").font(ZervaFonts.text(14, .semibold))
                ProgressView(value: value)
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    Text(updater.downloadSummary(now: context.date)).font(.callout.monospacedDigit())
                }
                Text("The download keeps going even if you close this window or leave the Mac idle. It stops only when you press Cancel download.")
                    .font(ZervaFonts.text(11.5)).foregroundStyle(Butter.inkMuted)
            }
        case .installing:
            HStack(spacing: 10) { ProgressView().controlSize(.small); Text("Installing. KeyDo will reopen in a moment.") }
        case .failed(let message):
            Label(message, systemImage: "exclamationmark.triangle.fill").foregroundStyle(Butter.burnt)
        }
    }
}
