# KeyDo 5.01

**Voice permissions are asked for when KeyDo starts**
- KeyDo now asks macOS for Speech Recognition and Microphone access as soon as it opens, one after the other, so dictation, "open popup" and every other voice feature work the first time.
- The microphone permission was missing from the app's signing settings, which could stop macOS from ever showing the Microphone question. It is added.
- If you said No before, KeyDo shows one message with buttons that open the right System Settings page. macOS never lets an app switch these on by itself, so you press the switch once.

**Keyboard safety:** checked. The key tap, popup, voice recognition and every mode that swallows keys are untouched. Only the permission request at start is new.
