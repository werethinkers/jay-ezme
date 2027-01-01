# KeyDo for iPhone

An iPhone app plus a KeyDo keyboard. The keyboard types like a normal keyboard, suggests your shortcuts as you type, and has a Features panel for sending text to other apps, dictating, and more. The project is described by `project.yml` and generated with [XcodeGen](https://github.com/yonaskolb/XcodeGen), so there is no hand-edited `.xcodeproj`.

## Open it on a Mac

```
brew install xcodegen
cd ios
xcodegen generate
open KeyDo.xcodeproj
```

In Xcode, pick your team under Signing & Capabilities for both targets (`KeyDo` and `KeyDoKeyboard`). Both need the App Group `group.com.ezme.keydo` (create it in your Apple developer account if it does not exist). Run on a phone: keyboards do not work properly in the simulator for Full Access and app switching.

Then on the phone: Settings, General, Keyboard, Keyboards, Add New Keyboard, KeyDo, and turn on Allow Full Access.

## How features work

A feature is one small struct (see `Shared/Features.swift`) that says what it is, what it needs, and what it does:

```swift
struct InsertDateFeature: KeyDoFeature {
    let id = "type.date"
    let title = "Today"
    let symbol = "calendar"
    let category = FeatureCategory.type
    let requirements: Set<Requirement> = []
    func perform(host: KeyboardHost) { host.insert("...") }
}
```

To add a feature: write the struct, then add it to `FeatureRegistry.all` in `Shared/Feature.swift`. That is the only wiring.

**Features that cannot work are ignored.** Each feature lists its `requirements` (Full Access, some text, clipboard text, a particular app installed). The keyboard only shows features whose requirements are all met right now, and the Features tab in the app lets the person switch any feature off. A new requirement is one more case in `Requirement` and `FeatureEnvironment`.

## What is in it now

| Feature | Needs |
|---|---|
| Shortcuts: type a few letters, tap the suggestion above the keys, or use the Shortcuts tab | nothing |
| The app: talk or type (cards, certificates, replies, reminders, sums, your shortcuts, questions), birthdays from Contacts, the main plan, Siri phrases | Microphone, Contacts and notifications only when used |
| Reply (opens the app on the reply page) | nothing |
| Dictate (opens the app, which listens; text is inserted when you switch back) | Full Access |
| Paste | Full Access, text on the clipboard |
| Today's date | nothing |
| Copy | Full Access, some text |
| Send selected or typed text to WhatsApp, Telegram, Messages, Mail | Full Access, text, the app installed |
| Open the KeyDo app | nothing |

## Releasing to TestFlight (separate from the Mac release)

The iPhone build has its own workflow, **Release KeyDo for iPhone (TestFlight)** (`.github/workflows/release-ios.yml`). It never waits for, or blocks, the Mac release: different workflow, different queue, different feed file (`update/ios-latest.json`). So there are always two builds: the Mac zip (`update/latest.json`) and the iPhone build in TestFlight. Like the Mac release it only runs when started by hand (Actions, Run workflow).

One-time setup (needs the paid Apple Developer account):

1. **App Store Connect > Apps > New App**: bundle ID `com.ezme.keydo.ios`, name KeyDo. (The keyboard, `com.ezme.keydo.ios.keyboard`, is part of the same app.) Create the App Group `group.com.ezme.keydo` under Certificates, Identifiers & Profiles if it does not exist.
2. **App Store Connect > Users and Access > Integrations > App Store Connect API**: create a key with the **App Manager** (or Admin) role. Download the `.p8` once. Note the **Key ID** and the **Issuer ID**.
3. In the GitHub repo, **Settings > Secrets and variables > Actions**, add secrets: `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_KEY_P8` (the text of the .p8 file, or its base64), `APPLE_TEAM_ID` (your 10-character team ID, in the Apple Developer account under Membership).
4. Optional: a repository **variable** `TESTFLIGHT_URL` with the public TestFlight link, so it is recorded in `update/ios-latest.json` for the website.
5. Add yourself under App Store Connect > TestFlight > Internal Testing, install the TestFlight app on the phone, and run the workflow.

Signing is Apple's cloud signing through the API key, so no certificate or profile files are stored in GitHub. Build numbers count up by themselves (the workflow run number plus 100); change `MARKETING_VERSION` in `project.yml` for a new version. Apple needs a few minutes to process an upload before it shows in TestFlight. The first upload can be refused if the app has no 1024 pixel icon or a required privacy answer is missing: the workflow prints Apple's message.

## Things to know

- **Not compiled by hand.** The workflow `Build KeyDo for iPhone (compile check)` builds for the simulator on every push that touches `ios/`. Nothing here has been run on a phone yet.
- **Opening other apps from a keyboard** is not an official API. It uses the responder chain (`KeyboardViewController.open`). If iOS refuses, the text is copied so it can be pasted in the app. Test on a real phone before relying on it, and expect App Review to look at it.
- **Dictation** cannot use the microphone inside the keyboard (iOS does not allow it), so the person is taken to the app and returns by tapping the app name at the top left of the screen.
- **Installed apps** are detected by the app each time it opens and handed to the keyboard. Open the KeyDo app once after installing WhatsApp or Telegram.
- **Shortcut import** reads a JSON list with `key`, `name`, `text`, `group` (the Mac app's field names). A Mac export button does not exist yet.
- The keyboard uses a fixed light cream look, with charcoal text, as the brand rules require (`brand/BRAND.md`).

## Ideas for the next features

Greeting cards (HBD and HWA, drawn locally as on the Mac), Wish Studio shortcuts with images, AI rewrite and reply, clipboard history, translate, saved prompts for AI sites, contact and CRM lookup, share to Slack and LinkedIn, and cloud sync of shortcuts with the same KeyDo account as the Mac app.
