import SwiftUI

struct AboutView: View {
    @EnvironmentObject private var data: CostData

    var body: some View {
        List {
            Section {
                Text(L("about_text"))
            }
            Section(L("where_from")) {
                Text(L("where_from_text"))
                if !data.overview.readOn.isEmpty {
                    HStack { Text(L("last_read")); Spacer(); Text(longDate(data.overview.readOn)).foregroundStyle(.secondary) }
                }
                NavigationLink(L("official_sources")) { SourcesView() }
                Link(L("how_we_compare"), destination: Brand.page("/methodology", from: "about"))
            }
            Section(L("good_to_know")) {
                Text(L("disclaimer"))
            }
            Section(L("privacy")) {
                Text(L("privacy_text"))
                Link(L("privacy_policy"), destination: URL(string: "https://llcformation.cc/legal/privacy")!)
            }
            Section {
                Link(L("contact"), destination: Brand.page("/contact", from: "about"))
                Link("llcformation.cc", destination: Brand.page("/", from: "about"))
            }
        }
        .navigationTitle(L("tab_about"))
    }
}

/// The official website each state's fees were read on, with the day.
struct SourcesView: View {
    @EnvironmentObject private var data: CostData

    var body: some View {
        List(data.states) { state in
            VStack(alignment: .leading, spacing: 3) {
                Text(state.name).font(.body.weight(.semibold))
                if let line = state.llc.sourceLine { Text(line).font(.footnote).foregroundStyle(.secondary) }
            }
        }
        .navigationTitle(L("official_sources"))
        .navigationBarTitleDisplayMode(.inline)
    }
}
