import Foundation

/// A KeyDo shortcut: a few typed letters (`key`) that expand to `text`.
/// Field names match the Mac app's `Clip`, so a JSON export from the Mac can be imported.
/// Unknown fields in that JSON are ignored.
struct Shortcut: Identifiable, Codable, Equatable, Hashable {
    var id: UUID
    var key: String
    var name: String
    var text: String
    var group: String

    init(id: UUID = UUID(), key: String, name: String, text: String, group: String = "Personal") {
        self.id = id
        self.key = key
        self.name = name
        self.text = text
        self.group = group
    }

    enum CodingKeys: String, CodingKey { case id, key, name, text, group }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        key = try c.decode(String.self, forKey: .key)
        id = (try? c.decode(UUID.self, forKey: .id)) ?? UUID()
        name = (try? c.decode(String.self, forKey: .name)) ?? key
        text = (try? c.decode(String.self, forKey: .text)) ?? ""
        group = (try? c.decode(String.self, forKey: .group)) ?? "Personal"
    }
}
