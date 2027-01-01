import SwiftUI
import AppKit
import Foundation
import CryptoKit
import AuthenticationServices

// Cloud accounts and sync.
// People sign in with email and password (Supabase Auth in the Lovable Cloud project). Their workspace lives in the cloud:
//  - text files in the profile folder (clips.json, collections.json, ...) and the app's settings go to the
//    workspace_files table, one row per file, readable only by that user (row level security);
//  - attachments and other files go to the private ezme-media storage bucket under <user id>/.
// While someone is signed in, EzMe keeps a working copy in its profile folder so shortcuts expand instantly.
// Signing out uploads anything pending, then deletes that copy and the synced settings from this Mac.

extension Notification.Name {
    static let ezmeCloudDataChanged = Notification.Name("EzMeCloudDataChanged")
}

struct EzMeCloudSession: Codable {
    var accessToken: String
    var refreshToken: String
    var expiresAt: Double
    var userID: String
    var email: String
    var name: String?
}

enum EzMeCloudError: Error {
    case message(String)
}

@MainActor
final class EzMeCloud: ObservableObject {
    static let shared = EzMeCloud()

    nonisolated static let supabaseURL = EzMeUpdater.supabaseURL
    nonisolated static let supabaseKey = EzMeUpdater.supabaseKey
    nonisolated static let bucket = "ezme-media"
    private static let sessionAccount = "ezme.cloud.session"
    private static let settingsPath = "settings.plist"
    private static let secretsPath = "keys.plist"
    private static let manifestName = ".ezme-sync-manifest.json"
    private static let profileToken = "{{EZME_PROFILE}}"

    @Published private(set) var session: EzMeCloudSession?
    @Published var status = ""
    @Published var isWorking = false
    @Published private(set) var lastSynced: Date?
    @Published var lastError: String?
    /// Files that stay on this Mac because they are too big for the cloud (over 45 MB), or could not be sent this time.
    @Published private(set) var leftOnMac: [String] = []
    /// The biggest file the cloud storage accepts is 50 MB. Bigger ones are skipped so one film never stops the whole account.
    static let mostBytes: Int64 = 45 * 1024 * 1024

    private var profile: URL?
    private var manifest: [String: ManifestEntry] = [:]
    private var timer: Timer?
    private var tick = 0
    private var syncing = false
    private var pullRequested = false
    private var activationObserver: NSObjectProtocol?
    private var pendingAppleNonce: String?
    private var googleAuthSession: ASWebAuthenticationSession?
    private let webAuthContext = WebAuthContext()
    @Published var pendingOTPEmail: String? = nil
    private var pendingOTPPassword: String = ""

    struct ManifestEntry: Codable {
        var sha: String?
        var size: Int64?
        var mtime: Double?
        var remote: String?
    }

    init() {
        // Without an account server there is no session to look for, so the Keychain is left alone and the app opens at once.
        if KeyDoServer.isSet, let raw = KeyStore.load(account: Self.sessionAccount), let data = raw.data(using: .utf8),
           let saved = try? JSONDecoder().decode(EzMeCloudSession.self, from: data) {
            session = saved
        }
    }

    var isSignedIn: Bool { session != nil }
    var email: String { session?.email ?? "" }

