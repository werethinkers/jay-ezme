// KeyDo cards. Eight original ideas, each drawn by code for one name.
// KeyDoCard.set({design, occasion, name, message, from, photo, face, size, tone, lang, who, seed, date}) draws one and resolves when it is ready.
// Rules: the name changes the picture, two to four flat inks, no gradients, no glow, no idea used twice.
const W = 1080, TAU = Math.PI * 2;
const SIZES = { status: 1920, post: 1350, square: 1080 };

// ---------- small tools ----------
const hash = s => { let h = 2166136261; for (const c of String(s)) { h ^= c.codePointAt(0); h = Math.imul(h, 16777619); } return h >>> 0; };
const rng = s => { let a = hash(s); return () => { a = (a + 0x6D2B79F5) | 0; let t = Math.imul(a ^ (a >>> 15), 1 | a); t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t; return ((t ^ (t >>> 14)) >>> 0) / 4294967296; }; };
const n1 = v => Math.round(v * 10) / 10;
const esc = s => String(s ?? '').replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');
const pick = (r, list) => list[Math.floor(r() * list.length)];
/// Smooth noise around a circle or along a line, from -1 to 1.
const wave = (r, count) => { const v = Array.from({ length: count }, () => r() * 2 - 1); return t => { const x = ((t % 1) + 1) % 1 * count, i = Math.floor(x), f = x - i, k = f * f * (3 - 2 * f); return v[i % count] * (1 - k) + v[(i + 1) % count] * k; }; };
const poly = p => 'M' + p.map(q => n1(q[0]) + ' ' + n1(q[1])).join('L') + 'Z';
const curve = (p, closed) => { // a smooth line through points
  let d = `M${n1(p[0][0])} ${n1(p[0][1])}`; const n = p.length, at = i => closed ? p[(i + n) % n] : p[Math.max(0, Math.min(n - 1, i))];
  for (let i = 0; i < (closed ? n : n - 1); i++) { const a = at(i - 1), b = at(i), c = at(i + 1), e = at(i + 2); d += `C${n1(b[0] + (c[0] - a[0]) / 6)} ${n1(b[1] + (c[1] - a[1]) / 6)} ${n1(c[0] - (e[0] - b[0]) / 6)} ${n1(c[1] - (e[1] - b[1]) / 6)} ${n1(c[0])} ${n1(c[1])}`; }
  return d + (closed ? 'Z' : '');
};
/// A pen or marker line with the thickness of a real one.
const pen = (pts, size, o = {}) => {
  const out = KDPen.getStroke(pts, { size, thinning: 0.35, smoothing: 0.6, streamline: 0.35, simulatePressure: true, start: { taper: 0 }, end: { taper: 0 }, ...o });
  if (out.length < 3) return '';
  let d = `M${n1(out[0][0])} ${n1(out[0][1])}Q`; out.forEach((a, i) => { const b = out[(i + 1) % out.length]; d += `${n1(a[0])} ${n1(a[1])} ${n1((a[0] + b[0]) / 2)} ${n1((a[1] + b[1]) / 2)} `; });
  return d + 'Z';
};
/// The same line drawn by a hand: a little unsteady.
const shaky = (r, pts, amount, step = 16) => {
  const out = []; for (let i = 0; i < pts.length - 1; i++) { const [a, b] = [pts[i], pts[i + 1]], L = Math.hypot(b[0] - a[0], b[1] - a[1]), k = Math.max(1, Math.round(L / step)); for (let j = 0; j < k; j++) out.push([a[0] + (b[0] - a[0]) * j / k, a[1] + (b[1] - a[1]) * j / k]); }
  out.push(pts[pts.length - 1]); const wx = wave(r, Math.max(3, Math.round(out.length / 5))), wy = wave(r, Math.max(3, Math.round(out.length / 5)));
  return out.map((p, i) => [p[0] + wx(i / out.length * 0.98) * amount, p[1] + wy(i / out.length * 0.98) * amount]);
};
const arc = (cx, cy, rx, ry, a0, a1, n = 40) => Array.from({ length: n + 1 }, (_, i) => { const a = a0 + (a1 - a0) * i / n; return [cx + Math.cos(a) * rx, cy + Math.sin(a) * ry]; });
const path = (d, fill, more = '') => `<path d="${d}" fill="${fill}" ${more}/>`;
const line = (d, stroke, w, more = '') => `<path d="${d}" fill="none" stroke="${stroke}" stroke-width="${w}" stroke-linecap="round" stroke-linejoin="round" ${more}/>`;
const rect = (x, y, w, h, f, more = '') => `<rect x="${n1(x)}" y="${n1(y)}" width="${n1(w)}" height="${n1(h)}" fill="${f}" ${more}/>`;
const sheet = (inner, H, defs = '') => `<svg width="${W}" height="${H}" viewBox="0 0 ${W} ${H}" xmlns="http://www.w3.org/2000/svg"><defs>${defs}</defs>${inner}</svg>`;

// ---------- words on the card ----------
const F = { rozha: "Rozha,serif", khand: "Khand,sans-serif", hand: "Reenie,Kalam,cursive", kalam: "Kalam,cursive", bowlby: "Bowlby,Modak,sans-serif", bowlbyText: "Bowlby,Khand,sans-serif", londrinaText: "Londrina,Khand,sans-serif", marker: "Marker,Kalam,cursive", londrina: "Londrina,Modak,sans-serif", courier: "Courier,Khand,monospace", inknut: "Inknut,serif", grace: "Grace,Kalam,cursive" };
const ruler = document.createElement('canvas').getContext('2d');
const wide = (text, font, size, weight = 400) => { ruler.font = `${weight} 100px ${font}`; return ruler.measureText(text).width * size / 100; };
/// The largest size, up to max, at which the text fits the width.
const sized = (text, font, max, room, weight = 400) => Math.min(max, max * room / Math.max(1, wide(text, font, max, weight)));
const wrap = (text, font, size, room, weight = 400) => { const rows = []; for (const part of String(text).split('\n')) { let row = ''; for (const w of part.split(/\s+/)) { const next = row ? row + ' ' + w : w; if (row && wide(next, font, size, weight) > room) { rows.push(row); row = w; } else row = next; } rows.push(row); } return rows; };
/// Wraps to at most `most` lines, smaller letters when it has to, then evens the lines out: the narrowest width that keeps the same number of them.
const block = (text, font, size, room, most, weight = 400) => {
  const widest = Math.max(...String(text).split(/\s+/).map(w => wide(w, font, 100, weight))) / 100; let s = Math.min(size, room / Math.max(0.01, widest)), rows = wrap(text, font, s, room, weight); while (rows.length > most && s > 22) { s *= 0.95; rows = wrap(text, font, s, room, weight); }
  for (let k = 0.97; k > 0.5 && rows.length > 1 && room * k > widest * s; k -= 0.03) { const next = wrap(text, font, s, room * k, weight); if (next.length > rows.length) break; rows = next; }
  return { rows, size: s };
};
const deva = t => /[\u0900-\u097f]/.test(t);
const say = (text, x, y, size, font, fill, o = {}) => text ? `<text x="${n1(x)}" y="${n1(y)}" font-family="${font}" font-size="${n1(size)}" font-weight="${o.w || 400}" fill="${fill}" text-anchor="${o.a || 'start'}" ${o.ls ? `letter-spacing="${o.ls}"` : ''} ${o.t ? `transform="${o.t}"` : ''} ${o.more || ''}>${esc(text)}</text>` : '';
const says = (b, x, y, gap, font, fill, o = {}) => b.rows.map((row, i) => say(row, x, y + i * b.size * gap, b.size, font, fill, o)).join('');
/// Ink that did not take evenly: tiny gaps and soft edges.
const worn = (id, seed, much = 0.55, rough = 3, size = 0.035) => `<filter id="${id}" x="-5%" y="-5%" width="110%" height="110%"><feTurbulence type="fractalNoise" baseFrequency="${size}" numOctaves="3" seed="${seed}" result="n"/><feDisplacementMap in="SourceGraphic" in2="n" scale="${rough}" result="d"/><feColorMatrix in="n" type="matrix" values="0 0 0 0 0  0 0 0 0 0  0 0 0 0 0  0 0 0 -9 ${n1(9 * much + 1)}" result="m"/><feComposite in="d" in2="m" operator="in"/></filter>`;

const DESIGNS = {};

