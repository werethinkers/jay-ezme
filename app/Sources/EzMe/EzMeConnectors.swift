// Setup > Connectors: the places KeyDo can reach out to. Google and Zoho come with their tools; more providers and your own
// web tools can be added. A connector added here shows in your list and opens in the KeyDo browser, where you are signed in.
// Two-way data sync (reading your Zoho CRM contacts into collections, say) needs a sign-in key for each provider; that is a
// separate step, and the page says so instead of pretending a link is a live sync.
import SwiftUI
import AppKit

struct ConnectorTool: Identifiable, Hashable {
    let id: String
    let provider: String
    let name: String
    let symbol: String
    let url: String
    let detail: String
}

struct ConnectorProvider: Identifiable {
    let name: String
    let symbol: String
    let blurb: String
    var id: String { name }
}

enum ConnectorCatalogue {
    static let providers: [ConnectorProvider] = [
        ConnectorProvider(name: "Google", symbol: "g.circle.fill", blurb: "Mail, calendar, files, documents and contacts from your Google account."),
        ConnectorProvider(name: "Zoho", symbol: "z.circle.fill", blurb: "Zoho CRM, contacts and the rest of the Zoho suite."),
    ]

    static let tools: [ConnectorTool] = [
        ConnectorTool(id: "google-gmail", provider: "Google", name: "Gmail", symbol: "envelope.fill", url: "https://mail.google.com", detail: "Read and write email"),
        ConnectorTool(id: "google-calendar", provider: "Google", name: "Google Calendar", symbol: "calendar", url: "https://calendar.google.com", detail: "Events and meetings"),
        ConnectorTool(id: "google-drive", provider: "Google", name: "Google Drive", symbol: "externaldrive.fill", url: "https://drive.google.com", detail: "Files and folders"),
        ConnectorTool(id: "google-docs", provider: "Google", name: "Google Docs", symbol: "doc.text.fill", url: "https://docs.google.com/document", detail: "Documents"),
        ConnectorTool(id: "google-sheets", provider: "Google", name: "Google Sheets", symbol: "tablecells.fill", url: "https://docs.google.com/spreadsheets", detail: "Spreadsheets"),
        ConnectorTool(id: "google-slides", provider: "Google", name: "Google Slides", symbol: "rectangle.on.rectangle", url: "https://docs.google.com/presentation", detail: "Presentations"),
        ConnectorTool(id: "google-contacts", provider: "Google", name: "Google Contacts", symbol: "person.crop.circle.fill", url: "https://contacts.google.com", detail: "People and groups"),
        ConnectorTool(id: "google-meet", provider: "Google", name: "Google Meet", symbol: "video.fill", url: "https://meet.google.com", detail: "Video meetings"),
        ConnectorTool(id: "google-maps", provider: "Google", name: "Google Maps", symbol: "mappin.circle.fill", url: "https://maps.google.com", detail: "Places and directions"),
        ConnectorTool(id: "google-photos", provider: "Google", name: "Google Photos", symbol: "photo.fill", url: "https://photos.google.com", detail: "Pictures and videos"),
        ConnectorTool(id: "zoho-crm", provider: "Zoho", name: "Zoho CRM", symbol: "person.3.fill", url: "https://crm.zoho.com", detail: "Leads, deals and accounts"),
        ConnectorTool(id: "zoho-contacts", provider: "Zoho", name: "Zoho Contacts", symbol: "person.crop.rectangle.stack.fill", url: "https://contacts.zoho.com", detail: "Your contact book"),
        ConnectorTool(id: "zoho-mail", provider: "Zoho", name: "Zoho Mail", symbol: "envelope.badge.fill", url: "https://mail.zoho.com", detail: "Email"),
        ConnectorTool(id: "zoho-books", provider: "Zoho", name: "Zoho Books", symbol: "book.closed.fill", url: "https://books.zoho.com", detail: "Invoices and accounts"),
        ConnectorTool(id: "zoho-desk", provider: "Zoho", name: "Zoho Desk", symbol: "headphones", url: "https://desk.zoho.com", detail: "Customer support"),
        ConnectorTool(id: "zoho-campaigns", provider: "Zoho", name: "Zoho Campaigns", symbol: "megaphone.fill", url: "https://campaigns.zoho.com", detail: "Email campaigns"),
        ConnectorTool(id: "zoho-projects", provider: "Zoho", name: "Zoho Projects", symbol: "checklist", url: "https://projects.zoho.com", detail: "Tasks and projects"),
        ConnectorTool(id: "zoho-cliq", provider: "Zoho", name: "Zoho Cliq", symbol: "bubble.left.and.bubble.right.fill", url: "https://cliq.zoho.com", detail: "Team chat"),
        ConnectorTool(id: "zoho-workdrive", provider: "Zoho", name: "Zoho WorkDrive", symbol: "externaldrive.connected.to.line.below.fill", url: "https://workdrive.zoho.com", detail: "Team files"),
    ]
}

