# LLC Formation Cost by State (iPhone)

The iPhone app of [LLCformation.cc](https://llcformation.cc): what a US LLC or corporation costs to form and to keep, in every state and DC.

- **Cost**: the state's filing fee, yearly report and tax for the company you choose, and each formation service's whole bill for it.
- **Compare**: every state, lowest first, by the first year, each year after or five years. A state with a fee that is not confirmed is never ranked.
- **Deadlines**: your companies' state filings and Form 5472, with reminders. Saved on the phone only.

Native SwiftUI, iOS 16 and later, no third-party code, no accounts, no tracking.

## Data

The app carries a copy of the site's figures (`Resources/Data`) and refreshes from the public feed:

- `https://llcformation.cc/api/v1/formation-costs` (every state)
- `https://llcformation.cc/api/v1/formation-costs?state=WY` (one state's services)

Each state fee is read on the state's own pages and each service's price on the service's own page. LLCformation.cc is not a government agency, a law firm, an accountant or a registered agent.

## Build

`brew install xcodegen && swift scripts/make-icon.swift Resources/Assets.xcassets/AppIcon.appiconset/AppIcon.png && xcodegen generate`, then open `LLCCost.xcodeproj`. Every push builds an unsigned `.ipa` and the App Store screenshots on GitHub Actions.