    nonisolated static func profileDirectoryPath(identity: String) -> URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("MiniJ", isDirectory: true)
            .appendingPathComponent("Profiles", isDirectory: true)
            .appendingPathComponent(ezmeProfileSlug(identity), isDirectory: true)
    }

    static func profileDirectory(identity: String) -> URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("MiniJ", isDirectory: true)
            .appendingPathComponent("Profiles", isDirectory: true)
            .appendingPathComponent(ezmeProfileSlug(identity), isDirectory: true)
    }

    // MARK: - Email sign-in

    /// Signs in, or creates the account first when `create` is true.
    func signIn(email rawEmail: String, password: String, create: Bool, onSignedIn: @escaping (String) -> Void) {
        guard !isWorking else { return }
        let email = rawEmail.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard email.contains("@"), email.contains("."), email.count >= 5 else { lastError = "Enter a valid email address."; return }
        guard password.count >= 8 else { lastError = "Use a password of at least 8 characters."; return }
        lastError = nil
        isWorking = true
        status = create ? "Creating your account..." : "Signing in..."
        Task {
            do {
                let body = try JSONSerialization.data(withJSONObject: ["email": email, "password": password])
                if create {
                    let data = try await Self.authRequest(path: "/auth/v1/signup", body: body)
                    if let newSession = try? Self.decodeSession(data) {
                        await finishSignIn(newSession, onSignedIn: onSignedIn)
                    } else {
                        await MainActor.run {
                            isWorking = false
                            status = ""
                            pendingOTPEmail = email
                            pendingOTPPassword = password
                        }
                    }
                } else {
                    let data = try await Self.authRequest(path: "/auth/v1/token?grant_type=password", body: body)
                    await finishSignIn(try Self.decodeSession(data), onSignedIn: onSignedIn)
                }
            } catch {
                fail(Self.describe(error))
            }
        }
    }

    func verifyEmailOTP(code: String, onSignedIn: @escaping (String) -> Void) {
        guard let email = pendingOTPEmail, !isWorking else { return }
        let token = code.trimmingCharacters(in: .whitespacesAndNewlines)
        guard token.count == 6 else { lastError = "Enter the 6-digit code from your email."; return }
        lastError = nil; isWorking = true; status = "Verifying code..."
        let pwd = pendingOTPPassword
        Task {
            do {
                let verifyBody = try JSONSerialization.data(withJSONObject: ["type": "signup", "email": email, "token": token])
                _ = try await Self.authRequest(path: "/auth/v1/verify", body: verifyBody)
                let loginBody = try JSONSerialization.data(withJSONObject: ["email": email, "password": pwd])
                let data = try await Self.authRequest(path: "/auth/v1/token?grant_type=password", body: loginBody)
                await MainActor.run { pendingOTPEmail = nil; pendingOTPPassword = "" }
                await finishSignIn(try Self.decodeSession(data), onSignedIn: onSignedIn)
            } catch { fail(Self.describe(error)) }
        }
    }

    func cancelOTP() {
        pendingOTPEmail = nil; pendingOTPPassword = ""; lastError = nil; status = ""
    }

    func sendPasswordReset(email rawEmail: String) {
        let email = rawEmail.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard email.contains("@") else { lastError = "Type your email address first."; return }
        lastError = nil
        Task {
            do {
                let body = try JSONSerialization.data(withJSONObject: ["email": email])
                _ = try await Self.authRequest(path: "/auth/v1/recover", body: body)
                status = "If \(email) has an account, a reset link is on its way."
            } catch { fail(Self.describe(error)) }
        }
    }

    // MARK: - OAuth sign-in (Apple + Google via Supabase)

    func prepareAppleSignIn(request: ASAuthorizationAppleIDRequest) {
        let raw = Self.randomURLSafe(32)
        pendingAppleNonce = raw
        request.requestedScopes = [.email, .fullName]
        request.nonce = Self.sha256(raw)
    }

    func completeAppleSignIn(result: Result<ASAuthorization, Error>, onSignedIn: @escaping (String) -> Void) {
        switch result {
        case .success(let auth):
            guard let cred = auth.credential as? ASAuthorizationAppleIDCredential,
                  let tokenData = cred.identityToken,
                  let idToken = String(data: tokenData, encoding: .utf8) else {
                fail("Apple didn't return an identity token."); return
            }
            isWorking = true; status = "Signing in with Apple..."
            let nonce = pendingAppleNonce; pendingAppleNonce = nil
            Task {
                do {
                    var params: [String: Any] = ["access_token": idToken]
                    if let n = nonce { params["nonce"] = n }
                    let body = try JSONSerialization.data(withJSONObject: params)
                    let data = try await Self.authRequest(path: "/auth/v1/token?grant_type=apple", body: body)
                    await finishSignIn(try Self.decodeSession(data), onSignedIn: onSignedIn)
                } catch { fail(Self.describe(error)) }
            }
        case .failure(let error):
            if (error as? ASAuthorizationError)?.code != .canceled { fail(error.localizedDescription) }
        }
    }

    func signInWithGoogle(onSignedIn: @escaping (String) -> Void) {
        guard !isWorking else { return }
        isWorking = true; status = "Opening Google sign-in..."
        var comps = URLComponents(string: Self.supabaseURL + "/auth/v1/authorize")!
        comps.queryItems = [
            URLQueryItem(name: "provider", value: "google"),
            URLQueryItem(name: "redirect_to", value: "keydo://auth/callback")
        ]
        guard let authURL = comps.url else { fail("Could not build sign-in URL."); return }
        let session = ASWebAuthenticationSession(url: authURL, callbackURLScheme: "keydo") { [weak self] callbackURL, error in
            Task { @MainActor in
                guard let self else { return }
                self.googleAuthSession = nil
                if let error {
                    if (error as? ASWebAuthenticationSessionError)?.code == .canceledLogin { self.isWorking = false }
                    else { self.fail(error.localizedDescription) }
                    return
                }
                guard let url = callbackURL else { self.fail("No callback URL received."); return }
                await self.handleOAuthCallback(url, onSignedIn: onSignedIn)
            }
        }
        session.presentationContextProvider = webAuthContext
        session.prefersEphemeralWebBrowserSession = false
        googleAuthSession = session
        session.start()
    }

    private func handleOAuthCallback(_ url: URL, onSignedIn: @escaping (String) -> Void) async {
        let fragment = url.fragment ?? ""
        var params: [String: String] = [:]
        for part in fragment.split(separator: "&") {
            let kv = part.split(separator: "=", maxSplits: 1)
            if kv.count == 2 { params[String(kv[0])] = String(kv[1]).removingPercentEncoding ?? String(kv[1]) }
        }
        guard let accessToken = params["access_token"], let refreshToken = params["refresh_token"] else {
            fail("OAuth callback missing tokens. Enable the Google provider in your Supabase dashboard.")
            return
        }
        let expiresAt = Double(params["expires_at"] ?? "") ?? (Date().timeIntervalSince1970 + 3600)
        do {
            let newSession = try await Self.fetchOAuthUser(accessToken: accessToken, refreshToken: refreshToken, expiresAt: expiresAt)
            await finishSignIn(newSession, onSignedIn: onSignedIn)
        } catch { fail(Self.describe(error)) }
    }

    nonisolated private static func fetchOAuthUser(accessToken: String, refreshToken: String, expiresAt: Double) async throws -> EzMeCloudSession {
        var req = URLRequest(url: URL(string: supabaseURL + "/auth/v1/user")!, timeoutInterval: 30)
        req.setValue(supabaseKey, forHTTPHeaderField: "apikey")
        req.setValue("Bearer " + accessToken, forHTTPHeaderField: "Authorization")
        let (data, response) = try await URLSession.shared.data(for: req)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            throw EzMeCloudError.message("Could not fetch user profile from OAuth session.")
        }
        struct Meta: Decodable { var full_name: String?; var name: String? }
        struct User: Decodable { var id: String; var email: String?; var user_metadata: Meta? }
        let user = try JSONDecoder().decode(User.self, from: data)
        guard let email = user.email, !email.isEmpty else {
            throw EzMeCloudError.message("The OAuth account has no email address.")
        }
        return EzMeCloudSession(accessToken: accessToken, refreshToken: refreshToken, expiresAt: expiresAt,
                                userID: user.id, email: email.lowercased(),
                                name: user.user_metadata?.full_name ?? user.user_metadata?.name)
    }

    func finishSignIn(_ newSession: EzMeCloudSession, onSignedIn: @escaping (String) -> Void) async {
        do {
            store(newSession)
            status = "Loading your workspace..."
            let folder = Self.profileDirectory(identity: newSession.email)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            profile = folder
            manifest = loadManifest(folder); stamps = [:]
            let remoteFiles = try await listRemoteFiles()
            let remoteMedia = try await listRemoteMedia()
            if remoteFiles.isEmpty && remoteMedia.isEmpty {
                let imported = importLocalAccount(into: folder, email: newSession.email)
                try await push()
                if let imported { finishImport(imported) }
            } else {
                _ = try await pull(files: remoteFiles, media: remoteMedia)
            }
            saveManifest()
            lastSynced = Date()
            status = "Signed in as \(newSession.email)"
            isWorking = false
            onSignedIn(newSession.email)
        } catch {
            fail(Self.describe(error))
        }
    }

    func fail(_ message: String) {
        isWorking = false
        status = ""
        lastError = message
    }

    // MARK: - Sign out

    /// Uploads pending changes, then removes this person's working copy and synced settings from the Mac.
    /// If the upload fails, nothing is deleted unless `force` is true.
    func signOut(force: Bool = false) async -> Bool {
        isWorking = true
        defer { isWorking = false }
        stopSync()
        if session != nil, profile != nil, !force {
            stamps = [:]
            do { try await push(); saveManifest() } catch {
                lastError = "Couldn't upload your latest changes (\(Self.describe(error))). Connect to the internet and try again, or sign out anyway."
                startSync(profile: profile!)
                return false
            }
        }
        if let session {
            var request = URLRequest(url: URL(string: Self.supabaseURL + "/auth/v1/logout")!)
            request.httpMethod = "POST"
            request.setValue(Self.supabaseKey, forHTTPHeaderField: "apikey")
            request.setValue("Bearer " + session.accessToken, forHTTPHeaderField: "Authorization")
            _ = try? await URLSession.shared.data(for: request)
            try? FileManager.default.removeItem(at: Self.profileDirectory(identity: session.email))
        }
        for key in Self.syncedDefaultsKeys() { UserDefaults.standard.removeObject(forKey: key) }
        for account in Self.syncedKeychainAccounts() { _ = KeyStore.save("", account: account) }
        _ = KeyStore.save("", account: Self.sessionAccount)
        session = nil
        profile = nil
        manifest = [:]
        stamps = [:]
        lastSynced = nil
        lastError = nil
        status = "Signed out. Nothing from your account is left on this Mac."
        return true
    }

    // MARK: - Sync loop

    func startSync(profile folder: URL) {
        guard session != nil else { return }
        if profile?.standardizedFileURL != folder.standardizedFileURL || manifest.isEmpty {
            profile = folder
            manifest = loadManifest(folder); stamps = [:]
        }
        guard timer == nil else { return }
        pullRequested = true
        timer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.timerFired() }
        }
        activationObserver = NotificationCenter.default.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.pullRequested = true }
        }
        timerFired()
    }

    func stopSync() {
        timer?.invalidate()
        timer = nil
        if let activationObserver { NotificationCenter.default.removeObserver(activationObserver) }
        activationObserver = nil
    }

    func syncNow() {
        pullRequested = true
        timerFired()
    }

    private func timerFired() {
        guard !syncing, session != nil, profile != nil else { return }
        tick += 1
        let doPull = pullRequested || tick % 12 == 0
        pullRequested = false
        syncing = true
        Task {
            defer { syncing = false }
            do {
                try await push()
                if doPull {
                    let changed = try await pull(files: listRemoteFiles(), media: listRemoteMedia())
                    if changed { NotificationCenter.default.post(name: .ezmeCloudDataChanged, object: nil) }
                }
                saveManifest()
                lastSynced = Date()
                lastError = nil
            } catch {
                lastError = Self.describe(error)
            }
        }
    }

    // MARK: - Push (this Mac -> cloud)

    /// Size and date of the text files that were read last. A file that did not change is not read and worked out again every five seconds.
    private var stamps: [String: String] = [:]
    private static func stamp(_ url: URL) -> String? {
        guard let about = try? FileManager.default.attributesOfItem(atPath: url.path), let size = about[.size] as? NSNumber, let date = about[.modificationDate] as? Date else { return nil }
        return "\(size) \(date.timeIntervalSince1970)"
    }

    private func push() async throws {
        guard let folder = profile, let session = try await freshSession() else { return }
        let fm = FileManager.default
        // Settings, keys and the folders with pictures are looked at every half minute; a changed shortcut still goes up within five seconds.
        let whole = stamps.isEmpty || tick % 6 == 0

        // Text files at the top of the profile folder, with this Mac's folder path replaced by a token.
        var seenText = Set<String>()
        // A folder or a file that cannot be read for a moment is not a deleted one.
        let inside = try fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.isRegularFileKey])
        for url in inside where url.pathExtension.lowercased() == "json" && url.lastPathComponent != Self.manifestName {
            let path = url.lastPathComponent, stamp = Self.stamp(url)
            if let stamp, stamps[path] == stamp, manifest[path] != nil { seenText.insert(path); continue }
            seenText.insert(path)
            guard let raw = try? String(contentsOf: url, encoding: .utf8) else { continue }
            let content = tokenize(raw, folder: folder)
            let sha = Self.sha256(content)
            if manifest[path]?.sha != sha {
                try await upsertFile(path: path, content: content, sha: sha, session: session)
                manifest[path] = ManifestEntry(sha: sha, remote: sha)
            }
            stamps[path] = stamp
        }
        for key in manifest.keys where !whole && !key.hasPrefix("media:") && key != Self.settingsPath && key != Self.secretsPath && !seenText.contains(key) {
            try await deleteFile(path: key, session: session)
            manifest[key] = nil
        }
        guard whole else { return }
        // Settings.
        let settings = tokenize(Self.settingsSnapshot(), folder: folder)
        let settingsSHA = Self.sha256(settings)
        seenText.insert(Self.settingsPath)
        if manifest[Self.settingsPath]?.sha != settingsSHA {
            try await upsertFile(path: Self.settingsPath, content: settings, sha: settingsSHA, session: session)
            manifest[Self.settingsPath] = ManifestEntry(sha: settingsSHA, remote: settingsSHA)
        }

        // AI provider keys and other EzMe Keychain items, so they follow the account too.
        let secrets = Self.secretsSnapshot()
        let secretsSHA = Self.sha256(secrets)
        seenText.insert(Self.secretsPath)
        if manifest[Self.secretsPath]?.sha != secretsSHA {
            try await upsertFile(path: Self.secretsPath, content: secrets, sha: secretsSHA, session: session)
            manifest[Self.secretsPath] = ManifestEntry(sha: secretsSHA, remote: secretsSHA)
        }

        // Everything in subfolders (attachments, media) goes to storage.
        var seenMedia = Set<String>()
        var stayed: [String] = []
        var failures = 0
        for (path, url) in mediaFiles(in: folder) {
            seenMedia.insert(path)
            let values = try? url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
            let size = Int64(values?.fileSize ?? 0)
            let mtime = values?.contentModificationDate?.timeIntervalSince1970 ?? 0
            let known = manifest["media:" + path]
            if size > Self.mostBytes {
                // Too big for the cloud: it stays on this Mac and never holds up the rest.
                stayed.append(url.lastPathComponent)
                manifest["media:" + path] = ManifestEntry(size: size, mtime: mtime, remote: nil)
                continue
            }
            if known?.size != size || known?.mtime != mtime {
                do {
                    try await uploadMedia(path: path, file: url, session: session)
                    manifest["media:" + path] = ManifestEntry(size: size, mtime: mtime, remote: nil)
                } catch {
                    let why = Self.describe(error)
                    stayed.append(url.lastPathComponent)
                    if why.contains("413") || why.localizedCaseInsensitiveContains("too large") {
                        manifest["media:" + path] = ManifestEntry(size: size, mtime: mtime, remote: nil)
                    } else {
                        // Tried again next time. After three files in a row fail, the connection is the problem: stop and say so.
                        failures += 1
                        if failures >= 3 { leftOnMac = stayed; throw error }
                    }
                }
            }
        }
        leftOnMac = stayed

        // Files deleted on this Mac since the last sync.
        for key in manifest.keys {
            if key.hasPrefix("media:") {
                let path = String(key.dropFirst(6))
                if !seenMedia.contains(path) { try await deleteMedia(path: path, session: session); manifest[key] = nil }
            } else if !seenText.contains(key) {
                try await deleteFile(path: key, session: session)
                manifest[key] = nil
            }
        }
    }

    // MARK: - Pull (cloud -> this Mac)

    struct RemoteFile: Decodable { var path: String; var sha256: String?; var updated_at: String? }
    struct RemoteMedia { var path: String; var key: String; var stamp: String }

    /// Returns true when something on this Mac changed.
    private func pull(files: [RemoteFile], media: [RemoteMedia]) async throws -> Bool {
        guard let folder = profile, let session = try await freshSession() else { return false }
        let fm = FileManager.default
        var changed = false

        let remotePaths = Set(files.map(\.path))
        for file in files where file.sha256 == nil || manifest[file.path]?.remote != file.sha256 {
            guard let content = try await downloadFile(path: file.path, session: session) else { continue }
            let sha = Self.sha256(content)
            let local = detokenize(content, folder: folder, json: file.path.hasSuffix(".json"))
            if file.path == Self.settingsPath {
                Self.applySettings(local)
            } else if file.path == Self.secretsPath {
                Self.applySecrets(content)
            } else if Self.isSafeRelativePath(file.path) {
                try local.write(to: folder.appendingPathComponent(file.path), atomically: true, encoding: .utf8)
            }
            manifest[file.path] = ManifestEntry(sha: sha, remote: sha)
            changed = true
        }
        for key in manifest.keys where !key.hasPrefix("media:") && !remotePaths.contains(key) && manifest[key]?.remote != nil {
            if key != Self.settingsPath && key != Self.secretsPath { try? fm.removeItem(at: folder.appendingPathComponent(key)) }
            manifest[key] = nil
            changed = true
        }

        let remoteMediaPaths = Set(media.map(\.path))
        for item in media where Self.isSafeRelativePath(item.path) {
            let key = "media:" + item.path
            let target = folder.appendingPathComponent(item.path)
            if let known = manifest[key] {
                if known.remote == nil { manifest[key]?.remote = item.stamp; continue } // our own upload
                if known.remote == item.stamp { continue }
            } else if fm.fileExists(atPath: target.path) {
                // Same file already here (for example after an import): just remember it.
                let values = try? target.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
                manifest[key] = ManifestEntry(size: Int64(values?.fileSize ?? 0), mtime: values?.contentModificationDate?.timeIntervalSince1970, remote: item.stamp)
                continue
            }
            try await downloadMedia(key: item.key, to: target, session: session)
            let values = try? target.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
            manifest[key] = ManifestEntry(size: Int64(values?.fileSize ?? 0), mtime: values?.contentModificationDate?.timeIntervalSince1970, remote: item.stamp)
            changed = true
        }
        for key in manifest.keys where key.hasPrefix("media:") && manifest[key]?.remote != nil && !remoteMediaPaths.contains(String(key.dropFirst(6))) {
            try? fm.removeItem(at: folder.appendingPathComponent(String(key.dropFirst(6))))
            manifest[key] = nil
            changed = true
        }
        return changed
    }

    // MARK: - Importing a local account from an earlier version

    struct ImportedAccount { var folder: URL; var username: String }

    /// First sign-in with an empty cloud workspace: copies the local EzMe account last used on this Mac into
    /// the cloud workspace so nothing is lost.
    private func importLocalAccount(into folder: URL, email: String) -> ImportedAccount? {
        let fm = FileManager.default
        guard let username = UserDefaults.standard.string(forKey: "ezmeLocalUsername"), !username.isEmpty else { return nil }
        let old = Self.profileDirectory(identity: username)
        guard old.standardizedFileURL != folder.standardizedFileURL,
              let items = try? fm.contentsOfDirectory(at: old, includingPropertiesForKeys: nil), !items.isEmpty else { return nil }
        for item in items where item.lastPathComponent != ".DS_Store" {
            let dest = folder.appendingPathComponent(item.lastPathComponent)
            try? fm.removeItem(at: dest)
            try? fm.copyItem(at: item, to: dest)
        }
        // Point attachment paths at the new folder.
        for url in (try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [] where url.pathExtension == "json" {
            guard var text = try? String(contentsOf: url, encoding: .utf8) else { continue }
            text = text.replacingOccurrences(of: Self.jsonEscaped(old.path), with: Self.jsonEscaped(folder.path))
                .replacingOccurrences(of: old.path, with: folder.path)
            try? text.write(to: url, atomically: true, encoding: .utf8)
        }
        // Per-account settings keys.
        let defaults = UserDefaults.standard
        let oldSlug = ezmeProfileSlug(username), newSlug = ezmeProfileSlug(email)
        for (key, value) in defaults.dictionaryRepresentation() {
            var newKey: String?
            if key.hasSuffix("." + oldSlug) { newKey = String(key.dropLast(oldSlug.count)) + newSlug }
            if key.hasPrefix("ezme.stats.\(username).") { newKey = "ezme.stats.\(email)." + key.dropFirst("ezme.stats.\(username).".count) }
            if let newKey, defaults.object(forKey: newKey) == nil { defaults.set(value, forKey: newKey) }
        }
        status = "Moved your shortcuts from the local account \(username) to the cloud."
        return ImportedAccount(folder: old, username: username)
    }

    /// After the imported data is safely in the cloud, the old local copy goes to the Trash.
    private func finishImport(_ imported: ImportedAccount) {
        try? FileManager.default.trashItem(at: imported.folder, resultingItemURL: nil)
        UserDefaults.standard.set(false, forKey: "ezmeLocalSignedIn")
        UserDefaults.standard.removeObject(forKey: "ezmeLocalUsername")
    }

    // MARK: - Settings snapshot

    private static let localOnlyKeys: Set<String> = [
        "ezmePickerOriginX", "ezmePickerOriginY", "ezmeCurrentEmail", "ezmeLocalSignedIn", "ezmeLocalUsername",
        "ezmeLegacyDataClaimed", "ezmeLocalLegacyProfileMoved", "ezmeBrowserPrivateWorkspace",
        "ezmeUpdateLastCheck", "ezmeUpdateSkippedBuild", "EzMeUpdateFeed", "EzMeAutoInstallUpdate",
    ]

    static func syncedDefaultsKeys() -> [String] {
        UserDefaults.standard.dictionaryRepresentation().keys.filter { key in
            (key.hasPrefix("ezme") || key.hasPrefix("miniJ")) && !localOnlyKeys.contains(key)
        }.sorted()
    }

    static func settingsSnapshot() -> String {
        var values: [String: Any] = [:]
        let defaults = UserDefaults.standard
        for key in syncedDefaultsKeys() { if let value = defaults.object(forKey: key) { values[key] = value } }
        guard let data = try? PropertyListSerialization.data(fromPropertyList: values, format: .xml, options: 0) else { return "" }
        return String(decoding: data, as: UTF8.self)
    }

    static func applySettings(_ text: String) {
        guard let data = text.data(using: .utf8),
              let values = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else { return }
        let defaults = UserDefaults.standard
        for (key, value) in values where !localOnlyKeys.contains(key) { defaults.set(value, forKey: key) }
    }

    // MARK: - Keychain items (AI keys and similar)

    /// Keychain items that travel with the account. The sign-in session and old local passwords stay out.
    static func syncedKeychainAccounts() -> [String] {
        KeyStore.allAccounts().filter { $0 != sessionAccount && !$0.hasPrefix("ezme.local.user.") }
    }

    static func secretsSnapshot() -> String {
        var values: [String: String] = [:]
        for account in syncedKeychainAccounts() { if let value = KeyStore.load(account: account), !value.isEmpty { values[account] = value } }
        guard let data = try? PropertyListSerialization.data(fromPropertyList: values, format: .xml, options: 0) else { return "" }
        return String(decoding: data, as: UTF8.self)
    }

    static func applySecrets(_ text: String) {
        guard let data = text.data(using: .utf8),
              let values = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: String] else { return }
        for (account, value) in values where account != sessionAccount && !account.hasPrefix("ezme.local.user.") {
            if KeyStore.load(account: account) != value { _ = KeyStore.save(value, account: account) }
        }
    }

    // MARK: - Paths

    private func tokenize(_ text: String, folder: URL) -> String {
        text.replacingOccurrences(of: Self.jsonEscaped(folder.path), with: Self.profileToken)
            .replacingOccurrences(of: folder.path, with: Self.profileToken)
    }

    private func detokenize(_ text: String, folder: URL, json: Bool) -> String {
        text.replacingOccurrences(of: Self.profileToken, with: json ? Self.jsonEscaped(folder.path) : folder.path)
    }

    private static func jsonEscaped(_ path: String) -> String { path.replacingOccurrences(of: "/", with: "\\/") }

    static func isSafeRelativePath(_ path: String) -> Bool {
        !path.isEmpty && !path.hasPrefix("/") && !path.split(separator: "/").contains("..")
    }

    private func mediaFiles(in folder: URL) -> [(String, URL)] {
        var result: [(String, URL)] = []
        let fm = FileManager.default
        for top in (try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.isDirectoryKey])) ?? [] {
            guard (try? top.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true,
                  let walker = fm.enumerator(at: top, includingPropertiesForKeys: [.isRegularFileKey]) else { continue }
            for case let url as URL in walker {
                guard (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true, url.lastPathComponent != ".DS_Store" else { continue }
                let relative = String(url.standardizedFileURL.path.dropFirst(folder.standardizedFileURL.path.count + 1))
                result.append((relative, url))
            }
        }
        return result
    }

    private func loadManifest(_ folder: URL) -> [String: ManifestEntry] {
        guard let data = try? Data(contentsOf: folder.appendingPathComponent(Self.manifestName)),
              let decoded = try? JSONDecoder().decode([String: ManifestEntry].self, from: data) else { return [:] }
        return decoded
    }

    private func saveManifest() {
        guard let folder = profile, let data = try? JSONEncoder().encode(manifest) else { return }
        try? data.write(to: folder.appendingPathComponent(Self.manifestName), options: .atomic)
    }

    // MARK: - Session

    private func store(_ newSession: EzMeCloudSession) {
        session = newSession
        if let data = try? JSONEncoder().encode(newSession), let text = String(data: data, encoding: .utf8) {
            _ = KeyStore.save(text, account: Self.sessionAccount)
        }
    }

    /// For the live report only (EzMeBusiness.swift): the person's own sign-in, made fresh.
    func reportAccess() async -> (token: String, person: String)? { (try? await freshSession()).flatMap { $0 }.map { ($0.accessToken, $0.userID) } }

    private func freshSession() async throws -> EzMeCloudSession? {
        guard var current = session else { return nil }
        if current.expiresAt - Date().timeIntervalSince1970 > 120 { return current }
        let body = try JSONSerialization.data(withJSONObject: ["refresh_token": current.refreshToken])
        let data = try await Self.authRequest(path: "/auth/v1/token?grant_type=refresh_token", body: body)
        let refreshed = try Self.decodeSession(data)
        current = refreshed
        store(current)
        return current
    }

    nonisolated private static func authRequest(path: String, body: Data) async throws -> Data {
        var request = URLRequest(url: URL(string: supabaseURL + path)!, timeoutInterval: 30)
        request.httpMethod = "POST"
        request.setValue(supabaseKey, forHTTPHeaderField: "apikey")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = body
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            let detail = (try? JSONSerialization.jsonObject(with: data) as? [String: Any]).flatMap { $0["error_description"] as? String ?? $0["msg"] as? String ?? $0["message"] as? String }
            throw EzMeCloudError.message(detail ?? "The sign-in server refused the request.")
        }
        return data
    }

    nonisolated private static func decodeSession(_ data: Data) throws -> EzMeCloudSession {
        struct Meta: Decodable { var full_name: String?; var name: String? }
        struct User: Decodable { var id: String; var email: String?; var user_metadata: Meta? }
        struct Token: Decodable { var access_token: String; var refresh_token: String; var expires_in: Double?; var expires_at: Double?; var user: User }
        let token = try JSONDecoder().decode(Token.self, from: data)
        let expires = token.expires_at ?? (Date().timeIntervalSince1970 + (token.expires_in ?? 3600))
        guard let email = token.user.email, !email.isEmpty else { throw EzMeCloudError.message("The account has no email address.") }
        return EzMeCloudSession(accessToken: token.access_token, refreshToken: token.refresh_token, expiresAt: expires,
                                userID: token.user.id, email: email.lowercased(), name: token.user.user_metadata?.full_name ?? token.user.user_metadata?.name)
    }

    // MARK: - REST: workspace_files

    private func restRequest(_ path: String, method: String = "GET", session: EzMeCloudSession) -> URLRequest {
        var request = URLRequest(url: URL(string: Self.supabaseURL + path)!, timeoutInterval: 60)
        request.httpMethod = method
        request.setValue(Self.supabaseKey, forHTTPHeaderField: "apikey")
        request.setValue("Bearer " + session.accessToken, forHTTPHeaderField: "Authorization")
        return request
    }

    private func send(_ request: URLRequest, accept: Set<Int> = [200, 201, 204]) async throws -> Data {
        let (data, response) = try await URLSession.shared.data(for: request)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard accept.contains(code) else {
            let text = String(data: data.prefix(300), encoding: .utf8) ?? ""
            throw EzMeCloudError.message("Cloud request failed (\(code)). \(text)")
        }
        return data
    }

    private static func queryValue(_ value: String) -> String {
        value.addingPercentEncoding(withAllowedCharacters: .alphanumerics.union(CharacterSet(charactersIn: "-._~"))) ?? value
    }

    private func listRemoteFiles() async throws -> [RemoteFile] {
        guard let session = try await freshSession() else { return [] }
        let data = try await send(restRequest("/rest/v1/workspace_files?select=path,sha256,updated_at", session: session))
        return try JSONDecoder().decode([RemoteFile].self, from: data)
    }

    private func downloadFile(path: String, session: EzMeCloudSession) async throws -> String? {
        let data = try await send(restRequest("/rest/v1/workspace_files?select=content&path=eq." + Self.queryValue(path), session: session))
        struct Row: Decodable { var content: String }
        return try JSONDecoder().decode([Row].self, from: data).first?.content
    }

    private func upsertFile(path: String, content: String, sha: String, session: EzMeCloudSession) async throws {
        var request = restRequest("/rest/v1/workspace_files", method: "POST", session: session)
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("resolution=merge-duplicates,return=minimal", forHTTPHeaderField: "Prefer")
        let row: [String: Any] = [
            "user_id": session.userID, "path": path, "content": content, "sha256": sha,
            "device": String((Host.current().localizedName ?? "Mac").prefix(120)),
            "updated_at": ISO8601DateFormatter().string(from: Date()),
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: [row])
        _ = try await send(request)
    }

    private func deleteFile(path: String, session: EzMeCloudSession) async throws {
        _ = try await send(restRequest("/rest/v1/workspace_files?path=eq." + Self.queryValue(path), method: "DELETE", session: session))
    }

    // MARK: - REST: storage (object names are base64url of the relative path, so any file name works)

    private func objectKey(_ path: String, session: EzMeCloudSession) -> String {
        session.userID + "/f/" + Self.base64URL(Data(path.utf8))
    }

    private func listRemoteMedia() async throws -> [RemoteMedia] {
        guard let session = try await freshSession() else { return [] }
        var result: [RemoteMedia] = []
        var offset = 0
        struct Object: Decodable { var name: String; var id: String?; var updated_at: String? }
        while true {
            var request = restRequest("/storage/v1/object/list/" + Self.bucket, method: "POST", session: session)
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONSerialization.data(withJSONObject: [
                "prefix": session.userID + "/f/", "limit": 1000, "offset": offset,
                "sortBy": ["column": "name", "order": "asc"],
            ] as [String: Any])
            let objects = try JSONDecoder().decode([Object].self, from: try await send(request))
            for object in objects where object.id != nil {
                guard let decoded = Self.fromBase64URL(object.name), let path = String(data: decoded, encoding: .utf8) else { continue }
                result.append(RemoteMedia(path: path, key: session.userID + "/f/" + object.name, stamp: object.updated_at ?? ""))
            }
            if objects.count < 1000 { break }
            offset += objects.count
        }
        return result
    }

    private func uploadMedia(path: String, file: URL, session: EzMeCloudSession) async throws {
        var request = restRequest("/storage/v1/object/" + Self.bucket + "/" + objectKey(path, session: session), method: "POST", session: session)
        request.setValue("true", forHTTPHeaderField: "x-upsert")
        request.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 600
        let (data, response) = try await URLSession.shared.upload(for: request, fromFile: file)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard code == 200 || code == 201 else {
            throw EzMeCloudError.message("Upload of \(file.lastPathComponent) failed (\(code)). \(String(data: data.prefix(200), encoding: .utf8) ?? "")")
        }
    }

    private func downloadMedia(key: String, to target: URL, session: EzMeCloudSession) async throws {
        var request = restRequest("/storage/v1/object/authenticated/" + Self.bucket + "/" + key, session: session)
        request.timeoutInterval = 600
        let (temp, response) = try await URLSession.shared.download(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw EzMeCloudError.message("Download failed for \(target.lastPathComponent).") }
        try FileManager.default.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? FileManager.default.removeItem(at: target)
        try FileManager.default.moveItem(at: temp, to: target)
    }

    private func deleteMedia(path: String, session: EzMeCloudSession) async throws {
        var request = restRequest("/storage/v1/object/" + Self.bucket, method: "DELETE", session: session)
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["prefixes": [objectKey(path, session: session)]])
        _ = try await send(request)
    }

    // MARK: - Helpers

    nonisolated static func sha256(_ text: String) -> String {
        SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    nonisolated static func base64URL(_ data: Data) -> String {
        data.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }

    nonisolated static func fromBase64URL(_ text: String) -> Data? {
        var value = text.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while value.count % 4 != 0 { value += "=" }
        return Data(base64Encoded: value)
    }

    nonisolated static func randomURLSafe(_ count: Int) -> String {
        var bytes = [UInt8](repeating: 0, count: count)
        _ = SecRandomCopyBytes(kSecRandomDefault, count, &bytes)
        return base64URL(Data(bytes))
    }

    nonisolated static func describe(_ error: Error) -> String {
        if let error = error as? EzMeCloudError, case .message(let text) = error { return text }
        return error.localizedDescription
    }
}

