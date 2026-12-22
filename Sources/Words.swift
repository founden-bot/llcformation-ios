import Foundation

/// The app's words in the phone's language: Resources/<language>.lproj, written by make_strings.py from the words the Android app uses too.
func L(_ key: String, _ values: String...) -> String {
    var words = Bundle.main.localizedString(forKey: key, value: nil, table: nil)
    for (i, value) in values.enumerated() { words = words.replacingOccurrences(of: "%\(i + 1)$s", with: value) }
    // In Arabic and Urdu a text that begins with Latin letters ("LLC", a state, our own name) would run left to right: an invisible mark opens it.
    return Words.rightToLeft && words.first?.isASCII == true && words.first?.isLetter == true ? "\u{200F}" + words : words
}

enum Words {
    static let language = Bundle.main.preferredLocalizations.first ?? "en"
    static let gregorian = Calendar(identifier: .gregorian)
    static let rightToLeft = Locale.Language(identifier: language).characterDirection == .rightToLeft

    /// Dates are written the way the phone does when the app speaks its language, and always in the digits the figures use.
    static let locale: Locale = {
        let own = Locale.current
        let same = own.language.languageCode == Locale(identifier: language).language.languageCode
        let id = same ? own.identifier : language
        return Locale(identifier: id + (id.contains("@") ? ";" : "@") + "numbers=latn")
    }()
}

/// "LLC in Wyoming".
func companyTitle(_ state: String, _ entity: Entity) -> String { L(entity == .llc ? "title_llc" : "title_corp", state) }

/// A day in the reader's language, on the calendar US filings use.
func written(_ date: Date, short: Bool = false, zone: TimeZone = .current) -> String {
    let writer = DateFormatter()
    writer.locale = Words.locale
    writer.calendar = Words.gregorian
    writer.timeZone = zone
    writer.dateStyle = short ? .medium : .long
    writer.timeStyle = .none
    return writer.string(from: date)
}

/// "in 12 days", "tomorrow", "5 days ago".
func daysAway(_ days: Int) -> String {
    let words = RelativeDateTimeFormatter()
    words.locale = Words.locale
    words.dateTimeStyle = .named
    return words.localizedString(from: DateComponents(day: days))
}

extension FeeLine {
    /// The state records' ordinary labels, which the app's own words already say.
    private var plain: Bool { key == "formation" || label == "Annual report" || label == "Report every two years" }
    var title: String {
        switch key {
        case "before": return L("line_before")
        case "formation": return L("line_formation")
        case "initial": return L("line_initial")
        case "report": return L(label == "Report every two years" ? "line_report_two" : "line_report")
        case "tax": return L("line_tax")
        default: return label
        }
    }
    var remarks: String? {
        let words = [plain ? nil : label, excluded ? L("not_in_totals_note") : nil, note].compactMap { $0 }
        return words.isEmpty ? nil : words.joined(separator: "\n")
    }
}

extension BillLine {
    func title(_ offer: ServiceOffer) -> String {
        switch key ?? "" {
        case "state": return L(label == "Initial filing after formation" ? "line_initial" : "bill_state")
        case "state-payment": return L("bill_state_payment")
        case "state-yearly": return L("bill_state_yearly")
        case "plan": return offer.plan.map { L("bill_plan", $0) } ?? label
        case "agent": return L("bill_agent")
        case "ein": return L("bill_ein")
        default: return label
        }
    }
    /// The feed's own notes in the reader's language; one written for a single service stays as the site says it.
    var remark: String? {
        switch note {
        case nil, "Included": return nil
        case "Included, without an SSN": return L("note_ein_included")
        case "Free from the IRS by fax or mail with Form SS-4": return L("note_ein_fax")
        case "Free from the IRS online": return L("note_ein_online")
        case "Billed every year": return L("note_yearly")
        case "Price not stated": return L("note_no_price")
        case "Formation filing included in the plan": return L("note_filing_in_plan")
        default: return note
        }
    }
}
