// EzMeInfoTray.swift
// Two more small popups, the same style as the card popup: "My Calendar" (see and manage the calendar) and "Apps" (every KeyDo app and
// its shortcut word, in small letters, to open it).
import SwiftUI
import AppKit
import EventKit

@MainActor final class KDInfoTray: ObservableObject {
    static let shared = KDInfoTray()
    static let size = CGSize(width: 390, height: 620)
    enum Mode { case calendar, apps }

    @Published private(set) var on = false
    @Published private(set) var mode = Mode.calendar
    // Calendar
    @Published var month = Date()
    @Published var selected = Date()
    @Published private(set) var events: [EKEvent] = []
    @Published private(set) var allowed = false
    @Published private(set) var note = ""
    @Published var newTitle = ""
    @Published var newTime = Date()
    // Apps
    @Published var search = ""

    private let store = EKEventStore()
    private var keys: Any?

    private lazy var window: PillWindow = {
        let made = PillWindow(contentRect: NSRect(origin: .zero, size: Self.size), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        made.contentView = KDStillView(NSHostingView(rootView: KDInfoTrayView(tray: self)))
        return made
    }()

    func show(_ wanted: Mode) {
        mode = wanted
        search = ""; newTitle = ""; note = ""
        selected = Date(); month = Date(); newTime = Date()
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) ?? NSScreen.main else { return }
        let room = screen.visibleFrame
        window.setFrameOrigin(NSPoint(x: room.midX - Self.size.width / 2, y: room.minY + 44))
        window.ignoresMouseEvents = false
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(nil)
        withAnimation(.easeOut(duration: 0.16)) { on = true }
        if keys == nil {
            keys = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                let used = MainActor.assumeIsolated { self?.key(event) ?? false }
                return used ? nil : event
            }
        }
        if wanted == .calendar { Task { @MainActor in allowed = await KDDay.shared.allow(); if allowed { reload() } else { note = "Allow KeyDo to use your calendar first." } } }
    }

    private func key(_ event: NSEvent) -> Bool {
        guard on, window.isKeyWindow else { return false }
        if event.keyCode == 53 { close(); return true }
        return false
    }

    func close() {
        if let keys { NSEvent.removeMonitor(keys) }
        keys = nil
        window.ignoresMouseEvents = true
        window.orderOut(nil)
        on = false
    }

    // MARK: Calendar

    private var calendar: Calendar { Calendar.current }

    /// Every event of the month shown, for the dots and for the list of the chosen day.
    func reload() {
        guard allowed, let start = calendar.date(from: calendar.dateComponents([.year, .month], from: month)), let end = calendar.date(byAdding: .month, value: 1, to: start) else { return }
        events = store.events(matching: store.predicateForEvents(withStart: start, end: end, calendars: nil)).filter { $0.status != .canceled }.sorted { $0.startDate < $1.startDate }
    }

    func shift(_ months: Int) {
        month = calendar.date(byAdding: .month, value: months, to: month) ?? month
        reload()
    }

    func dayEvents(_ day: Date) -> [EKEvent] { events.filter { calendar.isDate($0.startDate, inSameDayAs: day) } }

    /// The days of the month shown, with empty places before the first so weeks line up (Monday first).
    var grid: [Date?] {
        guard let start = calendar.date(from: calendar.dateComponents([.year, .month], from: month)), let days = calendar.range(of: .day, in: .month, for: start) else { return [] }
        let weekday = (calendar.component(.weekday, from: start) + 5) % 7
        return Array(repeating: nil, count: weekday) + days.compactMap { calendar.date(byAdding: .day, value: $0 - 1, to: start) }
    }

    func add() {
        let title = newTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard allowed, !title.isEmpty else { note = title.isEmpty ? "Write what it is first." : note; return }
        let parts = calendar.dateComponents([.hour, .minute], from: newTime)
        guard let begin = calendar.date(bySettingHour: parts.hour ?? 9, minute: parts.minute ?? 0, second: 0, of: selected) else { return }
        let event = EKEvent(eventStore: store)
        event.title = title
        event.startDate = begin
        event.endDate = begin.addingTimeInterval(3600)
        // The calendar of the person's own Google account when there is one, otherwise the Mac's default.
        event.calendar = store.calendars(for: .event).first { $0.title.lowercased().contains("jaykumarjain@gmail.com") && $0.allowsContentModifications } ?? store.defaultCalendarForNewEvents
        do { try store.save(event, span: .thisEvent); newTitle = ""; note = "Added."; reload() } catch { note = "Could not add it: " + error.localizedDescription }
    }

    func remove(_ event: EKEvent) {
        do { try store.remove(event, span: .thisEvent); note = "Removed."; reload() } catch { note = "Could not remove it: " + error.localizedDescription }
    }

    // MARK: Apps

    struct Entry: Identifiable { let id: String; let title: String; let code: String; let symbol: String; let run: () -> Void }

    func entries() -> [Entry] {
        var list: [Entry] = []
        for tool in KDCatalog.all {
            list.append(Entry(id: "tool." + tool.title, title: tool.title, code: tool.code, symbol: tool.symbol) { [weak self] in self?.open(tool) })
        }
        let words = search.lowercased().trimmingCharacters(in: .whitespaces)
        for app in AppShortcutStore.apps() {
            let word = AppShortcutStore.word(of: app)
            list.append(Entry(id: "app." + app, title: app, code: "\\" + word, symbol: "square.grid.2x2") { [weak self] in self?.open(app: app) })
        }
        return words.isEmpty ? list : list.filter { $0.title.lowercased().contains(words) || $0.code.lowercased().contains(words) }
    }

    private func go(_ section: String) {
        close()
        KDMainWindow.show()
        NotificationCenter.default.post(name: .keydoOpenSection, object: nil, userInfo: ["section": section])
    }

    private func open(_ tool: KDTool) {
        if tool.title == "Cards" { close(); KDCardTray.shared.show(KDCard(), app: nil) { _ in KDMainWindow.show(); NotificationCenter.default.post(name: .keydoOpenSection, object: nil, userInfo: ["section": KDPlaces.cards]) }; return }
        switch tool.target {
        case .page(let id): go(id)
        case .builder(let name):
            UserDefaults.standard.set(name, forKey: "ezmeAIBuilderApp"); UserDefaults.standard.set(true, forKey: "ezmeAppBuilderHasSeenHome"); go("AppBuilder")
        case .studio: go("Ez Studio")
        default: go(KDPlaces.tools)
        }
    }

    private func open(app: String) {
        if CardTemplateStore.load().contains(where: { CardTemplateStore.appName(for: $0) == app }) || app.lowercased().contains("card") {
            close(); KDCardTray.shared.show(KDCard(), app: nil) { _ in KDMainWindow.show(); NotificationCenter.default.post(name: .keydoOpenSection, object: nil, userInfo: ["section": KDPlaces.cards]) }; return
        }
        UserDefaults.standard.set(app, forKey: "ezmeAIBuilderApp"); UserDefaults.standard.set(true, forKey: "ezmeAppBuilderHasSeenHome")
        go("AppBuilder")
    }

    func openFullCalendar() { NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Calendar.app")) }
    func allow() { Task { @MainActor in allowed = await KDDay.shared.allow(); if allowed { note = ""; reload() } else { KDDay.openSettings() } } }
}

