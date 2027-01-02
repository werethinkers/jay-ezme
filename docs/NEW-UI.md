# KeyDo, where things are

Read `app/RELEASE_NOTES.md` for every change. A push to `main` changes the website and the source, never the copies people have installed: a release is started by hand.

## Build and open (Apple silicon Mac, macOS 14 or later, Xcode command line tools)

    ./app/build.sh && open app/build/EzMe.app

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
| `EzMeAide.swift` | What a sentence asks the assistant for, and the names it learned |
| `EzMeAideRun.swift`, `EzMeSheet.swift` | Doing it, and the one window that shows results |
| `EzMeDay.swift` | Meetings, reminders before them, the morning brief |
| `EzMeWhatsAppWeb.swift` | Sending on WhatsApp in the background |
| `EzMeBrand.swift`, `EzMeFilm.swift` | Brands read from a website, and motion films |
| `EzMeAideViews.swift` | The day on Today, the Brands page, the browser's start page |
| `EzMeAccounts.swift` | Accounts page, permissions, Zerva's API |
| `EzMeHear.swift` | Listening with Apple's newest model next to the older one, putting names right, teaching the name |
| `EzMeVoiceHere.swift`, `app/Sources/VoiceHelper/main.cc` | KeyDo's own voice: the model is fetched once, a small program speaks. `build.sh` compiles it and fetches ONNX Runtime with a checksum |
| `EzMeEyes.swift` | Read my screen, reply to this, circle to search |
| `EzMeGeminiPage.swift` | Answers and pictures from the person's own Gemini page, off until turned on. For own use: check Google's terms before this ships to customers |
| `EzMeSecrets.swift` | Notices copied keys, offers to use them, keeps them out of the clipboard list |
| `EzMeHeyKeyDo.swift` | "Hey KeyDo" and the voice bubble. Listening is off until a person turns it on, and only ever on the Mac |
| `EzMeBrowserNew.swift` | How the browser looks: the list on the left, the address bar, find, history, downloads |
| `EzMeBrowserCore.swift` | How it works: sign-in windows, a page's questions, other apps, history, closed and sleeping tabs, keys |
| `EzMeBrowserTest.swift` | Tries the browser and the voice on a real Mac during the page test |
| `EzMeBrowserLoad.swift` | Loading line, clear error pages, "Ask this page" |
| `EzMeGmail.swift` | Gmail from the web: read, answer after Approve |
| `EzMeAssistant.swift` | "Can I do this for you?" and the spoken conversation |
| `EzMeVoiceOut.swift` | KeyDo's voice, the greetings, the languages |
| `EzMeBuddy.swift` | Memory, the way KeyDo talks, replies from the open chat, a skill from one sentence, the diary, help with the screen |
| `EzMeAlwaysOn.swift` | Menu bar icon, start with the Mac, whether a film or slides are on |
| `EzMeBusiness.swift` | The live report of Ezyourlife: a closed list of reading requests, only for admins |
| `EzMeCardPhoto.swift`, `Resources/Cards/photos.js`, `certificates.js` | The best photo of a person, photo cards, certificates |
| `EzMeToolHome.swift` | The Tools page people see first |
| `EzMeBoard.swift` | The ideas board |
| `EzMePhotoPick.swift` | Apple Photos, Google Photos, folders, and the best of a few |
| `EzMeMakerAI.swift` | AI inside the card and poster windows |
| `EzMeVideoWords.swift` | A sentence becomes cuts, captions, shape, colours and a title; the style of another video |
| `EzMeDailyPost.swift` | The post of the day: kinds, words, picture, and the page to post it |
| `EzMeBrowserReader.swift` | Only the article, and reading it aloud |
| `EzMeWriter.swift` | Who writes: Apple's model here, Ollama when it runs, then a key |
| `EzMeCarousel.swift` | Carousels |
| `EzMeQuiet.swift` | "Don't interrupt me": the one place that says when KeyDo may appear by itself |
| `EzMeReadyShortcuts.swift` | The 62 ready shortcuts and their page |
| `EzMeAIKeys.swift` | AI keys, one box for each provider |
| `EzMeHoliday.swift` | The real day of each holiday, for the calendar card |
| `EzMeStillWindow.swift` | Keeps small windows the size KeyDo gives them (this fixed a crash) |
| `Resources/Cards/` | The drawing code for cards, posters and invoices (JavaScript, no network) |
| `Resources/Tools/best.js` | The forty tools on the page, the hundred that are only found by name, and those for the voice. The other files there hold about 600 more; add a short word to a list to bring one back. `node app/tests/tools-test.js` tries them |
| `EzMeToolBox.swift`, `EzMeToolBoxDo.swift` | The engine, what the person changed, hot keys, reading the selection, running a tool or several in a row |
| `EzMeToolBoxMac.swift`, `EzMeToolBoxFiles.swift` | What a tool does on the Mac: windows, sound, settings, pictures, PDF, film, files with undo |
| `EzMeToolBoxPanel.swift`, `EzMeToolShelf.swift`, `EzMeToolBoxPage.swift` | The window over any app (Control Command K), the tiles on the Tools page, and changing a tool |
| `EzMeWords.swift` | Spelling and translation on the Mac, without a key |
| `EzMeRoutines.swift` | Tools that run by themselves |
| `EzMeToolBoxTest.swift` | Tries the library on a real Mac during the page test |
| `EzMeShots.swift`, `app/tests/mac-page-shots.sh` | Draws every page and checks the spoken commands |

## State on 1 January 2027

Checked by the machine on every build: 115 pictures of pages in light and dark, 152 examples of tools, every file tool on samples, 308 spoken sentences, 16 speech tests with four English voices.
Tried by hand on a Mac: the greeting and brief with Gmail, Zerva connected, WhatsApp linked and its page repairing itself, copied keys hidden.

Not finished:

- WhatsApp: linking works. Pictures did not get into the hidden page in the first real test; the way they are handed over was rewritten
  after that. Press Settings, Accounts, Check once on your Mac: it tries words and picture and sends nothing.
- Read my screen and Circle to search were only checked by the automatic tests.
- macOS does not hand out its voices behind a locked screen. KeyDo no longer waits for them (`KDVoiceOut.warm`), and the test run
  skips the speech and film steps then.
- WhatsApp's and Gemini's web pages are used for the owner's own work. Read their terms before this goes to customers.
- The app still shows the old yearly price. Payments are not set up.
- For sale it needs a Developer ID certificate and notarization. Until then macOS asks for "Open Anyway" once.

The key tap (`miniJSlashTap`) was changed in one place on 2 January 2027: after `\reply` a Space is passed on and the command goes on, so a tone can follow. Nothing new is swallowed.
