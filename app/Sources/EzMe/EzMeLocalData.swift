// KeyDo connectors that read data already on this Mac: WhatsApp Desktop (groups, members, calls), the Mac call history
// (phone and FaceTime) and Apple Mail (sender, subject, unread). Read only, never changed, never uploaded, no message
// text. macOS asks for "Full Disk Access" once; without it these functions return nothing and say why.
import Foundation
import AppKit
import SQLite3

enum FullDiskAccess {
    static func openSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles") { NSWorkspace.shared.open(url) }
    }
}

/// A small read-only SQLite reader. It works on a copy, so the app that owns the database is never disturbed.
final class LocalSQLite {
    private var db: OpaquePointer?
    private var folder: URL?

    init?(_ source: URL) {
        let manager = FileManager.default
        let temp = manager.temporaryDirectory.appendingPathComponent("keydo-read-" + UUID().uuidString, isDirectory: true)
        do { try manager.createDirectory(at: temp, withIntermediateDirectories: true) } catch { return nil }
        let target = temp.appendingPathComponent("data.sqlite")
        do { try manager.copyItem(at: source, to: target) } catch { try? manager.removeItem(at: temp); return nil }
        for suffix in ["-wal", "-shm"] {
            let extra = URL(fileURLWithPath: source.path + suffix)
            if manager.fileExists(atPath: extra.path) { try? manager.copyItem(at: extra, to: URL(fileURLWithPath: target.path + suffix)) }
        }
        folder = temp
        if sqlite3_open_v2(target.path, &db, SQLITE_OPEN_READONLY, nil) != SQLITE_OK { close(); return nil }
    }

    deinit { close() }

    private func close() {
        if let db { sqlite3_close(db) }
        db = nil
        if let folder { try? FileManager.default.removeItem(at: folder) }
        folder = nil
    }

    /// Every row as column name to text. Blobs are read as text when they are text.
    func rows(_ sql: String) -> [[String: String]] {
        guard let db else { return [] }
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK else { return [] }
        defer { sqlite3_finalize(statement) }
        var result = [[String: String]]()
        let count = sqlite3_column_count(statement)
        while sqlite3_step(statement) == SQLITE_ROW {
            var row = [String: String]()
            for index in 0..<count {
                let name = String(cString: sqlite3_column_name(statement, index))
                switch sqlite3_column_type(statement, index) {
                case SQLITE_INTEGER: row[name] = String(sqlite3_column_int64(statement, index))
                case SQLITE_FLOAT: row[name] = String(sqlite3_column_double(statement, index))
                case SQLITE_TEXT: if let text = sqlite3_column_text(statement, index) { row[name] = String(cString: text) }
                case SQLITE_BLOB:
                    let length = Int(sqlite3_column_bytes(statement, index))
                    if length > 0, length < 4096, let bytes = sqlite3_column_blob(statement, index) {
                        row[name] = String(decoding: Data(bytes: bytes, count: length), as: UTF8.self).filter { !$0.isNewline && $0 != "\0" }
                    }
                default: break
                }
            }
            result.append(row)
        }
        return result
    }

    func tables() -> [String] { rows("SELECT name FROM sqlite_master WHERE type='table'").compactMap { $0["name"] } }

    func columns(_ table: String) -> Set<String> {
        let safe = table.filter { $0.isLetter || $0.isNumber || $0 == "_" }
        return Set(rows("PRAGMA table_info(\(safe))").compactMap { $0["name"] })
    }
}

// MARK: - Shapes

struct WAMember: Identifiable, Equatable {
    var id: String { number.isEmpty ? name : number }
    var name: String
    var number: String
    var isAdmin: Bool
}

struct WAGroupInfo: Identifiable, Equatable {
    var id: String { jid }
    var jid: String
    var name: String
    var members: [WAMember]
    var lastActive: Date?
    var unread: Int
}

struct BriefCall: Identifiable, Equatable {
    var id: String
    var source: String   // "Phone" or "WhatsApp"
    var name: String
    var number: String
    var date: Date
    var seconds: Int
    var missed: Bool
}

struct BriefMail: Identifiable, Equatable {
    var id: String
    var sender: String
    var address: String
    var subject: String
    var date: Date
    var unread: Bool
    var flagged: Bool
}

/// What a connector found, or why it found nothing.
struct SourceResult<T> {
    var items: [T] = []
    var note: String = ""
    var needsAccess = false
}

// MARK: - WhatsApp Desktop

enum WhatsAppLocal {
    private static var databases: [URL] {
        let home = FileManager.default.homeDirectoryForCurrentUser
        return [home.appendingPathComponent("Library/Group Containers/group.net.whatsapp.WhatsApp.shared/ChatStorage.sqlite")]
    }

    static var existingDatabase: URL? { databases.first { FileManager.default.fileExists(atPath: $0.path) } }

