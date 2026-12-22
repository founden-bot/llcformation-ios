import Foundation

/// Every state's costs and each state's services. The app carries a full copy, so it opens and works offline, and reads the
/// current figures from llcformation.cc whenever there is a connection.
@MainActor
final class CostData: ObservableObject {
    @Published private(set) var overview: Overview
    @Published private(set) var services: [String: StateServices] = [:]
    private var refreshed: Set<String> = []
    private var bundled: [String: StateServices]?

    init() {
        overview = CostData.bundle("states", as: Overview.self) ?? Overview(version: 1, readOn: "", agentUsd: nil, states: [])
    }

    var states: [USState] { overview.states }
    func state(_ code: String) -> USState? { overview.states.first { $0.code == code } }

    func refreshStates() async {
        guard !refreshed.contains("*") else { return }
        if let fresh: Overview = await CostData.fetch(nil), fresh.version == overview.version, fresh.states.count >= 51 {
            overview = fresh
            refreshed.insert("*")
        }
    }

    func loadServices(_ code: String) async {
        if services[code] == nil {
            if bundled == nil {
                bundled = await Task.detached(priority: .userInitiated) { CostData.bundle("services", as: [String: StateServices].self) ?? [:] }.value
            }
            services[code] = bundled?[code]
        }
        guard !refreshed.contains(code) else { return }
        if let fresh: StateServices = await CostData.fetch(code), !fresh.llc.abroad.isEmpty {
            services[code] = fresh
            refreshed.insert(code)
        }
    }

    nonisolated private static func bundle<T: Decodable>(_ name: String, as type: T.Type) -> T? {
        guard let url = Bundle.main.url(forResource: name, withExtension: "json"), let raw = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(type, from: raw)
    }

    nonisolated private static func fetch<T: Decodable>(_ state: String?) async -> T? {
        var parts = URLComponents(string: "https://llcformation.cc/api/v1/formation-costs")!
        if let state { parts.queryItems = [URLQueryItem(name: "state", value: state)] }
        var request = URLRequest(url: parts.url!, timeoutInterval: 20)
        request.setValue("LLCformation-iOS/1.1 (cc.llcformation.app)", forHTTPHeaderField: "User-Agent")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        guard let (raw, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return try? JSONDecoder().decode(T.self, from: raw)
    }
}
