import Foundation

enum Entity: String, Codable, CaseIterable, Identifiable {
    case llc, corp
    var id: String { rawValue }
    var short: String { self == .llc ? "LLC" : "C corporation" }
}

struct Choice: Codable, Equatable {
    var state: String
    var entity: Entity
    var hasSSN: Bool

    /// The company the reader last priced, so the app opens on it again.
    static var last: Choice? {
        get { UserDefaults.standard.data(forKey: "choice.v1").flatMap { try? JSONDecoder().decode(Choice.self, from: $0) } }
        set { UserDefaults.standard.set(newValue.flatMap { try? JSONEncoder().encode($0) }, forKey: "choice.v1") }
    }
}

struct FeeLine: Codable, Hashable {
    let key: String
    let label: String
    let usd: Double?
    let perYear: Double?
    let excluded: Bool
    let note: String?
}

struct StateCosts: Codable, Hashable {
    let complete: Bool
    let publication: Bool
    let filing: Double?
    let yearly: Double?
    let yearOne: Double?
    let fiveYears: Double?
    let due: String
    let dueDay: String?
    let lines: [FeeLine]

    /// Whether the state asks for a report only every second year.
    var everyTwoYears: Bool { lines.contains { $0.key == "report" && $0.label.contains("two years") } }
    /// Whether anything falls due with the state each year at all.
    var hasYearlyFiling: Bool { dueDay != nil || lines.contains { $0.key == "report" || $0.key == "tax" } || !due.lowercased().hasPrefix("no ") }
}

struct USState: Codable, Hashable, Identifiable {
    let code: String
    let name: String
    let slug: String
    let llc: StateCosts
    let corp: StateCosts
    var id: String { code }
    func costs(_ entity: Entity) -> StateCosts { entity == .llc ? llc : corp }
}

struct Overview: Codable {
    let version: Int
    let readOn: String
    let agentUsd: Double?
    let states: [USState]
}

struct BillLine: Codable, Hashable {
    let label: String
    let usd: Double?
    let note: String?
    var included: Bool { usd == 0 && (note ?? "").hasPrefix("Included") }
}

struct ServiceOffer: Codable, Hashable, Identifiable {
    let slug: String
    let name: String
    let logo: Bool
    let plan: String?
    let yearOne: Double?
    let yearly: Double?
    let start: Bool
    let path: String
    let lines: [BillLine]
    let gaps: [String]
    var id: String { slug }
    var logoURL: URL? { logo ? URL(string: "https://llcformation.cc/brand/providers/\(slug).png") : nil }
}

struct Board: Codable {
    let ssn: [ServiceOffer]
    let abroad: [ServiceOffer]
}

struct StateServices: Codable {
    let code: String
    let llc: Board
    let corp: Board
    func offers(_ choice: Choice) -> [ServiceOffer] {
        let board = choice.entity == .llc ? llc : corp
        return choice.hasSSN ? board.ssn : board.abroad
    }
}

/// US dollars, with cents only when there are any.
func usd(_ value: Double?) -> String {
    guard let value else { return "Not confirmed" }
    let whole = value.rounded() == value
    return value.formatted(.currency(code: "USD").locale(Locale(identifier: "en_US")).precision(.fractionLength(whole ? 0 : 2)))
}

func longDate(_ iso: String) -> String {
    let reader = DateFormatter()
    reader.locale = Locale(identifier: "en_US_POSIX")
    reader.timeZone = TimeZone(identifier: "UTC")
    reader.dateFormat = "yyyy-MM-dd"
    guard let date = reader.date(from: iso) else { return iso }
    let writer = DateFormatter()
    writer.locale = Locale(identifier: "en_US")
    writer.timeZone = TimeZone(identifier: "UTC")
    writer.dateStyle = .long
    return writer.string(from: date)
}
