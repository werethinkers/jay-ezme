// Real sign-in for Google and Zoho, so KeyDo can read your contacts through their official APIs.
// The standard "installed app" flow (browser sign-in with PKCE): no secret is stored in KeyDo, only the Client ID you paste from your
// own Google Cloud or Zoho API Console project, and the tokens, which go in the Keychain. Nothing is read until you press Connect.
import SwiftUI
import AppKit
import AuthenticationServices
import CryptoKit

enum ConnectorAPI: String, CaseIterable {
    case google, zoho

    var title: String { self == .google ? "Google" : "Zoho" }
    var clientKey: String { "oauth.\(rawValue).clientID" }
    var tokenKey: String { "oauth.\(rawValue).token" }
    var dataCentreKey: String { "oauth.zoho.dc" }

    static func forProvider(_ provider: String) -> ConnectorAPI { provider == "Google" ? .google : .zoho }
}

struct ConnectorToken: Codable {
    var access: String
    var refresh: String?
    var expires: Date
}

enum ConnectorAuthError: LocalizedError {
    case message(String)
    var errorDescription: String? { if case .message(let text) = self { return text } else { return nil } }
}

private final class ConnectorAnchor: NSObject, ASWebAuthenticationPresentationContextProviding {
    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        NSApp.keyWindow ?? NSApp.windows.first ?? NSWindow()
    }
}

@MainActor final class ConnectorAuth: ObservableObject {
    static let shared = ConnectorAuth()
    @Published private(set) var stamp = 0
    private var session: ASWebAuthenticationSession?
    private let anchor = ConnectorAnchor()

    static let zohoCentres: [(String, String)] = [("com", "United States (.com)"), ("in", "India (.in)"), ("eu", "Europe (.eu)"), ("com.au", "Australia (.com.au)"), ("jp", "Japan (.jp)")]

    // MARK: Settings

    func clientID(_ api: ConnectorAPI) -> String { KeyStore.load(account: api.clientKey) ?? "" }

    func setClientID(_ value: String, for api: ConnectorAPI) {
        _ = KeyStore.save(value.trimmingCharacters(in: .whitespacesAndNewlines), account: api.clientKey)
        stamp += 1
    }

    var zohoCentre: String {
        get { UserDefaults.standard.string(forKey: ConnectorAPI.zoho.dataCentreKey) ?? "com" }
        set { UserDefaults.standard.set(newValue, forKey: ConnectorAPI.zoho.dataCentreKey); stamp += 1 }
    }

    func redirectURI(_ api: ConnectorAPI) -> String {
        switch api {
        case .google: return "\(googleScheme(clientID(api))):/oauth2redirect"
        case .zoho: return "keydo://zoho/callback"
        }
    }

    /// Google's installed-app clients use the Client ID, written backwards, as the address they return to.
    private func googleScheme(_ id: String) -> String {
        let bare = id.replacingOccurrences(of: ".apps.googleusercontent.com", with: "")
        return "com.googleusercontent.apps.\(bare)"
    }

    private func callbackScheme(_ api: ConnectorAPI) -> String { api == .google ? googleScheme(clientID(api)) : "keydo" }

    private func authEndpoint(_ api: ConnectorAPI) -> String {
        api == .google ? "https://accounts.google.com/o/oauth2/v2/auth" : "https://accounts.zoho.\(zohoCentre)/oauth/v2/auth"
    }

    private func tokenEndpoint(_ api: ConnectorAPI) -> String {
        api == .google ? "https://oauth2.googleapis.com/token" : "https://accounts.zoho.\(zohoCentre)/oauth/v2/token"
    }

    private func scope(_ api: ConnectorAPI) -> String {
        api == .google ? "https://www.googleapis.com/auth/contacts.readonly" : "ZohoCRM.modules.contacts.READ"
    }

    // MARK: Connection state

    private func storedToken(_ api: ConnectorAPI) -> ConnectorToken? {
        guard let text = KeyStore.load(account: api.tokenKey), let data = text.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(ConnectorToken.self, from: data)
    }

