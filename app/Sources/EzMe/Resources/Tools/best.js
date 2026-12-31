// What people see: the best hundred, ten in each group, with names that need no explanation. None of them needs a key.
// The other files hold more tools than this list. To bring one back, add its short word here.
(function () {
  'use strict';
  var t = KD.t, old = KD.get;

  // ---- a few that do the work of several, and two that use what the Mac knows by itself ----
  function same(id, extra) { return old(id).run(extra); }
  t('case', 'Change case', '', { f: ['text|Text|text', 'to|To|choice|Title Case|Title Case,CAPITALS,small letters,Sentence case'], out: 'paste', s: 'textformat', also: 'uppercase lowercase capital letters title sentence caps',
    say: ['(make this |change this to )(title case|sentence case)', '(make this )uppercase', '(make this )lowercase', 'change (the |)case'],
    run: function (v) { KD.need(v.text, 'Select or copy some text first'); return old({ CAPITALS: 'upper', 'small letters': 'lower', 'Sentence case': 'sentence' }[v.to] || 'title').run({ text: v.text }); },
    tests: [[{ text: 'hello there' }, 'Hello There'], [{ text: 'hello there', to: 'CAPITALS' }, 'HELLO THERE'], [{ text: 'HELLO THERE', to: 'small letters' }, 'hello there']] });
  t('pic-convert', 'Convert picture', '', { f: ['files|Files|files|||image', 'type|To|choice|JPG|JPG,PNG,HEIC,TIFF'], kind: 'file', out: 'file', live: false, s: 'arrow.triangle.2.circlepath', also: 'image photo jpeg heic png tiff webp format',
    say: ['(picture|image|photo) to {type}', 'convert (this |the |)(picture |image |photo |)to {type}'],
    run: function (v) { var type = String(v.type).trim().toUpperCase().replace('JPEG', 'JPG'); if (['JPG', 'PNG', 'HEIC', 'TIFF'].indexOf(type) < 0) KD.stop('Pick JPG, PNG, HEIC or TIFF'); return { act: 'file', do: 'pic-type', files: v.files || '', type: type.toLowerCase() }; },
    tests: [[{ type: 'PNG' }, { act: 'file', do: 'pic-type', files: '', type: 'png' }]] });
  function mac(id, name, does, icon, also, say, o) {
    o = o || {};
    t(id, name, '', { f: o.f, kind: 'mac', live: false, out: o.out || 'none', s: icon, also: also, say: say, run: function (v) { if (o.f) KD.need(v.text, 'Select or copy some text first'); return Object.assign({ act: 'mac' }, does, o.f ? { text: v.text } : {}, o.v ? o.v(v) : {}); }, tests: [[o.f ? { text: 'hi' } : {}, o.w || Object.assign({ act: 'mac' }, does, o.f ? { text: 'hi' } : {})]] });
  }
  mac('mic', 'Mute microphone', { do: 'mic-switch' }, 'mic.slash', 'mute unmute call meeting', ['mute or unmute (my |the )(mic|microphone)']);
  mac('screen-text', 'Text from screen', { do: 'phrase', text: 'copy text from screen' }, 'text.viewfinder', 'ocr copy read extract words picture', ['copy text off (the |my )screen']);
  mac('screen-colour', 'Pick a colour', { do: 'phrase', text: 'pick a colour' }, 'eyedropper', 'color picker hex code', ['get a colour from (the |my )screen']);
  mac('spelling', 'Fix spelling', { do: 'spelling' }, 'checkmark.circle', 'grammar correct mistakes typo check', ['fix (the |my |this |)spelling', 'fix (the |my )mistakes', 'correct (this|my text)', 'check (the |my |)spelling'], { f: ['text|Text|text'], out: 'paste' });
  var tongues = 'English~Spanish~French~German~Italian~Portuguese~Dutch~Polish~Turkish~Russian~Ukrainian~Arabic~Hindi~Chinese~Japanese~Korean~Vietnamese~Thai~Indonesian';
  KD.drop('translate');
  mac('translate', 'Translate', { do: 'translate' }, 'character.bubble', 'language english spanish french german', ['translate (this |it |)(to|into) {to}', 'translate {text} (to|into) {to}', 'translate this'], { f: ['text|Text|text', 'to|To|choice|English|' + tongues], out: 'paste',
    v: function (v) { var to = tongues.split('~').filter(function (x) { return x.toLowerCase() === String(v.to).trim().toLowerCase(); })[0]; if (!to) KD.stop('I do not know that language yet'); return { to: to }; }, w: { act: 'mac', do: 'translate', text: 'hi', to: 'English' } });

  KD.best([
    ['Pictures', 'photo', [
      ['pic-cut-out', 'Remove background'], ['pic-smaller', 'Resize picture'], ['pic-light', 'Compress picture'], ['pic-convert', 'Convert picture'], ['pic-crop', 'Crop picture'],
      ['pic-better', 'Enhance photo'], ['pic-text', 'Text from picture'], ['pic-join', 'Pictures side by side'], ['pic-mark', 'Watermark picture'], ['pic-no-place', 'Remove location', 'Takes the place, time and camera out of the photo']]],
    ['PDF', 'doc.richtext', [
      ['pdf-join', 'Join PDFs'], ['pdf-split', 'Split PDF'], ['pdf-pages', 'Take pages out'], ['pdf-small', 'Compress PDF', 'Pages become pictures, so text cannot be copied after'], ['pdf-words', 'Text from PDF'],
      ['pdf-pictures', 'PDF to pictures'], ['pic-pdf', 'Pictures to PDF'], ['pdf-lock', 'Lock PDF'], ['pdf-open', 'Unlock PDF'], ['pdf-mark', 'Watermark PDF']]],
    ['Files', 'folder', [
      ['sort-folder', 'Tidy a folder', 'Each kind gets its own folder. You can undo it'], ['doubles', 'Find duplicates'], ['biggest', 'Biggest files'], ['oldest', 'Forgotten files'], ['rename', 'Rename files'],
      ['rename-words', 'Replace in names'], ['zip', 'Zip'], ['unzip', 'Unzip'], ['file-kind', 'Convert document'], ['undo-files', 'Undo file change']]],
    ['Video', 'film', [
      ['film-small', 'Compress video'], ['film-gif', 'Video to GIF'], ['film-cut', 'Cut video'], ['film-sound', 'Sound from video'], ['film-mute', 'Remove sound'],
      ['film-frame', 'Picture from video'], ['film-join', 'Join videos'], ['film-fast', 'Change speed'], ['film-mp4', 'Convert to MP4'], ['say-file', 'Text to speech']]],
    ['Screen', 'camera.viewfinder', [
      ['shot', 'Screenshot'], ['shot-window', 'Window screenshot'], ['shot-file', 'Screenshot to file'], ['shot-later', 'Screenshot in 5 seconds'], ['screen-film', 'Record screen'],
      ['screen-text', 'Text from screen'], ['scan-code', 'Scan QR code'], ['screen-colour', 'Pick a colour'], ['desk-icons', 'Hide desktop icons'], ['dark', 'Dark or light']]],
    ['Windows', 'macwindow.on.rectangle', [
      ['left-half', 'Left half'], ['right-half', 'Right half'], ['fill', 'Fill the screen'], ['centre', 'Centre'], ['next-screen', 'Next screen'],
      ['two-windows', 'Two side by side'], ['four-windows', 'Four corners'], ['keep-place', 'Save my windows'], ['bring-place', 'Open my windows'], ['hide-others', 'Hide the others']]],
    ['Mac', 'laptopcomputer', [
      ['open-apps', 'Open my apps'], ['quit-all', 'Quit all apps'], ['awake', 'Stay awake'], ['mic', 'Mute microphone'], ['read-aloud', 'Read aloud'],
      ['type-copy', 'Type what I copied', 'For boxes where paste does not work'], ['my-day', 'Time in each app'], ['storage', 'Free space'], ['eject', 'Eject disks'], ['empty-trash', 'Empty Trash']]],
    ['Text', 'textformat', [
      ['spelling', 'Fix spelling'], ['translate', 'Translate'], ['plain-paste', 'Plain text'], ['tidy', 'Clean up text'], ['case', 'Change case'],
      ['replace', 'Find and replace'], ['count', 'Count words'], ['compare', 'Compare texts'], ['private', 'Hide private details', 'Emails, phone and card numbers go'], ['find-emails', 'Get all emails']]],
    ['Create', 'wand.and.stars', [
      ['qr', 'QR code'], ['qr-wifi', 'Wi-Fi QR code'], ['qr-contact', 'Contact QR code'], ['barcode', 'Barcode'], ['password', 'Password'],
      ['signature', 'Email signature'], ['palette', 'Matching colours'], ['untrack', 'Clean link'], ['calendar-link', 'Calendar link'], ['pic-icons', 'App icons']]],
    ['Work', 'briefcase', [
      ['meeting-time', 'Meeting time'], ['time-zone', 'Time zones'], ['currency', 'Currency'], ['add-tax', 'Add tax'], ['margin', 'Profit margin'],
      ['sum', 'Add up numbers'], ['time-sheet', 'Add up hours'], ['days-between', 'Days between'], ['loan', 'Loan payment'], ['who-owes', 'Who owes whom']]]
  ], ['tell', 'phrase', 'brighter', 'darker', 'loudness', 'mute', 'unmute', 'mic-on', 'mic-off', 'play', 'music-stop', 'next-song', 'song-before', 'screen-off', 'lock']);
})();