    private static func open() -> (LocalSQLite?, String, Bool) {
        guard let url = existingDatabase else { return (nil, "WhatsApp Desktop was not found on this Mac. Install it from the Mac App Store or whatsapp.com and sign in.", false) }
        guard let db = LocalSQLite(url) else { return (nil, "KeyDo needs Full Disk Access to read WhatsApp on this Mac.", true) }
        return (db, "", false)
    }

    private static func cocoa(_ text: String?) -> Date? {
        guard let text, let value = Double(text), value > 0 else { return nil }
        return Date(timeIntervalSinceReferenceDate: value)
    }

    /// Every group: name, members (name and number) and when it was last active. No message text is read.
    static func groups() -> SourceResult<WAGroupInfo> {
        let (opened, note, needs) = open()
        guard let db = opened else { return SourceResult(note: note, needsAccess: needs) }
        let sessionColumns = db.columns("ZWACHATSESSION")
        guard sessionColumns.contains("ZCONTACTJID") else { return SourceResult(note: "This WhatsApp version stores its chats differently, so groups could not be read.") }
        func pick(_ column: String) -> String { sessionColumns.contains(column) ? column : "NULL AS \(column)" }
        let sessions = db.rows("SELECT Z_PK, ZCONTACTJID, \(pick("ZPARTNERNAME")), \(pick("ZLASTMESSAGEDATE")), \(pick("ZUNREADCOUNT")) FROM ZWACHATSESSION WHERE ZCONTACTJID LIKE '%@g.us'")

        var pushNames = [String: String]()
        if db.tables().contains("ZWAPROFILEPUSHNAME") {
            for row in db.rows("SELECT ZJID, ZPUSHNAME FROM ZWAPROFILEPUSHNAME") { if let jid = row["ZJID"], let name = row["ZPUSHNAME"], !name.isEmpty { pushNames[jid] = name } }
        }
        var members = [String: [WAMember]]()
        if db.tables().contains("ZWAGROUPMEMBER") {
            let memberColumns = db.columns("ZWAGROUPMEMBER")
            let nameColumn = memberColumns.contains("ZCONTACTNAME") ? "ZCONTACTNAME" : "NULL AS ZCONTACTNAME"
            let adminColumn = memberColumns.contains("ZISADMIN") ? "ZISADMIN" : "NULL AS ZISADMIN"
            for row in db.rows("SELECT ZCHATSESSION, ZMEMBERJID, \(nameColumn), \(adminColumn) FROM ZWAGROUPMEMBER") {
                guard let session = row["ZCHATSESSION"], let jid = row["ZMEMBERJID"], !jid.isEmpty else { continue }
                let number = jid.hasSuffix("@s.whatsapp.net") ? String(jid.dropLast("@s.whatsapp.net".count)) : ""
                let known = row["ZCONTACTNAME"].flatMap { $0.isEmpty ? nil : $0 } ?? pushNames[jid] ?? ""
                members[session, default: []].append(WAMember(name: known, number: number, isAdmin: row["ZISADMIN"] == "1"))
            }
        }
        var list = [WAGroupInfo]()
        for row in sessions {
            guard let jid = row["ZCONTACTJID"], let pk = row["Z_PK"] else { continue }
            let name = (row["ZPARTNERNAME"] ?? "").trimmingCharacters(in: .whitespaces)
            list.append(WAGroupInfo(jid: jid, name: name.isEmpty ? "Group " + jid.prefix(6) : name, members: members[pk] ?? [], lastActive: cocoa(row["ZLASTMESSAGEDATE"]), unread: Int(row["ZUNREADCOUNT"] ?? "") ?? 0))
        }
        list.sort { ($0.lastActive ?? .distantPast) > ($1.lastActive ?? .distantPast) }
        return SourceResult(items: list, note: list.isEmpty ? "No groups found in WhatsApp Desktop." : "")
    }

    /// Recent WhatsApp calls. WhatsApp keeps these in a table whose name has CALL in it; a duration of 0 means nobody talked.
    static func calls() -> SourceResult<BriefCall> {
        let (opened, note, needs) = open()
        guard let db = opened else { return SourceResult(note: note, needsAccess: needs) }
        var found = [BriefCall]()
        for table in db.tables() where table.uppercased().contains("CALL") && !table.uppercased().contains("PROFILE") {
            let columns = db.columns(table)
            guard let dateColumn = columns.first(where: { $0.uppercased().contains("DATE") }) else { continue }
            let durationColumn = columns.first { $0.uppercased().contains("DURATION") }
            let whoColumn = columns.first { $0.uppercased().contains("JID") || $0.uppercased().contains("NAME") }
            let select = [dateColumn, durationColumn, whoColumn].compactMap { $0 }.joined(separator: ", ")
            for (index, row) in db.rows("SELECT \(select) FROM \(table) ORDER BY \(dateColumn) DESC LIMIT 60").enumerated() {
                guard let date = cocoa(row[dateColumn]) else { continue }
                let seconds = Int(Double(durationColumn.flatMap { row[$0] } ?? "") ?? 0)
                let who = whoColumn.flatMap { row[$0] } ?? ""
                let number = who.hasSuffix("@s.whatsapp.net") ? String(who.dropLast("@s.whatsapp.net".count)) : ""
                found.append(BriefCall(id: table + "\(index)", source: "WhatsApp", name: number.isEmpty ? who : "", number: number, date: date, seconds: seconds, missed: seconds == 0))
            }
        }
        return SourceResult(items: found, note: found.isEmpty ? "No WhatsApp call records were found." : "")
    }
}

