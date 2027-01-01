import Contacts
import SwiftUI
import UserNotifications

struct Birthday: Identifiable, Equatable {
    let id: String
    let name: String
    let date: Date
    let image: Data?
    var days: Int { Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: Date()), to: date).day ?? 0 }
    var when: String { days == 0 ? "Today" : days == 1 ? "Tomorrow" : date.formatted(.dateTime.day().month(.wide)) }
}

/// The next birthdays from Contacts, and a reminder on the morning of each. Contacts stay on the phone.
@MainActor final class Birthdays: ObservableObject {
    @Published private(set) var next: [Birthday] = []
    @Published private(set) var allowed = CNContactStore.authorizationStatus(for: .contacts) == .authorized

    func ask() async {
        allowed = (try? await CNContactStore().requestAccess(for: .contacts)) ?? false
        await load()
    }
    func load() async {
        guard allowed else { return }
        let found = await Task.detached(priority: .utility) { () -> [Birthday] in
            let keys = [CNContactGivenNameKey, CNContactFamilyNameKey, CNContactBirthdayKey, CNContactImageDataAvailableKey, CNContactThumbnailImageDataKey] as [CNKeyDescriptor]
            var list: [Birthday] = []
            let today = Calendar.current.startOfDay(for: Date())
            try? CNContactStore().enumerateContacts(with: CNContactFetchRequest(keysToFetch: keys)) { one, _ in
                guard let born = one.birthday, let day = born.day, let month = born.month, !one.givenName.isEmpty,
                      let date = Calendar.current.nextDate(after: today.addingTimeInterval(-1), matching: DateComponents(month: month, day: day), matchingPolicy: .nextTime) else { return }
                list.append(Birthday(id: one.identifier, name: one.givenName, date: date, image: one.thumbnailImageData))
            }
            return Array(list.sorted { $0.date < $1.date }.prefix(20))
        }.value
        next = found
        remind()
    }
    /// Only when notifications were already allowed; nothing is asked here.
    private func remind() {
        let list = next
        Task {
            let centre = UNUserNotificationCenter.current()
            guard await centre.notificationSettings().authorizationStatus == .authorized else { return }
            for one in list {
                let note = UNMutableNotificationContent()
                note.title = "It\u{2019}s \(one.name)\u{2019}s birthday"
                note.body = "Want to send a card? It takes ten seconds."
                note.sound = .default
                note.userInfo = ["card": one.name]
                var when = Calendar.current.dateComponents([.year, .month, .day], from: one.date)
                when.hour = 9
                try? await centre.add(UNNotificationRequest(identifier: "birthday-" + one.id, content: note, trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: false)))
            }
        }
    }
    /// The large photo is only read for the person whose card is made.
    nonisolated static func photo(_ id: String) async -> Data? {
        await Task.detached { try? CNContactStore().unifiedContact(withIdentifier: id, keysToFetch: [CNContactImageDataKey as CNKeyDescriptor]).imageData }.value
    }
}