// MARK: - UI

struct EzMeCloudOTPView: View {
    @ObservedObject var cloud: EzMeCloud
    var email: String
    var onSignedIn: (String) -> Void
    @State private var code = ""

    var body: some View {
        VStack(spacing: 20) {
            Spacer()
            if let logo = ezMeBrandImage() {
                Image(nsImage: logo).resizable().scaledToFit().frame(width: 150, height: 100)
            }
            Image(systemName: "envelope.badge.fill").font(.system(size: 48)).foregroundStyle(Butter.plum)
            Text("Check your email").font(ZervaFonts.text(26, .semibold))
            Text("We sent a 6-digit code to **\(email)**.\nEnter it below to verify your account.")
                .font(ZervaFonts.text(14)).foregroundStyle(Butter.inkMuted).multilineTextAlignment(.center).frame(maxWidth: 400)
            TextField("6-digit code", text: $code)
                .font(.system(size: 32, weight: .semibold, design: .monospaced))
                .multilineTextAlignment(.center)
                .textFieldStyle(.kdField)
                .frame(width: 200)
                .onChange(of: code) { v in if v.count > 6 { code = String(v.prefix(6)) } }
            Button(action: { cloud.verifyEmailOTP(code: code, onSignedIn: onSignedIn) }) {
                Text("Verify").font(ZervaFonts.text(14, .semibold)).frame(width: 200, height: 26)
            }
            .buttonStyle(.kdProminent).controlSize(.large)
            .disabled(cloud.isWorking || code.count < 6)
            Button("Back to sign in") { cloud.cancelOTP() }.buttonStyle(.link).font(ZervaFonts.text(11.5))
            if cloud.isWorking {
                HStack(spacing: 8) { ProgressView().controlSize(.small); Text(cloud.status).foregroundStyle(Butter.inkMuted) }
            }
            if let error = cloud.lastError {
                Label(error, systemImage: "exclamationmark.triangle.fill").foregroundStyle(Butter.burnt).frame(maxWidth: 400)
            }
            Spacer()
        }
        .padding(28)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(LinearGradient(colors: [Butter.teal.opacity(0.04), Butter.plum.opacity(0.05)], startPoint: .topLeading, endPoint: .bottomTrailing))
    }
}

