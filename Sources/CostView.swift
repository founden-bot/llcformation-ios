import StoreKit
import SwiftUI

enum OfferOrder: String, CaseIterable, Identifiable {
    case best = "order_best", yearOne = "order_first", yearly = "order_after"
    var id: String { rawValue }
    var title: String { L(rawValue) }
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
                while data.services[choice.state] == nil { try? await Task.sleep(nanoseconds: 300_000_000) }
                for _ in 0..<2 {
                    try? await Task.sleep(nanoseconds: 2_000_000_000)
                    proxy.scrollTo("services", anchor: .top)
                }
                await Launch.ready()
            }
        }
        .navigationTitle(data.state(choice.state).map { companyTitle($0.name, choice.entity) } ?? L("tab_cost"))
        .task { await data.refreshStates() }
        .task(id: choice.state) {
            await data.loadServices(choice.state)
            if openFirst, opened == nil { opened = offers.first }
            if Launch.tab == .cost, !Launch.showServices { await Launch.ready() }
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
        companyTitle(data.state(choice.state)?.name ?? "", choice.entity)
    }

    private var chooser: some View {
        Section {
            Button { picking = true } label: {
                HStack {
                    Text(L("state"))
                    Spacer()
                    Text(data.state(choice.state)?.name ?? choice.state).foregroundStyle(.secondary)
                    Image(systemName: "chevron.up.chevron.down").font(.footnote).foregroundStyle(.secondary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(L("choose_state"))
            Picker(L("company_name"), selection: $choice.entity) {
                ForEach(Entity.allCases) { Text($0.short).tag($0) }
            }
            .pickerStyle(.segmented)
            Toggle(L("have_ssn"), isOn: $choice.hasSSN)
        }
    }

    private func servicesSection(_ state: USState) -> some View {
        Section {
            Picker(L("services_title"), selection: $order) {
                ForEach(OfferOrder.allCases) { Text($0.title).tag($0) }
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
            Text(L("services_title"))
        } footer: {
            Text(L("services_foot") + "\n" + L("partner_line"))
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
            HStack(alignment: .bottom, spacing: 16) {
                figure(L("first_year"), costs.yearOne)
                figure(L("each_year_after"), costs.yearly)
                figure(L("five_years"), costs.fiveYears)
            }
            .padding(.vertical, 4)
            ForEach(costs.lines, id: \.self) { line in
                VStack(alignment: .leading, spacing: 3) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(line.title).font(.subheadline)
                        Spacer(minLength: 12)
                        Text(usd(line.usd)).font(.subheadline.monospacedDigit())
                    }
                    if let note = line.remarks {
                        Text(note).font(.footnote).foregroundStyle(.secondary)
                    }
                }
            }
            if let agentUsd {
                HStack(alignment: .firstTextBaseline) {
                    Text(L("agent_if_needed")).font(.subheadline)
                    Spacer(minLength: 12)
                    Text(L("from_a_year", usd(agentUsd))).font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                }
            }
        } header: {
            Text(L("state_charges"))
        } footer: {
            if !footnote.isEmpty { Text(footnote) }
        }
        Section {
            Text(costs.due).font(.subheadline)
        } header: {
            Text(L("when_due"))
        } footer: {
            if !Words.language.hasPrefix("en") { Text(L("state_words_english")) }
        }
    }

    private var footnote: String {
        var words: [String] = []
        if costs.everyTwoYears { words.append(L("foot_state")) }
        if costs.publication { words.append(L("foot_newspaper")) } else if !costs.complete { words.append(L("foot_incomplete")) }
        if let source = costs.sourceLine { words.append(source) }
        return words.joined(separator: "\n")
    }

    private func figure(_ label: String, _ value: Double?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.caption).foregroundStyle(.secondary)
            Text(value == nil ? "–" : usd(value))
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
            // The name shares its line with the short figure only, so a long "then $159 a year" never squeezes it.
            VStack(spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(offer.name).font(.body.weight(.semibold)).frame(maxWidth: .infinity, alignment: .leading)
                    Text(offer.yearOne == nil ? L("see_bill") : usd(offer.yearOne)).font(.body.weight(.semibold).monospacedDigit())
                }
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(offer.plan ?? "").font(.footnote).foregroundStyle(.secondary).lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
                    if let yearly = offer.yearly {
                        Text(L("then_yearly", usd(yearly))).font(.footnote.monospacedDigit()).foregroundStyle(.secondary).layoutPriority(1)
                    }
                }
            }
            Image(systemName: "chevron.forward").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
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
                            Text([company, offer.plan].compactMap { $0 }.joined(separator: ", ")).font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 4)
                }
                Section(L("first_year_bill")) {
                    ForEach(offer.lines, id: \.self) { line in
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(alignment: .firstTextBaseline) {
                                Text(line.title(offer)).font(.subheadline)
                                Spacer(minLength: 12)
                                Text(line.included ? L("included") : usd(line.usd)).font(.subheadline.monospacedDigit())
                            }
                            if let note = line.remark {
                                Text(note).font(.footnote).foregroundStyle(.secondary)
                            }
                        }
                    }
                    HStack(alignment: .firstTextBaseline) {
                        Text(L("first_year")).font(.headline)
                        Spacer()
                        Text(offer.yearOne == nil ? L("no_total") : usd(offer.yearOne)).font(.headline.monospacedDigit())
                    }
                    HStack(alignment: .firstTextBaseline) {
                        Text(L("each_year_after")).font(.headline)
                        Spacer()
                        Text(offer.yearly == nil ? L("no_total") : usd(offer.yearly)).font(.headline.monospacedDigit())
                    }
                }
                if !offer.gaps.isEmpty {
                    Section(L("not_in_totals")) {
                        ForEach(offer.gaps, id: \.self) { Text($0).font(.subheadline) }
                    }
                }
            }
            .safeAreaInset(edge: .bottom) {
                Button {
                    openURL(Brand.page(offer.path, from: offer.start ? "start" : "bill"))
                } label: {
                    Text(offer.start ? L("start_with", offer.name) : L("see_plans"))
                        .font(.headline).lineLimit(1).minimumScaleFactor(0.7)
                        .frame(maxWidth: .infinity).padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
                .padding(.horizontal, 20).padding(.vertical, 12)
                .background(.bar)
            }
            .navigationTitle(L("full_bill"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(L("ok")) { dismiss() } } }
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
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: L("find_state"))
            .keyboardType(.asciiCapable)
            .navigationTitle(L("choose_state"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(L("cancel")) { dismiss() } } }
        }
    }
}
