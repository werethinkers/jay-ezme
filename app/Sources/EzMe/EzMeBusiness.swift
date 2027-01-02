// EzMeBusiness.swift
// "Give me the live report of Ezyourlife": the numbers of the business, read live with the person's own KeyDo sign-in, said in a few seconds.
// KeyDo only ever reads here. The list of questions below is closed, and the first one is always whether this account is an admin. Everybody else gets a clear no,
// because the database would answer them with their own rows only, and that would look like a report. Names, mail addresses and IP addresses are never asked for.
import SwiftUI
import AppKit

/// What was found. A number that could not be read is nil and is shown as "not available", never as 0.
struct KDBizNumbers: Equatable {
    var people: Int?, newToday: Int?, newWeek: Int?
    var views: Int?, viewsWeek: Int?
    var runs: Int?, runsWeek: Int?, failed: Int?, failedWeek: Int?, active: Int?
    var credits: Int?, creditsWeek: Int?
    var sales: Int?, salesWeek: Int?, buyers: Int?
    var requests: Int?, leads: Int?, refunds: Int?
    var top: [String] = []
    var failing: [String] = []
}

enum KDBizWords {
    static func money(_ value: Int) -> String {
        let f = NumberFormatter(); f.numberStyle = .currency; f.currencyCode = "INR"; f.locale = Locale(identifier: "en_IN"); f.maximumFractionDigits = 0
        return f.string(from: NSNumber(value: value)) ?? "\u{20B9}\(value)"
    }
    static func count(_ value: Int) -> String { NumberFormatter.localizedString(from: NSNumber(value: value), number: .decimal) }
    static func several(_ value: Int, _ one: String, _ many: String) -> String { count(value) + " " + (value == 1 ? one : many) }

    /// The report in two or three spoken sentences.
    static func said(_ n: KDBizNumbers) -> String {
        var out: [String] = []
        if let today = n.newToday {
            var line = today == 0 ? "Nobody new today yet" : several(today, "new person", "new people") + " today"
            if let week = n.newWeek { line += ", " + count(week) + " in seven days" }
            out.append(line + ".")
        }
        if let runs = n.runs {
            var line = runs == 0 ? "No app was used today" : "Apps were used " + several(runs, "time", "times") + " today"
            if let bad = n.failed, bad > 0 { line += ", and " + count(bad) + " did not work" }
            out.append(line + ".")
        }
        if let week = n.salesWeek { out.append(n.sales.map { $0 > 0 } == true ? "Sales today are " + money(n.sales ?? 0) + ", and " + money(week) + " in seven days." : "No sale today, and " + money(week) + " in seven days.") }
        return out.isEmpty ? "I could not read any number just now." : out.joined(separator: " ")
    }

    /// What to do about it: only what the numbers really show, the most urgent first.
    static func advice(_ n: KDBizNumbers) -> [String] {
        var out: [String] = []
        if let runs = n.runsWeek, let bad = n.failedWeek, bad > 0, runs >= 10, Double(bad) / Double(runs) >= 0.1 {
            out.append("\(Int((Double(bad) / Double(runs) * 100).rounded()))% of runs failed this week" + (n.failing.first.map { ", most of them in " + $0 } ?? "") + ". Fix that first.")
        } else if let first = n.failing.first { out.append(first + " failed this week. Try it once yourself.") }
        if let refunds = n.refunds, refunds > 0 { out.append(several(refunds, "refund is", "refunds are") + " waiting for an answer.") }
        if let leads = n.leads, leads > 0 { out.append(several(leads, "company is", "companies are") + " waiting for an answer.") }
        if let views = n.viewsWeek, let fresh = n.newWeek, views >= 100, Double(fresh) / Double(views) < 0.02 { out.append("Many look, few join. Make the first step on the start page easier.") }
        if let fresh = n.newWeek, let runs = n.runsWeek, fresh >= 10, runs < fresh { out.append("New people join and do not try an app. Show them one app right after they sign up.") }
        if let runs = n.runsWeek, let sales = n.salesWeek, runs >= 30, sales == 0 { out.append("Apps are used and nobody paid this week. Offer a small pack when the free credits end.") }
        if let asked = n.requests, asked > 0 { out.append(several(asked, "person", "people") + " asked for a new app. Those are ideas that already have a customer.") }
        if let best = n.top.first { out.append(best + " is used the most. Put it first in your next post.") }
        return Array(out.prefix(4))
    }
}