// ---------- 1. Red-letter day: a tear-off calendar, and the day is printed in red ----------
DESIGNS.calendar = {
  own: ['We marked your day in red. Office has not agreed yet.', 'आपका दिन लाल रंग में। दफ़्तर अभी नहीं माना।'],
  faces: [['Rozha', 400], ['Khand', 500], ['Khand', 700], ['Reenie', 400], ['Kalam', 400]],
  tones: [['#E8E6DD', '#C4161C', '#1A1918', '#CFCBBD'], ['#DCE6EA', '#C2182B', '#152330', '#BCCAD0'], ['#F3D9D3', '#B3122A', '#2A1214', '#DEBDB5']],
  draw(c, p, H, r) {
    const [paper, red, ink, under] = p, d = c.date, day = d.getDate(), month = d.getMonth(), year = d.getFullYear(), sq = H < 1200, tall = H > 1500;
    const M = c.hi ? ['जनवरी', 'फ़रवरी', 'मार्च', 'अप्रैल', 'मई', 'जून', 'जुलाई', 'अगस्त', 'सितंबर', 'अक्टूबर', 'नवंबर', 'दिसंबर'] : ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];
    const D = c.hi ? ['रविवार', 'सोमवार', 'मंगलवार', 'बुधवार', 'गुरुवार', 'शुक्रवार', 'शनिवार'] : ['Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday'];
    const S = c.hi ? ['र', 'सो', 'मं', 'बु', 'गु', 'शु', 'श'] : ['S', 'M', 'T', 'W', 'T', 'F', 'S'];
    let s = rect(0, 0, W, H, paper);
    // The metal strip that holds the pad, and what is left of yesterday's sheet under it.
    const strip = sq ? 58 : 76, torn = [[0, strip - 4]]; const deep = wave(r, 9), fine = wave(r, 60);
    for (let x = 0; x <= W; x += 9) torn.push([x, strip + 26 + deep(x / W) * 20 + fine(x / W) * 9 + r() * 5]); torn.push([W, strip - 4]);
    s += path(poly(torn.map(q => [q[0], q[1] + 7])), under) + path(poly(torn), '#FBFAF6') + rect(0, 0, W, strip, ink) + [270, 810].map(x => rect(x - 46, strip * 0.42, 92, 9, paper, 'rx="4.5"')).join('');
    // The number, cut by the left edge.
    const num = String(day), top = strip + (sq ? 96 : tall ? 170 : 126), numH = sq ? 400 : tall ? 830 : 610; ruler.font = `400 1000px ${F.rozha}`; const m = ruler.measureText(num), cap = m.actualBoundingBoxAscent, left = -m.actualBoundingBoxLeft, real = m.actualBoundingBoxRight + m.actualBoundingBoxLeft;
    let size = numH / cap * 1000; const room = W + (num.length > 1 ? 40 : -300); if (real * size / 1000 > room) size = room / real * 1000;
    const base = top + 30 + numH, x = -left * size / 1000 - (num.length > 1 ? 78 : 60);
    s += `<g style="mix-blend-mode:multiply">${say(num, x + 4, base + 3, size, F.rozha, red)}</g>`;
    // Month and weekday run down the right side of the number, or above it.
    const head = sq ? 52 : 62; s += say(`${D[d.getDay()]}`, 60, top, head, F.khand, ink, { w: 700 }) + say(`${M[month]} ${year}`, W - 60, top, head, F.khand, ink, { w: 700, a: 'end' }) + rect(60, top + 20, W - 120, 4, ink);
    // The holiday slot.
    const y = base + (sq ? 92 : tall ? 170 : 124), title = c.day, ts = block(title, F.rozha, sq ? 92 : 118, 960, 1); s += says(ts, 58, y, 1, F.rozha, red);
    // The month, small, with a pen ring round the day.
    const cw = sq ? 50 : 58, rh = sq ? 39 : tall ? 58 : 44, gx = W - 60 - cw * 7, from = c.week, first = (new Date(year, month, 1).getDay() - from + 7) % 7, days = new Date(year, month + 1, 0).getDate(), rows = Math.ceil((first + days) / 7), gy = H - (sq ? 40 : tall ? 170 : 58) - rows * rh, fs = sq ? 30 : 36; let ring = '';
    for (let i = 0; i < 7; i++) { const d = (i + from) % 7; s += say(S[d], gx + cw * (i + 0.5), gy - 12, fs * 0.92, F.khand, d ? ink : red, { w: 700, a: 'middle' }); }
    for (let i = 1; i <= days; i++) { const k = first + i - 1, cx = gx + cw * (k % 7 + 0.5), cy = gy + rh * Math.floor(k / 7) + rh * 0.76; s += say(String(i), cx, cy, fs, F.khand, (k + from) % 7 === 0 || i === day ? red : ink, { w: i === day ? 700 : 500, a: 'middle' }); if (i === day) { const q = shaky(r, arc(cx, cy - fs * 0.33, cw * 0.68, rh * 0.78, -1.9, -1.9 + TAU * 1.13, 44).map((v, j) => [v[0] + j * 0.12, v[1] - j * 0.1]), 2.4); ring = path(pen(q, 6.5), ink); } }
    s += ring;
    const b = block(c.msg, F.khand, sq ? 42 : 52, gx - 60 - 50, sq ? 4 : 5, 500), my = tall ? gy + 8 : y + (sq ? 66 : 92);
    s += says(b, 60, my, 1.12, F.khand, ink, { w: 500 });
    if (c.from) s += say(c.from, 58, Math.max(my + b.rows.length * b.size * 1.12 + (sq ? 24 : 50), H - (sq ? 52 : tall ? 178 : 74)), sq ? 72 : 92, F.hand, ink);
    return sheet(s, H);
  },
};

// ---------- 2. Rough draft: three openings crossed out, the fourth one stays ----------
DESIGNS.draft = {
  always: true,
  own: ['This took four tries and one whole pen.', 'चार बार लिखा, तब जाकर ठीक लगा।'],
  faces: [['Reenie', 400], ['Kalam', 400]],
  tones: [['#F1F4F6', '#1F3FA8', '#C81E25', '#C3D3E2'], ['#FBF6C9', '#23262B', '#C8321E', '#D6D4A2'], ['#E4EFE6', '#1B4D3E', '#B8362B', '#B5CDBB']],
  draw(c, p, H, r) {
    const [paper, ink, red, rule] = p, sq = H < 1200, tall = H > 1500, gap = sq ? 92 : tall ? 128 : 112, start = sq ? 128 : tall ? 330 : 172; let s = rect(0, 0, W, H, paper);
    for (let y = start; y < H + gap; y += gap) s += rect(0, y, W, 3, rule); for (let y = start - gap; y > 20; y -= gap) s += y > 90 ? rect(0, y, W, 3, rule) : '';
    s += rect(132, 0, 3, H, red, 'opacity=".55"') + rect(140, 0, 3, H, red, 'opacity=".55"');
    const hand = F.hand, k = c.hi ? 0.62 : 1, big = (sq ? 122 : 150) * k, name = c.name;
    const tries = c.hi
      ? [name ? `आदरणीय ${name} जी,` : 'आदरणीय महोदय,', 'इस शुभ अवसर पर हम सब की ओर से', name ? `ओए ${name}!!` : 'ओए!!']
      : [name ? pick(r, [`Esteemed ${name},`, `Dear Sir/Madam ${name},`, `Attention: ${name}`]) : 'Dear Sir/Madam,', pick(r, ['On this most joyous occasion we', 'I hope this card finds you in good h', 'It is with great pleasure that we wi']), name ? pick(r, [`Yo ${name}!!`, name.length < 7 ? `${name} ${name} ${name}!` : `Hi ${name}!!`, `Hello hello ${name},`]) : pick(r, ['Yo!!', 'Hello hello,'])];
    const strike = (x0, x1, y, h, kind) => {
      if (kind === 0) return path(pen(shaky(r, [[x0 - 14, y - h * 0.2], [x1 + 24, y - h * 0.3]], 7), 8), ink) + path(pen(shaky(r, [[x1 + 12, y - h * 0.13], [x0 + 20, y - h * 0.08]], 8), 7), ink);
      if (kind === 1) { const q = []; const n = Math.max(6, Math.round((x1 - x0) / 34)); for (let i = 0; i <= n; i++) q.push([x0 + (x1 - x0) * i / n + (r() - 0.5) * 12, y - h * (i % 2 ? 0.42 + r() * 0.08 : 0.02 - r() * 0.06)]); return path(pen(shaky(r, q, 4), 7), ink); }
      const loops = []; const n = Math.round((x1 - x0) / 5); for (let i = 0; i <= n; i++) { const a = i * 0.62; loops.push([x0 + (x1 - x0) * i / n + Math.cos(a) * 26, y - h * 0.2 + Math.sin(a) * h * 0.22 * (0.8 + r() * 0.3)]); } return path(pen(loops, 6), ink);
    };
    const kinds = [0, 1, 2].sort(() => r() - 0.5); let y = start - 8;
    tries.forEach((t, i) => { const size = i === 1 ? big * 0.94 : Math.max(big * 0.72, sized(t, hand, big, 820)), x = 176 + [0, 14, 70][i] + r() * 16, end = Math.min(W + 40, x + wide(t, hand, size)); const tilt = (r() - 0.5) * 2.2; s += `<g transform="rotate(${n1(tilt)} ${x} ${n1(y)})">${say(t, x, y, size, hand, ink)}${strike(x, end, y, size * (c.hi ? 1 : 0.86), kinds[i])}</g>`; y += gap; });
    // The one that stays.
    const words = c.name || c.greet, one = deva(words) ? 210 : [...words].length < 4 ? 440 : 360, fs = sized(words, hand, sq ? one * 0.8 : one, 850); y += (sq ? 0.55 : tall ? 1.4 : 1) * gap; const lift = Math.max(0, fs * 0.6 - gap * 1.05); y += lift;
    s += `<g transform="rotate(-2.4 170 ${n1(y)})">${say(words, 168, y, fs, hand, red)}${say(words, 169.5, y + 1, fs, hand, red)}</g>`;
    y += gap * (sq ? 1 : 1.12); const after = c.name ? c.greet.charAt(0).toLowerCase() + c.greet.slice(1) + '.' : '', as = sized(after, hand, (sq ? 120 : 146) * k, 800); if (after) s += say(c.hi ? c.greet : after, 180, y, as, hand, ink) + say(c.hi ? c.greet : after, 181, y, as, hand, ink);
    const b = block(c.msg, hand, (sq ? 72 : 88) * (c.hi ? 0.66 : 1), 800, 3); y += gap * (sq ? 0.95 : 1.05); b.rows.forEach((row, i) => { s += say(row, 180, y + i * gap * (sq ? 0.78 : 0.86), b.size, hand, ink); });
    if (c.from) s += say(c.from, W - 90, Math.min(H - (sq ? 34 : tall ? 220 : 54), y + (b.rows.length - 1) * gap * 0.86 + gap * 1.12), (sq ? 84 : 108) * k, hand, ink, { a: 'end', t: `rotate(-3 ${W - 90} ${n1(H - 60)})` });
    return sheet(s, H);
  },
};

