# Zerva design guide for KeyDo

Source: https://zerva-ai.pages.dev (css/z4.css). KeyDo follows it screen by screen. Code: `EzMeZerva.swift` (colours, card, pill button) and `EzMeTypography.swift` (fonts, `KeyDoType`).

## Colour
| Token | Value | Use |
|---|---|---|
| bg | #09090b | window and popup background |
| panel / panel2 | #121215 / #18181c | cards, fields |
| line | white 8% | hairline borders |
| text | #f5efe6 | all body text on dark |
| muted | text at 72% | hints, captions (never lower: must stay readable) |
| accent / accent2 | #f2c9a8 / #e9b48b | buttons, highlights, selected |
| ink | #1b130e | text on the accent (always dark on peach) |

## Shape
Cards 22 pt, fields and nav 18 pt, big panels 28 pt, buttons and chips are pills (capsules). One hairline border, no heavy shadows.

## Type
- Plus Jakarta Sans (Regular, Medium, SemiBold, Bold, ExtraBold) for all text: title 22 bold, section 15 bold, row title 14 semibold, body 13, small 12, caption 11 medium.
- Big Shoulders Display Black, uppercase, tight, for big headlines only (`KeyDoType.hero`).
- Buttons: ExtraBold 13, ink on the peach gradient (`ZervaPillButton`).
- Fonts live in `app/Sources/EzMe/Resources/Fonts` (OFL), are copied by `build.sh` and registered at launch. If a file is missing the system font is used.

## Always readable
Cream text on dark surfaces, ink text on peach. A dark Zerva surface forces a dark appearance so system text never turns black on it. Never mix Zerva dark surfaces with `Butter.cocoa` text.

## Rollout
Done: type scale on every screen, clipboard window, WishStudio (home, showcase, app steps, tools). Next, in this order: WishStudio Builder and Gifting pages, top bar and home, Clipboard page, AppBuilder, Finder, Enhance. Screens not yet converted keep the cream look until they are moved, so nothing becomes unreadable half-way.
