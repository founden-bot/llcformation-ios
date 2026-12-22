import StoreKit
import SwiftUI

enum OfferOrder: String, CaseIterable, Identifiable {
    case best = "Best options", yearOne = "First year", yearly = "After"
    var id: String { rawValue }
}

struct CostView: View {
    @EnvironmentObject private var data: CostData
    @State private var choice: Choice
    @State private var order: OfferOrder = .best
    @State private var picking = false
    @State private var opened: ServiceOffer?
    @AppStorage("billsRead") private var billsRead = 0
    @Environment(\.requestReview) private var requestReview
    private let openFirst: Bool
    private let remembers: Bool

    init(start: Choice, detail: Bool = false, remembers: Bool = false) {
        _choice = State(initialValue: start)
        openFirst = detail
        self.remembers = remembers
    }

    private var offers: [ServiceOffer] {
        let list = data.services[choice.state]?.offers(choice) ?? []
        func by(_ figure: (ServiceOffer) -> Double?) -> [ServiceOffer] {
            list.filter { figure($0) != nil }.sorted { (figure($0)!, $0.name) < (figure($1)!, $1.name) } + list.filter { figure($0) == nil }
        }
        switch order {
        case .best: return list
        case .yearOne: return by(\.yearOne)
        case .yearly: return by(\.yearly)
        }
    }

    var body: some View {
        ScrollViewReader { proxy in
            List {
                chooser
                if let state = data.state(choice.state) {
                    StateCostSections(state: state, entity: choice.entity, agentUsd: data.overview.agentUsd)
                    servicesSection(state)
                }
            }
            .task {
                guard Launch.showServices else { return }
                try? await Task.sleep(nanoseconds: 2_500_000_000)
                proxy.scrollTo("services", anchor: .top)
            }
        }
        .navigationTitle(data.state(choice.state).map { "\($0.name) \(choice.entity == .llc ? "LLC" : "C corp")" } ?? "Cost")
        .task { await data.refreshStates() }
        .task(id: choice.state) {
            await data.loadServices(choice.state)
            if openFirst, opened == nil { opened = offers.first }
        }
        .sheet(isPresented: $picking) { StatePicker(selected: $choice.state) }
        .sheet(item: $opened, onDismiss: billClosed) { offer in
            ServiceDetail(offer: offer, company: companyName)
        }
        .onChange(of: choice) { if remembers { Choice.last = $0 } }
    }

    /// Someone who compared three services has seen what the app does: the one moment it asks for a rating.
    private func billClosed() {
        billsRead += 1
        guard billsRead == 3 else { return }
        Task { @MainActor in
            await Task.yield()
            requestReview()
        }
    }

    private var companyName: String {
        "\(data.state(choice.state)?.name ?? "") \(choice.entity == .llc ? "LLC" : "C corp")"
    }

