import SwiftUI

struct DeadlinesView: View {
    @EnvironmentObject private var data: CostData
    @EnvironmentObject private var store: CompanyStore
    @State private var editing: SavedCompany?

    var body: some View {
        Group {
            if store.companies.isEmpty { empty } else { list }
        }
        .navigationTitle("Deadlines")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { editing = SavedCompany() } label: { Label("Add a company", systemImage: "plus") }
            }
        }
        .sheet(item: $editing) { CompanyEditor(company: $0, isNew: !store.companies.contains($0)) }
    }

    private var empty: some View {
        VStack(spacing: 14) {
            Image(systemName: "calendar.badge.clock").font(.system(size: 44)).foregroundStyle(.secondary)
            Text("Never miss a filing").font(.title3.weight(.semibold))
            Text("Add your company and get a reminder a month before, a week before and on the day its state filing and Form 5472 are due.")
                .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
            Button("Add a company") { editing = SavedCompany() }.buttonStyle(.borderedProminent).padding(.top, 4)
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(uiColor: .systemGroupedBackground))
    }

    private var list: some View {
        List {
            Section("Next up") {
                ForEach(store.deadlines) { deadline in
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(deadline.title).font(.body.weight(.semibold))
                            Text(deadline.company.name).font(.footnote).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 8)
                        VStack(alignment: .trailing, spacing: 2) {
                            Text(deadline.date.formatted(.dateTime.day().month(.abbreviated).year())).font(.subheadline.monospacedDigit())
                            Text(left(deadline.daysLeft)).font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                    .accessibilityElement(children: .combine)
                    .swipeActions(edge: .trailing) {
                        if deadline.kind == .state { Button("Filed") { store.filed(deadline.company) }.tint(Brand.teal) }
                    }
                }
                if store.deadlines.isEmpty { Text("No filing dates set.").foregroundStyle(.secondary) }
            }
            Section("Your companies") {
                ForEach(store.companies) { company in
                    NavigationLink { CompanyView(id: company.id) } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(company.name).font(.body.weight(.semibold))
                            Text("\(data.state(company.state)?.name ?? company.state) \(company.entity == .llc ? "LLC" : "C corp")")
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
    }

    private func left(_ days: Int) -> String {
        switch days {
        case ..<0: return "was due \(-days) days ago"
        case 0: return "today"
        case 1: return "tomorrow"
        default: return "in \(days) days"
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
            Step(id: "ein", title: "Get its EIN, the US tax ID", text: "Free from the IRS with Form SS-4. Without a US Social Security number you apply by phone, fax or mail.", path: "/non-us-founders/ein-without-ssn"),
            Step(id: "bank", title: "Open a business account", text: "You need the EIN and the state's formation papers first.", path: "/non-us-founders/business-bank-account"),
            Step(id: "address", title: "Set up a US address", text: "A registered agent receives legal papers. Ordinary mail needs a mailing address of its own.", path: "/non-us-founders/us-business-address"),
        ]
        if company.entity == .llc, company.foreignOwned {
            out.append(Step(id: "5472", title: "Keep records for Form 5472", text: "An LLC wholly owned by one foreign person generally files it for a year with payments between the owner and the LLC, the formation costs included.", path: "/non-us-founders/form-5472"))
        }
        return out
    }

    private func content(_ company: SavedCompany) -> some View {
        List {
            if let state = data.state(company.state) {
                Section("State filing") {
                    if let due = company.stateDue {
                        HStack { Text("Next due"); Spacer(); Text(due.formatted(date: .long, time: .omitted)).foregroundStyle(.secondary) }
                        Button("I filed it") { store.filed(company) }
                    }
                    Text(state.costs(company.entity).due).font(.subheadline).foregroundStyle(.secondary)
                    HStack { Text("Cost each year"); Spacer(); Text(usd(state.costs(company.entity).yearly)).foregroundStyle(.secondary).monospacedDigit() }
                }
            }
            Section("After you form it") {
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
                        .accessibilityLabel(company.done.contains(step.id) ? "Done: \(step.title)" : "Mark done: \(step.title)")
                        VStack(alignment: .leading, spacing: 4) {
                            Text(step.title).font(.body.weight(.semibold))
                            Text(step.text).font(.subheadline).foregroundStyle(.secondary)
                            if let path = step.path {
                                Button("How to do it") { openURL(Brand.page(path, from: "step-\(step.id)")) }
                                    .font(.subheadline.weight(.medium)).buttonStyle(.borderless)
                            }
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
            Section { Button("Remove this company", role: .destructive) { store.remove(company) } }
        }
        .navigationTitle(company.name)
        .toolbar { ToolbarItem(placement: .primaryAction) { Button("Edit") { editing = true } } }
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
                    TextField("Company name", text: $company.name)
                    Picker("State", selection: $company.state) {
                        ForEach(data.states) { Text($0.name).tag($0.code) }
                    }
                    Picker("Type", selection: $company.entity) { ForEach(Entity.allCases) { Text($0.short).tag($0) } }
                    DatePicker("Formed on", selection: $company.formed, displayedComponents: .date)
                    if company.entity == .llc {
                        Toggle("One owner, from outside the US", isOn: $company.foreignOwned)
                    }
                }
                Section {
                    Toggle("Track its state filing", isOn: Binding(
                        get: { company.stateDue != nil },
                        set: { company.stateDue = $0 ? (costs.flatMap { Day.suggested($0, formed: company.formed) } ?? Day.anniversaryMonth(of: company.formed)) : nil }
                    ))
                    if company.stateDue != nil {
                        DatePicker("Next due", selection: Binding(get: { company.stateDue ?? Date() }, set: { company.stateDue = $0 }), displayedComponents: .date)
                        Toggle("Due every two years", isOn: $company.everyTwoYears)
                    }
                } header: {
                    Text("State filing")
                } footer: {
                    if let costs {
                        if costs.recurring, costs.dueRule == nil {
                            Text("\(costs.due). Its day is not confirmed here: check it with the state, then turn this on and set the date.")
                        } else {
                            Text(costs.recurring ? "The rule: \(costs.due). Check the date against it." : "\(costs.due).")
                        }
                    }
                }
                Section {
                    Toggle("Remind me", isOn: $company.remind)
                } footer: {
                    Text("A month before, a week before and on the day. A company with one foreign owner also gets April 15, when Form 5472 is due for a calendar year (the next business day when that is a weekend or holiday).")
                }
            }
            .navigationTitle(isNew ? "Add a company" : "Edit")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        if company.name.trimmingCharacters(in: .whitespaces).isEmpty { company.name = "My \(company.entity == .llc ? "LLC" : "corporation")" }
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