/// Reads the numbers. Every address is written here in full; nothing else can be asked.
enum KDBizReader {
    enum Problem: Error, Equatable { case signedOut, notAdmin, offline }
    private static let base = EzMeUpdater.supabaseURL + "/rest/v1/"

    private static func request(_ path: String, _ token: String, method: String = "GET", body: [String: Any]? = nil) -> URLRequest? {
        guard let url = URL(string: base + path) else { return nil }
        var request = URLRequest(url: url, timeoutInterval: 8)
        request.httpMethod = method
        request.setValue(EzMeUpdater.supabaseKey, forHTTPHeaderField: "apikey")
        request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
        if let body { request.setValue("application/json", forHTTPHeaderField: "Content-Type"); request.httpBody = try? JSONSerialization.data(withJSONObject: body) }
        return request
    }
    /// "0-24/318" is 318.
    static func total(_ range: String?) -> Int? { range?.split(separator: "/").last.flatMap { Int($0) } }

    private static func count(_ path: String, _ token: String) async -> Int? {
        guard var request = request(path, token, method: "HEAD") else { return nil }
        request.setValue("count=exact", forHTTPHeaderField: "Prefer")
        guard let (_, response) = try? await URLSession.shared.data(for: request), let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { return nil }
        return total(http.value(forHTTPHeaderField: "Content-Range"))
    }
    /// The server gives a thousand rows at a time. Ten pages are enough for a week; beyond that the line is left out instead of being wrong.
    private static func rows(_ path: String, _ token: String) async -> [[String: Any]]? {
        var all: [[String: Any]] = []
        for page in 0..<10 {
            guard let request = request(path + "&limit=1000&offset=\(page * 1000)", token), let (data, response) = try? await URLSession.shared.data(for: request),
                  (response as? HTTPURLResponse)?.statusCode == 200 || (response as? HTTPURLResponse)?.statusCode == 206, let part = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return nil }
            all += part
            if part.count < 1000 { return all }
        }
        return nil
    }

    /// True only when the database itself says that this account is an admin there.
    static func admin(_ token: String, _ person: String) async throws -> Bool {
        guard let request = request("rpc/has_role", token, method: "POST", body: ["_user_id": person, "_role": "admin"]) else { return false }
        guard let (data, response) = try? await URLSession.shared.data(for: request) else { throw Problem.offline }
        return (response as? HTTPURLResponse)?.statusCode == 200 && String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines) == "true"
    }

    static func stamp(_ date: Date) -> String { let f = ISO8601DateFormatter(); f.timeZone = TimeZone(identifier: "UTC"); return f.string(from: date) }
    private static func number(_ value: Any?) -> Int { (value as? NSNumber)?.intValue ?? (value as? String).flatMap { Double($0) }.map { Int($0) } ?? 0 }

    static func read(_ token: String, names: @escaping (String) -> String, now: Date = Date()) async -> KDBizNumbers {
        let day = Calendar.current.startOfDay(for: now), week = Calendar.current.date(byAdding: .day, value: -7, to: now) ?? now
        let t0 = stamp(day), t7 = stamp(week)
        async let people = count("profiles?select=id", token)
        async let newToday = count("profiles?select=id&created_at=gte." + t0, token)
        async let newWeek = count("profiles?select=id&created_at=gte." + t7, token)
        async let views = count("page_views?select=id&created_at=gte." + t0, token)
        async let viewsWeek = count("page_views?select=id&created_at=gte." + t7, token)
        async let requests = count("tool_requests?select=id&status=eq.pending", token)
        async let leads = count("enterprise_inquiries?select=id&status=eq.new", token)
        async let refunds = count("refund_requests?select=id&status=eq.pending", token)
        async let runs = rows("tool_runs?select=tool_id,status,user_id,started_at&started_at=gte." + t7 + "&order=started_at.desc", token)
        async let credits = rows("credit_ledger?select=delta,created_at&reason=eq.tool_run&created_at=gte." + t7 + "&order=created_at.desc", token)
        async let packs = rows("credit_purchases?select=user_id,inr_amount,paid_at&status=eq.paid&inr_amount=gt.0&paid_at=gte." + t7 + "&order=paid_at.desc", token)
        async let orders = rows("ip_orders?select=inr_amount,paid_at&status=eq.paid&paid_at=gte." + t7 + "&order=paid_at.desc", token)
        var n = KDBizNumbers()
        (n.people, n.newToday, n.newWeek) = await (people, newToday, newWeek)
        (n.views, n.viewsWeek, n.requests, n.leads, n.refunds) = await (views, viewsWeek, requests, leads, refunds)
        fold(&n, runs: await runs, credits: await credits, packs: await packs, orders: await orders, day: day, names: names)
        return n
    }

    /// Dates come as "2027-01-02T04:11:09.123456+00:00".
    static func date(_ value: Any?) -> Date? {
        guard let text = value as? String, text.count >= 19 else { return nil }
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = TimeZone(identifier: "UTC"); f.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        return f.date(from: String(text.prefix(19)).replacingOccurrences(of: " ", with: "T"))
    }

    static func fold(_ n: inout KDBizNumbers, runs: [[String: Any]]?, credits: [[String: Any]]?, packs: [[String: Any]]?, orders: [[String: Any]]?, day: Date, names: (String) -> String) {
        func today(_ row: [String: Any], _ key: String) -> Bool { (date(row[key]) ?? .distantPast) >= day }
        func ranked(_ list: [[String: Any]]) -> [String] {
            Dictionary(grouping: list.compactMap { $0["tool_id"] as? String }, by: { $0 }).mapValues(\.count).sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }.prefix(3).map { names($0.key) }
        }
        if let runs {
            let now = runs.filter { today($0, "started_at") }, bad = runs.filter { $0["status"] as? String == "failed" }
            n.runs = now.count; n.runsWeek = runs.count
            n.failed = now.filter { $0["status"] as? String == "failed" }.count; n.failedWeek = bad.count
            n.active = Set(runs.compactMap { $0["user_id"] as? String }).count
            n.top = ranked(runs); n.failing = ranked(bad)
        }
        if let credits {
            n.creditsWeek = credits.reduce(0) { $0 - number($1["delta"]) }
            n.credits = credits.filter { today($0, "created_at") }.reduce(0) { $0 - number($1["delta"]) }
        }
        // Both tills have to answer, or the sum would be too small.
        if let packs, let orders {
            let all = packs + orders
            n.salesWeek = all.reduce(0) { $0 + number($1["inr_amount"]) }
            n.sales = all.filter { today($0, "paid_at") }.reduce(0) { $0 + number($1["inr_amount"]) }
            n.buyers = Set(packs.compactMap { $0["user_id"] as? String }).count
        }
    }
}