// ---------- 3. Too big for the card: the name cut from paper, larger than the sheet ----------
DESIGNS.big = {
  always: true,
  own: ['Your name did not fit. We are getting a bigger card.', 'नाम कार्ड से बड़ा निकला।'],
  faces: [['Bowlby', 400], ['Modak', 400], ['Khand', 700]],
  tones: [['#F6C21C', '#0B4F3A'], ['#F4A6B8', '#7A1330'], ['#BFE3EE', '#C7330F']],
  draw(c, p, H, r) {
    const [ground, cut] = p; let s = rect(0, 0, W, H, ground);
    const plain = (c.name || c.greet).normalize('NFD').replace(/[\u0300-\u036f]/g, '').toUpperCase(), latin = /^[A-Z0-9&'’.\- ]+$/.test(plain);
    const letters = w => latin ? [...w].filter(ch => CUT[ch]) : (Intl.Segmenter ? [...new Intl.Segmenter('hi', { granularity: 'grapheme' }).segment(w)].map(q => q.segment) : [...w]);
    const weight = ch => latin ? Math.max(0.5, Math.min(1.25, CUT[ch].w)) : 0.8 + 0.25 * Math.min(2, [...ch].length - 1);
    const words = plain.split(/\s+/).reduce((l, w) => { if (w === '&' && l.length) l[l.length - 1] += w; else l.push(w); return l; }, []).map(letters).filter(w => w.length), total = words.flat().length;
    // Rows of letters. The number of rows is the one that bends the letters least.
    const cost = rows => { let q = 0; const h = H / rows.length; rows.forEach(row => { const w = W / row.reduce((a, ch) => a + weight(ch), 0); q += Math.abs(Math.log(w / h)) ** 1.6 * row.length; }); return q / total; };
    const split = (w, n) => { const out = []; let i = 0; for (let k = 0; k < n; k++) { const take = Math.ceil((w.length - i) / (n - k)); out.push(w.slice(i, i + take)); i += take; } return out.filter(q => q.length); };
    let best = null; const tryRows = n => { const per = total / n, rows = words.length > 1 ? words.flatMap(w => split(w, Math.max(1, Math.round(w.length / per)))) : split(words[0], n), v = cost(rows); if (!best || v < best.v) best = { v, rows }; };
    for (let n = 1; n <= Math.min(total, 9); n++) tryRows(n);
    const rows = best.rows, text = 'TEXT', last = rows[rows.length - 1], sum = last.reduce((a, ch) => a + weight(ch), 0);
    // What is left over in the last row is all the room the words get.
    const need = Math.max(0.42 * W, 420), share = need / (W - need) * sum; last.push(text);
    const sizeOf = ch => ch === text ? share : weight(ch), bleed = latin ? 46 : 14, L = -bleed, R = W + bleed, T = -bleed * 0.8, B = H + bleed * 0.8;
    const hs = rows.map(() => 0.9 + r() * 0.24), least = (H < 1200 ? 370 : 430) / (B - T); let ht = hs.reduce((a, b) => a + b, 0); if (hs.length > 1 && hs[hs.length - 1] / ht < least) { hs[hs.length - 1] = least * (ht - hs[hs.length - 1]) / (1 - least); ht = hs.reduce((a, b) => a + b, 0); } const ys = [T]; hs.forEach(h => ys.push(ys[ys.length - 1] + (B - T) * h / ht)); ys[ys.length - 1] = B;
    // Every row line is one bent edge shared by the letters above and below it.
    const edge = ys.map((y, i) => i === 0 || i === ys.length - 1 ? () => y : (w => x => y + w(x / W) * H * 0.028 + (x / W - 0.5) * (r0 => r0)(0))(wave(r, 4)));
    const slope = ys.map((_, i) => i === 0 || i === ys.length - 1 ? 0 : (r() - 0.5) * H * 0.05), yAt = (i, x) => edge[i](x) + slope[i] * (x / W - 0.5);
    let words2 = '';
    rows.forEach((row, i) => {
      const unit = (R - L) / row.reduce((a, ch) => a + sizeOf(ch), 0); let x = L; const cuts = [[L, L]]; row.forEach((ch, j) => { x += sizeOf(ch) * unit; const lean = (r() - 0.5) * 54; cuts.push(j === row.length - 1 ? [R, R] : [x + lean, x - lean]); });
      row.forEach((ch, j) => {
        const [tl, bl] = cuts[j], [tr, br] = cuts[j + 1], g = 11, quad = (u, v) => { const xt = tl + g + (tr - tl - 2 * g) * u, xb = bl + g + (br - bl - 2 * g) * u, x = xt + (xb - xt) * v, a = yAt(i, x) + g, b = yAt(i + 1, x) - g; return [x, a + (b - a) * v]; };
        if (ch === text) { const [x0] = quad(0, 0.5), y0 = Math.max(yAt(i, x0 + 200), 0), x1 = Math.max(tl, bl) + 34, room = W - x1 - 48, h = Math.min(yAt(i + 1, x0 + 200), H) - y0; const FT = F.bowlbyText, wt = c.hi ? 700 : 400; let k = c.hi ? 1.2 : 1, G, Mx, tall2; do { G = c.name ? block(c.greet, FT, 62 * k, room, 3, wt) : { rows: [], size: 0 }; Mx = block(c.msg, FT, 36 * k, room, 7, wt); tall2 = G.rows.length * G.size * 1.04 + 20 + Mx.rows.length * Mx.size * 1.24 + (c.from ? 66 * k : 0); k *= 0.95; } while (tall2 > h - 70 && k > 0.5);
          let y = y0 + (h - tall2) / 2 + G.size * 0.8; words2 += says(G, x1, y, 1.04, FT, cut, { w: wt }); y += G.rows.length * G.size * 1.04 + 20 - G.size * 0.8 + Mx.size * 0.8; words2 += says(Mx, x1, y, 1.24, FT, cut, { w: wt }); y += Mx.rows.length * Mx.size * 1.24 + 22 * k; if (c.from) { const fs = sized(c.from, FT, Mx.size, room, wt); words2 += say(c.from, x1, y, fs, FT, cut, { w: wt }) + rect(x1, y + fs * 0.2, wide(c.from, FT, fs, wt), Math.max(3, fs * 0.09), cut); } return; }
        if (latin) { const jig = 0.017; s += path(CUT[ch].c.map(k => { const q = []; for (let a = 0; a < k.length; a += 2) q.push(quad(k[a] / 1000 + (r() - 0.5) * jig, k[a + 1] / 1000 + (r() - 0.5) * jig)); return poly(q); }).join(''), cut, 'fill-rule="nonzero"'); return; }
        // Hindi: whole syllables, stretched into their place.
        ruler.font = `400 400px ${F.bowlby}`; const m = ruler.measureText(ch), bw = m.actualBoundingBoxLeft + m.actualBoundingBoxRight, bh = m.actualBoundingBoxAscent + m.actualBoundingBoxDescent, a = quad(0, 0), b = quad(1, 1), sx = (b[0] - a[0]) / bw, sy = (b[1] - a[1]) / bh;
        s += `<g transform="translate(${n1(a[0])} ${n1(a[1])}) rotate(${n1((r() - 0.5) * 4)}) scale(${sx.toFixed(4)} ${sy.toFixed(4)})">${say(ch, m.actualBoundingBoxLeft, m.actualBoundingBoxAscent, 400, F.bowlby, cut)}</g>`;
      });
    });
    return sheet(s + words2, H);
  },
};

// ---------- 4. Marker: a photo that somebody drew on, or a portrait by a friend who cannot draw ----------
DESIGNS.marker = {
  always: true,
  own: ['I drew you. Sorry.', 'आपकी तस्वीर बनाई है। माफ़ करना।'], ownPhoto: ['Best photo of you. I checked them all.', 'सबसे अच्छी तस्वीर यही है। सब देखीं।'],
  faces: [['Marker', 400], ['Kalam', 700]],
  tones: [['#1F45C9', '#FFE600', '#FFFFFF', '#0C1C5C'], ['#E8482C', '#1B1512', '#FFF1DC', '#2A0E08'], ['#F3F1EC', '#D61F69', '#161616', '#2B2430']],
  draw(c, p, H, r) {
    const [ground, mark, white, dark] = c.photo ? [p[3], ['#FFE600', '#FF7A55', '#FF5C9C'][c.tone], ['#FFFFFF', '#FFF1DC', '#F3F1EC'][c.tone], p[3]] : p, sq = H < 1200, tall = H > 1500, font = F.marker, wt = c.hi ? 700 : 400; let s = '', defs = '';
    const stroke = (pts, size = 22, col = mark, shake = 5) => path(pen(shaky(r, pts, shake), size, { thinning: 0.18, streamline: 0.4 }), col);
    const name = c.name || c.greet, big = sq ? 250 : tall ? 360 : 330, ns = Math.max(120, sized(name, font, big, 960, wt));
    const nameRows = wide(name, font, ns, wt) > 980 ? wrap(name, font, sized(name.split(/\s+/).sort((a, b) => b.length - a.length)[0], font, 220, 960, wt), 980, wt) : [name], fs = nameRows.length > 1 ? sized(nameRows.slice().sort((a, b) => wide(b, font, 100, wt) - wide(a, font, 100, wt))[0], font, 220, 960, wt) : sized(name, font, big, 960, wt);
    const foot = sq ? 60 : tall ? 210 : 70;
    if (c.photo) {
      const [dr, dg, db] = [1, 3, 5].map(i => parseInt(dark.substr(i, 2), 16) / 255);
      defs = `<filter id="one" color-interpolation-filters="sRGB"><feColorMatrix type="matrix" values=".36 .56 .11 0 0 .36 .56 .11 0 0 .36 .56 .11 0 0 0 0 0 1 0"/><feComponentTransfer><feFuncR type="table" tableValues="${n1(dr * 10) / 10} ${(dr + (0.96 - dr) * 0.42).toFixed(3)} .97"/><feFuncG type="table" tableValues="${n1(dg * 10) / 10} ${(dg + (0.96 - dg) * 0.42).toFixed(3)} .97"/><feFuncB type="table" tableValues="${n1(db * 10) / 10} ${(db + (0.96 - db) * 0.42).toFixed(3)} .97"/></feComponentTransfer></filter>`;
      const pw = c.photoSize[0] || 3, ph = c.photoSize[1] || 4, k = Math.max(W / pw, H / ph), w = pw * k, h = ph * k; let ox = (W - w) / 2, oy = Math.min(0, (H - h) * 0.3), f = null;
      if (c.face) { const [fx, fy, fw, fh] = c.face; ox = Math.max(W - w, Math.min(0, W / 2 - (fx + fw / 2) * w)); oy = Math.max(H - h, Math.min(0, H * 0.36 - (fy + fh / 2) * h)); f = { x: ox + fx * w, y: oy + fy * h, w: fw * w, h: fh * h }; }
      s += rect(0, 0, W, H, dark) + `<image href="${c.photo}" x="${n1(ox)}" y="${n1(oy)}" width="${n1(w)}" height="${n1(h)}" preserveAspectRatio="none" filter="url(#one)"/>`;
      // Words need a quiet place: the lower part is filled in with the same marker, stroke by stroke.
      const nh = nameRows.length * fs * 0.86, by = H - foot - (sq ? 150 : 210) - nh * 0.6; let fill = ''; for (let y = by - fs * 0.1, i = 0; y < H + 40; y += 58, i++) fill += path(pen(shaky(r, i % 2 ? [[W + 30, y], [-30, y + 26]] : [[-30, y], [W + 30, y + 26]], 9, 60), 84, { thinning: 0.05 }), dark); s += fill;
      if (f && f.y > 60) { const cw = f.w * 1.12, ch = f.w * 0.62, x = f.x + f.w / 2 - cw / 2, y = Math.max(ch * 1.2 + 34, f.y + f.h * 0.02), q = [[x, y], [x - cw * 0.05, y - ch], [x + cw * 0.27, y - ch * 0.45], [x + cw * 0.5, y - ch * 1.18], [x + cw * 0.73, y - ch * 0.45], [x + cw * 1.05, y - ch], [x + cw, y], [x, y - 4]]; s += stroke(q, 20, mark, 6); }
      else { const q = arc(W / 2, H * 0.36, W * 0.43, H * 0.29, -2.2, -2.2 + TAU * 1.06, 70); s += stroke(q, 20, mark, 12); }
      s += nameRows.map((row, i) => say(row, 54, H - foot - (sq ? 130 : 180) - (nameRows.length - 1 - i) * fs * 0.86, fs, font, mark, { w: wt })).join('');
      const g = c.name ? c.greet : ''; const m = block((g ? g + (c.hi ? '।\n' : '.\n') : '') + c.msg, font, sq ? 44 : 52, 740, 3, wt); s += says(m, 58, H - foot - (sq ? 74 : 100), 1.08, font, white, { w: wt });
      if (c.from) s += say(c.from, W - 56, H - foot - (sq ? 20 : 34), sized(c.from, font, sq ? 52 : 64, 250, wt), font, mark, { w: wt, a: 'end' });
      return sheet(s, H, defs);
    }
    // The portrait. Hair, glasses, ears, smile and hat all come from the name.
    s += rect(0, 0, W, H, ground); const roof = tall ? 200 : 34, floor = H - foot - (sq ? 138 : 190) - nameRows.length * fs * 0.86 - (deva(name) ? fs * 0.26 : 0), R = Math.min((floor - roof) / 3.36, 330), cx = 540 + (r() - 0.5) * 90, cy = roof + R * 2.12, wide1 = 0.86 + r() * 0.2, lw = R * 0.082, X = v => cx + v * R, Y = v => cy + v * R;
    const face = arc(cx, cy, R * wide1, R * 1.06, -1.4, -1.4 + TAU * 1.04, 70).map((q, i) => { const a = -1.4 + TAU * 1.04 * i / 70; const chin = Math.max(0, Math.sin(a)); return [cx + (q[0] - cx) * (1 - chin * 0.12), q[1]]; }); s += stroke(face, lw, mark, 9);
    // ears, neck and shoulders
    s += stroke(arc(X(-wide1 - 0.06), Y(0.05), R * 0.13, R * 0.2, 1.1, 5.2, 16), lw, mark, 3) + stroke(arc(X(wide1 + 0.06), Y(0.05), R * 0.13, R * 0.2, 2.0, -2.0, 16), lw, mark, 3);
    s += stroke([[X(-0.28), Y(1.06)], [X(-0.3), Y(1.34)], [X(-1.15), Y(1.62)], [X(-1.5), Y(2.2)]], lw) + stroke([[X(0.3), Y(1.06)], [X(0.32), Y(1.33)], [X(1.2), Y(1.6)], [X(1.55), Y(2.15)]], lw);
    const hair = Math.floor(r() * 5), hat = r() < 0.55 ? 'party' : 'crown';
    if (hair === 0) for (let i = 0; i < 15; i++) { const a = Math.PI * (1.08 + 0.84 * i / 14), l = 0.24 + r() * 0.16; s += stroke([[cx + Math.cos(a) * R * wide1 * 0.98, cy + Math.sin(a) * R * 1.02], [cx + Math.cos(a + 0.06) * R * (wide1 + l), cy + Math.sin(a + 0.06) * R * (1.02 + l)]], lw * 0.9, mark, 3); }
    else if (hair === 1) { const q = []; for (let i = 0; i <= 150; i++) { const t = i / 150, a = Math.PI * (0.94 + 1.12 * t); q.push([cx + Math.cos(a) * R * (wide1 + 0.1) + Math.cos(i * 0.72) * R * 0.15, cy + Math.sin(a) * R * 1.12 + Math.sin(i * 0.72) * R * 0.15]); } s += stroke(q, lw * 0.8, mark, 2); }
    else if (hair === 2) { for (const d of [-1, 1]) for (let i = 0; i < 4; i++) { const o = 0.02 + i * 0.13; s += stroke(shaky(r, [[X(d * 0.08), Y(-1.04 - o * 0.4)], [X(d * (wide1 * 0.75 + o * 0.5)), Y(-0.78 - o * 0.4)], [X(d * (wide1 + 0.1 + o)), Y(-0.05)], [X(d * (wide1 + 0.14 + o)), Y(0.98 + r() * 0.2)]], 6), lw * 0.85, mark, 4); } }
    else if (hair === 3) { s += stroke(arc(cx, Y(-0.52), R * wide1 * 0.9, R * 0.62, Math.PI * 1.02, Math.PI * 1.98, 30), lw, mark, 5) + stroke([[X(-0.55), Y(-0.62)], [X(-0.2), Y(-0.98)], [X(0.1), Y(-0.6)], [X(0.35), Y(-0.98)], [X(0.62), Y(-0.6)]], lw, mark, 5); }
    else { const q = []; for (let i = 0; i <= 40; i++) q.push([X(-wide1 * 0.86 + wide1 * 1.72 * i / 40), Y(-0.62 - 0.46 * Math.sin(Math.PI * i / 40) + (i % 2 ? 0.2 : -0.06))]); s += stroke(q, lw * 0.85, mark, 3); }
    // eyes, brows, glasses
    const ex = 0.36 + r() * 0.05, ey = -0.12, eyes = Math.floor(r() * 3), glasses = r() < 0.42; for (const d of [-1, 1]) { const x = X(d * ex), y = Y(ey); if (eyes === 0) s += path(pen([[x, y - 7], [x + 2, y + 7]], lw * 1.55, { thinning: 0 }), mark); else if (eyes === 1) s += stroke(arc(x, y + R * 0.06, R * 0.12, R * 0.11, Math.PI * 1.05, Math.PI * 1.95, 12), lw, mark, 2); else s += stroke(arc(x, y, R * 0.11, R * 0.13, 0, TAU * 1.05, 20), lw * 0.7, mark, 2) + path(pen([[x + d * 6, y], [x + d * 6 + 2, y + 5]], lw, { thinning: 0 }), mark); if (glasses) s += stroke(arc(x, y, R * 0.26, R * 0.23, -2, -2 + TAU * 1.05, 28), lw * 0.75, white, 3); else s += stroke([[X(d * (ex - 0.13)), Y(ey - 0.27 - r() * 0.05)], [X(d * (ex + 0.14)), Y(ey - 0.25 + r() * 0.05)]], lw * 0.9, mark, 3); }
    if (glasses) s += stroke([[X(-ex + 0.25), Y(ey - 0.02)], [X(0), Y(ey - 0.08)], [X(ex - 0.25), Y(ey - 0.02)]], lw * 0.75, white, 2);
    s += stroke(r() < 0.5 ? [[X(0.02), Y(-0.05)], [X(-0.1), Y(0.24)], [X(0.07), Y(0.26)]] : arc(X(0), Y(0.18), R * 0.11, R * 0.09, 0.3, Math.PI - 0.2, 12), lw * 0.9, mark, 3);
    const smile = arc(cx, Y(0.36), R * (0.36 + r() * 0.12), R * (0.26 + r() * 0.12), 0.12, Math.PI - 0.12, 24); s += stroke(smile, lw, mark, 3); if (r() < 0.5) { const a = smile[0], b = smile[smile.length - 1]; s += stroke([b, a], lw * 0.8, mark, 3); for (let i = 1; i < 5; i++) { const x = b[0] + (a[0] - b[0]) * i / 5, t = (x - cx) / (a[0] - cx), yb = Y(0.36) + Math.sqrt(Math.max(0, 1 - t * t)) * (smile[12][1] - Y(0.36)); s += stroke([[x, a[1]], [x, yb]], lw * 0.5, mark, 1); } }
    // the hat, in the second colour
    if (hat === 'party') { const lean = (r() - 0.5) * 0.5, tip = [X(lean), Y(-2.02)], a = [X(-0.42), Y(-0.98)], b = [X(0.44), Y(-1.0)]; s += path(poly([a, tip, b]), ground) + stroke([a, tip, b, a], lw, white, 4); for (let i = 1; i < 4; i++) { const t = i / 4; s += stroke([[a[0] + (tip[0] - a[0]) * t, a[1] + (tip[1] - a[1]) * t], [b[0] + (tip[0] - b[0]) * (t - 0.12), b[1] + (tip[1] - b[1]) * (t - 0.12)]], lw * 0.7, white, 3); } for (let i = 0; i < 7; i++) { const g = i * TAU / 7 + 0.3; s += stroke([tip, [tip[0] + Math.cos(g) * R * 0.17, tip[1] + Math.sin(g) * R * 0.17]], lw * 0.6, white, 1); } }
    else { const q = [[-0.62, -0.92], [-0.76, -1.62], [-0.36, -1.24], [0.02, -1.86], [0.38, -1.24], [0.8, -1.6], [0.64, -0.92], [-0.62, -0.94]].map(v => [X(v[0]), Y(v[1])]); s += path(poly(q), ground) + stroke(q, lw, white, 5); }
    // The name covers the shoulders.
    const low = deva(name) ? fs * 0.26 : 0, nb = H - foot - (sq ? 138 : 190) - low, nh = nameRows.length * fs * 0.86; let cover = ''; const from = nb - nh * 0.94; for (let y = from, i = 0; y < H + 60; y += 56, i++) cover += path(pen(shaky(r, i % 2 ? [[W + 40, y + 8], [-40, y + 24]] : [[-40, y + 10], [W + 40, y + 20]], 7, 70), 80, { thinning: 0.04 }), ground); s += cover;
    s += nameRows.map((row, i) => say(row, 50, nb - (nameRows.length - 1 - i) * fs * 0.86, fs, font, white, { w: wt })).join('');
    const m = block((c.name ? c.greet + (c.hi ? '।\n' : '.\n') : '') + c.msg, font, sq ? 46 : 58, c.from ? 700 : 940, 3, wt); s += says(m, 56, nb + low + (sq ? 62 : 84), 1.08, font, mark, { w: wt }); if (c.from) s += say(c.from, W - 54, H - foot, sized(c.from, font, sq ? 54 : 68, 260, wt), font, white, { w: wt, a: 'end' });
    return sheet(s, H);
  },
};

// ---------- 5. Not cake: the cake is late, so the candle went into a pretzel (with Hindi words, a jalebi) ----------
// Londrina for Latin; Hindi names in Modak, Hindi sentences in Khand.
DESIGNS.pretzel = {
  own: ['The cake is stuck in traffic. This was warm.', 'केक रास्ते में है। जलेबी गरम थी।'],
  faces: [['Londrina', 400], ['Londrina', 900], ['Modak', 400], ['Khand', 700]],
  tones: [['#CFE0C3', '#C9742A', '#7A3510', '#4A1E0A', '#FFFDF5'], ['#F7C9CF', '#CC772C', '#7E3712', '#541B12', '#FFFDF5'], ['#BBD6E8', '#CC772C', '#7B3611', '#3E2110', '#FFFDF5']],
  draw(c, p, H, r) {
    const [ground, , , ink, white] = p, orange = c.hi ? '#EF7F12' : p[1], edge = c.hi ? '#A63F06' : p[2], sq = H < 1200, tall = H > 1500, font = F.londrina, small = F.londrinaText, sw = c.hi ? 700 : 400; let s = rect(0, 0, W, H, ground);
    const name = c.name || (c.hi ? 'आपके लिए' : 'Somebody'), R = sq ? 212 : tall ? 390 : 318, cx = sq ? 700 : 548, most = sq ? 104 : tall ? 176 : 150, ns = Math.min(most, sized(name, font, most, R * 2.5, deva(name) ? 400 : 900)), NR = R * 1.2 + (sq ? 34 : 44) + ns * 0.72, cy = H - (sq ? 34 : tall ? 210 : 44) - NR - ns * 0.12;
    // One line of batter, dropped in rings that cross each other. The name decides the turns.
    const turns = 3.1 + r() * 0.5, loops = 5 + Math.floor(r() * 3), turnAt = r() * TAU, w1 = wave(r, 9), w2 = wave(r, 7), n = 760, pts = [];
    // The pretzel: one rope that crosses itself twice and rests on its own back.
    const pull = 0.92 + r() * 0.16, sway = (r() - 0.5) * 0.12;
    if (!c.hi) for (let i = 0; i <= n; i++) { const t = -4.05 + 8.1 * i / n, u = R * 0.43; pts.push([cx + (3.3 * pull - 0.4 * t * t * pull) * Math.sin(t) * u + sway * R * Math.cos(t), cy - R * 0.1 + (2.5 - 0.3 * t * t) * Math.cos(t) * u * 1.02]); }
    else for (let i = 0; i <= n; i++) {
      const t = i / n, a = turnAt + t * turns * TAU, outer = Math.max(0, (t - 0.62) / 0.38), base = R * (0.1 + 0.78 * Math.pow(Math.min(1, t / 0.7), 0.9)), curl = outer > 0 ? R * 0.2 * Math.min(1, outer * 3) : 0, q = a * loops / 1.0;
      const rad = base * (1 + 0.07 * w1(t * 2)) + Math.cos(q) * curl; pts.push([cx + Math.cos(a) * rad - Math.sin(a) * Math.sin(q) * curl * 0.8, cy + Math.sin(a) * rad * 0.93 + Math.cos(a) * Math.sin(q) * curl * 0.8]);
    }
    const thick = i => (sq ? 31 : tall ? 55 : 45) * (c.hi ? 1 : 1.72 - 0.62 * Math.pow(Math.abs(i / n - 0.5) * 2, 2)) * (1 + (c.hi ? 0.3 : 0.1) * w2(i / n * 3)) * (i < 14 ? 0.75 + i / 56 : i > n - 14 ? 0.75 + (n - i) / 56 : 1);
    const ribbon = (from, to, grow) => { const a = [], b = []; for (let i = from; i <= to; i++) { const q = pts[Math.max(0, i - 1)], z = pts[Math.min(n, i + 1)], L = Math.hypot(z[0] - q[0], z[1] - q[1]) || 1, nx = -(z[1] - q[1]) / L, ny = (z[0] - q[0]) / L, h = thick(i) / 2 + grow; a.push([pts[i][0] + nx * h, pts[i][1] + ny * h]); b.unshift([pts[i][0] - nx * h, pts[i][1] - ny * h]); } return a.concat(b); };
    const dot = (i, h, f) => `<circle cx="${n1(pts[i][0])}" cy="${n1(pts[i][1])}" r="${n1(h)}" fill="${f}"/>`; const step = 6;
    s += dot(0, thick(0) / 2 + 8, edge);
    for (let i = 0; i < n; i += step) { const to = Math.min(n, i + step + 1); s += path(poly(ribbon(i, to, 8)), edge) + (i ? path(poly(ribbon(Math.max(0, i - 5), to, 0)), orange) : dot(0, thick(0) / 2, orange) + path(poly(ribbon(0, to, 0)), orange)); }
    s += dot(n, thick(n) / 2 + 8, edge) + path(poly(ribbon(n - 12, n, 0)), orange) + dot(n, thick(n) / 2, orange);
    if (!c.hi) { // The split along its back, and salt. No two names get the same salt.
      const mid = []; for (let i = Math.floor(n * 0.43); i <= n * 0.57; i += 4) mid.push([pts[i][0], pts[i][1] - thick(i) * 0.06]); s += path(pen(mid, sq ? 20 : 30, { thinning: 0.7, start: { taper: 90 }, end: { taper: 90 } }), '#EBC58C');
      for (let k = 0; k < 58; k++) { const i = Math.floor(n * (0.05 + 0.9 * r())); if (Math.abs(i / n - 0.5) < 0.085) continue; const q = pts[Math.max(0, i - 2)], z = pts[Math.min(n, i + 2)], L = Math.hypot(z[0] - q[0], z[1] - q[1]) || 1, off = (r() - 0.5) * thick(i) * 0.62, x = pts[i][0] - (z[1] - q[1]) / L * off, y = pts[i][1] + (z[0] - q[0]) / L * off; if (pts.some((v, j) => Math.abs(j - i) > 60 && Math.hypot(v[0] - x, v[1] - y) < thick(j) * 0.62)) continue; const g = (sq ? 6 : 8.5) * (0.8 + r() * 0.6); s += `<rect x="${n1(x - g / 2)}" y="${n1(y - g * 0.7)}" width="${n1(g)}" height="${n1(g * 1.4)}" rx="1.5" fill="${white}" transform="rotate(${n1(r() * 180)} ${n1(x)} ${n1(y)})"/>`; }
    }
    // A little syrup light on the outer ring only.
    if (c.hi) for (let k = 0; k < 4; k++) { const from = Math.floor(n * (0.68 + k * 0.075)), q = []; for (let i = from; i < from + 14 + r() * 12; i++) { const z = pts[Math.min(n, i)]; q.push([z[0] - thick(i) * 0.14, z[1] - thick(i) * 0.2]); } s += path(pen(q, sq ? 7 : 9, { thinning: 0.6, start: { taper: 24 }, end: { taper: 24 } }), white); }
    // The candle leans. Only on days that would have had a cake.
    if (c.cake) {
    const lean = (r() < 0.5 ? -1 : 1) * (5 + r() * 6), ch = sq ? 190 : tall ? 350 : 280, cw = sq ? 22 : 31, bx = cx + (r() - 0.5) * (c.hi ? 50 : 16), by = cy + (c.hi ? 20 : R * 0.12); let stripes = ''; for (let y = 18; y < ch; y += cw * 1.5) stripes += path(`M${-cw / 2} ${-y}L${cw / 2} ${-y - cw * 0.8}V${-y - cw * 0.8 - cw * 0.55}L${-cw / 2} ${-y - cw * 0.55}Z`, ink);
    s += `<g transform="translate(${n1(bx)} ${n1(by)}) rotate(${n1(lean)})">${rect(-cw / 2 - 5, -ch - 5, cw + 10, ch + 10, ground, 'rx="8"')}${rect(-cw / 2, -ch, cw, ch, white, 'rx="4"')}${stripes}${line(`M0 ${-ch}q3 -10 0 -22`, ink, 5)}${path(`M0 ${-ch - 18}C${-cw * 0.85} ${-ch - 34} ${-cw * 0.5} ${-ch - cw * 1.9} ${n1(-lean * 0.8)} ${-ch - cw * 3}C${cw * 0.45} ${-ch - cw * 2} ${cw * 0.9} ${-ch - 40} 0 ${-ch - 18}Z`, '#D8301F')}</g>`;
    }
    // The name follows the outer curl.
    // Hindi letters join up, so that name stays on a straight line; the others follow the curve.
    if (deva(name)) s += say(name, cx, cy + NR + ns * 0.02, ns, font, ink, { a: 'middle' }); else s += `<path id="curl" d="M${cx - NR} ${cy}A${NR} ${NR} 0 0 0 ${cx + NR} ${cy}" fill="none"/><text font-family="${font}" font-weight="${deva(name) ? 400 : 900}" font-size="${n1(ns)}" fill="${ink}" text-anchor="middle" letter-spacing="${deva(name) ? 0 : 3}"><textPath href="#curl" startOffset="50%">${esc(name)}</textPath></text>`;
    const top = sq ? 104 : tall ? 330 : 150, gs = sized(c.greet, c.hi ? small : font, sq ? 104 : 142, 820, c.hi ? 700 : 900); s += say(c.greet, 62, top, gs, c.hi ? small : font, ink, { w: c.hi ? 700 : 900 });
    const b = block(c.msg, small, sq ? 46 : 58, sq ? 400 : 620, 3, sw), by2 = top + (sq ? 62 : 84); s += says(b, 66, by2, 1.12, small, ink, { w: sw }); if (c.from) s += sq ? say(c.from, 66, by2 + b.rows.length * b.size * 1.12 + 14, sized(c.from, small, 46, 340, 900), small, ink, { w: deva(c.from) ? 700 : 900 }) : say(c.from, W - 60, by2, sized(c.from, small, 58, 300, 900), small, ink, { a: 'end', w: deva(c.from) ? 700 : 900 });
    return sheet(s, H);
  },
};

// ---------- 6. Another good ring: a tree keeps the year ----------
DESIGNS.ring = {
  own: ['A tree does it quietly too. One more good ring.', 'पेड़ भी हर साल एक घेरा जोड़ता है। चुपचाप।'],
  faces: [['Inknut', 400], ['Inknut', 600]],
  tones: [['#EFE9DC', '#6B2A12', '#B4532A'], ['#DDE7DA', '#20402F', '#A8431F'], ['#E3DDEB', '#3B2450', '#A5372F']],
  draw(c, p, H, r) {
    const [paper, ink, fresh] = p, sq = H < 1200, tall = H > 1500, font = F.inknut, cx = W * (0.9 + r() * 0.08), cy = sq ? H * 1.06 : tall ? H * 0.84 : H * 0.985, big = sq ? 690 : tall ? 960 : 830;
    const bend = Array.from({ length: 7 }, () => wave(r, 7)), fine = wave(r, 41), knotA = Math.PI * (1.12 + r() * 0.5), knotR = big * (0.42 + r() * 0.24), knotS = 46 + r() * 30, scar = Math.PI * (1.1 + r() * 0.55);
    const at = (a, q) => { const t = a / TAU, k = q / big, lay = k * 5, i = Math.floor(lay), f = lay - i; let v = q * (1 + 0.05 * (bend[i](t) * (1 - f) + bend[i + 1](t) * f) + 0.03 * bend[6](t)) + fine(t) * 2.6; const da = Math.atan2(Math.sin(a - knotA), Math.cos(a - knotA)) * q, dr = q - knotR; v += Math.sign(dr || 1) * knotS * Math.exp(-(da * da) / (2 * knotS * knotS * 1.7) - (dr * dr) / (2 * knotS * knotS * 2.2)); return v; };
    const ring = (q, from = Math.PI * 0.72, to = Math.PI * 1.98, k = 230) => Array.from({ length: k + 1 }, (_, i) => { const a = from + (to - from) * i / k, v = at(a, q); return [cx + Math.cos(a) * v, cy + Math.sin(a) * v]; });
    let rings = '', q = 18; const year = wave(r, 23); let i = 0;
    while (q < big - 60) { const w = 2.6 + 3.4 * Math.abs(year(i / 23)) + (r() < 0.14 ? 4 : 0); rings += line(curve(ring(q)), ink, n1(w), r() < 0.35 ? `stroke-dasharray="${n1(160 + r() * 420)} ${n1(6 + r() * 16)}"` : ''); q += 13 + 15 * (0.5 + 0.5 * year((i * 3 % 23) / 23)); i++; }
    // One crack, from the heart outwards.
    const crack = []; for (let v = 60; v < big * 0.6; v += 30) { const a = scar + (r() - 0.5) * 0.05; crack.push([cx + Math.cos(a) * at(a, v), cy + Math.sin(a) * at(a, v)]); } const cr = crack.map((z, k) => { const h = 9 * (1 - k / crack.length) + 1; return [z[0] + h, z[1] - h * 0.4]; }).concat(crack.slice().reverse().map((z, k) => { const h = 9 * (k / crack.length) + 1; return [z[0] - h, z[1] + h * 0.4]; }));
    const newest = ring(big), bark = ring(big + 26).map((z, k) => { const j = (k % 3 - 1) * 5 + (r() - 0.5) * 9, d = Math.hypot(z[0] - cx, z[1] - cy); return [z[0] + (z[0] - cx) / d * j, z[1] + (z[1] - cy) / d * j]; });
    let gaps = ''; for (let i = 0; i < 620; i++) { const a = Math.PI * (0.95 + r() * 0.6), v = big * (0.1 + 0.93 * Math.sqrt(r())), x = cx + Math.cos(a) * v, y = cy + Math.sin(a) * v; if (x < -10 || x > W + 10 || y > H + 10) continue; const g = 2 + r() * 5, t = r() * TAU; gaps += `M${n1(x + Math.cos(t) * g * 1.8)} ${n1(y + Math.sin(t) * g * 1.8)}L${n1(x + Math.cos(t + 1.9) * g)} ${n1(y + Math.sin(t + 1.9) * g)}L${n1(x + Math.cos(t + 3.1) * g * 1.5)} ${n1(y + Math.sin(t + 3.1) * g * 1.5)}L${n1(x + Math.cos(t + 4.6) * g * 0.8)} ${n1(y + Math.sin(t + 4.6) * g * 0.8)}Z`; }
    let s = rect(0, 0, W, H, paper) + `<g>${rings}${path(poly(cr), paper, `stroke="${ink}" stroke-width="3"`)}${line(curve(newest), fresh, sq ? 20 : 27)}${line(curve(bark), ink, 11)}${path(gaps, paper)}</g>`;
    // The words sit in the open corner; the name is the largest thing on the page.
    const name = c.name || c.greet, top = (sq ? 138 : tall ? 350 : 194) + (deva(name) ? 26 : 0), ns = sized(name, font, sq ? 118 : 160, 960, 600); s += say(name, 58, top, ns, font, ink, { w: 600, ls: c.hi ? 0 : -3 });
    let y = top + (sq ? 74 : 104) + (deva(name) ? ns * 0.34 : 0); if (c.name) { s += say(c.greet, 62, y, sized(c.greet, font, sq ? 54 : 70, 700), font, fresh); y += sq ? 62 : 86; }
    const quiet = y => { const d = cy - y, reach = big * 1.07 + 50; return d > reach ? 900 : Math.max(300, cx - Math.sqrt(Math.max(0, reach * reach - d * d)) - 90); };
    let b; for (const n of [1, 2, 3, 4, 5, 6]) { const fs = sq ? 34 : 42; b = block(c.msg, font, fs, Math.min(740, quiet(y + (n - 1) * fs * 1.5 + 14)), 6); if (b.rows.length <= n) break; } s += says(b, 62, y, 1.5, font, ink); y += b.rows.length * b.size * 1.5 + (sq ? 4 : 18); if (c.from) s += say(c.from, 62, y + 10, sized(c.from, font, sq ? 36 : 44, quiet(y + 24)), font, ink, { w: 600 });
    return sheet(s, H);
  },
};

// ---------- 7. Marksheet: a school report on the person ----------
DESIGNS.report = {
  own: ['Top of the class in being you. Party pending.', 'आप होने में पूरे अंक। पार्टी बाकी है।'],
  faces: [['Courier', 400], ['Courier', 700], ['Kalam', 400], ['Khand', 700]],
  tones: [['#DCEBDD', '#1D2B4F', '#5A3FA0', '#A9C4AF'], ['#F6DFE0', '#3A1D2A', '#1E5C8C', '#DCB6B9'], ['#E3E6F2', '#23232B', '#B02A30', '#B9BFD8']],
  draw(c, p, H, r) {
    const [paper, ink, stamp, rule] = p, sq = H < 1200, tall = H > 1500, font = F.courier; let s = rect(0, 0, W, H, paper);
    const subjects = c.hi
      ? [['समय पर पहुँचना', ['३१*', '२८*', '३३*']], ['मीम भेजना', ['९८', '९९', '९६']], ['फ़ोन उठाना', ['अनुपस्थित', 'अनुपस्थित']], ['सलाह देना', ['९१', '९४']], ['नाश्ता बाँटना', ['१२', '०९']], ['पुराने क़िस्से याद रखना', ['१००', '९७']], ['पाँच मिनट में आना', ['०४', '०२']]]
      : [['Reaching on time', ['31*', '28*', '33*']], ['Sending memes', ['98', '99', '96']], ['Picking up calls', ['ABSENT', 'ABSENT']], ['Giving advice', ['91', '94', '89']], ['Sharing snacks', ['12', '09', '15']], ['Remembering old stories', ['100', '97', '99']], ['"Five minutes away"', ['04', '02', '07']], ['Making good coffee', ['88', '76', '93']], ['Finding the best seat', ['95', '92', '97']]];
    const chosen = subjects.map(v => [r(), v]).sort((a, b) => a[0] - b[0]).slice(0, 5).map(v => v[1]).map(v => [v[0], pick(r, v[1])]);
    const L = 70, Rr = W - 70, top = tall ? 210 : 56, u = sq ? 0.8 : tall ? 1.16 : 1; let y = top;
    s += `<rect x="${L - 26}" y="${y - 10}" width="${Rr - L + 52}" height="${H - y - (tall ? 190 : 46)}" fill="none" stroke="${ink}" stroke-width="5"/><rect x="${L - 14}" y="${y + 2}" width="${Rr - L + 28}" height="${H - y - (tall ? 214 : 70)}" fill="none" stroke="${ink}" stroke-width="2"/>`;
    y += 88 * u; s += say(c.hi ? 'वार्षिक प्रगति पत्र' : 'ANNUAL REPORT', W / 2, y, 74 * u, font, ink, { w: 700, a: 'middle', ls: c.hi ? 0 : 2 }); y += 48 * u; s += say(c.hi ? 'विषय: इंसान होना' : 'in the subject of being a person', W / 2, y, 34 * u, font, ink, { a: 'middle' });
    // Typed a little off the dotted line, as always.
    y += 112 * u; const label = c.hi ? 'नाम' : 'Name'; s += say(label, L + 8, y, 38 * u, font, ink); const lx = L + 8 + wide(label + ' ', font, 38 * u); s += line(`M${n1(lx)} ${n1(y + 10)}H${Rr - 10}`, ink, 4, 'stroke-dasharray="1 11"');
    const name = c.name || (c.hi ? 'आप' : 'You'), ns = sized(name, font, 108 * u, Rr - lx - 40, 700); s += say(name, lx + 24, y - 9, ns, font, ink, { w: 700, t: `rotate(-0.7 ${n1(lx)} ${n1(y)})` });
    y += 50 * u; const x2 = Rr - 236 * u, row = (sq ? 74 : 88) * (tall ? 1.16 : 1); s += rect(L - 13, y, Rr - L + 26, row * 0.8, ink); s += say(c.hi ? 'विषय' : 'SUBJECT', L + 12, y + row * 0.55, 36 * u, font, paper, { w: 700 }) + say(c.hi ? 'अंक' : 'SCORE', x2 + 24, y + row * 0.55, 36 * u, font, paper, { w: 700 }); y += row * 0.8; const y0 = y;
    chosen.forEach(([a, b], i) => { const fs = Math.min(44 * u, sized(a, font, 44 * u, x2 - L - 40)); s += say(a, L + 12, y + row * 0.64, fs, font, ink) + say(b, x2 + 24, y + row * 0.65, sized(b, font, 50 * u, Rr - x2 - 40, 700), font, ink, { w: 700 }); y += row; s += rect(L - 13, y - 2, Rr - L + 26, i === 4 ? 5 : 2.5, i === 4 ? ink : rule); }); s += rect(x2, y0, 3, y - y0, ink);
    if (chosen.some(v => v[1].includes('*'))) s += say(c.hi ? '*कृपांक सहित' : '*on the second try', Rr - 4, y + 34 * u, 28 * u, font, ink, { a: 'end' });
    // A remark by hand, and a stamp that was not held straight.
    y += (sq ? 62 : 92) * (tall ? 1.4 : 1); s += say(c.hi ? 'शिक्षक की टिप्पणी:' : 'Teacher’s remark:', L + 8, y, 34 * u, font, ink); const b = block(c.msg, F.kalam, sq ? 42 : 52, 500, 4); s += says(b, L + 12, y + (sq ? 54 : 74), 1.22, F.kalam, stamp); if (c.from) s += say(c.from, L + 12, H - (sq ? 74 : tall ? 252 : 92), sq ? 46 : 58, F.kalam, ink, { t: `rotate(-3 ${L} ${H - 90})` });
    const sx = W - (sq ? 232 : 262), sy = H - (sq ? 186 : tall ? 440 : 246), sr = sq ? 128 : 168, words = (c.greet + ' * ' + c.greet + ' * ').toUpperCase(), tilt = (r() < 0.5 ? -1 : 1) * (6 + r() * 6), circ = TAU * sr * 0.77; const fs = Math.min(sr * 0.2, 100 * circ / wide(words, font, 100, 700) * 0.98);
    s += `<g transform="translate(${sx} ${sy}) rotate(${n1(tilt)})" filter="url(#rub)"><circle r="${sr}" fill="none" stroke="${stamp}" stroke-width="9"/><circle r="${n1(sr * 0.66)}" fill="none" stroke="${stamp}" stroke-width="5"/><path id="round" d="M0 ${n1(sr * 0.77)}A${n1(sr * 0.77)} ${n1(sr * 0.77)} 0 1 1 0.1 ${n1(sr * 0.77)}" fill="none"/><text font-family="${font}" font-weight="700" font-size="${n1(fs)}" fill="${stamp}" ${c.hi ? '' : `textLength="${n1(circ * 0.985)}"`}><textPath href="#round">${esc(words)}</textPath></text>${c.hi ? say('उत्तीर्ण', 0, sr * 0.12, sr * 0.44, F.khand, stamp, { w: 700, a: 'middle' }) : say('PASSED', 0, sr * 0.1, sr * 0.29, font, stamp, { w: 700, a: 'middle' })}</g>`;
    return sheet(s, H, worn('rub', hash(name) % 97, 0.56, 4, 0.045));
  },
};

// ---------- 8. Found you: a crowd on a wire, and only one dressed for the day ----------
DESIGNS.found = {
  own: ['Only one of us remembered the hat.', 'टोपी सिर्फ़ एक ने पहनी है।'],
  faces: [['Grace', 400], ['Kalam', 700]],
  tones: [['#A9C9DD', '#262D38', '#D93A17'], ['#F2B79A', '#33202B', '#1F5FA8'], ['#C9D6A3', '#25301F', '#C22A57']],
  draw(c, p, H, r) {
    const [sky, ink, hat] = p, sq = H < 1200, tall = H > 1500, font = F.grace, wt = c.hi ? 700 : 400, k = c.hi ? 0.66 : 1; let s = rect(0, 0, W, H, sky);
    // Two wires, each with its own sag.
    const wires = [{ y0: H * (sq ? 0.6 : 0.6) + r() * 20, y1: H * (sq ? 0.57 : 0.555) + r() * 30, sag: 46 + r() * 26 }, { y0: H * (sq ? 0.83 : 0.8) + r() * 24, y1: H * (sq ? 0.86 : 0.83) - r() * 24, sag: 54 + r() * 26 }], at = (w, x) => { const t = x / W; return w.y0 + (w.y1 - w.y0) * t + w.sag * 4 * t * (1 - t); };
    wires.forEach(w => { s += line(`M-10 ${n1(at(w, -10))}` + Array.from({ length: 28 }, (_, i) => `L${i * 41} ${n1(at(w, i * 41))}`).join(''), ink, 5); });
    // Six ways to sit on a wire. (0,0) is the feet, the bird faces right.
    const eye = (x, y) => `<circle cx="${x}" cy="${y}" r="4.6" fill="${sky}"/>`, legs = (a = -9, b = 9) => line(`M${a} -14V4M${b} -14V4`, ink, 5);
    const poses = [
      { d: 'M-66 34C-58 6 -52 -22 -36 -46C-20 -72 4 -84 18 -92C20 -112 36 -124 52 -118C62 -114 66 -106 66 -98L84 -92L64 -86C62 -70 58 -56 50 -40C40 -18 16 -8 -8 -10C-22 -10 -34 -2 -44 14L-54 38Z', e: [48, -103], h: [44, -120] },
      { d: 'M-30 40C-34 6 -44 -30 -36 -62C-30 -88 -16 -100 -12 -112C-8 -130 8 -138 24 -132C34 -128 38 -120 38 -112L56 -108L37 -100C40 -84 46 -66 42 -44C38 -22 22 -10 2 -9C-8 -8 -12 4 -14 20L-18 44Z', e: [19, -117], h: [14, -134] },
      { d: 'M-52 22C-56 -14 -48 -52 -22 -68C-4 -78 16 -78 32 -68C52 -56 58 -34 46 -18C34 -4 6 -4 -12 -8C-26 -8 -34 6 -40 26ZM20 -70C32 -84 52 -82 60 -68L76 -58L58 -54C46 -46 30 -50 20 -70Z', e: [47, -65], h: [36, -78] },
      { d: 'M-84 -34C-62 -36 -46 -48 -28 -62C-10 -76 14 -80 32 -92C38 -112 56 -118 70 -110C78 -105 80 -98 80 -92L98 -84L78 -80C74 -58 58 -34 36 -20C16 -8 -8 -8 -24 -14C-44 -20 -62 -22 -86 -20Z', e: [66, -97], h: [60, -113] },
      { d: 'M-60 40C-54 10 -52 -26 -32 -52C-18 -70 0 -76 14 -72C28 -58 46 -46 62 -20C68 -6 70 8 62 14C50 18 40 6 34 -6C20 -4 -4 -8 -14 -8C-28 -6 -38 12 -46 42ZM58 4L74 26L50 16Z', e: [57, 0], h: [10, -74] },
      { d: 'M-46 34C-48 0 -50 -34 -36 -60C-26 -78 -10 -86 2 -88C-6 -106 8 -124 26 -120C40 -116 44 -102 38 -90C48 -78 52 -58 46 -38C40 -18 22 -9 2 -9C-14 -9 -22 0 -28 18L-34 38ZM12 -112L-12 -112L8 -100Z', e: [22, -106], h: [26, -122] },
    ];
    const birds = []; wires.forEach((w, wi) => { let x = 30 + r() * 90; const size = sq ? 0.86 : 1; while (x < W - 40) { const z = (0.8 + r() * 0.42) * size; birds.push({ x, w: wi, z, pose: Math.floor(r() * 6), flip: r() < 0.5, lean: (r() - 0.5) * 11 }); x += (r() < 0.24 ? 74 : r() < 0.3 ? 230 : 128) * z * 1.05 + r() * 18; } });
    // Neighbours never sit the same way.
    birds.forEach((b, i) => { if (i && birds[i - 1].pose === b.pose && birds[i - 1].w === b.w) b.pose = (b.pose + 1 + Math.floor(r() * 4)) % 6; });
    const front = birds.filter(b => b.x > 220 && b.x < W - 250 && b.w === 0), star = front[hash(c.name + 'bird') % front.length]; if (star.pose === 4) star.pose = 0; star.z = Math.max(star.z, 1.08 * (sq ? 0.86 : 1)); // Nobody sits in front of the one with the hat.
    for (let i = birds.length - 1; i >= 0; i--) if (birds[i] !== star && birds[i].w === star.w && Math.abs(birds[i].x - star.x) < 92 * star.z) birds.splice(i, 1);
    birds.forEach(b => { const q = poses[b.pose], y = at(wires[b.w], b.x); s += `<g transform="translate(${n1(b.x)} ${n1(y - 4)}) scale(${n1((b.flip ? -b.z : b.z) * 100) / 100} ${n1(b.z * 100) / 100}) rotate(${n1(b.lean)})">${path(q.d, ink)}${legs()}${eye(...q.e)}${b === star ? `<g transform="translate(${q.h[0]} ${q.h[1] + 8}) rotate(12)">${path('M-24 0L3 -66L26 -2C10 5 -8 6 -24 0Z', hat)}${line('M-15 -16C-4 -10 10 -12 20 -20M-7 -36C0 -32 8 -33 13 -38', sky, 5)}${path('M3 -66l-11 -13 12 5 6 -13 2 14 13 -2 -11 9Z', hat)}</g>` : ''}</g>`; });
    // The label and its arrow.
    const name = c.name || c.greet, ns = sized(name, font, (sq ? 190 : 250) * k, 900, wt), ny = sq ? 178 : tall ? 420 : 238, nw = wide(name, font, ns, wt); s += say(name, 60, ny, ns, font, ink, { w: wt });
    const hx = star.x + (star.flip ? -1 : 1) * poses[star.pose].h[0] * star.z, hy = at(wires[0], star.x) + (poses[star.pose].h[1] - 92) * star.z, b = block(c.msg, font, (sq ? 58 : 74) * k, 760, 2, wt); let y = ny + (sq ? 84 : 116) + (deva(name) ? ns * 0.18 : 0); if (c.name) { s += say(c.greet, 64, y, (sq ? 78 : 104) * k, font, ink, { w: wt }); y += (sq ? 66 : 88) * (c.hi ? 0.86 : 1); } const y1 = y; s += says(b, 64, y, 1.06, font, ink, { w: wt }); y += (b.rows.length - 1) * b.size * 1.06; if (c.from) { y += b.size * 1.2; s += say(c.from, 64, y, b.size, font, hat, { w: wt }); }
    const last = b.rows.length - 1, rowEnd = i => 64 + wide(b.rows[i], font, b.size, wt) + 26, rowY = i => y1 + i * b.size * 1.06 - b.size * 0.24; const back = hx < rowEnd(last) + 30, from = back ? [rowEnd(last) - 10, rowY(last) + b.size * 0.62] : [Math.min(W - 60, rowEnd(last)), rowY(last)], side = back ? 0.3 : 1; const pts = [from, [Math.min(W - 40, Math.max(from[0], hx) + 130 * side), from[1] + (back ? 34 : -30)], [hx + 150 * side, (from[1] + hy) / 2], [hx + 5, hy]];
    const bez = Array.from({ length: 34 }, (_, i) => { const t = i / 33, m = 1 - t; return [0, 1].map(j => m * m * m * pts[0][j] + 3 * m * m * t * pts[1][j] + 3 * m * t * t * pts[2][j] + t * t * t * pts[3][j]); }); const e = bez[33], f = bez[27], a = Math.atan2(e[1] - f[1], e[0] - f[0]);
    s += path(pen(shaky(r, bez, 3), 9), hat) + path(pen([[e[0] - Math.cos(a - 0.55) * 36, e[1] - Math.sin(a - 0.55) * 36], e, [e[0] - Math.cos(a + 0.55) * 36, e[1] - Math.sin(a + 0.55) * 36]].flatMap((q, i, l) => i < 2 ? [q, [(q[0] + l[i + 1][0]) / 2, (q[1] + l[i + 1][1]) / 2]] : [q]), 9, { streamline: 0 }), hat);
    return sheet(s, H);
  },
};

// ---------- putting a card together ----------
const KeyDoCard = {
  current: null,
  async set(o) {
    o = { design: 'calendar', occasion: 'birthday', name: '', from: '', message: '', size: 'post', tone: 0, lang: 'en', photo: '', face: null, who: '', seed: 0, date: '', week: 0, ...o };
    this.current = o;
    const occ = OCCASIONS[o.occasion] || OCCASIONS.birthday, hi = o.lang === 'hi', H = SIZES[o.size] || 1350, key = DESIGNS[o.design] ? o.design : 'calendar', d = DESIGNS[key], name = o.name.trim().replace(/\s+/g, ' ');
    const at = /^(\d{4})-(\d\d)-(\d\d)$/.exec(o.date), date = at ? new Date(+at[1], at[2] - 1, +at[3]) : new Date();
    // One line of text: the person's own, else one for who it is for, else the design's own.
    const seed = Math.max(0, Math.floor(o.seed || 0)), group = hi ? occ.lines.hi : occ.lines[o.who] || occ.lines.any, order = Object.keys(DESIGNS).indexOf(key), own = (o.photo && d.ownPhoto) || d.own, plain = !o.who && !seed && (o.occasion === 'birthday' || d.always);
    const said = o.message.trim() || (plain ? own[hi ? 1 : 0] : group[(hash(name + o.who) + order + seed) % group.length]);
    const tone = ((o.tone % d.tones.length) + d.tones.length) % d.tones.length;
    const c = { hi, name, tone, week: o.week === 1 ? 1 : 0, cake: ['birthday', 'anniversary', 'work'].includes(o.occasion), greet: hi ? occ.hi[0] : occ.greet, day: (o.moves ? (hi ? occ.hi[0] : occ.greet) : hi ? occ.hi[1] : occ.day).replace('{n}', name || (hi ? 'आप' : 'Your')).replace('Your’s', 'Your').replace('आप का', 'आपका').replace('आप की', 'आपकी'), msg: said, from: o.from.trim(), date, photo: /^data:image/.test(o.photo) ? o.photo.replace(/"/g, '') : '', photoSize: [0, 0], cut: !!o.cut, face: Array.isArray(o.face) && o.face.length === 4 ? o.face : null };
    const all = [name, c.greet, c.day, said, c.from, 'Aa09 &', hi ? 'जनवरी सोमवार आदरणीय' : 'Esteemed Attention'].join(' ');
    await Promise.all(d.faces.flatMap(([f, w]) => [document.fonts.load(`${w} 40px ${f}`, all).catch(() => 0), hi || /[\u0900-\u097f]/.test(all) ? document.fonts.load(`${w} 40px ${f}`, 'अआ' + all).catch(() => 0) : 0]));
    if (/[\u0900-\u097f]/.test(all)) await Promise.all([['Kalam', 400], ['Kalam', 700], ['Modak', 400], ['Khand', 500], ['Khand', 700]].map(([f, w]) => document.fonts.load(`${w} 40px ${f}`, all).catch(() => 0)));
    if (c.photo) await new Promise(k => { const m = new Image(); m.onload = () => { c.photoSize = [m.naturalWidth, m.naturalHeight]; k(); }; m.onerror = () => { c.photo = ''; k(); }; m.src = c.photo; });
    if (this.current !== o) return false;
    const p = d.tones[tone], box = document.getElementById('card');
    box.style.height = H + 'px'; box.innerHTML = d.draw(c, p, H, rng(key + o.occasion + name + seed));
    this.fitWindow(); document.body.dataset.ready = '1';
    return true;
  },
  fitWindow() {
    const box = document.getElementById('card'), H = parseFloat(box.style.height) || 1350, k = Math.min(innerWidth / W, innerHeight / H) || 1;
    document.getElementById('fit').style.transform = `translate(${(innerWidth - W * k) / 2}px,${(innerHeight - H * k) / 2}px) scale(${k})`;
  },
  designs: Object.keys(DESIGNS), occasions: Object.keys(OCCASIONS),
};
addEventListener('resize', () => KeyDoCard.fitWindow());
window.KeyDoCard = KeyDoCard;
