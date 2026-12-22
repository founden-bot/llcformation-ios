import Foundation

enum Entity: String, Codable, CaseIterable, Identifiable {
    case llc, corp
    var id: String { rawValue }
    var short: String { L(self == .llc ? "llc" : "corp") }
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
    /// How its yearly filing day is counted ("06-01", "04-01/odd", "first", "last", "before", "date", "90days"); nil when the state's words do not settle it.
    let dueRule: String?
    let recurring: Bool
    let everyTwoYears: Bool
    let lines: [FeeLine]
    /// The official websites its fees were read on, and the last day they were.
    let sources: [String]?
    let readOn: String?
    var sourceLine: String? {
        guard let sources, !sources.isEmpty, let readOn else { return nil }
        return L("source_line", sources.joined(separator: ", "), longDate(readOn))
    }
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
    /// Whether an answer from the site carries everything this version shows; an older one leaves the app's own copy in place.
    var usable: Bool { states.count >= 51 && states.allSatisfy { $0.llc.sources?.isEmpty == false && $0.corp.sources?.isEmpty == false } }
}

struct BillLine: Codable, Hashable {
    let key: String?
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
    var usable: Bool {
        [llc.ssn, llc.abroad, corp.ssn, corp.abroad].allSatisfy { list in
            !list.isEmpty && list.allSatisfy { offer in !offer.lines.isEmpty && offer.lines.allSatisfy { $0.key?.isEmpty == false } }
        }
    }
}

/// US dollars, with cents only when there are any.
func usd(_ value: Double?) -> String {
    guard let value else { return L("not_confirmed") }
    let whole = value.rounded() == value
    return value.formatted(.currency(code: "USD").locale(Locale(identifier: "en_US")).precision(.fractionLength(whole ? 0 : 2)))
}

func longDate(_ iso: String) -> String {
    let reader = DateFormatter()
    reader.locale = Locale(identifier: "en_US_POSIX")
    reader.timeZone = TimeZone(identifier: "UTC")
    reader.dateFormat = "yyyy-MM-dd"
    guard let date = reader.date(from: iso) else { return iso }
    return written(date, zone: TimeZone(identifier: "UTC") ?? .current)
}