struct KDInfoTrayView: View {
    @ObservedObject var tray: KDInfoTray
    private let week = ["M", "T", "W", "T", "F", "S", "S"]

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 8) {
                Text(tray.mode == .calendar ? "My Calendar" : "Apps").font(ZervaFonts.text(18, .bold)).foregroundStyle(PillLook.cream)
                Spacer()
                round("xmark", "Close") { tray.close() }
            }
            if tray.mode == .calendar { calendarBody } else { appsBody }
        }
        .padding(16)
        .background(PillLook.panel, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(Color.white.opacity(0.14), lineWidth: 1))
        .shadow(color: .black.opacity(0.35), radius: 14, y: 6)
        .padding(18)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        .scaleEffect(tray.on ? 1 : 0.97, anchor: .bottom).opacity(tray.on ? 1 : 0)
        .preferredColorScheme(.dark)
    }

    // MARK: Calendar

    @ViewBuilder private var calendarBody: some View {
        if !tray.allowed {
            VStack(spacing: 10) {
                Image(systemName: "calendar").font(.system(size: 34)).foregroundStyle(PillLook.coral)
                Text(tray.note.isEmpty ? "Allow KeyDo to see your calendar." : tray.note).font(ZervaFonts.text(13.5, .medium)).foregroundStyle(PillLook.cream).multilineTextAlignment(.center)
                Button { tray.allow() } label: {
                    Text("Allow calendar").font(ZervaFonts.text(14.5, .bold)).foregroundStyle(Butter.onCoral).frame(maxWidth: .infinity).frame(height: 42)
                        .background(PillLook.coral, in: RoundedRectangle(cornerRadius: 12, style: .continuous)).contentShape(Rectangle())
                }.buttonStyle(.plain)
            }.frame(maxHeight: .infinity)
        } else {
            HStack {
                round("chevron.left", "Earlier month") { tray.shift(-1) }
                Spacer()
                Text(tray.month.formatted(.dateTime.month(.wide).year())).font(ZervaFonts.text(15, .semibold)).foregroundStyle(PillLook.cream)
                Spacer()
                round("chevron.right", "Later month") { tray.shift(1) }
            }
            let columns = Array(repeating: GridItem(.flexible(), spacing: 2), count: 7)
            LazyVGrid(columns: columns, spacing: 2) {
                ForEach(Array(week.enumerated()), id: \.offset) { item in Text(item.element).font(ZervaFonts.text(11, .semibold)).foregroundStyle(PillLook.cream.opacity(0.55)) }
                ForEach(Array(tray.grid.enumerated()), id: \.offset) { item in
                    if let day = item.element { dayCell(day) } else { Color.clear.frame(height: 34) }
                }
            }
            Text(tray.selected.formatted(.dateTime.weekday(.wide).day().month(.wide))).font(ZervaFonts.text(13.5, .semibold)).foregroundStyle(PillLook.cream).frame(maxWidth: .infinity, alignment: .leading)
            ScrollView {
                VStack(spacing: 6) {
                    let list = tray.dayEvents(tray.selected)
                    if list.isEmpty { Text("Nothing on this day.").font(ZervaFonts.text(13)).foregroundStyle(PillLook.cream.opacity(0.65)).frame(maxWidth: .infinity, alignment: .leading) }
                    ForEach(list, id: \.eventIdentifier) { event in
                        HStack(spacing: 10) {
                            Text(event.isAllDay ? "All day" : event.startDate.formatted(date: .omitted, time: .shortened)).font(ZervaFonts.text(12, .semibold)).foregroundStyle(PillLook.coral).frame(width: 64, alignment: .leading)
                            Text(event.title ?? "Event").font(ZervaFonts.text(13.5, .medium)).foregroundStyle(PillLook.cream).lineLimit(1)
                            Spacer(minLength: 0)
                            if event.calendar?.allowsContentModifications == true {
                                Button { tray.remove(event) } label: { Image(systemName: "trash").font(.system(size: 12)).foregroundStyle(PillLook.cream.opacity(0.7)) }.buttonStyle(.plain).help("Remove this event")
                            }
                        }
                        .padding(.horizontal, 10).frame(height: 36).background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                }
            }
            .frame(maxHeight: .infinity)
            if !tray.note.isEmpty { Text(tray.note).font(ZervaFonts.text(12)).foregroundStyle(PillLook.cream.opacity(0.75)).frame(maxWidth: .infinity, alignment: .leading) }
            HStack(spacing: 8) {
                TextField("New event", text: $tray.newTitle, prompt: Text("New event on this day").foregroundColor(PillLook.cream.opacity(0.62))).textFieldStyle(.plain)
                    .font(ZervaFonts.text(13.5, .medium)).foregroundStyle(PillLook.cream).padding(.horizontal, 12).frame(height: 36)
                    .background(Color.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 10, style: .continuous)).onSubmit { tray.add() }
                DatePicker("Time", selection: $tray.newTime, displayedComponents: .hourAndMinute).labelsHidden().frame(width: 84)
            }
            Button { tray.add() } label: {
                Text("Add to calendar").font(ZervaFonts.text(14.5, .bold)).foregroundStyle(Butter.onCoral).frame(maxWidth: .infinity).frame(height: 42)
                    .background(PillLook.coral, in: RoundedRectangle(cornerRadius: 12, style: .continuous)).contentShape(Rectangle())
            }.buttonStyle(.plain)
        }
    }

    private func dayCell(_ day: Date) -> some View {
        let cal = Calendar.current
        let chosen = cal.isDate(day, inSameDayAs: tray.selected), today = cal.isDateInToday(day), busy = !tray.dayEvents(day).isEmpty
        return Button { tray.selected = day } label: {
            VStack(spacing: 2) {
                Text("\(cal.component(.day, from: day))").font(ZervaFonts.text(13, chosen || today ? .bold : .medium)).foregroundStyle(chosen ? Butter.onCoral : PillLook.cream)
                Circle().fill(busy ? (chosen ? Butter.onCoral : PillLook.coral) : Color.clear).frame(width: 4, height: 4)
            }
            .frame(maxWidth: .infinity).frame(height: 34)
            .background(chosen ? PillLook.coral : (today ? Color.white.opacity(0.12) : Color.clear), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            .contentShape(Rectangle())
        }.buttonStyle(.plain)
    }

    // MARK: Apps

    private var appsBody: some View {
        VStack(spacing: 10) {
            TextField("Search apps", text: $tray.search, prompt: Text("Search apps").foregroundColor(PillLook.cream.opacity(0.62))).textFieldStyle(.plain)
                .font(ZervaFonts.text(13.5, .medium)).foregroundStyle(PillLook.cream).padding(.horizontal, 12).frame(height: 36)
                .background(Color.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            ScrollView {
                VStack(spacing: 4) {
                    ForEach(tray.entries()) { entry in
                        Button { entry.run() } label: {
                            HStack(spacing: 10) {
                                Image(systemName: entry.symbol).font(.system(size: 13, weight: .semibold)).foregroundStyle(PillLook.cream).frame(width: 30, height: 30)
                                    .background(Color.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                                Text(entry.title).font(ZervaFonts.text(13.5, .semibold)).foregroundStyle(PillLook.cream).lineLimit(1)
                                Spacer(minLength: 4)
                                if !entry.code.isEmpty { Text(entry.code.lowercased()).font(ZervaFonts.text(10.5, .medium)).foregroundStyle(PillLook.cream.opacity(0.6)).lineLimit(1) }
                            }
                            .padding(.horizontal, 8).frame(height: 44).contentShape(Rectangle())
                        }.buttonStyle(.plain)
                    }
                }
            }
        }
        .frame(maxHeight: .infinity)
    }

    private func round(_ symbol: String, _ name: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 13, weight: .bold)).foregroundStyle(PillLook.cream).frame(width: 34, height: 34)
                .background(Color.white.opacity(0.10), in: Circle()).contentShape(Circle())
        }.buttonStyle(.plain).help(name).accessibilityLabel(name)
    }
}
