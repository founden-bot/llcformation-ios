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

    /// The state's one due day ("06-01") in the first year after the company was formed that is still ahead.
    static func next(_ monthDay: String, after formed: Date) -> Date? {
        let parts = monthDay.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 2 else { return nil }
        var year = calendar.component(.year, from: formed) + 1
        while year < 2100 {
            if let date = calendar.date(from: DateComponents(year: year, month: parts[0], day: parts[1])),
               date >= calendar.startOfDay(for: Date()) { return date }
            year += 1
        }
        return nil
    }

    static func nextAnniversary(of formed: Date) -> Date {
        var years = 1
        while years < 200, let date = calendar.date(byAdding: .year, value: years, to: formed) {
            if date >= calendar.startOfDay(for: Date()) { return date }
            years += 1
        }
        return formed
    }

    /// A first guess for the next state filing, shown in a date field beside the state's own words for the reader to correct.
    static func suggested(_ costs: StateCosts, formed: Date) -> Date? {
        guard costs.hasYearlyFiling else { return nil }
        if let day = costs.dueDay { return next(day, after: formed) }
        if costs.due.contains("within 90 days"), let first = calendar.date(byAdding: .day, value: 90, to: formed), first >= Date() { return first }
        return nextAnniversary(of: formed)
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
        next.stateDue = Day.calendar.date(byAdding: .year, value: company.everyTwoYears ? 2 : 1, to: due)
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
