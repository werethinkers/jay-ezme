// Tries every tool of the library with its own examples:  node app/tests/tools-test.js [-v]
const fs = require('fs'), path = require('path'), vm = require('vm'), crypto = require('crypto');
const folder = path.join(__dirname, '../Sources/EzMe/Resources/Tools');
for (const file of fs.readdirSync(folder).filter(f => f.endsWith('.js')).sort()) vm.runInThisContext(fs.readFileSync(path.join(folder, file), 'utf8'), file);
const real = () => crypto.randomInt(2 ** 40) / 2 ** 40;
KD.host.random = real;
KD.host.now = () => new Date(2027, 0, 1, 10, 30, 0);
let bad = 0, done = 0, untried = [];
const fail = (id, words) => { bad++; console.log('WRONG ' + id + ': ' + words); };
const seen = {};
for (const tool of KD.tools) {
  if (!tool.tests.length) untried.push(tool.id);
  for (const [given, wanted] of tool.tests) {
    const values = typeof given === 'object' ? given : { [tool.fields.length ? tool.fields[0].id : 'text']: given };
    const got = KD.run(tool.id, values);
    const out = got.error !== undefined ? 'ERROR ' + got.error + (got.why && got.why !== got.error ? ' (' + got.why + ')' : '') : got.act ? got : got.text;
    done++;
    const ok = typeof wanted === 'function' ? wanted(out) : wanted instanceof RegExp ? wanted.test(typeof out === 'string' ? out : JSON.stringify(out)) : typeof wanted === 'object' ? JSON.stringify(wanted) === JSON.stringify(out) : wanted === out;
    if (!ok) fail(tool.id, JSON.stringify(given).slice(0, 120) + '\n   got    ' + JSON.stringify(out).slice(0, 500) + '\n   wanted ' + String(typeof wanted === 'string' || wanted instanceof RegExp || typeof wanted === 'function' ? wanted : JSON.stringify(wanted)).slice(0, 300));
  }
  // Nothing may crash when it is opened with empty boxes.
  const empty = KD.run(tool.id, {});
  if (empty.why && empty.why !== empty.error) fail(tool.id, 'broke with empty boxes: ' + empty.why);
  if (typeof empty.text === 'string' && /undefined|NaN|\[object/.test(empty.text)) fail(tool.id, 'odd words with empty boxes: ' + empty.text.slice(0, 80));
  const name = tool.name.toLowerCase();
  if (seen[name]) fail(tool.id, 'same name as ' + seen[name]); seen[name] = tool.id;
  if (tool.line.length > 62) fail(tool.id, 'line too long (' + tool.line.length + '): ' + tool.line);
  if (tool.name.length > 32) fail(tool.id, 'name too long: ' + tool.name);
  if (!/^[a-z0-9-]+$/.test(tool.id)) fail(tool.id, 'odd short word');
  // Its own name and its short word have to find it.
  if (tool.hidden) { if (KD.find(tool.id, 40).some(h => h.id === tool.id)) fail(tool.id, 'should not be shown'); } else {
  const place = q => KD.find(q, 40).findIndex(h => h.id === tool.id);
  if (place(tool.id) !== 0) fail(tool.id, 'its short word finds ' + (KD.find(tool.id, 1)[0] || {}).id);
  if (place(tool.name) < 0 || place(tool.name) > 2) fail(tool.id, 'its name finds ' + KD.find(tool.name, 3).map(h => h.id).join(', '));
  }
  // Every spoken example has to lead to this tool.
  const byId = { link: 'https://a.com', site: 'example.com', pages: '1-3', from: { line: '0:05', date: 'today' }, to: { line: '0:09' } };
  const spoken = { unix: { text: '1800000000' }, bases: { text: '255' }, chmod: { text: '755' }, http: { code: '404' }, mime: { ending: 'pdf' }, 'px-rem': { text: '24' }, sum: { text: '3 and 4' }, average: { text: '3 and 4' }, spread: { text: '3 and 4' }, round: { number: '3.456', places: '2' }, roman: { text: '2027' }, pace: { distance: '5', time: '25:00' }, shoes: { size: '42' }, age: { born: '5 March 1990' }, 'hours-decimal': { time: '7:45' }, sign: { name: 'euro' } }[tool.id] || {};
  const sample = { number: '12', choice: null, date: '5 March 2027', time: '9:30', colour: '#ff7a45' };
  for (const line of tool.say) {
    const options = line.replace(/\(([^()|]*)\)/g, '').replace(/\(([^()|]*)\|[^()]*\)/g, '$1').replace(/ +/g, ' ').trim();
    const said = options.replace(/\{(\w+)\}/g, (all, id) => { const f = tool.fields.find(x => x.id === id); if (spoken[id]) return spoken[id]; if (f.kind === 'choice') return f.choices[f.choices.length > 1 && f.id === 'to' ? 1 : 0]; if (tool.id === 'time-zone' || tool.id === 'directions') return f.kind === 'time' ? '3 pm' : f.id === 'from' ? 'London' : 'Tokyo'; if (tool.id === 'world-clock' || tool.id === 'meeting-time') return 'London, Paris'; if (/^(new-whatsapp|new-call)$/.test(tool.id)) return '+44 7700 900123'; const own = byId[id]; return (own && (own[f.kind] || typeof own === 'string' && own)) || sample[f.kind] || 'green tea'; });
    const got = KD.hear(said, false);
    if (!got || got.id !== tool.id) fail(tool.id, 'saying \u201c' + said + '\u201d leads to ' + (got ? got.id : 'nothing'));
  }
}
// A tool's name with what goes in, as people type it.
for (const [words, id, values] of [
  ['loan 5000 7 3', 'loan', { amount: '5000', rate: '7', years: '3' }], ['5000 loan', 'loan', { amount: '5000' }], ['20% add tax', 'add-tax', { rate: '20' }], ['resize picture 800', 'pic-smaller', { size: '800' }], ['resize 800', 'pic-smaller', { size: '800' }],
  ['translate good morning into French', 'translate', { text: 'good morning', to: 'French' }], ['translate french', 'translate', { to: 'French' }], ['password 24', 'password', { length: '24' }], ['qr https://keydo.app', 'qr', { text: 'https://keydo.app' }],
  ['currency 100 USD EUR', 'currency', { from: 'USD', to: 'EUR', amount: '100' }], ['stay awake 90', 'awake', { minutes: '90' }], ['convert picture png', 'pic-convert', { type: 'PNG' }], ['fix spelling teh door', 'spelling', { text: 'teh door' }],
  ['hello there', null], ['my new shortcut', null], ['the meeting is at 5', null], ['I will be there in 20 minutes', null], ['Left half', null], ['send 3 boxes to Emma', null],
]) {
  const got = KD.typed(words); done++;
  if ((got ? got.id : null) !== id || id && JSON.stringify(Object.entries(got.values).sort()) !== JSON.stringify(Object.entries(values).sort())) fail('typed', words + ' gives ' + JSON.stringify(got));
}
for (const [words, id] of [['Screen darker and darker.', 'darker'], ['Make the screen a bit brighter', 'brighter'], ['Translate good morning into French', 'translate'], ['dim the screen', 'darker']]) { const got = KD.hear(words, true); done++; if (!got || got.id !== id) fail('heard', words + ' gives ' + JSON.stringify(got)); }
for (const words of ['Sleep now', 'The screen is darker than before', 'I like this song', 'Stop it', 'Can you make it brighter for the photo']) { const got = KD.hear(words, true); done++; if (got) fail('heard', '\u201c' + words + '\u201d is chat, but gives ' + got.id); }
const groups = {};
for (const tool of KD.tools) groups[tool.group] = (groups[tool.group] || 0) + 1;
console.log(Object.entries(groups).map(([g, n]) => n + ' ' + g).join(', '));
const shown = KD.tools.filter(t => !t.hidden);
const forty = KD.list ? KD.list().filter(t => t.place) : KD.tools.filter(t => t.place);
if (forty.length !== 40) fail('best', forty.length + ' tools on the page instead of 40');
for (const t of forty) { if (!t.line || t.line.length > 30) fail(t.id, 'its line on the tile: ' + t.line); if (t.place === 'Apps' && !t.site) fail(t.id, 'no site for its icon'); }
if (KD.tools.some(t => t.kind === 'ai')) fail('best', 'a tool needs a key');
const deep = shown.filter(t => t.deep).length; if (shown.length - deep !== 121) fail("best", (shown.length - deep) + " tools on the page instead of 121");
console.log(deep + " of them without a tile");
console.log(shown.length + ' tools and ' + (KD.tools.length - shown.length) + ' for voice only, ' + done + ' examples, ' + bad + ' wrong' + (untried.length ? ', without an example: ' + untried.join(' ') : ''));
if (process.argv.includes('-v')) for (const tool of KD.tools) console.log(tool.id + ' | ' + tool.name + ' | ' + tool.line);
process.exit(bad ? 1 : 0);