struct EzMeCloudSignInView: View {
    @ObservedObject var cloud: EzMeCloud
    var onSignedIn: (String) -> Void
    var onLocal: () -> Void = {}
    @State private var email = ""
    @State private var password = ""
    @State private var creating = false
    @State private var showPassword = false

    private func submit() { cloud.signIn(email: email, password: password, create: creating, onSignedIn: onSignedIn) }

    var body: some View {
        if let otpEmail = cloud.pendingOTPEmail {
            EzMeCloudOTPView(cloud: cloud, email: otpEmail, onSignedIn: onSignedIn)
        } else {
            ScrollView {
                VStack(spacing: 22) {
                    KDMark(size: 64)
                    VStack(spacing: 8) {
                        Text("Welcome to KeyDo").font(ZervaFonts.display(38)).tracking(-1.4).foregroundStyle(Butter.cocoa)
                        Text("Type, speak, create and find, in any app on your Mac.").font(ZervaFonts.text(16)).foregroundStyle(Butter.inkMuted)
                    }
                    Button(action: onLocal) {
                        Text("Start using KeyDo").frame(width: 300, height: 24)
                    }
                    .buttonStyle(.kdProminent).controlSize(.large).keyboardShortcut(KeyDoServer.isSet ? nil : .defaultAction)
                    Text("No account needed. Everything stays on this Mac.").font(ZervaFonts.text(13.5)).foregroundStyle(Butter.inkMuted)
                    if KeyDoServer.isSet { account }
                }
                .padding(.vertical, 48).padding(.horizontal, 28)
                .frame(maxWidth: .infinity)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Butter.butter)
        }
    }

