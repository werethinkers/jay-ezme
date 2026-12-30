# KeyDo brand guidelines

KeyDo was called EzMe until 2026-11-12. These rules cover the name, logo, icon and colours. They are taken from the logo files supplied by Vijay Jain (`keydo-logo.png`, `keydo-icon.png`). The logo was replaced on 2026-11-14: the "do" in the word is coral, the rest charcoal.

## Trial look on `arinjay-new-ui` (28 December 2026)

This branch tries a new look inside the Mac app. It replaces "Look since 5.20" below for this branch only; the brand files in this folder, the website and the iPhone app are unchanged. The new mark has not had a trademark check.

| Token | Light | Dark | Use |
|---|---|---|---|
| `cocoa` | #1D2022 charcoal | #EDEFF1 | text and icons |
| `butter` | #E9EDEF mist | #17191D | the window |
| `cream` | #F6F8F9 | #1D2024 | bars, sheets, side lists |
| `surface` | #FFFFFF | #23272C | cards, the popup |
| `field` / `fieldLine` | #FFFFFF / #BFC6CB | #1A1D21 / #434A52 | what you type in (`.kdField`, `.kdTextBox`) |
| `tile` | #E9EDEF | #2E3339 | quiet tiles on a card |
| `honey` | #D5DADE | #363B42 | thin lines |
| `inkMuted` | #4A5157 slate | #AAB1B8 | second line of text |
| `coral` | #FC774D | #FF835C | the one main button, always with `onCoral` charcoal text |
| `burnt` | #BC3F17 | #FFB79E | small accents in text and icons |
| `chosen` / `chosenInk` | #1D2022 / white | #454C55 / white | the chosen tab, row or item |
| `deep` | #1D2022 | #0E1012 | the dock and dark panels, with white text |

Every token is made with `Butter.pair(light, dark)` and is resolved when it is drawn, so a colour can never be left behind when the look changes. Do not force a page to `.light`, and do not write `Butter.isDark ? a : b` for a colour: add a pair. Tools have one quiet colour for each job (`KDJobColor`).

Font: Instrument Sans (SIL Open Font License, `Resources/Fonts/InstrumentSans-OFL.txt`) through `ZervaFonts` and `KeyDoType`. Corners: 10 to 12 for buttons and tiles, 14 for rows, 18 for panels and the popup. The popup opens with no animation; everything else moves in about 0.15 seconds. The mark is drawn by `KDMark` in `EzMeNewLook.swift`.

## Name

- Write it **KeyDo**: capital K, capital D, one word. The logo itself uses lowercase "keydo"; that is a drawing, not the spelling for text.
- Tagline: **Type less. Say less. Do more.** Always three short sentences with full stops.
- Never write "EzMe" in anything a person reads. Technical names keep EzMe so installed copies keep updating: the bundle id `com.ezme.mac`, the `EzMe.app` file, the `EzMe-*.zip` release files, workflow names, the Lovable project and the ezme.ezyourlife.com address.

## Colours

| Role | Name | Hex |
|---|---|---|
| Text, outlines, dark surfaces | Charcoal | `#1D2022` |
| Backgrounds, light surfaces | Cream | `#F8EFE1` |
| Accent, arrow, buttons, highlights | Coral | `#FC774D` |

- Coral is a graphic and button colour. Put charcoal text on coral. Do not put coral text on cream or white for small text; use the darker coral `#BC3F17` there (the website does this for links and eyebrows) because `#FC774D` is too pale to read.
- The app's own warm palette (`Butter` in `EzMeButter.swift`) was kept for its screens. New brand surfaces (logo tiles, the app icon, the website) use the three colours above.

## Look since 5.20 (colours, fonts, illustrations)

Inspired by the warm cream and deep green look of modern Mac app sites. Light look tokens live in `Butter` (`EzMeButter.swift`, `EzMeStandardHeader.swift`); the dark Zerva look is unchanged.