// MARK: - Phone call history

enum MacCalls {
    static func recent() -> SourceResult<BriefCall> {
        let url = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/CallHistoryDB/CallHistory.storedata")
        guard FileManager.default.fileExists(atPath: url.path) || FileManager.default.isReadableFile(atPath: url.path) else {
            return SourceResult(note: "Mac call history is not available. It needs Full Disk Access, and calls on your iPhone must be allowed on this Mac (iPhone Settings, Phone, Calls on Other Devices).", needsAccess: true)
        }
        guard let db = LocalSQLite(url) else { return SourceResult(note: "KeyDo needs Full Disk Access to read the Mac call history.", needsAccess: true) }
        let columns = db.columns("ZCALLRECORD")
        guard columns.contains("ZDATE") else { return SourceResult(note: "The call history on this Mac has a different layout, so it could not be read.") }
        func pick(_ column: String) -> String { columns.contains(column) ? column : "NULL AS \(column)" }
        var list = [BriefCall]()
        for (index, row) in db.rows("SELECT ZDATE, \(pick("ZADDRESS")), \(pick("ZNAME")), \(pick("ZANSWERED")), \(pick("ZORIGINATED")), \(pick("ZDURATION")) FROM ZCALLRECORD ORDER BY ZDATE DESC LIMIT 80").enumerated() {
            guard let raw = row["ZDATE"], let value = Double(raw) else { continue }
            let incoming = row["ZORIGINATED"] != "1"
            let answered = row["ZANSWERED"] == "1"
            list.append(BriefCall(id: "phone\(index)", source: "Phone", name: row["ZNAME"] ?? "", number: row["ZADDRESS"] ?? "", date: Date(timeIntervalSinceReferenceDate: value),
                                  seconds: Int(Double(row["ZDURATION"] ?? "") ?? 0), missed: incoming && !answered))
        }
        return SourceResult(items: list, note: list.isEmpty ? "No calls found." : "")
    }
}

// MARK: - Apple Mail

enum MacMail {
    private static var envelope: URL? {
        let mail = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Mail")
        guard let versions = try? FileManager.default.contentsOfDirectory(atPath: mail.path) else { return nil }
        for version in versions.filter({ $0.hasPrefix("V") }).sorted(by: >) {
            let file = mail.appendingPathComponent(version).appendingPathComponent("MailData/Envelope Index")
            if FileManager.default.fileExists(atPath: file.path) { return file }
        }
        return nil
    }

    /// Mail received in the last days: who, subject, unread, flagged. No mail body is read.
    static func recent(days: Int = 3) -> SourceResult<BriefMail> {
        guard let file = envelope else {
            return SourceResult(note: "Apple Mail data was not found. Add your accounts to the Mail app, and give KeyDo Full Disk Access.", needsAccess: true)
        }
        guard let db = LocalSQLite(file) else { return SourceResult(note: "KeyDo needs Full Disk Access to read Apple Mail.", needsAccess: true) }
        let columns = db.columns("messages")
        guard columns.contains("date_received"), columns.contains("subject"), columns.contains("sender") else { return SourceResult(note: "This version of Mail stores messages differently, so they could not be read.") }
        let since = Int(Date().addingTimeInterval(-Double(days) * 86400).timeIntervalSince1970)
        let read = columns.contains("read") ? "m.read" : "1 AS read"
        let flagged = columns.contains("flagged") ? "m.flagged" : "0 AS flagged"
        let notDeleted = columns.contains("deleted") ? "AND m.deleted = 0" : ""
        let sql = "SELECT m.ROWID AS id, m.date_received AS received, \(read), \(flagged), s.subject AS subject, a.address AS address, a.comment AS name FROM messages m LEFT JOIN subjects s ON m.subject = s.ROWID LEFT JOIN addresses a ON m.sender = a.ROWID WHERE m.date_received > \(since) \(notDeleted) ORDER BY m.date_received DESC LIMIT 400"
        var list = [BriefMail]()
        for row in db.rows(sql) {
            guard let id = row["id"], let received = Double(row["received"] ?? "") else { continue }
            let address = row["address"] ?? ""
            let name = (row["name"] ?? "").trimmingCharacters(in: .whitespaces)
            list.append(BriefMail(id: id, sender: name.isEmpty ? address : name, address: address, subject: row["subject"] ?? "", date: Date(timeIntervalSince1970: received),
                                  unread: row["read"] != "1", flagged: row["flagged"] == "1"))
        }
        return SourceResult(items: list, note: list.isEmpty ? "No recent mail found." : "")
    }
}