    /// Only for people who want the same shortcuts on a second Mac.
    private var account: some View {
        VStack(spacing: 14) {
            Text("Use KeyDo on more than one Mac").font(ZervaFonts.text(17, .bold)).foregroundStyle(Butter.cocoa)
            HStack(spacing: 4) {
                choice("Sign in", on: !creating) { creating = false }
                choice("Create account", on: creating) { creating = true }
            }
            field("Email") { TextField("you@example.com", text: $email).textContentType(.username) }
            field("Password") {
                HStack(spacing: 6) {
                    if showPassword { TextField(creating ? "At least 8 characters" : "Your password", text: $password) }
                    else { SecureField(creating ? "At least 8 characters" : "Your password", text: $password) }
                    Button { showPassword.toggle() } label: {
                        Image(systemName: showPassword ? "eye.slash" : "eye").font(.system(size: 13, weight: .medium)).foregroundStyle(Butter.inkMuted)
                            .frame(width: 26, height: 26).contentShape(Rectangle())
                    }
                    .buttonStyle(.kdPress).help(showPassword ? "Hide password" : "Show password")
                }
                .textContentType(.password)
            }
            Button(action: submit) { Text(creating ? "Create account" : "Sign in").frame(maxWidth: .infinity).frame(height: 20) }
                .buttonStyle(.kdBordered).controlSize(.large).disabled(cloud.isWorking || email.isEmpty || password.isEmpty)
            if !creating {
                Button("Forgot password?") { cloud.sendPasswordReset(email: email) }.buttonStyle(.kdPress).font(ZervaFonts.text(13, .medium)).foregroundStyle(Butter.inkMuted)
            }
            Rectangle().fill(Butter.honey).frame(height: 1)
            KeyDoOAuthButtons(cloud: cloud, onSignedIn: onSignedIn)
            if cloud.isWorking {
                HStack(spacing: 8) { ProgressView().controlSize(.small); Text(cloud.status).font(ZervaFonts.text(13.5)).foregroundStyle(Butter.inkMuted) }
            } else if !cloud.status.isEmpty {
                Text(cloud.status).font(ZervaFonts.text(13.5)).foregroundStyle(Butter.inkMuted).multilineTextAlignment(.center)
            }
            if let error = cloud.lastError {
                Label(error, systemImage: "exclamationmark.triangle.fill").font(ZervaFonts.text(13.5, .medium)).foregroundStyle(Butter.burnt).multilineTextAlignment(.center)
            }
        }
        .padding(22).frame(width: 380)
        .background(Butter.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .padding(.top, 14)
    }

    private func choice(_ title: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(ZervaFonts.text(14, .semibold)).foregroundStyle(on ? Butter.chosenInk : Butter.cocoa)
                .frame(maxWidth: .infinity).frame(height: 36)
                .background(on ? Butter.chosen : Butter.tile, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.kdPress).accessibilityAddTraits(on ? .isSelected : [])
    }

    private func field<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(ZervaFonts.text(13, .semibold)).foregroundStyle(Butter.cocoa)
            content()
                .textFieldStyle(.plain).font(ZervaFonts.text(15)).foregroundStyle(Butter.cocoa).onSubmit(submit)
                .padding(.horizontal, 12).frame(height: 40)
                .background(Butter.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Butter.cocoa.opacity(0.45), lineWidth: 1))
        }
    }
}

