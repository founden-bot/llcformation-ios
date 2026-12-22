# LLC Formation Cost by State (iPhone)

The iPhone app of [LLCformation.cc](https://llcformation.cc): what a US LLC or corporation costs to form and to keep, in every state and DC.

- **Cost**: the state's filing fee, yearly report and tax for the company you choose, and each formation service's whole bill for it.
- **Compare**: every state, lowest first, by the first year, each year after or five years. A state with a fee that is not confirmed is never ranked.
- **Deadlines**: your companies' state filings and Form 5472, with reminders. Saved on the phone only.

Native SwiftUI, iOS 16 and later, no third-party code, no accounts, no tracking. In 20 languages: the words are `store/words/<lang>.json`, and `make_strings.py` writes the app's strings from them.

## Data

The app carries a copy of the site's figures (`Resources/Data`) and refreshes from the public feed:

- `https://llcformation.cc/api/v1/formation-costs` (every state)
- `https://llcformation.cc/api/v1/formation-costs?state=WY` (one state's services)

Each state fee is read on the state's own pages and each service's price on the service's own page. LLCformation.cc is not a government agency, a law firm, an accountant or a registered agent.

## Build

`brew install xcodegen && swift scripts/make-icon.swift Resources/Assets.xcassets/AppIcon.appiconset/AppIcon.png && xcodegen generate`, then open `LLCCost.xcodeproj`. Every push builds an unsigned `.ipa` and the App Store screenshots on GitHub Actions.

## Release

The next version waits on its own branch until Apple has put the one before it on sale (App Store Connect opens no new version while one is in review).

1. Merge the branch into `main`. The push builds the app and its pictures (`build`) and walks through every tab in German, Arabic, Japanese and Urdu (`check`). When GitHub has no free Apple silicon Mac, start either workflow by hand with `runner: macos-15-intel`.
2. From the release `build-<n>`: upload `LLCCost.ipa` to App Store Connect, and unpack every `store-<lang>.zip` into one folder.
3. `python3 store/asc.py version 1.1`, then `update <folder>` (words, update notes and pictures of every language), `build <n>` once Apple has processed the upload, and `submit`.
