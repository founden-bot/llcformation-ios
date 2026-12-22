import SwiftUI

struct AboutView: View {
    @EnvironmentObject private var data: CostData

    var body: some View {
        List {
            Section {
                Text("What a US LLC or corporation really costs, state by state: forming it, its yearly report and tax, a registered agent, and what each formation service would charge for the same company.")
            }
            Section("Where the figures come from") {
                Text("Each state fee is read on the state's own pages and each service's price on the service's own page. A fee that is not confirmed says so and is left out of the totals.")
                if !data.overview.readOn.isEmpty {
                    HStack { Text("State fees last read"); Spacer(); Text(longDate(data.overview.readOn)).foregroundStyle(.secondary) }
                }
                Link("How we compare", destination: Brand.page("/methodology", from: "about"))
            }
            Section("Good to know") {
                Text("LLCformation.cc is an independent comparison. It is not a government agency, a law firm, an accountant or a registered agent, and nothing here is legal or tax advice.")
            }
            Section("Privacy") {
                Text("No account, no ads and no tracking. The companies and dates you save stay on this iPhone.")
                Link("Privacy policy", destination: URL(string: "https://llcformation.cc/legal/privacy")!)
            }
            Section {
                Link("Questions? Write to us", destination: Brand.page("/contact", from: "about"))
                Link("llcformation.cc", destination: Brand.page("/", from: "about"))
            }
        }
        .navigationTitle("About")
    }
}