    private func store(_ token: ConnectorToken, for api: ConnectorAPI) {
        if let data = try? JSONEncoder().encode(token), let text = String(data: data, encoding: .utf8) { _ = KeyStore.save(text, account: api.tokenKey) }
        stamp += 1
    }

    func isConnected(_ api: ConnectorAPI) -> Bool { _ = stamp; return storedToken(api) != nil }

    func disconnect(_ api: ConnectorAPI) {
        _ = KeyStore.save("", account: api.tokenKey)
        stamp += 1
    }

    // MARK: Sign in

    private static func randomString(_ count: Int) -> String {
        var bytes = [UInt8](repeating: 0, count: count)
        _ = SecRandomCopyBytes(kSecRandomDefault, count, &bytes)
        return Data(bytes).base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }

    private static func challenge(for verifier: String) -> String {
        let hash = SHA256.hash(data: Data(verifier.utf8))
        return Data(hash).base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }

    func connect(_ api: ConnectorAPI) async throws {
        let id = clientID(api)
        guard !id.isEmpty else { throw ConnectorAuthError.message("Paste your \(api.title) Client ID first.") }
        let verifier = Self.randomString(48)
        var items = [
            URLQueryItem(name: "client_id", value: id),
            URLQueryItem(name: "redirect_uri", value: redirectURI(api)),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "scope", value: scope(api)),
            URLQueryItem(name: "code_challenge", value: Self.challenge(for: verifier)),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(name: "access_type", value: "offline")
        ]
        if api == .zoho { items.append(URLQueryItem(name: "prompt", value: "consent")) }
        var parts = URLComponents(string: authEndpoint(api))
        parts?.queryItems = items
        guard let url = parts?.url else { throw ConnectorAuthError.message("Could not build the sign-in address.") }
        let callback = try await runSession(url: url, scheme: callbackScheme(api))
        guard let code = URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "code" })?.value else {
            let reason = URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "error" })?.value ?? "no code came back"
            throw ConnectorAuthError.message("\(api.title) did not finish signing in (\(reason)).")
        }
        let body = ["client_id": id, "code": code, "redirect_uri": redirectURI(api), "grant_type": "authorization_code", "code_verifier": verifier]
        let token = try await requestToken(api, body: body, previousRefresh: nil)
        store(token, for: api)
    }

    private func runSession(url: URL, scheme: String) async throws -> URL {
        try await withCheckedThrowingContinuation { continuation in
            let session = ASWebAuthenticationSession(url: url, callbackURLScheme: scheme) { callback, error in
                if let error { continuation.resume(throwing: error) } else if let callback { continuation.resume(returning: callback) } else {
                    continuation.resume(throwing: ConnectorAuthError.message("No answer came back from the sign-in."))
                }
            }
            session.presentationContextProvider = anchor
            session.prefersEphemeralWebBrowserSession = false
            self.session = session
            if !session.start() { continuation.resume(throwing: ConnectorAuthError.message("The sign-in window could not open.")) }
        }
    }

    // MARK: Tokens

    private func formBody(_ fields: [String: String]) -> Data {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        let text = fields.map { key, value in "\(key)=\(value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value)" }.joined(separator: "&")
        return Data(text.utf8)
    }

    private func requestToken(_ api: ConnectorAPI, body: [String: String], previousRefresh: String?) async throws -> ConnectorToken {
        guard let url = URL(string: tokenEndpoint(api)) else { throw ConnectorAuthError.message("Bad token address.") }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = formBody(body)
        let (data, _) = try await URLSession.shared.data(for: request)
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw ConnectorAuthError.message("\(api.title) sent an answer KeyDo could not read.") }
        if let problem = json["error"] as? String {
            let detail = (json["error_description"] as? String) ?? problem
            throw ConnectorAuthError.message("\(api.title) said: \(detail)")
        }
        guard let access = json["access_token"] as? String else { throw ConnectorAuthError.message("\(api.title) did not give an access token.") }
        let seconds = (json["expires_in"] as? Double) ?? (json["expires_in"] as? NSNumber)?.doubleValue ?? 3000
        let refresh = (json["refresh_token"] as? String) ?? previousRefresh
        return ConnectorToken(access: access, refresh: refresh, expires: Date().addingTimeInterval(seconds - 60))
    }

    func accessToken(_ api: ConnectorAPI) async throws -> String {
        guard let token = storedToken(api) else { throw ConnectorAuthError.message("Connect \(api.title) first.") }
        if token.expires > Date() { return token.access }
        guard let refresh = token.refresh else { disconnect(api); throw ConnectorAuthError.message("The \(api.title) sign-in ended. Connect again.") }
        let body = ["client_id": clientID(api), "refresh_token": refresh, "grant_type": "refresh_token"]
        let fresh = try await requestToken(api, body: body, previousRefresh: refresh)
        store(fresh, for: api)
        return fresh.access
    }

    // MARK: Contacts

    func fetchContacts(_ api: ConnectorAPI) async throws -> [EzContact] {
        let token = try await accessToken(api)
        return api == .google ? try await googleContacts(token) : try await zohoContacts(token)
    }

    private func getJSON(_ address: String, token: String, zoho: Bool) async throws -> [String: Any] {
        guard let url = URL(string: address) else { throw ConnectorAuthError.message("Bad address.") }
        var request = URLRequest(url: url)
        request.setValue(zoho ? "Zoho-oauthtoken \(token)" : "Bearer \(token)", forHTTPHeaderField: "Authorization")
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 204 { return [:] }
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw ConnectorAuthError.message("The answer could not be read (code \(status)).") }
        if status >= 400 {
            let error = json["error"] as? [String: Any]
            let text = (error?["message"] as? String) ?? (json["message"] as? String) ?? (json["code"] as? String) ?? "code \(status)"
            throw ConnectorAuthError.message(text)
        }
        return json
    }

    private func googleContacts(_ token: String) async throws -> [EzContact] {
        var found: [EzContact] = []
        var page: String?
        for _ in 0..<40 {
            var address = "https://people.googleapis.com/v1/people/me/connections?personFields=names,emailAddresses,phoneNumbers,organizations,addresses&pageSize=1000"
            if let page { address += "&pageToken=\(page)" }
            let json = try await getJSON(address, token: token, zoho: false)
            for person in (json["connections"] as? [[String: Any]]) ?? [] { if let contact = googlePerson(person) { found.append(contact) } }
            page = json["nextPageToken"] as? String
            if page == nil || found.count >= EzContactImport.maxContacts { break }
        }
        return found
    }

    private func firstValue(_ list: Any?, _ key: String) -> String {
        ((list as? [[String: Any]])?.first?[key] as? String) ?? ""
    }

    private func googlePerson(_ person: [String: Any]) -> EzContact? {
        var item = EzContact()
        item.source = "Google Contacts"
        item.full = firstValue(person["names"], "displayName")
        item.first = firstValue(person["names"], "givenName")
        item.last = firstValue(person["names"], "familyName")
        item.email = firstValue(person["emailAddresses"], "value")
        let phones = ((person["phoneNumbers"] as? [[String: Any]]) ?? []).compactMap { $0["value"] as? String }
        item.phones = phones
        item.mobile = phones.first ?? ""
        item.company = firstValue(person["organizations"], "name")
        item.title = firstValue(person["organizations"], "title")
        item.address = firstValue(person["addresses"], "formattedValue")
        return item.displayName.isEmpty ? nil : item
    }

    private func zohoContacts(_ token: String) async throws -> [EzContact] {
        var found: [EzContact] = []
        let fields = "First_Name,Last_Name,Email,Phone,Mobile,Title,Account_Name,Mailing_Street,Mailing_City,Mailing_State,Mailing_Country"
        for page in 1...40 {
            let address = "https://www.zohoapis.\(zohoCentre)/crm/v3/Contacts?fields=\(fields)&per_page=200&page=\(page)"
            let json = try await getJSON(address, token: token, zoho: true)
            let rows = (json["data"] as? [[String: Any]]) ?? []
            for row in rows { if let contact = zohoRow(row) { found.append(contact) } }
            let more = ((json["info"] as? [String: Any])?["more_records"] as? Bool) ?? false
            if !more || found.count >= EzContactImport.maxContacts { break }
        }
        return found
    }

    private func zohoRow(_ row: [String: Any]) -> EzContact? {
        func text(_ key: String) -> String { (row[key] as? String) ?? "" }
        var item = EzContact()
        item.source = "Zoho CRM"
        item.first = text("First_Name")
        item.last = text("Last_Name")
        item.email = text("Email")
        item.mobile = text("Mobile").isEmpty ? text("Phone") : text("Mobile")
        item.phones = [text("Mobile"), text("Phone")].filter { !$0.isEmpty }
        item.title = text("Title")
        item.company = ((row["Account_Name"] as? [String: Any])?["name"] as? String) ?? ""
        item.address = [text("Mailing_Street"), text("Mailing_City"), text("Mailing_State"), text("Mailing_Country")].filter { !$0.isEmpty }.joined(separator: ", ")
        return item.displayName.isEmpty ? nil : item
    }
}