@MainActor enum KDBusiness {
    private(set) static var last: (numbers: KDBizNumbers, at: Date)?
    private static var busy = false
    /// Its tile is only there for somebody who runs the business: after the first report, or in a copy that is not the one customers get.
    nonisolated static let ownerKey = "keydoRunsEzyourlife"
    static var owner: Bool { UserDefaults.standard.bool(forKey: ownerKey) || Bundle.main.bundleIdentifier != "com.ezme.mac" }

    nonisolated static func heard(_ words: String) -> Bool {
        let text = words.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: " .?!"))
        let name = "(?:ezyourlife|ezy your life|easy your life|ez your life)"
        let what = "(?:report|numbers|stats|statistics|sales|figures|status|update)"
        return text.range(of: "^(?:hey keydo,? )?(?:please )?(?:(?:give|show|tell|send|read|get)(?: me)?|what(?:'s| is| are)|how(?:'s| is| are))?\\s*(?:the |my )?(?:live |daily |today's |latest )?(?:business )?(?:\(what)(?: (?:of|for|on|about|from) (?:the )?\(name))|\(name)(?:'s)?(?: (?:live |daily )?\(what))?)(?: (?:today|now|doing|going|doing today))*$", options: .regularExpression) != nil && text.range(of: "\(what)|how", options: .regularExpression) != nil
    }

    static func report(aloud: Bool) {
        guard !busy else { return }
        busy = true
        PillCenter.shared.say("Reading Ezyourlife")
        Task { @MainActor in
            defer { busy = false }
            do {
                let n = try await numbers()
                show(n)
                if aloud { await KDVoiceOut.shared.say(KDBizWords.said(n)) }
            } catch KDBizReader.Problem.signedOut {
                KDSheet.shared.show("Sign in once", text: "Sign in to KeyDo with the account that runs Ezyourlife. After that the report comes in seconds.", buttons: [KDSheetButton(title: "Sign in", main: true) { KDMainWindow.show(); NotificationCenter.default.post(name: .keydoOpenSection, object: nil, userInfo: ["section": "Settings"]) }])
            } catch KDBizReader.Problem.notAdmin {
                KDSheet.shared.show("This account cannot see the numbers", text: (EzMeCloud.shared.session?.email ?? "This account") + " is not an admin of Ezyourlife. Sign in with the admin account, or make this one an admin there.")
            } catch { PillCenter.shared.say("Ezyourlife did not answer. Check the internet.") }
        }
    }

    static func numbers() async throws -> KDBizNumbers {
        guard let (token, person) = await EzMeCloud.shared.reportAccess() else { throw KDBizReader.Problem.signedOut }
        guard try await KDBizReader.admin(token, person) else { throw KDBizReader.Problem.notAdmin }
        let n = await KDBizReader.read(token, names: { id in id.replacingOccurrences(of: "-", with: " ").replacingOccurrences(of: "_", with: " ").capitalized })
        last = (n, Date())
        UserDefaults.standard.set(true, forKey: ownerKey)
        return n
    }

    private static func show(_ n: KDBizNumbers) {
        let c = KDBizWords.count, m = KDBizWords.money
        func line(_ lead: String, _ now: Int?, _ week: Int?, _ write: (Int) -> String) -> KDSheetLine {
            KDSheetLine(lead: lead, title: now.map { write($0) + " today" } ?? "Not available", line: week.map { write($0) + " in seven days" } ?? "")
        }
        var lines = [line("Sales", n.sales, n.salesWeek, m), line("New people", n.newToday, n.newWeek, c), line("App runs", n.runs, n.runsWeek, c), line("Visits", n.views, n.viewsWeek, c), line("Credits", n.credits, n.creditsWeek, c)]
        if let all = n.people { lines.append(KDSheetLine(lead: "Everyone", title: c(all) + " people", line: n.active.map { c($0) + " used an app this week" } ?? "")) }
        if !n.top.isEmpty { lines.append(KDSheetLine(lead: "Most used", title: n.top.joined(separator: ", "))) }
        for tip in KDBizWords.advice(n) { lines.append(KDSheetLine(lead: "Next", title: tip)) }
        KDSheet.shared.show("Ezyourlife, live", text: KDBizWords.said(n), lines: lines, buttons: [KDSheetButton(title: "Read it to me", main: true, stays: true) { Task { await KDVoiceOut.shared.say(KDBizWords.said(n) + " " + KDBizWords.advice(n).joined(separator: " ")) } }, KDSheetButton(title: "Open the dashboard") { KDAccount.open("https://ezyourlife.com/admin") }])
    }
}
