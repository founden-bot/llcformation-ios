import Foundation
import UserNotifications

/// A company the reader formed, kept on this device only.
struct SavedCompany: Codable, Identifiable, Equatable {
    var id = UUID()
    var name = ""
    var state = "WY"
    var entity: Entity = .llc
    var formed = Date()
    /// When its next state filing is due (nil: the state asks for none, or the reader turned it off).
    var stateDue: Date?
    var everyTwoYears = false
    var foreignOwned = true
    var remind = true
    var done: Set<String> = []
}

struct Deadline: Identifiable {
    enum Kind { case state, form5472 }
    let company: SavedCompany
    let kind: Kind
    let date: Date
    var id: String { "\(company.id)-\(kind == .state ? "state" : "5472")" }
    var title: String { kind == .state ? "State filing" : "Form 5472 with pro forma 1120" }
    var daysLeft: Int { Day.calendar.dateComponents([.day], from: Day.calendar.startOfDay(for: Date()), to: Day.calendar.startOfDay(for: date)).day ?? 0 }
}

enum Day {
    static var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = .current
        return c
    }

    /// The first day of the kind asked for that is still ahead, looking from the year after the company was formed.
    private static func next(after formed: Date, _ day: (Int) -> Date?) -> Date? {
        let start = calendar.component(.year, from: formed) + 1
        return (start...(start + 80)).lazy.compactMap(day).first { $0 >= calendar.startOfDay(for: Date()) }
    }

    /// "06-01", with "/odd", "/even" or "/match" (like the year it was formed) for a filing due every second year.
    static func next(_ rule: String, after formed: Date) -> Date? {
        let parts = rule.split(separator: "/")
        let monthDay = (parts.first ?? "").split(separator: "-").compactMap { Int($0) }
        guard monthDay.count == 2 else { return nil }
        let formedYear = calendar.component(.year, from: formed)
        return next(after: formed) { year in
            switch parts.count > 1 ? parts[1] : "" {
            case "odd": guard year % 2 == 1 else { return nil }
            case "even": guard year % 2 == 0 else { return nil }
            case "match": guard year % 2 == formedYear % 2 else { return nil }
            default: break
            }
            return calendar.date(from: DateComponents(year: year, month: monthDay[0], day: monthDay[1]))
        }
    }

    /// The first day of the month the company was formed in, next time it comes round: the earliest day such a filing can be due.
    static func anniversaryMonth(of formed: Date) -> Date {
        let month = calendar.component(.month, from: formed)
        return next(after: formed) { calendar.date(from: DateComponents(year: $0, month: month, day: 1)) } ?? formed
    }

    /// The filing after one that was made. One due in the first weeks after formation (California's, within 90 days) is followed by filings
    /// in the anniversary month, so the next is counted from formation: 90 days late otherwise.
    static func following(_ due: Date, formed: Date, years: Int) -> Date? {
        let first = calendar.date(byAdding: .day, value: 92, to: formed) ?? formed
        guard due <= first else { return calendar.date(byAdding: .year, value: years, to: due) }
        let parts = calendar.dateComponents([.year, .month], from: formed)
        return calendar.date(from: DateComponents(year: (parts.year ?? 0) + years, month: parts.month, day: 1))
    }

    /// The next state filing day by the state's own rule, shown beside its words for the reader to check; nil when they do not settle it.
    static func suggested(_ costs: StateCosts, formed: Date) -> Date? {
        guard costs.recurring, let rule = costs.dueRule else { return nil }
        let month = calendar.component(.month, from: formed), day = calendar.component(.day, from: formed)
        func inMonth(_ make: @escaping (Date) -> Date?) -> Date? {
            next(after: formed) { calendar.date(from: DateComponents(year: $0, month: month, day: 1)).flatMap(make) }
        }
        switch rule {
        case "first": return anniversaryMonth(of: formed)
        case "before": return inMonth { calendar.date(byAdding: .day, value: -1, to: $0) }
        case "last": return inMonth { calendar.date(byAdding: DateComponents(month: 1, day: -1), to: $0) }
        case "date": return inMonth { first in
            let days = calendar.range(of: .day, in: .month, for: first)?.count ?? 28
            return calendar.date(byAdding: .day, value: min(day, days) - 1, to: first)
        }
        case "90days":
            let due = calendar.date(byAdding: .day, value: 90, to: calendar.startOfDay(for: formed))
            return due.flatMap { $0 >= calendar.startOfDay(for: Date()) ? $0 : nil }
        default: return next(rule, after: formed)
        }
    }
}

