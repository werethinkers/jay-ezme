# KeyDo, new interface (branch `arinjay-new-ui`)

Made from `arinjay-dev`. Nothing here releases to real users: `main`, the production database, the signing certificate and
the release workflows are untouched. Read `DEV-BRANCH.md` for the rules and `app/RELEASE_NOTES.md` for every change.

## Build and open (Apple silicon Mac, macOS 14 or later, Xcode command line tools)

    ./app/build.sh && open app/build/KeyDoDev.app

Press **Turn on** on the Today page and allow Accessibility. Without it KeyDo cannot type in other apps.
Quit the real KeyDo first, or both answer the backslash key.

## Where the new things are (`app/Sources/EzMe/`)

| File | What it holds |
|---|---|
| `EzMeNewLook.swift` | Dock, Today, the list of all tools |
| `EzMeToolsPage.swift`, `EzMePages.swift` | Tools, Shortcuts, Settings, Clipboard |
| `EzMeMini.swift`, `EzMePill.swift` | The small list at the cursor, the island |
| `EzMeTalk.swift`, `EzMeSpeech.swift` | Listening, spoken commands, "5 PM, no, make it 4 PM" |
| `EzMeCards.swift`, `EzMeCardTray.swift` | Cards, and changing them over any app |
| `EzMeMade.swift` | Posters and invoices |
| `Resources/Cards/` | The drawing code for cards, posters and invoices (JavaScript, no network) |
| `EzMeShots.swift`, `app/tests/mac-page-shots.sh` | Draws every page and checks the spoken commands |

## Not finished

- Pasting into WhatsApp and speaking into the microphone have not been tried by hand yet.
- The app still shows the old yearly price. Payments are not set up.
- For sale it needs a Developer ID certificate and notarization.
