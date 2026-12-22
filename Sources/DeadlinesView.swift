import SwiftUI

struct DeadlinesView: View {
    @EnvironmentObject private var data: CostData
    @EnvironmentObject private var store: CompanyStore
    @State private var editing: SavedCompany?

    var body: some View {
        Group {
            if store.companies.isEmpty { empty } else { list }
        }
        .navigationTitle(L("tab_deadlines"))
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { editing = SavedCompany() } label: { Label(L("add_company"), systemImage: "plus") }
            }
        }
        .sheet(item: $editing) { CompanyEditor(company: $0, isNew: !store.companies.contains($0)) }
    }

    private var empty: some View {
        VStack(spacing: 14) {
            Image(systemName: "calendar.badge.clock").font(.system(size: 44)).foregroundStyle(.secondary)
            Text(L("never_miss")).font(.title3.weight(.semibold))
            Text(L("never_miss_text"))
                .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
            Button(L("add_company")) { editing = SavedCompany() }.buttonStyle(.borderedProminent).padding(.top, 4)
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(uiColor: .systemGroupedBackground))
    }

    private var list: some View {
        List {
            Section(L("next_up")) {
                ForEach(store.deadlines) { deadline in
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(deadline.title).font(.body.weight(.semibold))
                            Text(deadline.company.name).font(.footnote).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 8)
                        VStack(alignment: .trailing, spacing: 2) {
                            Text(written(deadline.date, short: true)).font(.subheadline.monospacedDigit())
                            Text(daysAway(deadline.daysLeft)).font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                    .accessibilityElement(children: .combine)
                    .swipeActions(edge: .trailing) {
                        if deadline.kind == .state { Button(L("filed_it")) { store.filed(deadline.company) }.tint(Brand.teal) }
                    }
                }
                if store.deadlines.isEmpty { Text(L("no_dates")).foregroundStyle(.secondary) }
            }
            Section(L("your_companies")) {
                ForEach(store.companies) { company in
                    NavigationLink { CompanyView(id: company.id) } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(company.name).font(.body.weight(.semibold))
                            Text(companyTitle(data.state(company.state)?.name ?? company.state, company.entity))
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
    }
}

struct Step: Identifiable {
    let id: String
    let title: String
    let text: String
    let path: String?
}

/// One saved company: what is due, and what to set up after forming it.
struct CompanyView: View {
    let id: UUID
    @EnvironmentObject private var data: CostData
    @EnvironmentObject private var store: CompanyStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var editing = false

    var body: some View {
        if let company = store.companies.first(where: { $0.id == id }) {
            content(company)
        } else {
            Color.clear.onAppear { dismiss() }
        }
    }

    private func steps(_ company: SavedCompany) -> [Step] {
        var out = [
            Step(id: "ein", title: L("step_ein"), text: L("step_ein_text"), path: "/non-us-founders/ein-without-ssn"),
            Step(id: "bank", title: L("step_bank"), text: L("step_bank_text"), path: "/non-us-founders/business-bank-account"),
            Step(id: "address", title: L("step_address"), text: L("step_address_text"), path: "/non-us-founders/us-business-address"),
        ]
        if company.entity == .llc, company.foreignOwned {
            out.append(Step(id: "5472", title: L("step_5472"), text: L("step_5472_text"), path: "/non-us-founders/form-5472"))
        }
        return out
    }

    private func content(_ company: SavedCompany) -> some View {
        List {
            if let state = data.state(company.state) {
                Section(L("state_filing")) {
                    if let due = company.stateDue {
                        HStack { Text(L("next_due")); Spacer(); Text(written(due)).foregroundStyle(.secondary) }
                        Button(L("filed_it")) { store.filed(company) }
                    }
                    Text(state.costs(company.entity).due).font(.subheadline).foregroundStyle(.secondary)
                    HStack { Text(L("cost_each_year")); Spacer(); Text(usd(state.costs(company.entity).yearly)).foregroundStyle(.secondary).monospacedDigit() }
                }
            }
            Section(L("after_you_form")) {
                ForEach(steps(company)) { step in
                    HStack(alignment: .top, spacing: 12) {
                        Button {
                            var next = company
                            if next.done.contains(step.id) { next.done.remove(step.id) } else { next.done.insert(step.id) }
                            store.save(next)
                        } label: {
                            Image(systemName: company.done.contains(step.id) ? "checkmark.circle.fill" : "circle").font(.title3)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(L("mark_done")): \(step.title)")
                        .accessibilityAddTraits(company.done.contains(step.id) ? .isSelected : [])
                        VStack(alignment: .leading, spacing: 4) {
                            Text(step.title).font(.body.weight(.semibold))
                            Text(step.text).font(.subheadline).foregroundStyle(.secondary)
                            if let path = step.path {
                                Button(L("how_to")) { openURL(Brand.page(path, from: "step-\(step.id)")) }
                                    .font(.subheadline.weight(.medium)).buttonStyle(.borderless)
                            }
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
            Section { Button(L("remove_company"), role: .destructive) { store.remove(company) } }
        }
        .navigationTitle(company.name)
        .toolbar { ToolbarItem(placement: .primaryAction) { Button(L("edit")) { editing = true } } }
        .sheet(isPresented: $editing) { CompanyEditor(company: company, isNew: false) }
    }
}

struct CompanyEditor: View {
    @EnvironmentObject private var data: CostData
    @EnvironmentObject private var store: CompanyStore
    @Environment(\.dismiss) private var dismiss
    @State var company: SavedCompany
    let isNew: Bool

    private var costs: StateCosts? { data.state(company.state)?.costs(company.entity) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(L("company_name"), text: $company.name)
                        .keyboardType(.asciiCapable)
                        .textInputAutocapitalization(.words)
                    Picker(L("state"), selection: $company.state) {
                        ForEach(data.states) { Text($0.name).tag($0.code) }
                    }
                    Picker(L("llc"), selection: $company.entity) { ForEach(Entity.allCases) { Text($0.short).tag($0) } }.pickerStyle(.segmented)
                    DatePicker(L("formed_on"), selection: $company.formed, displayedComponents: .date)
                    if company.entity == .llc {
                        Toggle(L("foreign_owned"), isOn: $company.foreignOwned)
                    }
                }
                Section {
                    Toggle(L("track_state"), isOn: Binding(
                        get: { company.stateDue != nil },
                        set: { company.stateDue = $0 ? (costs.flatMap { Day.suggested($0, formed: company.formed) } ?? Day.anniversaryMonth(of: company.formed)) : nil }
                    ))
                    if company.stateDue != nil {
                        DatePicker(L("next_due"), selection: Binding(get: { company.stateDue ?? Date() }, set: { company.stateDue = $0 }), displayedComponents: .date)
                        Toggle(L("every_two_years"), isOn: $company.everyTwoYears)
                    }
                } header: {
                    Text(L("state_filing"))
                } footer: {
                    if let costs {
                        if costs.recurring, costs.dueRule == nil {
                            Text(L("rule_unknown", costs.due))
                        } else {
                            Text(L(costs.recurring ? "rule_check" : "rule_none", costs.due))
                        }
                    }
                }
                Section {
                    Toggle(L("remind_me"), isOn: $company.remind)
                } footer: {
                    Text(L("remind_foot"))
                }
            }
            .navigationTitle(L(isNew ? "add_company" : "edit"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(L("cancel")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(L("save")) {
                        if company.name.trimmingCharacters(in: .whitespaces).isEmpty { company.name = L("my_company") }
                        store.save(company)
                        dismiss()
                    }
                }
            }
            .onAppear { if isNew { suggest() } }
            .onChange(of: company.state) { _ in suggest() }
            .onChange(of: company.entity) { _ in suggest() }
            .onChange(of: company.formed) { _ in suggest() }
        }
    }

    private func suggest() {
        guard let costs else { return }
        company.stateDue = Day.suggested(costs, formed: company.formed)
        company.everyTwoYears = costs.everyTwoYears
    }
}
