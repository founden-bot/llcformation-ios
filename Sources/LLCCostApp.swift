import SwiftUI

@main
struct LLCCostApp: App {
    @StateObject private var data = CostData()
    @StateObject private var companies = CompanyStore()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(data)
                .environmentObject(companies)
                .tint(Brand.teal)
                .environment(\.locale, Words.locale)
                .environment(\.calendar, Words.gregorian)
        }
    }
}

enum AppTab: Hashable { case cost, compare, deadlines, about }

struct RootView: View {
    @State private var tab: AppTab = Launch.tab

    var body: some View {
        TabView(selection: $tab) {
            NavigationStack { CostView(start: Launch.choice, detail: Launch.openService, remembers: true) }
                .tabItem { Label(L("tab_cost"), systemImage: "dollarsign.circle") }
                .tag(AppTab.cost)
            NavigationStack { CompareView() }
                .tabItem { Label(L("tab_compare"), systemImage: "list.number") }
                .tag(AppTab.compare)
            NavigationStack { DeadlinesView() }
                .tabItem { Label(L("tab_deadlines"), systemImage: "calendar") }
                .tag(AppTab.deadlines)
            NavigationStack { AboutView() }
                .tabItem { Label(L("tab_about"), systemImage: "info.circle") }
                .tag(AppTab.about)
        }
        .task { if Launch.tab != .cost { await Launch.ready() } }
    }
}

enum Brand {
    /// The brand teal (#0E7490), used for buttons and the selected tab only; every word stays in the system's own ink.
    static let teal = Color(red: 0x0E / 255, green: 0x74 / 255, blue: 0x90 / 255)
    static let site = URL(string: "https://llcformation.cc")!

    /// An address on llcformation.cc, marked as opened from this app.
    static func page(_ path: String, from place: String) -> URL {
        var parts = URLComponents(string: "https://llcformation.cc" + path) ?? URLComponents(url: site, resolvingAgainstBaseURL: false)!
        parts.queryItems = (parts.queryItems ?? []) + [
            URLQueryItem(name: "utm_source", value: "ios_app"),
            URLQueryItem(name: "utm_medium", value: "app"),
            URLQueryItem(name: "utm_campaign", value: place),
        ]
        return parts.url ?? site
    }
}

/// Launch arguments used to take the App Store screenshots: -state WY -corp -ssn -tab compare -services -service -demoCompany -shoot
enum Launch {
    static let args = ProcessInfo.processInfo.arguments
    private static func value(_ flag: String) -> String? {
        guard let i = args.firstIndex(of: flag), i + 1 < args.count else { return nil }
        return args[i + 1]
    }
    static var tab: AppTab {
        switch value("-tab") {
        case "compare": return .compare
        case "deadlines": return .deadlines
        case "about": return .about
        default: return .cost
        }
    }
    static var choice: Choice {
        if value("-state") == nil, let last = Choice.last { return last }
        return Choice(state: value("-state") ?? "WY", entity: args.contains("-corp") ? .corp : .llc, hasSSN: args.contains("-ssn"))
    }
    static var showServices: Bool { args.contains("-services") }
    static var openService: Bool { args.contains("-service") }
    static var demoCompany: Bool { args.contains("-demoCompany") }

    /// Tells the script that photographs the app that the screen it asked for is drawn: a test machine can take six seconds or sixty.
    static func ready() async {
        guard args.contains("-shoot") else { return }
        try? await Task.sleep(nanoseconds: 2_000_000_000)
        guard let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { return }
        try? Data().write(to: folder.appendingPathComponent("ready"))
    }
}