@MainActor
final class CompanyStore: ObservableObject {
    @Published private(set) var companies: [SavedCompany] = []
    private let key = "companies.v1"

    init() {
        if Launch.demoCompany {
            let formed = Day.calendar.date(from: DateComponents(year: 2026, month: 9, day: 14)) ?? Date()
            companies = [
                SavedCompany(name: "Harbor & Pine LLC", state: "WY", formed: formed, stateDue: Day.calendar.date(from: DateComponents(year: 2027, month: 9, day: 1)), done: ["ein"]),
                SavedCompany(name: "Northlight Studio LLC", state: "DE", formed: formed, stateDue: Day.next("06-01", after: formed), foreignOwned: false),
            ]
        } else if let raw = UserDefaults.standard.data(forKey: key), let saved = try? JSONDecoder().decode([SavedCompany].self, from: raw) {
            companies = saved
        }
    }

    var deadlines: [Deadline] {
        companies.flatMap { company -> [Deadline] in
            var out: [Deadline] = []
            if let due = company.stateDue { out.append(Deadline(company: company, kind: .state, date: due)) }
            if company.foreignOwned, company.entity == .llc, let day = Day.next("04-15", after: company.formed) {
                out.append(Deadline(company: company, kind: .form5472, date: day))
            }
            return out
        }
        .sorted { $0.date < $1.date }
    }

    func save(_ company: SavedCompany) {
        if let i = companies.firstIndex(where: { $0.id == company.id }) { companies[i] = company } else { companies.append(company) }
        changed()
    }

    func remove(_ company: SavedCompany) {
        companies.removeAll { $0.id == company.id }
        changed()
    }

    /// The state filing was made: its next one is one year on, or two where the state asks every second year.
    func filed(_ company: SavedCompany) {
        guard let due = company.stateDue else { return }
        var next = company
        next.stateDue = Day.following(due, formed: company.formed, years: company.everyTwoYears ? 2 : 1)
        save(next)
    }

    private func changed() {
        guard !Launch.demoCompany else { return }
        if let raw = try? JSONEncoder().encode(companies) { UserDefaults.standard.set(raw, forKey: key) }
        let planned = deadlines.filter { $0.company.remind }
        Task { await CompanyStore.schedule(planned) }
    }

    /// Reminders a month before, a week before and on the day, at nine in the morning. iOS keeps at most 64 of them, the nearest first.
    private static func schedule(_ deadlines: [Deadline]) async {
        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()
        guard !deadlines.isEmpty, (try? await center.requestAuthorization(options: [.alert, .sound])) == true else { return }
        var planned: [(Date, UNNotificationRequest)] = []
        for deadline in deadlines {
            for (days, words) in [(30, "due in 30 days"), (7, "due in a week"), (0, "due today")] {
                guard let day = Day.calendar.date(byAdding: .day, value: -days, to: deadline.date),
                      let at = Day.calendar.date(bySettingHour: 9, minute: 0, second: 0, of: day), at > Date() else { continue }
                let content = UNMutableNotificationContent()
                content.title = "\(deadline.title) \(words)"
                content.body = deadline.company.name
                content.sound = .default
                let when = Day.calendar.dateComponents([.year, .month, .day, .hour, .minute], from: at)
                planned.append((at, UNNotificationRequest(identifier: "\(deadline.id)-\(days)", content: content,
                                                          trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: false))))
            }
        }
        for (_, request) in planned.sorted(by: { $0.0 < $1.0 }).prefix(60) { try? await center.add(request) }
    }
}
