// EzMeAIKeys.swift
// Settings, AI, AI keys. One box for each provider, because one key opens all of that provider's models.
import SwiftUI

@MainActor struct APIConfigurationView: View {
    @State private var profiles = AIModelProfileStore.load()
    @State private var showAdd = false
    @State private var message = ""

    private struct Provider: Identifiable {
        let id: String
        let name: String
        let models: [CollectionAIModelProfile]
    }

    /// In the order they are saved, so nothing jumps around.
    private var providers: [Provider] {
        var order: [String] = [], groups: [String: [CollectionAIModelProfile]] = [:]
        for profile in profiles {
            if groups[profile.keyAccount] == nil { order.append(profile.keyAccount) }
            groups[profile.keyAccount, default: []].append(profile)
        }
        return order.compactMap { account in groups[account].flatMap { list in list.first.map { Provider(id: account, name: $0.provider, models: list) } } }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 16) {
                Text("Paste a key from the AI you use. One is enough. It stays in this Mac\u{2019}s Keychain, and the provider bills you for what you use.")
                    .font(ZervaFonts.text(15)).foregroundStyle(Butter.cocoa).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 12)
                Button("Add a model") { showAdd = true }.buttonStyle(.kdBordered)
            }
            .padding(.bottom, 6)
            ForEach(providers) { provider in
                KDProviderBox(name: provider.name, account: provider.id, models: provider.models) { gone in remove(gone) }
            }
            if !message.isEmpty { Text(message).font(ZervaFonts.text(13)).foregroundStyle(Butter.inkMuted) }
        }
        .frame(maxWidth: 860, alignment: .leading).frame(maxWidth: .infinity).padding(.vertical, 8)
        .sheet(isPresented: $showAdd) {
            AddCollectionModelSheet { profile, key in
                profiles.append(profile)
                AIModelProfileStore.save(profiles)
                if !key.isEmpty { KeyStore.save(key, account: profile.keyAccount) }
                message = "Saved \(profile.name). It is ready in both builders."
            }
        }
    }

    private func remove(_ profile: CollectionAIModelProfile) {
        profiles.removeAll { $0.id == profile.id }
        AIModelProfileStore.save(profiles)
        if !profiles.contains(where: { $0.keyAccount == profile.keyAccount }) { KeyStore.save("", account: profile.keyAccount) }
        message = "Removed \(profile.name)."
    }
}

@MainActor private struct KDProviderBox: View {
    var name: String
    var account: String
    var models: [CollectionAIModelProfile]
    var remove: (CollectionAIModelProfile) -> Void
    @State private var key = ""
    @State private var read = false

    private var symbol: String { name == "Anthropic" ? "sun.max" : name.contains("Google") ? "sparkle" : "circle.hexagongrid" }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                KDToolIcon(symbol: symbol, job: "Create", size: 42)
                VStack(alignment: .leading, spacing: 2) {
                    Text(name).font(ZervaFonts.text(17, .bold)).foregroundStyle(Butter.cocoa)
                    Text(key.isEmpty ? "No key yet" : "Key saved").font(ZervaFonts.text(13)).foregroundStyle(Butter.inkMuted)
                }
                .frame(width: 150, alignment: .leading)
                SecureField("Paste your key", text: $key).textFieldStyle(.kdField).accessibilityLabel("\(name) key")
                Button("Billing") { openEzMeBrowser(aiProviderBillingURL(name)) }.buttonStyle(.kdBordered).help("Opens \(name)\u{2019}s billing page")
            }
            VStack(spacing: 0) {
                ForEach(models) { model in
                    Rectangle().fill(Butter.honey).frame(height: 1)
                    HStack(spacing: 10) {
                        Text(model.name).font(ZervaFonts.text(14, .medium)).foregroundStyle(Butter.cocoa)
                        Spacer()
                        Text(price(model)).font(ZervaFonts.text(13)).foregroundStyle(Butter.inkMuted).help(model.pricingHelp)
                        if model.id != CollectionAIModelProfile.starter.id {
                            Button { remove(model) } label: { Image(systemName: "xmark").font(.system(size: 11, weight: .bold)).foregroundStyle(Butter.inkMuted).frame(width: 26, height: 26).contentShape(Rectangle()) }
                                .buttonStyle(.kdPress).help("Remove \(model.name)").accessibilityLabel("Remove \(model.name)")
                        } else { Color.clear.frame(width: 26, height: 26) }
                    }
                    .padding(.vertical, 5)
                }
            }
        }
        .padding(18)
        .background(Butter.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .onAppear { key = KeyStore.load(account: account) ?? ""; DispatchQueue.main.async { read = true } }
        .onChange(of: key) { _, now in if read { KeyStore.save(now.trimmingCharacters(in: .whitespacesAndNewlines), account: account) } }
    }

    private func price(_ model: CollectionAIModelProfile) -> String {
        guard let into = model.inputRateUSD, let out = model.outputRateUSD else { return "Price on their site" }
        return String(format: "About $%.2f in, $%.2f out per million", into, out)
    }
}