/// The sign-in panel inside Connect: paste the Client ID, register the return address once, press Connect.
struct ConnectorAPISetup: View {
    let api: ConnectorAPI
    var onReady: () -> Void
    @ObservedObject private var auth = ConnectorAuth.shared
    @State private var clientID = ""
    @State private var status = ""
    @State private var working = false

    private var steps: String {
        switch api {
        case .google:
            return "1. In Google Cloud Console make a project and turn on the People API.\n2. Create an OAuth client of type iOS (it needs no secret). Use the bundle ID com.ezme.mac.\n3. Paste the Client ID here and press Connect."
        case .zoho:
            return "1. In the Zoho API Console add a Mobile based client.\n2. Add this return address: keydo://zoho/callback\n3. Paste the Client ID here, choose your Zoho region and press Connect."
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(steps).font(.system(size: 11)).foregroundStyle(Butter.cocoa.opacity(0.65)).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                TextField("\(api.title) Client ID", text: $clientID).textFieldStyle(.roundedBorder)
                    .onSubmit { auth.setClientID(clientID, for: api) }
                if api == .zoho {
                    Picker("", selection: Binding(get: { auth.zohoCentre }, set: { auth.zohoCentre = $0 })) {
                        ForEach(ConnectorAuth.zohoCentres, id: \.0) { Text($0.1).tag($0.0) }
                    }.labelsHidden().frame(width: 170)
                }
            }
            HStack(spacing: 8) {
                if auth.isConnected(api) {
                    Label("Connected", systemImage: "checkmark.circle.fill").font(.system(size: 12, weight: .semibold)).foregroundStyle(Color(red: 0.25, green: 0.55, blue: 0.3))
                    Button("Read contacts") { onReady() }.buttonStyle(.borderedProminent).tint(Butter.coral).controlSize(.small)
                    Button("Disconnect") { auth.disconnect(api); status = "" }.controlSize(.small)
                } else {
                    Button(working ? "Waiting for sign-in…" : "Connect \(api.title)") { connect() }
                        .buttonStyle(.borderedProminent).tint(Butter.coral).controlSize(.small).disabled(working || clientID.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                if !status.isEmpty { Text(status).font(.system(size: 11)).foregroundStyle(Color.orange).lineLimit(3) }
            }
        }
        .onAppear { clientID = auth.clientID(api) }
    }

    private func connect() {
        auth.setClientID(clientID, for: api)
        working = true
        status = ""
        Task { @MainActor in
            do {
                try await auth.connect(api)
                status = ""
            } catch {
                if (error as? ASWebAuthenticationSessionError)?.code != .canceledLogin { status = error.localizedDescription }
            }
            working = false
        }
    }
}
