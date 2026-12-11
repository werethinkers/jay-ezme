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
| Dictate (opens the app, which listens; text is inserted when you switch back) | Full Access |
| Paste | Full Access, text on the clipboard |
| Today's date | nothing |
| Copy | Full Access, some text |
| Send selected or typed text to WhatsApp, Telegram, Messages, Mail | Full Access, text, the app installed |
| Open the KeyDo app | nothing |

## Things to know

- **Not compiled by hand.** The workflow `Build KeyDo for iPhone (compile check)` builds for the simulator on every push that touches `ios/`. Nothing here has been run on a phone yet.
- **Opening other apps from a keyboard** is not an official API. It uses the responder chain (`KeyboardViewController.open`). If iOS refuses, the text is copied so it can be pasted in the app. Test on a real phone before relying on it, and expect App Review to look at it.
- **Dictation** cannot use the microphone inside the keyboard (iOS does not allow it), so the person is taken to the app and returns by tapping the app name at the top left of the screen.
- **Installed apps** are detected by the app each time it opens and handed to the keyboard. Open the KeyDo app once after installing WhatsApp or Telegram.
- **Shortcut import** reads a JSON list with `key`, `name`, `text`, `group` (the Mac app's field names). A Mac export button does not exist yet.
- The keyboard uses a fixed light cream look, with charcoal text, as the brand rules require (`brand/BRAND.md`).

## Ideas for the next features

Greeting cards (HBD and HWA, drawn locally as on the Mac), Wish Studio shortcuts with images, AI rewrite and reply, clipboard history, translate, saved prompts for AI sites, contact and CRM lookup, share to Slack and LinkedIn, and cloud sync of shortcuts with the same KeyDo account as the Mac app.
