(function () {
  'use strict';
  var t = KD.t, num = KD.num, whole = KD.whole, stop = KD.stop;
  // Asks the Mac to do something. `ask` is a question that has to be answered with yes every time, in a routine too.
  function m(id, name, line, does, also, icon, say, o) {
    o = o || {};
    t(id, name, line, { f: o.f, out: o.out || 'none', kind: 'mac', live: false, ask: o.ask, also: also, s: icon, say: say || [name.toLowerCase()], run: function (v) { return typeof does === 'function' ? does(v) : Object.assign({ act: 'mac' }, does); }, tests: o.tests || [[{}, Object.assign({ act: 'mac' }, does)]] });
  }

  KD.start('Windows', 'macwindow');
  function win(id, name, line, place, also, say, icon) { m(id, name, line, { do: 'window', place: place }, 'window snap tile move resize screen ' + also, icon, say); }
  win('left-half', 'Left half', 'This window fills the left side', 'left', 'side', ['left half', 'window left', 'put this (window |)on the left'], 'rectangle.lefthalf.filled');
  win('right-half', 'Right half', 'This window fills the right side', 'right', 'side', ['right half', 'window right', 'put this (window |)on the right'], 'rectangle.righthalf.filled');
  win('top-half', 'Top half', 'This window fills the upper part', 'top', 'up', ['top half', 'window top'], 'rectangle.tophalf.filled');
  win('bottom-half', 'Bottom half', 'This window fills the lower part', 'bottom', 'down', ['bottom half', 'window bottom'], 'rectangle.bottomhalf.filled');
  win('top-left', 'Top left corner', 'A quarter of the screen', 'top-left', 'quarter', ['top left corner'], 'rectangle.inset.topleft.filled');
  win('top-right', 'Top right corner', 'A quarter of the screen', 'top-right', 'quarter', ['top right corner'], 'rectangle.inset.topright.filled');
  win('bottom-left', 'Bottom left corner', 'A quarter of the screen', 'bottom-left', 'quarter', ['bottom left corner'], 'rectangle.inset.bottomleft.filled');
  win('bottom-right', 'Bottom right corner', 'A quarter of the screen', 'bottom-right', 'quarter', ['bottom right corner'], 'rectangle.inset.bottomright.filled');
  win('left-third', 'Left third', 'For three windows next to each other', 'left-third', 'three', ['left third'], 'rectangle.split.3x1');
  win('middle-third', 'Middle third', 'For three windows next to each other', 'middle-third', 'three center', ['middle third'], 'rectangle.split.3x1');
  win('right-third', 'Right third', 'For three windows next to each other', 'right-third', 'three', ['right third'], 'rectangle.split.3x1');
  win('left-two-thirds', 'Left two thirds', 'The big part, on the left', 'left-two-thirds', 'three wide', ['left two thirds'], 'rectangle.leadinghalf.inset.filled');
  win('right-two-thirds', 'Right two thirds', 'The big part, on the right', 'right-two-thirds', 'three wide', ['right two thirds'], 'rectangle.trailinghalf.inset.filled');
  win('fill', 'Fill the screen', 'As large as it goes, menu bar still there', 'full', 'maximise maximize big', ['fill the screen', 'maximi(s|z)e (this |)window'], 'rectangle.fill');
  win('almost-full', 'Nearly full', 'Large, with a little air around it', 'almost', 'maximise big', ['nearly full'], 'rectangle.inset.filled');
  win('centre', 'Into the middle', 'Same size, in the middle of the screen', 'centre', 'center', ['into the middle', 'cent(re|er) (this |the )window'], 'rectangle.center.inset.filled');
  win('focus-size', 'Reading size', 'Narrow and tall, in the middle', 'reading', 'narrow column focus', ['reading size'], 'rectangle.portrait.center.inset.filled');
  win('bigger', 'A little bigger', 'Grows on all sides', 'bigger', 'larger grow', ['make the window bigger'], 'plus.rectangle');
  win('smaller', 'A little smaller', 'Shrinks on all sides', 'smaller', 'shrink', ['make the window smaller'], 'minus.rectangle');
  win('next-screen', 'To the next screen', 'Keeps its place there', 'next-screen', 'display monitor external', ['(move |)to the next screen', 'other screen', 'move (this |)to the other screen'], 'rectangle.on.rectangle');
  win('window-back', 'Put the window back', 'Where it was before', 'back', 'undo restore', ['put the window back'], 'arrow.uturn.backward');
  win('two-windows', 'Two next to each other', 'This window and the one before it', 'two', 'split side by side compare', ['two next to each other', 'side by side', 'put them side by side'], 'rectangle.split.2x1');
  win('three-windows', 'Three next to each other', 'The last three windows', 'three', 'split columns', ['three next to each other', 'three columns'], 'rectangle.split.3x1');
  win('four-windows', 'Four corners', 'The last four windows, one in each corner', 'four', 'grid', ['four corners'], 'rectangle.split.2x2');
  win('minimise', 'Into the Dock', 'Makes this window small', 'minimise', 'minimize hide', ['minimi(s|z)e this( window)'], 'dock.arrow.down.rectangle');
  win('full-screen', 'Full screen on or off', 'The green button', 'full-screen', 'fullscreen', ['full screen'], 'arrow.up.left.and.arrow.down.right');
  m('hide-others', 'Only this app', 'Hides all other windows', { do: 'hide-others' }, 'focus clean desk window', 'eye.slash', ['only this app', 'hide (everything|all) else', 'hide the others']);
  m('show-desk', 'Show the desk', 'Hides every window', { do: 'hide-all' }, 'desktop clean minimise', 'menubar.dock.rectangle', ['show the desk', 'show (my |the )desktop']);
  m('keep-place', 'Remember these windows', 'Where every window is now', function (v) { return { act: 'mac', do: 'layout-save', name: KD.need(v.name, 'Give it a name') }; }, 'layout save arrangement workspace', 'square.and.arrow.down', ['remember these windows', 'remember these windows as {name}'], { f: ['name|Name|line|Work'], tests: [[{ name: 'Work' }, { act: 'mac', do: 'layout-save', name: 'Work' }]] });
  m('bring-place', 'Windows as I saved them', 'Opens the apps and puts all windows back', function (v) { return { act: 'mac', do: 'layout-load', name: KD.need(v.name, 'Type the name') }; }, 'layout restore arrangement workspace', 'square.and.arrow.up', ['windows as i saved them', 'put my {name} windows back'], { f: ['name|Name|line|Work'], tests: [[{ name: 'Work' }, { act: 'mac', do: 'layout-load', name: 'Work' }]] });

  KD.start('This Mac', 'desktopcomputer');
  m('lock', 'Lock the screen', 'When you leave the desk', { do: 'lock' }, 'security away', 'lock', ['lock( my| the)( mac| screen)'.replace(/\( my\| the\)\( mac\| screen\)/, ' (my|the) (mac|screen)'), 'lock the screen']);
  m('sleep', 'Sleep now', 'The Mac goes to sleep', { do: 'sleep' }, 'off night', 'moon.zzz', ['sleep now', 'put (my|the) mac to sleep']);
  m('screen-off', 'Screen off', 'Everything keeps running', { do: 'screen-off' }, 'display dark', 'display', ['screen off', 'turn off the screen']);
  m('screen-saver', 'Screen saver', 'Starts it now', { do: 'screen-saver' }, 'display', 'sparkles.tv', ['start the screen saver']);
  m('awake', 'Stay awake for a while', 'No sleep during a download or a talk', function (v) { return { act: 'mac', do: 'awake', minutes: whole(v.minutes, 'Minutes', 1, 1440) }; }, 'caffeine no sleep keep', 'cup.and.saucer', ['stay awake for {minutes} minutes'], { f: ['minutes|Minutes|number|60'], tests: [[{ minutes: 30 }, { act: 'mac', do: 'awake', minutes: 30 }]] });
  m('dark', 'Dark or light', 'Changes the look of the whole Mac', function (v) { return { act: 'mac', do: 'dark', to: String(v.to).toLowerCase() }; }, 'mode theme appearance night', 'circle.lefthalf.filled', ['dark mode( on)', 'light mode', 'change to dark or light'], { f: ['to|To|choice|The other one|The other one,Dark,Light'], tests: [[{ to: 'Dark' }, { act: 'mac', do: 'dark', to: 'dark' }]] });
  m('loudness', 'Loudness', 'From 0 to 100', function (v) { return { act: 'mac', do: 'volume', to: Math.max(0, Math.min(100, Math.round(num(v.to)))) }; }, 'volume sound louder quiet', 'speaker.wave.2', ['(set |)(the |)volume (to |){to}'.replace('(set |)(the |)', '(set the |set |)')], { f: ['to|Loudness|number|50'], tests: [[{ to: '30%' }, { act: 'mac', do: 'volume', to: 30 }]] });
  m('mute', 'Sound off', 'All sound of the Mac', { do: 'mute', on: true }, 'mute silence quiet', 'speaker.slash', ['sound off', 'mute the sound', 'mute (my|the) mac']);
  m('unmute', 'Sound on', 'And back again', { do: 'mute', on: false }, 'unmute', 'speaker.wave.3', ['sound on', 'unmute the sound', 'unmute (my|the) mac']);
  m('mic-off', 'Microphone off', 'In every app at once', { do: 'mic', on: false }, 'mute call meeting mic', 'mic.slash', ['microphone off', 'mute (my |the )(mic|microphone)']);
  m('mic-on', 'Microphone on', 'As loud as before', { do: 'mic', on: true }, 'unmute call meeting mic', 'mic', ['microphone on', 'unmute (my |the )(mic|microphone)']);
  m('play', 'Play or pause', 'Music and films in any app', { do: 'media', key: 'play' }, 'music song stop spotify', 'playpause', ['play or pause', '(pause|play) the music']);
  m('music-stop', 'Stop the music', 'Music and Spotify. It never starts anything', { do: 'music-stop' }, 'pause quiet call', 'pause.circle', ['stop the music', 'music off']);
  m('next-song', 'Next song', 'In any music app', { do: 'media', key: 'next' }, 'music skip track spotify', 'forward.end', ['next song', 'skip this song']);
  m('song-before', 'Song before', 'In any music app', { do: 'media', key: 'previous' }, 'music previous track spotify', 'backward.end', ['song before', 'previous song']);
  m('brighter', 'Screen brighter', 'Two steps up', { do: 'light', up: true }, 'brightness display', 'sun.max', ['(make |)(the |)screen (much |a bit |a little |even |)brighter( and brighter)', 'brighter screen']);
  m('darker', 'Screen darker', 'Two steps down', { do: 'light', up: false }, 'brightness dim display', 'sun.min', ['(make |)(the |)screen (much |a bit |a little |even |)darker( and darker)', 'darker screen', 'dim the screen']);
  m('wifi-off', 'Wi-Fi off', 'For quiet work', { do: 'wifi', on: false }, 'wlan internet offline', 'wifi.slash', ['(wifi|wi-fi) off', 'turn off (the |)(wifi|wi-fi)']);
  m('wifi-on', 'Wi-Fi on', 'Back online', { do: 'wifi', on: true }, 'wlan internet online', 'wifi', ['(wifi|wi-fi) on', 'turn on (the |)(wifi|wi-fi)']);
  m('ip', 'My internet address', 'In this network, and as the web sees it', { do: 'ip' }, 'ip network number', 'network', ['my internet address', "what(s|'s| is) my ip( address)"], { out: 'show' });
  m('battery', 'Battery', 'How full, how long, how healthy', { do: 'battery' }, 'power charge health', 'battery.75percent', ["how(s|'s| is) (my |the )battery", 'battery (level|health)'], { out: 'show' });
  m('storage', 'Free space', 'On this Mac and on every disk', { do: 'storage' }, 'disk full gb storage', 'internaldrive', ['free space', 'how much space (is left|do i have)'], { out: 'show' });
  m('busy', 'What makes my Mac slow?', 'The apps that work hardest right now', { do: 'busy' }, 'cpu memory slow fan activity monitor', 'gauge.high', ['what makes my mac slow', 'why is my mac (so |)slow'], { out: 'show' });
  m('mac-info', 'About my Mac', 'Model, chip, memory, macOS, time since restart', { do: 'mac-info' }, 'version system specs uptime', 'info.circle', ['about my mac', 'which mac (is this|do i have)'], { out: 'show' });
  m('empty-trash', 'Empty the Trash', 'Asks first. It cannot be undone', { do: 'trash' }, 'delete bin clean', 'trash', ['empty the (trash|bin)'], { ask: 'Empty the Trash? Everything in it is deleted for good.' });
  m('eject', 'Eject all disks', 'USB sticks and drives, so you can pull them out', { do: 'eject' }, 'usb drive unmount', 'eject', ['eject all disks', 'eject everything']);
  m('quit-all', 'Quit all apps', 'Asks first. Apps still ask to save', { do: 'quit-all' }, 'close end day clean', 'xmark.circle', ['quit all apps', 'close all apps'], { ask: 'Quit all apps except KeyDo and Finder?' });
  m('quit-app', 'Quit one app', 'Like Command and Q', function (v) { return { act: 'mac', do: 'quit', name: KD.need(v.name, 'Type the name of the app') }; }, 'close stop', 'xmark.square', ['quit the app {name}'], { f: ['name|App|app'], tests: [[{ name: 'Safari' }, { act: 'mac', do: 'quit', name: 'Safari' }]] });
  m('open-apps', 'Open my apps', 'All you need, with one word', function (v) { var l = String(KD.need(v.names, 'Type the names of the apps')).split(/[,;\n]/).map(function (x) { return x.trim(); }).filter(Boolean); return { act: 'mac', do: 'open-apps', names: l }; }, 'start launch workspace set', 'square.grid.2x2', ['open my apps'], { f: ['names|Apps|line|Mail, Calendar, Notes'], tests: [[{ names: 'Mail, Notes' }, { act: 'mac', do: 'open-apps', names: ['Mail', 'Notes'] }]] });
  m('hidden-files', 'Hidden files on or off', 'In Finder', { do: 'hidden-files' }, 'show dot files finder', 'eye', ['(show|hide) hidden files']);
  m('desk-icons', 'Icons on the desk on or off', 'Clean for a talk. Nothing is moved', { do: 'desk-icons' }, 'desktop hide clean presentation', 'menubar.rectangle', ['(hide|show) (the |my )desktop icons']);
  m('dock-hide', 'Dock on or off', 'It comes back when you point at it', { do: 'dock' }, 'hide autohide', 'dock.rectangle', ['(hide|show) the dock']);
  m('finder-again', 'Restart Finder', 'When it hangs', { do: 'finder-again' }, 'fix relaunch stuck', 'arrow.clockwise', ['restart (the |)finder'.replace('(the |)', '')]);
  m('clear-copy', 'Forget what I copied', 'Empties the clipboard', { do: 'clear-copy' }, 'clipboard clear private', 'clipboard', ['forget what i copied', 'clear the clipboard']);
  m('type-copy', 'Type what I copied', 'For boxes where paste does not work', { do: 'type-copy' }, 'clipboard paste blocked keystrokes remote', 'keyboard', ['type what i copied']);
  m('read-aloud', 'Read it to me', 'The words you selected or copied', function (v) { return { act: 'mac', do: 'speak', text: KD.need(v.text, 'Select or copy some text first') }; }, 'speak voice listen aloud', 'speaker.wave.2.bubble', ['read (it|this) to me', 'read this aloud'], { f: ['text|Text|text'], tests: [['Hello', { act: 'mac', do: 'speak', text: 'Hello' }]] });
  m('stop-reading', 'Stop reading', 'Quiet, please', { do: 'speak-stop' }, 'voice silence', 'speaker.slash.circle', ['stop reading']);
  m('apple-shortcut', 'Run an Apple Shortcut', 'Any one from the Shortcuts app', function (v) { return { act: 'mac', do: 'shortcut', name: KD.need(v.name, 'Type the name of the shortcut'), text: v.text || '' }; }, 'automation siri', 'square.stack.3d.up', ['run (the |my )shortcut {name}'], { f: ['name|Shortcut|line', 'text|Give it these words|text'], tests: [[{ name: 'Resize' }, { act: 'mac', do: 'shortcut', name: 'Resize', text: '' }]] });

  m('tell', 'Tell me something', 'Shows your words on the island, for a routine', function (v) { return { act: 'mac', do: 'tell', text: KD.need(v.text, 'Type what it should say') }; }, 'notice remind message show', 'bubble.left', ['tell me {text}'], { f: ['text|Words|line'], tests: [['Stand up', { act: 'mac', do: 'tell', text: 'Stand up' }]] });
  m('phrase', 'Anything you can say to KeyDo', 'Brief me, open Claude, read my mail\u2026', function (v) { return { act: 'mac', do: 'phrase', text: KD.need(v.text, 'Type it the way you would say it') }; }, 'command sentence assistant voice', 'waveform', ['anything i can say to keydo'], { f: ['text|Say|line|brief me'], tests: [[{}, { act: 'mac', do: 'phrase', text: 'brief me' }]] });

  KD.start('Screen pictures', 'camera.viewfinder');
  function shot(id, name, line, kind, also, say, icon) { m(id, name, line, { do: 'shot', kind: kind }, 'screenshot capture screen picture ' + also, icon || 'camera.viewfinder', say); }
  shot('shot', 'Picture of a part', 'Drag over it. It is copied', 'area-copy', 'area region', ['picture of a part', 'take a screenshot']);
  shot('shot-file', 'Picture of a part, as a file', 'Drag over it. It lands on the desk', 'area-file', 'area save', ['picture of a part as a file', 'save a screenshot']);
  shot('shot-window', 'Picture of a window', 'Press the window. It is copied', 'window', 'app', ['picture of a window', 'screenshot of a window']);
  shot('shot-screen', 'Picture of the whole screen', 'Copied at once', 'screen', 'full', ['picture of the whole screen', 'screenshot of the (whole |full |)screen']);
  shot('shot-later', 'Picture in five seconds', 'Time to open a menu first', 'later', 'timer delay', ['picture in five seconds'], 'timer');
  shot('screen-film', 'Film the screen', 'Opens the Mac\u2019s own recorder', 'film', 'record video recording', ['film the screen', 'record (my |the )screen'], 'record.circle');
  m('scan-code', 'Read a QR code on the screen', 'Drag over it. You get the link', { do: 'scan-code' }, 'barcode scan link', 'qrcode.viewfinder', ['read (a |the |this )qr code', 'scan (a |the |this )qr code']);

  KD.start('Folders', 'folder');
  function dir(id, name, path, also, icon) { m(id, name, 'Opens it in Finder', { do: 'folder', path: path }, 'finder open folder ' + also, icon || 'folder', ['open (my |the )' + name.toLowerCase().replace(' folder', '') + ' folder', name.toLowerCase()]); }
  dir('downloads', 'Downloads folder', 'Downloads', 'files', 'arrow.down.circle');
  dir('desk-folder', 'Desktop folder', 'Desktop', 'files', 'menubar.dock.rectangle');
  dir('documents', 'Documents folder', 'Documents', 'files', 'doc.on.doc');
  dir('home-folder', 'Home folder', '', 'user', 'house');
  dir('apps-folder', 'Applications folder', '/Applications', 'programs', 'square.grid.2x2');
  dir('pictures-folder', 'Pictures folder', 'Pictures', 'photos', 'photo.on.rectangle');
  dir('movies-folder', 'Movies folder', 'Movies', 'videos', 'film');
  dir('music-folder', 'Music folder', 'Music', 'songs', 'music.note.list');
  dir('icloud', 'iCloud Drive folder', 'Library/Mobile Documents/com~apple~CloudDocs', 'cloud apple', 'icloud');
  dir('trash-folder', 'Trash folder', '.Trash', 'bin deleted', 'trash');
  m('last-download', 'Open my last download', 'The newest file in Downloads', { do: 'newest', open: true }, 'file recent', 'arrow.down.doc', ['open my last download', 'open the last download']);
  m('show-download', 'Show my last download', 'In Finder, ready to drag', { do: 'newest', open: false }, 'file recent reveal', 'doc.viewfinder', ['show my last download']);

  // The pages of System Settings. The page test looks up every one of them on the Mac it runs on.
  KD.start('Mac settings', 'gearshape');
  function set(id, name, path, also, icon) { m(id, name + ' settings', 'Opens this page of System Settings', { do: 'settings', page: path }, 'system preferences options ' + also, icon, ['open ' + name.toLowerCase() + ' settings', name.toLowerCase() + ' settings']); }
  set('set-wifi', 'Wi-Fi', 'com.apple.wifi-settings-extension', 'network internet wlan', 'wifi');
  set('set-bluetooth', 'Bluetooth', 'com.apple.BluetoothSettings', 'headphones airpods connect pair', 'dot.radiowaves.left.and.right');
  set('set-network', 'Network', 'com.apple.Network-Settings.extension', 'internet dns ethernet', 'network');
  set('set-vpn', 'VPN', 'com.apple.NetworkExtensionSettingsUI.NESettingsUIExtension', 'private tunnel', 'lock.shield');
  set('set-battery', 'Battery', 'com.apple.Battery-Settings.extension', 'power energy', 'battery.100percent');
  set('set-general', 'General', 'com.apple.systempreferences.GeneralSettings', '', 'gearshape');
  set('set-update', 'Software update', 'com.apple.Software-Update-Settings.extension', 'macos new version', 'arrow.triangle.2.circlepath');
  set('set-storage', 'Storage', 'com.apple.settings.Storage', 'disk space full', 'internaldrive');
  set('set-login', 'Login items', 'com.apple.LoginItems-Settings.extension', 'startup start automatically', 'person.badge.key');
  set('set-language', 'Language', 'com.apple.Localization-Settings.extension', 'region country', 'character.bubble');
  set('set-date', 'Date and time', 'com.apple.Date-Time-Settings.extension', 'clock timezone', 'calendar.badge.clock');
  set('set-sharing', 'Sharing', 'com.apple.Sharing-Settings.extension', 'files screen name', 'folder.badge.person.crop');
  set('set-backup', 'Time Machine', 'com.apple.Time-Machine-Settings.extension', 'backup copy', 'clock.arrow.circlepath');
  set('set-airdrop', 'AirDrop', 'com.apple.AirDrop-Handoff-Settings.extension', 'handoff share', 'shareplay');
  set('set-access', 'Accessibility', 'com.apple.Accessibility-Settings.extension', 'zoom larger text vision hearing', 'accessibility');
  set('set-look', 'Appearance', 'com.apple.Appearance-Settings.extension', 'dark light colour theme', 'circle.lefthalf.filled');
  set('set-menu-bar', 'Control Centre', 'com.apple.ControlCenter-Settings.extension', 'menu bar center icons', 'switch.2');
  set('set-siri', 'Siri', 'com.apple.Siri-Settings.extension', 'voice assistant', 'waveform.circle');
  set('set-spotlight', 'Spotlight', 'com.apple.Spotlight-Settings.extension', 'search', 'magnifyingglass');
  set('set-displays', 'Display', 'com.apple.Displays-Settings.extension', 'screen monitor resolution night shift', 'display');
  set('set-wallpaper', 'Wallpaper', 'com.apple.Wallpaper-Settings.extension', 'background picture', 'photo');
  set('set-dock', 'Dock', 'com.apple.Desktop-Settings.extension', 'desktop stage manager hot corners', 'dock.rectangle');
  set('set-notify', 'Notification', 'com.apple.Notifications-Settings.extension', 'alerts messages', 'bell.badge');
  set('set-sound', 'Sound', 'com.apple.Sound-Settings.extension', 'speaker microphone audio output input', 'speaker.wave.2');
  set('set-focus', 'Focus', 'com.apple.Focus-Settings.extension', 'do not disturb quiet', 'moon');
  set('set-screen-time', 'Screen Time', 'com.apple.Screen-Time-Settings.extension', 'limits kids', 'hourglass');
  set('set-lock', 'Lock screen', 'com.apple.Lock-Screen-Settings.extension', 'password sleep', 'lock.display');
  set('set-touch-id', 'Touch ID', 'com.apple.Touch-ID-Settings.extension', 'password finger', 'touchid');
  set('set-users', 'Users', 'com.apple.Users-Groups-Settings.extension', 'accounts guest', 'person.2');
  set('set-accounts', 'Internet accounts', 'com.apple.Internet-Accounts-Settings.extension', 'mail google calendar', 'at');
  set('set-keyboard', 'Keyboard', 'com.apple.Keyboard-Settings.extension', 'keys shortcuts dictation text replacement', 'keyboard');
  set('set-mouse', 'Mouse', 'com.apple.Mouse-Settings.extension', 'speed scroll', 'magicmouse');
  set('set-trackpad', 'Trackpad', 'com.apple.Trackpad-Settings.extension', 'gestures click scroll', 'rectangle.and.hand.point.up.left');
  set('set-printers', 'Printer', 'com.apple.Print-Scan-Settings.extension', 'scan print', 'printer');
  set('set-mic', 'Microphone', 'com.apple.preference.security?Privacy_Microphone', 'privacy allow apps', 'mic');
  set('set-camera', 'Camera', 'com.apple.preference.security?Privacy_Camera', 'privacy allow apps', 'camera');
  set('set-recording', 'Screen recording', 'com.apple.preference.security?Privacy_ScreenCapture', 'privacy allow apps', 'rectangle.dashed.badge.record');
  set('set-location', 'Location', 'com.apple.preference.security?Privacy_LocationServices', 'privacy allow apps', 'location');
  set('set-files', 'Full disk access', 'com.apple.preference.security?Privacy_AllFiles', 'privacy allow apps files', 'externaldrive.badge.checkmark');
  set('set-control', 'Control of the Mac', 'com.apple.preference.security?Privacy_Accessibility', 'privacy accessibility allow apps', 'hand.raised');

  // Timers that ring on the island.
  KD.start('Focus and breaks', 'leaf');
  function timer(id, name, line, minutes, label, also, say, icon) { t(id, name, line, { f: ['minutes|Minutes|number|' + minutes], out: 'none', kind: 'mac', live: false, also: 'timer remind ' + also, s: icon, say: say, run: function (v) { return { act: 'mac', do: 'timer', seconds: Math.round(num(v.minutes, 'the minutes') * 60) || stop('Type how many minutes'), label: label }; }, tests: [[{}, { act: 'mac', do: 'timer', seconds: minutes * 60, label: label }]] }); }
  timer('focus', 'Work on one thing', '25 minutes, then a short break', 25, 'Time for a break', 'pomodoro focus deep work', ['work on one thing', 'start a pomodoro', 'focus for {minutes} minutes'], 'timer');
  timer('deep-work', 'Long quiet time', '90 minutes without a stop', 90, 'Long quiet time is over', 'focus deep work', ['long quiet time'], 'brain.head.profile');
  timer('short-break', 'Short break', 'Five minutes away from the desk', 5, 'Back to work', 'pause rest', ['short break'], 'figure.walk');
  timer('long-break', 'Long break', 'A quarter of an hour', 15, 'Back to work', 'pause rest', ['long break'], 'cup.and.saucer');
  timer('eyes', 'Rest my eyes', 'In 20 minutes: look far away for 20 seconds', 20, 'Look at something far away for 20 seconds', '20-20-20 vision health', ['rest my eyes'], 'eye');
  timer('water', 'Drink some water', 'In an hour', 60, 'Drink some water', 'health hydrate', ['remind me to drink( some) water'], 'drop');
  timer('stand', 'Stand up', 'In 45 minutes', 45, 'Stand up and stretch', 'health move posture', ['remind me to stand up'], 'figure.stand');
  timer('nap', 'Short nap', 'Twenty minutes, not longer', 20, 'Wake up', 'sleep rest power', ['short nap'], 'bed.double');
  timer('tea', 'Tea', 'Four minutes, then take the bag out', 4, 'Your tea is ready', 'kitchen drink', ['tea timer'], 'mug');
  timer('eggs', 'Eggs', 'Seven minutes for a soft middle', 7, 'Your eggs are ready', 'kitchen boil', ['egg timer'], 'oval.portrait');
  timer('laundry', 'Washing', 'In an hour, so it is not forgotten', 60, 'The washing is done', 'home clothes', ['laundry timer'], 'washer');
  t('breathe', 'Breathe slowly', 'One quiet minute, in and out', { out: 'none', kind: 'mac', live: false, also: 'calm relax stress meditation', s: 'wind', say: ['breathe slowly', 'help me calm down'], run: function () { return { act: 'mac', do: 'breathe' }; }, tests: [[{}, { act: 'mac', do: 'breathe' }]] });
  t('my-day', 'What did I do today?', 'Time in every app, counted on this Mac', { out: 'none', kind: 'mac', live: false, also: 'screen time usage habits', s: 'chart.bar', say: ['what did i do today', 'how long was i (on|in) (each|every) app'], run: function () { return { act: 'mac', do: 'day' }; }, tests: [[{}, { act: 'mac', do: 'day' }]] });
})();