    private var chooser: some View {
        Section {
            Button { picking = true } label: {
                HStack {
                    Text("State")
                    Spacer()
                    Text(data.state(choice.state)?.name ?? choice.state).foregroundStyle(.secondary)
                    Image(systemName: "chevron.up.chevron.down").font(.footnote).foregroundStyle(.secondary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Choose another state")
            Picker("Company", selection: $choice.entity) {
                ForEach(Entity.allCases) { Text($0.short).tag($0) }
            }
            .pickerStyle(.segmented)
            Toggle("I have a US Social Security number", isOn: $choice.hasSSN)
        }
    }

    private func servicesSection(_ state: USState) -> some View {
        Section {
            Picker("Order", selection: $order) {
                ForEach(OfferOrder.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .id("services")
            if offers.isEmpty {
                HStack { Spacer(); ProgressView(); Spacer() }
            }
            ForEach(offers) { offer in
                Button { opened = offer } label: { OfferRow(offer: offer) }
                    .buttonStyle(.plain)
            }
        } header: {
            Text("Services that form it for you")
        } footer: {
            Text("Each total is the state's fees plus the service's plan, a registered agent and the EIN. \(Brand.partnerLine) Best options lists first what you can start from here.")
        }
    }
}

/// What the state itself charges: the two totals, each line, and when the yearly filing is due.
struct StateCostSections: View {
    let state: USState
    let entity: Entity
    let agentUsd: Double?
    private var costs: StateCosts { state.costs(entity) }

    var body: some View {
        Section {
            HStack(alignment: .top, spacing: 16) {
                figure("First year", costs.yearOne)
                figure("Each year after", costs.yearly)
                figure("Five years", costs.fiveYears)
            }
            .padding(.vertical, 4)
            ForEach(costs.lines, id: \.self) { line in
                VStack(alignment: .leading, spacing: 3) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(line.label).font(.subheadline)
                        Spacer(minLength: 12)
                        Text(usd(line.usd)).font(.subheadline.monospacedDigit())
                    }
                    if let note = line.excluded ? (line.note ?? "Not in the totals") : line.note {
                        Text(note).font(.footnote).foregroundStyle(.secondary)
                    }
                }
            }
            if let agentUsd {
                HStack(alignment: .firstTextBaseline) {
                    Text("Registered agent, if you need one").font(.subheadline)
                    Spacer(minLength: 12)
                    Text("from \(usd(agentUsd)) a year").font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                }
            }
        } header: {
            Text("What the state charges")
        } footer: {
            Text(footnote)
        }
        Section("When it is due") {
            Text(costs.due).font(.subheadline)
        }
    }

    private var footnote: String {
        var words = "Read on the state's own pages. A report every two years counts at half in each year."
        if costs.publication { words += " The state also requires a newspaper notice, whose price the newspaper sets, so it is not in these totals." }
        else if !costs.complete { words += " A fee here is not confirmed yet, so the total leaves it out." }
        return words
    }

    private func figure(_ label: String, _ value: Double?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.caption).foregroundStyle(.secondary)
            Text(value == nil ? "n/a" : usd(value))
                .font(.title2.weight(.semibold).monospacedDigit())
                .lineLimit(1).minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

struct OfferRow: View {
    let offer: ServiceOffer

    var body: some View {
        HStack(spacing: 12) {
            ServiceLogo(offer: offer, size: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text(offer.name).font(.body.weight(.semibold))
                if let plan = offer.plan { Text(plan).font(.footnote).foregroundStyle(.secondary).lineLimit(1) }
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 2) {
                Text(offer.yearOne == nil ? "See bill" : usd(offer.yearOne)).font(.body.weight(.semibold).monospacedDigit())
                if let yearly = offer.yearly {
                    Text("then \(usd(yearly))/yr").font(.footnote.monospacedDigit()).foregroundStyle(.secondary)
                }
            }
            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}

struct ServiceLogo: View {
    let offer: ServiceOffer
    let size: CGFloat

    var body: some View {
        AsyncImage(url: offer.logoURL) { phase in
            if let image = phase.image {
                image.resizable().scaledToFit().padding(size * 0.08)
            } else {
                Text(offer.name.split(separator: " ").prefix(2).compactMap(\.first).map(String.init).joined().uppercased())
                    .font(.system(size: size * 0.34, weight: .semibold)).foregroundStyle(.secondary)
            }
        }
        .frame(width: size, height: size)
        .background(Color.white)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: size * 0.22, style: .continuous).strokeBorder(Color.primary.opacity(0.12)))
        .accessibilityHidden(true)
    }
}

/// One service's whole first-year bill for the chosen company.
struct ServiceDetail: View {
    let offer: ServiceOffer
    let company: String
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack(spacing: 14) {
                        ServiceLogo(offer: offer, size: 56)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(offer.name).font(.title3.weight(.semibold))
                            Text("\(offer.plan.map { "\($0), " } ?? "")\(company)").font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 4)
                }
                Section("First-year bill") {
                    ForEach(offer.lines, id: \.self) { line in
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(alignment: .firstTextBaseline) {
                                Text(line.label).font(.subheadline)
                                Spacer(minLength: 12)
                                Text(line.included ? "Included" : usd(line.usd)).font(.subheadline.monospacedDigit())
                            }
                            if let note = line.note, note != "Included" {
                                Text(note).font(.footnote).foregroundStyle(.secondary)
                            }
                        }
                    }
                    HStack(alignment: .firstTextBaseline) {
                        Text("First year").font(.headline)
                        Spacer()
                        Text(usd(offer.yearOne)).font(.headline.monospacedDigit())
                    }
                    HStack(alignment: .firstTextBaseline) {
                        Text("Each year after").font(.headline)
                        Spacer()
                        Text(usd(offer.yearly)).font(.headline.monospacedDigit())
                    }
                }
                if !offer.gaps.isEmpty {
                    Section("Not in the totals") {
                        ForEach(offer.gaps, id: \.self) { Text($0).font(.subheadline) }
                    }
                }
            }
            .safeAreaInset(edge: .bottom) {
                Button {
                    openURL(Brand.page(offer.path, from: offer.start ? "start" : "bill"))
                } label: {
                    Text(offer.start ? "Start with \(offer.name)" : "See its plans and prices")
                        .font(.headline).lineLimit(1).minimumScaleFactor(0.7)
                        .frame(maxWidth: .infinity).padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
                .padding(.horizontal, 20).padding(.vertical, 12)
                .background(.bar)
            }
            .navigationTitle("The full bill")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}

struct StatePicker: View {
    @EnvironmentObject private var data: CostData
    @Environment(\.dismiss) private var dismiss
    @Binding var selected: String
    @State private var search = ""

    private var found: [USState] {
        let words = search.trimmingCharacters(in: .whitespaces).lowercased()
        return words.isEmpty ? data.states : data.states.filter { $0.name.lowercased().contains(words) || $0.code.lowercased() == words }
    }

    var body: some View {
        NavigationStack {
            List(found) { state in
                Button {
                    selected = state.code
                    dismiss()
                } label: {
                    HStack {
                        Text(state.name)
                        Spacer()
                        if state.code == selected { Image(systemName: "checkmark") }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "Find a state")
            .navigationTitle("Choose a state")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
    }
}