/// A connector the person added by hand: any web tool, with a name and an address.
struct CustomConnector: Identifiable, Codable, Hashable {
    var id = UUID().uuidString
    var name: String
    var url: String
    var provider: String
}

struct ConnectorsView: View {
    @AppStorage("keydoConnectorsAdded") private var addedJSON = "[]"
    @AppStorage("keydoConnectorsCustom") private var customJSON = "[]"
    @State private var showAdd = false
    @State private var newName = ""
    @State private var newURL = ""
    @State private var newProvider = "Other"

    private var added: Set<String> {
        Set((try? JSONDecoder().decode([String].self, from: Data(addedJSON.utf8))) ?? [])
    }
    private var custom: [CustomConnector] {
        (try? JSONDecoder().decode([CustomConnector].self, from: Data(customJSON.utf8))) ?? []
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header
                ForEach(ConnectorCatalogue.providers) { provider in providerCard(provider) }
                customCard
                Text("A connector opens its tool in the KeyDo browser, where you are already signed in, and keeps it in your list. Reading and writing your data (for example Zoho CRM contacts into a collection) needs a sign-in key for that provider. That step is not set up yet.")
                    .font(.system(size: 11.5)).foregroundStyle(.secondary)
            }
            .padding(28).frame(maxWidth: 900, alignment: .leading).frame(maxWidth: .infinity)
        }
        .sheet(isPresented: $showAdd) { addSheet }
    }

    private var header: some View {
        HStack(spacing: 14) {
            Image(systemName: "puzzlepiece.extension.fill").font(.system(size: 18, weight: .medium)).foregroundStyle(Butter.coral)
                .frame(width: 44, height: 44).background(Butter.coral.opacity(0.12), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text("SETUP").font(.system(size: 10.5, weight: .semibold)).tracking(0.9).foregroundStyle(.secondary)
                Text("Connectors").font(.system(size: 26, weight: .semibold)).tracking(-0.4)
                Text("Bring your other tools into KeyDo.").font(.system(size: 13)).foregroundStyle(.secondary)
            }
            Spacer()
            Button { showAdd = true } label: { Label("Add connector", systemImage: "plus") }.buttonStyle(.borderedProminent).tint(Butter.coral)
        }
    }

    private func providerCard(_ provider: ConnectorProvider) -> some View {
        let tools = ConnectorCatalogue.tools.filter { $0.provider == provider.name }
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: provider.symbol).font(.system(size: 20)).foregroundStyle(Butter.coral)
                VStack(alignment: .leading, spacing: 1) {
                    Text(provider.name).font(.system(size: 15, weight: .semibold)).foregroundStyle(Butter.cocoa)
                    Text(provider.blurb).font(.system(size: 12)).foregroundStyle(.secondary)
                }
                Spacer()
                Button(allAdded(tools) ? "Remove all" : "Add all") { setAll(tools, on: !allAdded(tools)) }.controlSize(.small)
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 250), spacing: 10)], spacing: 10) {
                ForEach(tools) { tool in toolRow(tool) }
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Butter.cream.opacity(0.6)))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Butter.cocoa.opacity(0.1), lineWidth: 0.5))
    }

    private func toolRow(_ tool: ConnectorTool) -> some View {
        let on = added.contains(tool.id)
        return HStack(spacing: 10) {
            Image(systemName: tool.symbol).font(.system(size: 13, weight: .medium)).foregroundStyle(.white)
                .frame(width: 30, height: 30).background(Butter.coral.opacity(on ? 1 : 0.55), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            VStack(alignment: .leading, spacing: 1) {
                Text(tool.name).font(.system(size: 13, weight: .medium)).foregroundStyle(Butter.cocoa).lineLimit(1)
                Text(tool.detail).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 4)
            Button("Open") { open(tool.url) }.controlSize(.small)
            Button(on ? "Added" : "Add") { toggle(tool.id) }.controlSize(.small).tint(on ? Color.green : Butter.coral)
        }
        .padding(9)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white.opacity(0.8)))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Butter.cocoa.opacity(0.1), lineWidth: 0.5))
    }

    private var customCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Your own connectors").font(.system(size: 15, weight: .semibold)).foregroundStyle(Butter.cocoa)
            if custom.isEmpty {
                Text("Add any web tool, such as a CRM, a help desk or a spreadsheet, and it appears here.").font(.system(size: 12)).foregroundStyle(.secondary)
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 250), spacing: 10)], spacing: 10) {
                    ForEach(custom) { item in
                        HStack(spacing: 10) {
                            Image(systemName: "link").foregroundStyle(.white).frame(width: 30, height: 30).background(Butter.coral, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                            VStack(alignment: .leading, spacing: 1) {
                                Text(item.name).font(.system(size: 13, weight: .medium)).foregroundStyle(Butter.cocoa).lineLimit(1)
                                Text(item.url).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
                            }
                            Spacer(minLength: 4)
                            Button("Open") { open(item.url) }.controlSize(.small)
                            Button(role: .destructive) { removeCustom(item.id) } label: { Image(systemName: "trash") }.controlSize(.small)
                        }
                        .padding(9)
                        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white.opacity(0.8)))
                        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Butter.cocoa.opacity(0.1), lineWidth: 0.5))
                    }
                }
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Butter.cream.opacity(0.6)))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Butter.cocoa.opacity(0.1), lineWidth: 0.5))
    }

    private var addSheet: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Add connector").font(.system(size: 17, weight: .semibold))
            Text("Name it and paste the web address of the tool.").font(.system(size: 12)).foregroundStyle(.secondary)
            TextField("Name, for example HubSpot", text: $newName).textFieldStyle(.roundedBorder)
            TextField("Web address, for example https://app.hubspot.com", text: $newURL).textFieldStyle(.roundedBorder)
            HStack {
                Spacer()
                Button("Cancel") { showAdd = false }
                Button("Add") { addCustom() }.buttonStyle(.borderedProminent).tint(Butter.coral)
                    .disabled(newName.trimmingCharacters(in: .whitespaces).isEmpty || newURL.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(20).frame(width: 460)
    }

    // MARK: Actions

    private func allAdded(_ tools: [ConnectorTool]) -> Bool { tools.allSatisfy { added.contains($0.id) } }

    private func save(_ set: Set<String>) {
        if let data = try? JSONEncoder().encode(Array(set).sorted()), let text = String(data: data, encoding: .utf8) { addedJSON = text }
    }

    private func toggle(_ id: String) {
        var set = added
        if set.contains(id) { set.remove(id) } else { set.insert(id) }
        save(set)
    }

    private func setAll(_ tools: [ConnectorTool], on: Bool) {
        var set = added
        for tool in tools { if on { set.insert(tool.id) } else { set.remove(tool.id) } }
        save(set)
    }

    private func open(_ url: String) {
        NotificationCenter.default.post(name: .ezmeOpenSite, object: nil, userInfo: ["url": url])
    }

    private func addCustom() {
        var address = newURL.trimmingCharacters(in: .whitespacesAndNewlines)
        if !address.lowercased().hasPrefix("http") { address = "https://" + address }
        var list = custom
        list.append(CustomConnector(name: newName.trimmingCharacters(in: .whitespacesAndNewlines), url: address, provider: newProvider))
        if let data = try? JSONEncoder().encode(list), let text = String(data: data, encoding: .utf8) { customJSON = text }
        newName = ""; newURL = ""
        showAdd = false
    }

    private func removeCustom(_ id: String) {
        let list = custom.filter { $0.id != id }
        if let data = try? JSONEncoder().encode(list), let text = String(data: data, encoding: .utf8) { customJSON = text }
    }
}