| Token | Colour | Use |
|---|---|---|
| `cream` | #FFFAF1 | page background |
| `butter` | #F4ECDB | soft panels |
| `cocoa` | #1B3A35 | text and ink (11.9:1 on cream) |
| `inkMuted` | #4A5E58 | quiet text (6.7:1 on cream) |
| `coralInk` | #2A5E4F forest green | solid buttons (white text, 7.5:1), links, accent icons |
| `coral` | #EE8A4B orange | fills such as icon tiles and highlights; charcoal text on it (4.9:1) |
| `burnt` | #B5532A | second line of a headline, small accents (4.8:1 on cream) |
| `deep` | #17302E | window chrome and the ink outlines of the illustrations |
| `honey` | #E7DDC9 | borders and hover; `sage` mint #DDEEE3, `dustyBlue` #B9D9D3, `blush` #F2CEA5 are the soft tints |

Fonts: **Inter** (Regular, Medium, SemiBold, Bold) for reading and **Inter Tight** (SemiBold, Bold, ExtraBold) for bold text from 18 pt up and headlines, set with slightly negative tracking. Use `ZervaFonts.text(size, weight)` (or `KeyDoType`), never `.font(.system(size:))` or a text style, for text a person reads; icons (SF Symbols) keep `.font(.system(...))`. Plus Jakarta Sans and Big Shoulders stay in the bundle for the generated WishStudio covers only.

Illustrations: six original pictures (`KeyDoArt-home|create|manage|browse|setup|empty.png`, drawn as flat shapes with a deep green outline) in `app/Sources/EzMe/Resources`, shown by `KeyDoArt` and by the banner under the top bar (`KeyDoArtBanner`). Eleven pictures in all (the six tabs plus clipboard, update, welcome/tour, no results and shortcuts). The pictures are drawn by `tools/keydo-art/gen.py` (run it with an output folder, needs `rsvg-convert` and Inter fonts installed) and the PNGs are copied into `app/Sources/EzMe/Resources`. Empty lists use `KeyDoEmptyState` (same call as `ContentUnavailableView`). Status colours: `Butter.leaf` (green), `Butter.teal` (blue), `Butter.plum` (purple), `Butter.rose` (pink); do not use the bright system blue, green, purple, pink or orange.

## Always readable (rule for every screen, popup and message)

- Every message, hint, label, placeholder, status line and instruction must be clearly readable on the surface it sits on. If a person cannot read it, it is a bug and a release blocker, the same as a broken layout.
- **Cream, white and butter surfaces take charcoal text** (`Butter.cocoa`, or `Butter.inkMuted` for quiet text). Never use the system `.secondary`, `.tertiary`, `.white` or a pale opacity on them: in macOS Dark appearance those turn white and vanish on cream.
- A window, panel or popup with a fixed cream surface must also fix its own appearance to light (`NSAppearance(named: .aqua)` on the panel and `.preferredColorScheme(.light)` on the view), so it reads the same in light and dark macOS.
- **Coral takes charcoal text**, never white. On dark surfaces use cream text.
- Quiet text may be lighter than body text but never below about 4.5 to 1 contrast against its surface.
- Check every new screen in both light and dark macOS before shipping.

## Logo files

| File | Use |
|---|---|
| `keydo-logo.png` | Full logo with tagline, for light backgrounds. |
| `keydo-logo-light.png` | Full logo for dark backgrounds (charcoal parts turned cream; the bubble and arrow stay as drawn). |
| `keydo-icon.png` | The speech bubble and arrow on its own, for small spaces. |
| `keydo-app-icon.png` | The icon on a cream rounded tile. The macOS app icon (`AppIcon.icns`), website favicon and touch icon are made from it. |

All are transparent PNGs. Use the PNG wherever the image can be shown; do not redraw the logo as text or an SVG.

## Using the logo

- **Size.** Full logo: at least 140 px wide on screen. Below that, use the icon. Icon: at least 24 px.
- **Clear space.** Keep empty space around the logo equal to the height of the "k" in "keydo". Nothing else goes inside it.
- **Background.** Dark logo on cream, white or light photos. Light logo on charcoal. On a dark surface the icon sits on a cream tile.
- **Do not** stretch, rotate, recolour, add shadows or outlines, change the arrow colour, rearrange the icon and the word, or put the logo on busy images.

## Where the brand appears in the app

- App icon: `app/Sources/EzMe/Resources/AppIcon.icns`.
- Sidebar, sign-in, account page: `KeyDoLogo.png` and `KeyDoLogoLight.png`. Collapsed sidebar and the backslash popup: `KeyDoIcon.png` on a cream tile.
- Finder and the menu bar show "KeyDo" through the bundle display name.
