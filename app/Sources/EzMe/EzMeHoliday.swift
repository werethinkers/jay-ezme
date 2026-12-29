// EzMeHoliday.swift
// The day a holiday falls on, for the calendar card. Only days that are certain are worked out here.
import Foundation

enum KDHoliday {
    /// Days that move with the moon or differ from country to country. The card then greets, and does not say that today is the day.
    static let moves: Set<String> = ["mother", "father", "hanukkah", "eid", "lunar", "diwali", "holi", "rakhi", "ganesh", "navratri", "durga", "dussehra", "sankranti", "pongal", "onam", "baisakhi", "janmashtami"]

    /// The next one, or the one just gone for a card that is a few days late.
    static func date(_ occasion: String, today: Date = Date()) -> Date? {
        let calendar = Calendar(identifier: .gregorian), year = calendar.component(.year, from: today)
        guard let floor = calendar.date(byAdding: .day, value: -10, to: today) else { return nil }
        return [year - 1, year, year + 1].compactMap { day(occasion, in: $0, calendar) }.first { $0 >= floor }
    }

    private static func day(_ occasion: String, in year: Int, _ calendar: Calendar) -> Date? {
        func on(_ month: Int, _ day: Int) -> Date? { calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12)) }
        switch occasion {
        case "newyear": return on(1, 1)
        case "valentine": return on(2, 14)
        case "halloween": return on(10, 31)
        case "christmas": return on(12, 25)
        case "thanksgiving": return calendar.date(from: DateComponents(year: year, month: 11, hour: 12, weekday: 5, weekdayOrdinal: 4))
        case "easter":
            let a = year % 19, b = year / 100, c = year % 100
            let h = (19 * a + b - b / 4 - (b - (b + 8) / 25 + 1) / 3 + 15) % 30
            let l = (32 + 2 * (b % 4) + 2 * (c / 4) - h - c % 4) % 7
            let m = (a + 11 * h + 22 * l) / 451, sum = h + l - 7 * m + 114
            return on(sum / 31, sum % 31 + 1)
        default: return nil
        }
    }
}
