import SwiftUI

enum StateOrder: String, CaseIterable, Identifiable {
    case yearOne = "First year", yearly = "Each year", five = "Five years"
    var id: String { rawValue }
    func figure(_ costs: StateCosts) -> Double? {
        switch self {
        case .yearOne: return costs.yearOne
        case .yearly: return costs.yearly
        case .five: return costs.fiveYears
        }
    }
}

/// Every state in order of what it charges. A state with a fee that is not confirmed is listed apart and never ranked.
struct CompareView: View {
    @EnvironmentObject private var data: CostData
    @State private var entity: Entity = .llc
    @State private var order: StateOrder = .yearOne
    @State private var search = ""

    private var found: [USState] {
        let words = search.trimmingCharacters(in: .whitespaces).lowercased()
        return words.isEmpty ? data.states : data.states.filter { $0.name.lowercased().contains(words) || $0.code.lowercased() == words }
    }
    private func ranks() -> [String: Int] {
        let all = data.states.filter { $0.costs(entity).complete }.compactMap { order.figure($0.costs(entity)) }
        var out: [String: Int] = [:]
        for state in data.states where state.costs(entity).complete {
            if let own = order.figure(state.costs(entity)) { out[state.code] = 1 + all.filter { $0 < own }.count }
        }
        return out
    }

    var body: some View {
        let rank = ranks()
        let ranked = found.filter { rank[$0.code] != nil }
            .sorted { (order.figure($0.costs(entity))!, $0.name) < (order.figure($1.costs(entity))!, $1.name) }
        let open = found.filter { rank[$0.code] == nil }
        List {
            Section {
                Picker("Company", selection: $entity) { ForEach(Entity.allCases) { Text($0.short).tag($0) } }.pickerStyle(.segmented)
                Picker("Order", selection: $order) { ForEach(StateOrder.allCases) { Text($0.rawValue).tag($0) } }.pickerStyle(.segmented)
            } footer: {
                Text("What each state itself charges: forming the company, its report and any tax owed whatever you earn.")
            }
            Section("Lowest first") {
                ForEach(ranked) { row($0, rank: rank[$0.code]) }
            }
            if !open.isEmpty {
                Section {
                    ForEach(open) { row($0, rank: nil) }
                } header: {
                    Text("Not ranked")
                } footer: {
                    Text("These states have a cost that is not confirmed here or is set by a newspaper, so their figure is lower than what you would pay.")
                }
            }
        }
        .searchable(text: $search, prompt: "Find a state")
        .navigationTitle("Every state")
        .navigationDestination(for: USState.self) { state in
            CostView(start: Choice(state: state.code, entity: entity, hasSSN: false))
        }
        .task { await data.refreshStates() }
    }

    private func row(_ state: USState, rank: Int?) -> some View {
        NavigationLink(value: state) {
            HStack(spacing: 12) {
                Text(rank.map(String.init) ?? "–").font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                    .frame(width: 28, alignment: .leading)
                Text(state.name)
                Spacer()
                Text(usd(order.figure(state.costs(entity)))).font(.body.weight(.semibold).monospacedDigit())
            }
        }
    }
}