struct EzMeCloudAccountBox: View {
    @ObservedObject var cloud: EzMeCloud
    var onSignedOut: () -> Void
    @State private var offerForce = false

    var body: some View {
        GroupBox("KeyDo cloud account") {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label(cloud.email, systemImage: "person.crop.circle.fill")
                    Spacer()
                    Button("Sync now") { cloud.syncNow() }.buttonStyle(.kdBordered).disabled(cloud.isWorking)
                    Button("Sign out") {
                        Task { if await cloud.signOut() { onSignedOut() } else { offerForce = true } }
                    }
                    .buttonStyle(.kdBordered)
                    .disabled(cloud.isWorking)
                }
                Group {
                    if !cloud.leftOnMac.isEmpty && cloud.lastError == nil {
                        Label("\(cloud.leftOnMac.count) big or unsent file\(cloud.leftOnMac.count == 1 ? "" : "s") stay on this Mac (over 45 MB): " + cloud.leftOnMac.prefix(3).joined(separator: ", ") + (cloud.leftOnMac.count > 3 ? "..." : "") + ". Everything else is synced.", systemImage: "info.circle")
                            .foregroundStyle(Butter.inkMuted)
                    }
                    if let error = cloud.lastError {
                        Label(error, systemImage: "exclamationmark.icloud").foregroundStyle(Butter.burnt)
                    } else if let date = cloud.lastSynced {
                        Label("Synced \(date.formatted(date: .omitted, time: .shortened)). Changes upload within a few seconds.", systemImage: "checkmark.icloud")
                            .foregroundStyle(Butter.inkMuted)
                    } else {
                        Label("Syncing...", systemImage: "icloud").foregroundStyle(Butter.inkMuted)
                    }
                }
                .font(ZervaFonts.text(11.5))
                if offerForce {
                    Button("Sign out anyway (unsynced changes on this Mac will be lost)", role: .destructive) {
                        Task { if await cloud.signOut(force: true) { offerForce = false; onSignedOut() } }
                    }
                    .font(ZervaFonts.text(11.5))
                }
            }
            .padding(.vertical, 4)
        }
    }
}
