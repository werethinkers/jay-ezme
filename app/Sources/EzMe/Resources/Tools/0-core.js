// KeyDo's tool library. Plain JavaScript without a network, run by the Mac's own JavaScriptCore (EzMeToolBox.swift) and by app/tests/tools-test.js.
// A tool is one line: what it is called, what it asks for, and what it does. It gives back words, or says what the Mac should do ({act: ...}).
var KD = (function () {
  'use strict';
  var tools = [], byId = {}, group = '', symbol = '', mine = {}, own = [];
  var host = { now: function () { return new Date(); }, random: Math.random };

  // `missing` means a box is still empty, which is no mistake.
  function Say(words, missing) { this.message = words; this.missing = !!missing; }
  Say.prototype = Object.create(Error.prototype);
  function stop(words) { throw new Say(words); }

  // "bill|Bill|number|50|a,b" -> a box to fill in
  function field(line) {
    var p = line.split('|');
    var made = { id: p[0], name: p[1], kind: p[2] || 'line', value: p[3] || '' };
    if (p[4]) made.choices = p[4].split(p[4].indexOf('~') >= 0 ? '~' : ',');
    if (p[5]) made.hint = p[5];
    return made;
  }
  function start(name, icon) { group = name; symbol = icon; }
  // t(id, name, line, {also, say, f: fields, run, out, ask, s, tests})
  function t(id, name, line, o) {
    if (byId[id]) throw new Error('twice: ' + id);
    var tool = { id: id, name: name, line: line, group: group, symbol: o.s || symbol, also: o.also || '', say: o.say || [], fields: (o.f || []).map(field), out: o.out || 'text', ask: o.ask || '', kind: o.kind || 'js', run: o.run, tests: o.tests || [], live: o.live !== false };
    tools.push(tool); byId[id] = tool;
    return tool;
  }
  // A tool that changes the words you selected or copied.
  function w(id, name, line, run, tests, o) {
    o = o || {};
    return t(id, name, line, { also: o.also, say: o.say, s: o.s, f: ['text|Text|text'].concat(o.f || []), out: o.out || 'paste', tests: tests, run: function (v) { need(v.text, 'Select or copy some text first'); return run(v.text, v); } });
  }

  function need(value, words) { if (value === undefined || value === null || String(value).trim() === '') throw new Say(words, true); return value; }
  // "1,234.50", "$ 99", "1.5k", "12%" -> number
  function num(value, name) {
    var raw = String(value === undefined || value === null ? '' : value).trim();
    if (!raw) throw new Say('Type a number' + (name ? ' for ' + name : ''), true);
    var text = raw.replace(/[\s\u00a0,_'%]/g, '').replace(/[^\d.\-+eEkKmM]/g, '');
    var many = 1, last = /^[-+]?[\d.]+([kKmM])$/.exec(text);
    if (last) { many = /k/i.test(last[1]) ? 1e3 : 1e6; text = text.slice(0, -1); }
    var n = Number(text);
    if (!text || !isFinite(n)) stop('\u201c' + raw + '\u201d is not a number');
    return n * many;
  }
  function whole(value, name, low, high) {
    var n = Math.round(num(value, name));
    if (low !== undefined && n < low) stop((name || 'The number') + ' has to be ' + low + ' or more');
    if (high !== undefined && n > high) stop((name || 'The number') + ' can be ' + high + ' at most');
    return n;
  }
  // Every number in the words, in order.
  function numbers(text) {
    var found = String(text).match(/[-+]?(?:\d{1,3}(?:,\d{3})+|\d+)(?:\.\d+)?|[-+]?\.\d+/g) || [];
    return found.map(function (x) { return Number(x.replace(/,/g, '')); });
  }
  function fmt(n, max) {
    if (!isFinite(n)) stop('That has no answer');
    if (max === undefined) max = 2;
    var small = Math.abs(n) > 0 && Math.abs(n) < Math.pow(10, -max) ? { maximumSignificantDigits: 3 } : { maximumFractionDigits: max };
    var made = n.toLocaleString('en-US', small);
    return made === '-0' ? '0' : made;
  }
  function money(n) { if (!isFinite(n)) stop('That has no answer'); return (Math.round((n + (n < 0 ? -1e-9 : 1e-9)) * 100) / 100).toLocaleString('en-US', { minimumFractionDigits: 2, maximumFractionDigits: 2 }); }
  function lines(text) { return String(text).replace(/\r\n?/g, '\n').split('\n'); }
  function full(text) { return lines(text).map(function (x) { return x.trim(); }).filter(Boolean); }
  function words(text) { return String(text).match(/[\p{L}\p{N}]+(?:['\u2019\-][\p{L}\p{N}]+)*/gu) || []; }
  function rand(n) { return Math.min(n - 1, Math.floor(host.random() * n)); }
  function pick(list) { return list[rand(list.length)]; }
  function mix(list) { var a = list.slice(); for (var i = a.length - 1; i > 0; i--) { var j = rand(i + 1), x = a[i]; a[i] = a[j]; a[j] = x; } return a; }
  function many(n, one, more) { return fmt(n) + ' ' + (n === 1 ? one : more || one + 's'); }
  function chars(text) { return Array.from(String(text)); }
  function enc(x) { return encodeURIComponent(x); }

  // ---- finding and hearing ----
  function plain(text) { return String(text).toLowerCase().normalize('NFD').replace(/[\u0300-\u036f]/g, '').replace(/[\u2019']/g, '').replace(/[^\p{L}\p{N}.%$+#@:\/\-]+/gu, ' ').trim(); }
  function mineOf(tool) { return mine[tool.id] || {}; }
  function nameOf(tool) { return mineOf(tool).name || tool.name; }
  function codeOf(tool) { return mineOf(tool).code || tool.id; }

  var index = null;
  function build() {
    index = tools.concat(own).map(function (tool) {
      var name = plain(nameOf(tool)).replace(/-/g, ' '), code = plain(codeOf(tool));
      return { tool: tool, name: name, code: code, flat: code.replace(/-/g, ' '), parts: name.split(' '), more: plain(tool.name + ' ' + tool.also + ' ' + tool.id.replace(/-/g, ' ') + ' ' + tool.group).split(' '), line: plain(tool.line).split(' '), liked: !!mineOf(tool).liked };
    });
    heard = null;
  }
  // The best matches for a few letters, best first. Every word has to be found somewhere.
  function find(query, most, every) {
    if (!index) build();
    var q = plain(query), flat = q.replace(/-/g, ' '), asked = flat.split(' ').filter(Boolean);
    if (!asked.length) return [];
    var hits = [];
    for (var i = 0; i < index.length; i++) {
      var it = index[i], score = 0, ok = true;
      // Those without a place on the shelf only answer to a voice or a routine.
      if (it.tool.hidden && !every) continue;
      if (it.code === q || it.flat === flat) score = 260; else if (it.name === flat) score = 180; else if (it.code.indexOf(q) === 0 || it.flat.indexOf(flat) === 0) score = 90; else if (it.name.indexOf(flat) === 0) score = 85;
      for (var k = 0; k < asked.length && ok; k++) {
        var a = asked[k], best = 0;
        for (var p = 0; p < it.parts.length; p++) { if (it.parts[p] === a) best = Math.max(best, 30); else if (it.parts[p].indexOf(a) === 0) best = Math.max(best, 22 - Math.min(8, it.parts[p].length - a.length)); }
        if (best < 20) for (p = 0; p < it.more.length; p++) { if (it.more[p] === a) best = Math.max(best, 19); else if (a.length > 1 && it.more[p].indexOf(a) === 0) best = Math.max(best, 11); }
        if (!best && a.length > 2) for (p = 0; p < it.line.length; p++) { if (it.line[p] === a) best = Math.max(best, 7); else if (it.line[p].indexOf(a) === 0) best = Math.max(best, 4); }
        if (!best) ok = false; else score += best;
      }
      // "picture" and "pdf" first show the tools of that group.
      if (flat.length > 2 && it.tool.shelf && it.tool.group.toLowerCase().indexOf(flat) === 0) { score += 100; ok = true; }
      if (score && (ok || score >= 85)) hits.push({ id: it.tool.id, score: score + (it.liked ? 12 : 0) + (it.tool.place ? 6 : 0) - (it.tool.deep ? 14 : 0) - it.parts.length * 0.4 });
    }
    hits.sort(function (a, b) { return b.score - a.score; });
    return hits.slice(0, most || 40);
  }

  // Spoken sentences: "tip on {bill}", "search youtube for {words}". The words between belong to that box.
  // "(this )" may be left out, "(a|b)" is one of the two.
  var heard = null;
  function ready() {
    heard = [];
    tools.concat(own).forEach(function (tool) {
      var said = (mineOf(tool).say ? [mineOf(tool).say] : []).concat(tool.say);
      if (mineOf(tool).name) said.push(mineOf(tool).name);
      said.forEach(function (line, place) {
        var ids = [], own = place === 0 && !!mineOf(tool).say;
        var body = line.toLowerCase().split(/(\{\w+\})/).map(function (bit) {
          var hole = /^\{(\w+)\}$/.exec(bit);
          if (!hole) return bit.replace(/[.*+?^$[\]\\]/g, '\\$&').replace(/\(([^()]*)\)/g, function (all, inside) { return '(?:' + inside + ')' + (inside.indexOf('|') < 0 ? '?' : ''); }).replace(/ /g, '\\s+');
          var box = tool.fields.filter(function (f) { return f.id === hole[1]; })[0];
          if (!box) throw new Error(tool.id + ': no box ' + hole[1]);
          ids.push(box.id);
          return box.kind === 'number' ? '([-+$\u20ac\u00a3\u20b9]?\\s?[\\d][\\d.,]*[km%]?)' : box.kind === 'time' ? '(\\d{1,2}(?:[:.]\\d{2})?\\s?(?:[ap]\\.?m\\.?)?)' : '(.+?)';
        }).join('');
        heard.push({ id: tool.id, ids: ids, rule: new RegExp('^' + body + '$', 'i'), first: ids.length && line.charAt(0) === '{' ? '' : line.toLowerCase().split(/[ ({]/)[0], words: line.replace(/\{\w+\}|\([^()|]*\)/g, ' ').trim().split(/\s+/).length, own: own });
      });
    });
  }
  // What a sentence asks for, or null. `strict` is for words said over another app, where most sentences are meant for that app:
  // there only a clear order counts, one that starts with a verb, a number or the name of a window place.
  var orders = ' make give put turn set take remove fix convert search open show hide start create new translate sum summarize summarise find cut join merge combine split sort count replace change add clean get draw roll flip lock mute unmute read record scan save resize compress crop rotate mirror blur zip unzip rename quit tidy keep shuffle mix reverse insert type paste play pause skip minimise minimize maximise maximize center centre bring film picture move redact format minify shrink encode decode escape pull extract order number transpose explain proofread improve rewrite shorten simplify answer write stay stop restart clear forget run spell round random throw dim ';
  function hear(sentence, strict) {
    if (!heard) ready();
    var text = String(sentence).replace(/[\u2019]/g, "'").trim().replace(/[.?!]+$/, '').replace(/^(?:hey |ok |okay )?(?:keydo[, ]+)?(?:please |can you |could you )?/i, '').replace(/[, ]+please$/i, '').replace(/\s+/g, ' ');
    if (!text || text.length > 400) return null;
    var first = text.toLowerCase().split(' ')[0], best = null, order = /^[\d$\u20ac\u00a3]/.test(first) || orders.indexOf(' ' + first + ' ') >= 0;
    for (var i = 0; i < heard.length; i++) {
      var h = heard[i];
      // Over another app only the tools with a place listen.
      var deep = get(h.id).deep;
      if (strict && deep) continue;
      if (h.first && h.first !== first && first.indexOf(h.first) !== 0) continue;
      if (strict && !h.own && (h.words < 2 && !(h.ids.length > 1) || !order && get(h.id).group !== 'Windows' && !(get(h.id).group === 'This Mac' && !h.ids.length && h.id !== 'sleep'))) continue;
      if (strict && !h.own && get(h.id).kind === 'ai' && get(h.id).out === 'show' && first !== 'write') continue;
      var hit = h.rule.exec(text);
      if (!hit) continue;
      var values = {}, open = 0;
      h.ids.forEach(function (id, k) { values[id] = hit[k + 1].trim(); open += values[id].length; });
      if (strict && open > 120) continue;
      var score = (h.own ? 1000 : 0) + h.words * 10 - open * 0.05 - (deep ? 4 : 0);
      if (best && score <= best.score) continue;
      // "50 dollars to my brother" looks like changing money, until the tool looks at it.
      if (h.ids.length) { var tried = run(h.id, values); if (tried.error && !tried.missing) continue; }
      best = { id: h.id, values: values, score: score };
    }
    return best ? { id: best.id, values: best.values } : null;
  }

  // The name of a tool and then what goes in: "tip 84 20", "smaller 800", "translate good morning", "84 tip". For words that were typed, not said.
  var little = ' in into to of on for by at with and from the a an is = ';
  var tongues = ' english spanish french german italian portuguese dutch polish czech slovak hungarian romanian bulgarian greek turkish russian ukrainian swedish danish norwegian finnish icelandic irish welsh croatian serbian slovenian estonian latvian lithuanian arabic hebrew persian urdu hindi marathi gujarati punjabi bengali tamil telugu kannada malayalam nepali sinhala chinese mandarin cantonese japanese korean vietnamese thai indonesian malay filipino tagalog swahili zulu afrikaans amharic hausa yoruba latin catalan basque galician armenian georgian kazakh mongolian burmese khmer lao ';
  function fits(tool, rest, figures) {
    var left = rest.slice(), values = {}, given = 0;
    function trim() { while (left.length && little.indexOf(' ' + left[0].toLowerCase() + ' ') >= 0) left.shift(); while (left.length && little.indexOf(' ' + left[left.length - 1].toLowerCase() + ' ') >= 0) left.pop(); }
    tool.fields.forEach(function (f) {
      if (!f.choices || f.kind === 'number') return;
      // The first one in the words belongs to the first box, and a longer one goes before a shorter one.
      var all = f.choices.slice().sort(function (a, b) { return b.length - a.length; });
      for (var i = 0; i < left.length; i++) for (var c = 0; c < all.length; c++) {
        var want = all[c].toLowerCase().split(' ');
        if (i + want.length <= left.length && want.every(function (x, k) { return left[i + k].toLowerCase() === x; })) { left.splice(i, want.length); values[f.id] = all[c]; given++; return; }
      }
    });
    // "20%" goes to the box for per cent.
    var share = tool.fields.filter(function (f) { return f.kind === 'number' && f.name.indexOf('%') >= 0; })[0];
    if (share) for (var s = 0; s < left.length; s++) if (/^\d[\d.]*%$/.test(left[s])) { values[share.id] = left[s].slice(0, -1); left.splice(s, 1); given++; break; }
    tool.fields.forEach(function (f) {
      if (f.kind !== 'number' || values[f.id] !== undefined) return;
      for (var i = 0; i < left.length; i++) if (/^[-+]?[$\u20ac\u00a3\u20b9]?\d[\d.,]*[km%]?$/i.test(left[i])) { values[f.id] = left[i].replace(/[$\u20ac\u00a3\u20b9%]/g, ''); left.splice(i, 1); given++; return; }
    });
    trim();
    // "translate french" and "translate good morning into French".
    if (tool.id === 'translate' && left.length && tongues.indexOf(' ' + left[left.length - 1].toLowerCase() + ' ') >= 0) { var tongue = left.pop(); values.to = tongue.charAt(0).toUpperCase() + tongue.slice(1).toLowerCase(); given++; trim(); }
    if (left.length) {
      var box = tool.fields.filter(function (f) { return f.kind !== 'files' && f.kind !== 'number' && !f.choices && values[f.id] === undefined && !(f.kind === 'time' && !/\d/.test(left.join(' '))); })[0];
      if (!box || figures) return null;
      values[box.id] = left.join(' '); given++;
    }
    if (!given) return null;
    var tried = run(tool.id, values);
    return tried.error && !tried.missing ? null : values;
  }
  function typed(words) {
    if (!index) build();
    var all = String(words).trim().split(/\s+/), n = all.length;
    if (n < 2 || n > 60) return null;
    function named(head) { var q = plain(head), flat = q.replace(/-/g, ' '); return index.filter(function (it) { return it.code === q || it.flat === flat || it.name === flat; }).map(function (it) { return it.tool; }); }
    function first(list, rest, figures) { for (var i = 0; i < list.length; i++) { var v = fits(list[i], rest, figures); if (v) return { id: list[i].id, values: v }; } return null; }
    var made = null, k;
    for (k = Math.min(n - 1, 6); k > 0 && !made; k--) made = first(named(all.slice(0, k).join(' ')), all.slice(k));
    var figures = /^[-+]?[$\u20ac\u00a3\u20b9]?\d/;
    if (!made && figures.test(all[0])) for (k = 1; k < n && !made; k++) made = first(named(all.slice(k).join(' ')), all.slice(0, k));
    // Not the exact name: only with a number after it, or every sentence would find a tool.
    if (!made) for (k = Math.min(n - 1, 4); k > 0 && !made; k--) if (figures.test(all[k])) made = first(find(all.slice(0, k).join(' '), 6).map(function (h) { return get(h.id); }), all.slice(k), true);
    return made;
  }

  function get(id) { return byId[id] || own.filter(function (x) { return x.id === id; })[0]; }
  function run(id, values) {
    var tool = get(id);
    if (!tool) return { error: 'This tool is not here any more' };
    var full = {};
    tool.fields.forEach(function (f) { var kept = (mineOf(tool).values || {})[f.id]; full[f.id] = values && values[f.id] !== undefined && values[f.id] !== '' ? values[f.id] : kept !== undefined && kept !== '' ? kept : f.value; });
    if (values) for (var k in values) if (full[k] === undefined) full[k] = values[k];
    try {
      var made = tool.run(full);
      return typeof made === 'object' && made !== null ? made : { text: String(made) };
    } catch (e) { return { error: e instanceof Say ? e.message : 'That did not work with these words', why: String(e && e.message), missing: e instanceof Say && e.missing }; }
  }
  function card(tool) {
    var m = mineOf(tool);
    return { id: tool.id, name: tool.name, line: tool.line, group: tool.group, symbol: tool.symbol, also: tool.also, say: tool.say.slice(0, 3), fields: tool.fields, out: tool.out, ask: tool.ask, kind: tool.kind, live: tool.live, hidden: !!tool.hidden, deep: !!tool.deep, own: own.indexOf(tool) >= 0, place: tool.place, site: tool.site, rank: tool.rank };
  }

  // Tools a person made: an instruction for AI, a website, words to paste, a few tools in a row, or one of their Apple Shortcuts.
  function keep(list) {
    own = (list || []).map(function (x) {
      var fields = x.kind === 'chain' || x.kind === 'words' && x.body.indexOf('{words}') < 0 ? [] : [field('text|Words|text')];
      return { id: x.id, name: x.name, line: x.line || 'Made by you', group: 'Yours', symbol: x.symbol || 'star', also: x.also || '', say: x.kind === 'web' || x.kind === 'words' ? [x.name.toLowerCase()].concat(fields.length ? [x.name.toLowerCase() + ' {text}'] : []) : [x.name.toLowerCase()], fields: fields, out: x.kind === 'ai' || x.kind === 'words' ? 'paste' : 'none', ask: '', kind: x.kind === 'ai' ? 'ai' : x.kind === 'web' ? 'web' : 'js', live: false, tests: [],
        run: function (v) {
          var said = v.text || '';
          if (x.kind === 'web') return { act: 'web', url: x.body.replace(/\{words\}/g, enc(said)) };
          if (x.kind === 'ai') { need(said, 'Select or copy some text first'); return { act: 'ai', prompt: x.body.indexOf('{words}') >= 0 ? x.body.replace(/\{words\}/g, function () { return said; }) : x.body + '\n\n' + said }; }
          if (x.kind === 'shortcut') return { act: 'mac', do: 'shortcut', name: x.body, text: said };
          if (x.kind === 'chain') return { act: 'chain', steps: x.steps || [] };
          return { text: x.body.replace(/\{words\}/g, function () { return said; }).replace(/\{date\}/g, host.now().toLocaleDateString('en-GB', { day: 'numeric', month: 'long', year: 'numeric' })) };
        } };
    });
    index = null; heard = null;
  }

  // Every tool with its own examples. The page test runs this on the Mac, in the Mac's own JavaScript.
  function check() {
    var before = host.now, region = host.region, wrong = [], done = 0;
    host.region = 'US'; host.now = function () { return new Date(2027, 0, 1, 10, 30, 0); };
    tools.forEach(function (tool) {
      tool.tests.forEach(function (one) {
        var given = one[0], wanted = one[1], values = typeof given === 'object' ? given : {};
        if (typeof given !== 'object') values[tool.fields.length ? tool.fields[0].id : 'text'] = given;
        var got = run(tool.id, values), out = got.error !== undefined ? 'ERROR ' + got.error : got.act ? got : got.text, text = typeof out === 'string' ? out : JSON.stringify(out), ok;
        done++;
        try { ok = typeof wanted === 'function' ? wanted(out) : wanted instanceof RegExp ? wanted.test(text) : typeof wanted === 'object' ? JSON.stringify(wanted) === text : wanted === out; } catch (e) { ok = false; }
        if (!ok) wrong.push(tool.id + ' gave ' + text.slice(0, 90));
      });
    });
    host.now = before; host.region = region;
    return { tools: tools.length, done: done, wrong: wrong };
  }
  // What is shown: groups of tools with the names people see. Everything else leaves the library, and `quiet` ones stay for voice and routines.
  // `forty` is the page: the big apps and what KeyDo does itself, each with its own short line. They come first when something is looked for.
  function best(list, quiet, forty) {
    var kept = [], rank = 0;
    list.forEach(function (part) {
      part[2].forEach(function (one) {
        var tool = byId[one[0]];
        if (!tool || kept.indexOf(tool) >= 0) throw new Error('best: ' + one[0]);
        tool.also += ' ' + tool.name + ' ' + tool.line; tool.name = one[1]; tool.line = one[2] || ''; tool.group = part[0]; tool.shelf = part[1];
        kept.push(tool);
      });
    });
    forty.forEach(function (part) {
      part[1].forEach(function (one) {
        var tool = byId[one[0]];
        if (!tool || tool.place) throw new Error('forty: ' + one[0]);
        if (kept.indexOf(tool) < 0) { tool.group = part[0]; kept.push(tool); }
        tool.also += ' ' + tool.name + ' ' + tool.line; tool.name = one[1]; tool.line = one[2] || ''; tool.site = one[3]; tool.place = part[0]; tool.rank = ++rank;
      });
    });
    quiet.forEach(function (id) { var tool = byId[id]; if (!tool) throw new Error('quiet: ' + id); tool.hidden = true; kept.push(tool); });
    // The rest has no tile and is in no list. Typing its name or saying it clearly still finds it, after everything above.
    tools.forEach(function (tool) { if (kept.indexOf(tool) < 0 && !tool.gone && tool.kind !== 'ai' && tool.fields.length + tool.say.length) { tool.deep = true; kept.push(tool); } });
    tools.length = 0;
    kept.forEach(function (tool) { tools.push(tool); });
    index = null; heard = null;
  }
  function drop(id) { for (var i = tools.length - 1; i >= 0; i--) if (tools[i].id === id) tools.splice(i, 1); delete byId[id]; }
  // The web tools with a sample in them, to see if every address is still there.
  function addresses() { return tools.filter(function (x) { return x.kind === 'web'; }).map(function (x) { var one = x.tests[0]; if (!one) return null; var v = typeof one[0] === 'object' ? one[0] : {}; if (typeof one[0] !== 'object') v[x.fields.length ? x.fields[0].id : 'text'] = one[0]; var r = run(x.id, v); return r.url && /^https/.test(r.url) ? [x.id, r.url] : null; }).filter(Boolean); }

  return {
    checkJSON: function () { return JSON.stringify(check()); }, addressesJSON: function () { return JSON.stringify(addresses()); },
    host: host, tools: tools, start: start, t: t, w: w, stop: stop, need: need, num: num, whole: whole, numbers: numbers, fmt: fmt, money: money, lines: lines, full: full, words: words, rand: rand, pick: pick, mix: mix, many: many, chars: chars, enc: enc,
    find: find, hear: hear, run: run, get: get, keep: keep, best: best, drop: drop,
    change: function (all) { mine = all || {}; index = null; heard = null; },
    // What the app calls: words in, words out.
    listJSON: function () { return JSON.stringify(tools.concat(own).map(card)); },
    runJSON: function (id, values) { return JSON.stringify(run(id, JSON.parse(values || '{}'))); },
    typed: typed, typedJSON: function (words) { var h = typed(words); return h ? JSON.stringify(h) : ''; },
    findJSON: function (query, most, every) { return JSON.stringify(find(query, most, every)); },
    hearJSON: function (sentence, strict) { var h = hear(sentence, strict); return h ? JSON.stringify(h) : ''; },
    changeJSON: function (all, list) { mine = JSON.parse(all || '{}'); keep(JSON.parse(list || '[]')); }
  };
})();
