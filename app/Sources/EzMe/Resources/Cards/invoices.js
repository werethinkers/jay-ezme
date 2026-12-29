// KeyDo invoices. Four layouts on a real page, drawn in code. Every number arrives already worked out and written.
// KeyDoCard.set({kind:'invoice', design, tone, title, number, date, due, from, fromMore, to, toMore, items:[{name, qty, price, total}], sums:[[label, value]], total, pay, note})
const KDInvoices = (() => {
  const H = 1527, SA = 'Sans,Khand,sans-serif', SH = 'Shoulders,Khand,sans-serif';
  const T = (t, x, y, s, c, o = {}) => `<text x="${n1(x)}" y="${n1(y)}" font-family="${o.f || SA}" font-size="${n1(s)}" fill="${c}" font-weight="${o.w || 400}" text-anchor="${o.a || 'start'}" style="font-variant-numeric:tabular-nums">${esc(t)}</text>`;
  const text = (t, x, y, s, c, room, o = {}) => { const l = wrap(t || '', o.f || SA, s, room, o.w || 400).filter(Boolean).slice(0, o.most || 5); return { h: l.length * s * 1.36, s: l.map((r, i) => T(r, x, y + i * s * 1.36, s, c, o)).join('') }; };
  const rule = (x, y, w, c, h = 1.5) => rect(x, y, w, h, c);
  /// The lines of the bill. Many lines get smaller together, so they always stay on the page.
  const table = (c, x, y, w, room, ink, soft, o = {}) => {
    const n = c.items.length, deep = n > 8 ? 1 : 2, s = Math.min(n > 14 ? 17 : n > 9 ? 20 : 23, ...c.items.map(i => sized(i.total, SA, 23, w * (w < 700 ? 0.235 : 0.19), 600))), tight = w < 700, cols = [x + w * (tight ? 0.5 : 0.62), x + w * (tight ? 0.745 : 0.80), x + w], nw = w * (tight ? 0.42 : 0.52); let r = '', q = y;
    r += T(c.words[0], x, q, 18, soft, { w: 600 }) + T(c.words[1], cols[0], q, 18, soft, { w: 600, a: 'end' }) + T(c.words[2], cols[1], q, 18, soft, { w: 600, a: 'end' }) + T(c.words[3], cols[2], q, 18, soft, { w: 600, a: 'end' }); q += 18; r += rule(x, q, w, ink, o.head || 2);
    const tall = c.items.map(i => Math.min(deep, wrap(i.name, SA, s, nw, 600).length)), need = tall.reduce((a, b) => a + b * s * 1.3, 0), pad = Math.max(8, Math.min(26, (room - need) / Math.max(1, n) / 2));
    c.items.forEach((i, k) => { q += pad + s; const l = wrap(i.name, SA, s, nw, 600).slice(0, deep); l.forEach((t, j) => { r += T(t, x, q + j * s * 1.3, s, ink, { w: 600 }); }); r += T(i.qty, cols[0], q, s, ink, { a: 'end' }) + T(i.price, cols[1], q, s, ink, { a: 'end' }) + T(i.total, cols[2], q, s, ink, { w: 600, a: 'end' }); q += (l.length - 1) * s * 1.3 + pad * 0.8; r += rule(x, q, w, o.line || soft, o.thin || 1); });
    return { s: r, y: q };
  };
  const sums = (c, x, y, w, ink, soft) => { let r = '', q = y; for (const [a, b] of c.sums) { q += 38; r += T(a, x, q, 22, soft) + T(b, x + w, q, 22, ink, { a: 'end' }); } return { s: r, y: q }; };
  const facts = (list, x, y, ink, soft, gap) => list.map(([a, b], i) => T(a, x + i * gap, y, 18, soft) + T(b, x + i * gap, y + 32, 23, ink, { w: 600 })).join('');

  const D = {
    // The amount first: it is what the reader looks for.
    amount: { tones: [['#FFFFFF', '#16181B', '#E4502B', '#6A7178'], ['#FFFFFF', '#14213D', '#1C54D1', '#66708A'], ['#FFFFFF', '#12281F', '#0F7A55', '#62756C']], draw(c, [bg, ink, spot, soft]) {
      let o = rect(0, 0, W, H, bg) + T(c.from, 72, 104, 34, ink, { w: 700 }) + text(c.fromMore, 1008, 92, 19, soft, 380, { a: 'end' }).s;
      const s = sized(c.total, SA, 168, 936, 700); o += T(c.due_line, 72, 276, 26, soft) + T(c.total, 66, 276 + s * 0.92, s, spot, { w: 700 });
      const y = 500; o += rule(72, y, 936, ink, 3); const a = text(c.to, 72, y + 84, 30, ink, 420, { w: 700, most: 2 }); o += (c.to ? T(c.words[4], 72, y + 44, 18, soft) : '') + a.s + text(c.toMore, 72, y + 84 + a.h - 4, 20, soft, 420).s + facts([[c.title, c.number], [c.words[5], c.date], [c.words[6], c.due]], 540, y + 44, ink, soft, 164);
      const t = table(c, 72, y + 250, 936, 380, ink, soft, { line: '#DDE1E4' }); o += t.s; const u = sums(c, 640, t.y + 16, 368, ink, soft); o += u.s + rule(640, u.y + 20, 368, ink, 3) + T(c.words[7], 640, u.y + 62, 26, ink, { w: 700 }) + T(c.total, 1008, u.y + 62, 26, ink, { w: 700, a: 'end' }); return o + end(c, 72, ink, soft, 936);
    } },
    // A coloured side with everything about the two people; the work has the white side to itself.
    side: { tones: [['#12355B', '#FFFFFF', '#B9CCE0', '#16181B'], ['#0F5B43', '#FFFFFF', '#BCD9CC', '#16181B'], ['#2B2B2B', '#FFFFFF', '#C9C9C9', '#16181B']], draw(c, [bar, on, pale, ink]) {
      const soft = '#666E75'; let o = rect(0, 0, W, H, '#FFFFFF') + rect(0, 0, 330, H, bar), y = 96; const part = (a, b, more, only) => { if (!b && !more && !only) return; const n = text(b, 44, y + 38, 26, on, 250, { w: 700, most: 3 }); o += T(a, 44, y, 18, pale) + n.s; const m = text(more, 44, y + 38 + n.h, 18, pale, 250, { most: 6 }); o += m.s; y += 38 + n.h + m.h + 46; };
      part(c.words[8], c.from, c.fromMore); part(c.words[4], c.to, c.toMore); for (const [a, b] of [[c.words[5], c.date], [c.words[6], c.due]]) { o += T(a, 44, y, 18, pale) + T(b, 44, y + 34, 24, on, { w: 600 }); y += 88; } if (c.pay) { y += 10; part(c.words[9], '', '', 1); y -= 84 + 0; o += text(c.pay, 44, y + 38, 19, on, 250, { most: 8 }).s; }
      o += T(c.title, 386, 132, 60, ink, { w: 700 }) + T(c.number, 1024, 132, 28, soft, { a: 'end', w: 600 }); const t = table(c, 386, 236, 638, 640, ink, soft, { line: '#DDE1E4' }); o += t.s; const u = sums(c, 660, t.y + 14, 364, ink, soft); o += u.s + T(c.words[7], 386, u.y + 104, 28, ink, { w: 700 }) + T(c.total, 1024, u.y + 110, sized(c.total, SA, 66, 470, 700), bar, { w: 700, a: 'end' }) + text(c.note, 386, H - 96, 20, soft, 638, { most: 2 }).s; return o;
    } },
    // An account book: ruled paper, a red margin, a total struck twice.
    ledger: { tones: [['#F7F3E6', '#1D2B3A', '#C4362B', '#9DB7C4'], ['#EEF4EA', '#1F3A2C', '#B7472A', '#A5C2A8'], ['#FFFFFF', '#1B1B1B', '#C4362B', '#BFCBD6']], draw(c, [bg, ink, red, blue]) {
      const soft = '#5F6A70'; let o = rect(0, 0, W, H, bg); for (let y = 470; y < H - (c.pay || c.note ? 190 : 40); y += 46) o += rule(0, y, W, blue, 1.2); o += rule(118, 0, 0, red) + rect(118, 0, 2, H, red) + rect(125, 0, 2, H, red);
      const x = 156, r = 1012; o += T(c.from, x, 112, sized(c.from, SH, 78, 540), ink, { f: SH }) + text(c.fromMore, x, 152, 19, soft, 480, { most: 3 }).s + T(c.title, r, 100, 28, red, { w: 700, a: 'end' }) + T(c.number, r, 138, 26, ink, { w: 600, a: 'end' }) + T(c.date, r, 174, 21, soft, { a: 'end' }) + T(c.words[6] + ' ' + c.due, r, 206, 21, soft, { a: 'end' });
      if (c.to) o += T(c.words[4], x, 292, 18, soft) + T(c.to, x, 334, sized(c.to, SA, 32, 820, 700), ink, { w: 700 }) + text(c.toMore, x, 366, 19, soft, 820, { most: 2 }).s;
      const big = c.items.length > 13, st = big ? 1 : c.items.length > 7 ? 1 : 2, s = 22; let y = 460; o += T(c.words[0], x, y, 18, red, { w: 600 }) + T(c.words[1], 690, y, 18, red, { w: 600, a: 'end' }) + T(c.words[2], 850, y, 18, red, { w: 600, a: 'end' }) + T(c.words[3], r, y, 18, red, { w: 600, a: 'end' });
      for (const i of c.items) { y += 46 * st; o += T(wrap(i.name, SA, s, 440, 600)[0], x, y, s, ink, { w: 600 }) + T(i.qty, 690, y, s, ink, { a: 'end' }) + T(i.price, 850, y, s, ink, { a: 'end' }) + T(i.total, r, y, s, ink, { w: 600, a: 'end' }); }
      y += 46; for (const [a, b] of c.sums) { y += 46; o += T(a, 850, y, 21, soft, { a: 'end' }) + T(b, r, y, 21, ink, { a: 'end' }); } y += 92; const w = Math.max(240, wide(c.total, SA, 44, 700) + 40); o += T(c.words[7], r - w - 24, y, 26, ink, { w: 700, a: 'end' }) + T(c.total, r, y, 44, ink, { w: 700, a: 'end' }) + rect(r - w, y - 54, w, 2.5, ink) + rect(r - w, y + 14, w, 2.5, red) + rect(r - w, y + 21, w, 2.5, red); return o + end(c, x, ink, soft, 856, bg);
    } },
    // Bold and short: the title fills the top, the facts sit under it.
    bold: { tones: [['#FC774D', '#16181B', '#FFFFFF'], ['#F6C21C', '#16181B', '#FFFFFF'], ['#C9D8F2', '#14213D', '#FFFFFF']], draw(c, [top, ink, bg]) {
      const soft = '#626A71', t0 = c.title.toUpperCase(), s = Math.min(330, 936 / wide(t0, SH, 1)); let o = rect(0, 0, W, H, bg) + rect(0, 0, W, 470, top) + T(c.from, 72, 92, 30, ink, { w: 700 }) + T(c.number, 1008, 92, 30, ink, { w: 700, a: 'end' }) + T(t0, 66, 432, s, ink, { f: SH });
      let y = 540; const a = text(c.to, 72, y + 36, 26, ink, 270, { w: 700, most: 2 }), b = text(c.from, 380, y + 36, 26, ink, 270, { w: 700, most: 2 }); o += (c.to ? T(c.words[4], 72, y, 18, soft) : '') + a.s + text(c.toMore, 72, y + 36 + a.h, 19, soft, 270, { most: 4 }).s + (c.from ? T(c.words[8], 380, y, 18, soft) : '') + b.s + text(c.fromMore, 380, y + 36 + b.h, 19, soft, 270, { most: 4 }).s + T(c.words[5], 740, y, 18, soft) + T(c.date, 740, y + 36, 24, ink, { w: 600 }) + T(c.words[6], 740, y + 84, 18, soft) + T(c.due, 740, y + 120, 24, ink, { w: 600 });
      const t = table(c, 72, 778, 936, 330, ink, soft, { head: 4, line: '#DDE1E4' }); o += t.s; const u = sums(c, 640, t.y + 10, 368, ink, soft), w = Math.max(420, wide(c.total, SA, 46, 700) + 190); o += u.s + rect(1008 - w, u.y + 28, w, 88, top) + T(c.words[7], 1008 - w + 26, u.y + 84, 26, ink, { w: 700 }) + T(c.total, 984, u.y + 88, 46, ink, { w: 700, a: 'end' }); return o + end(c, 72, ink, soft, 936);
    } },
  };
  const end = (c, x, ink, soft, w, bg) => { const p = wrap(c.pay || '', SA, 20, w * 0.52).filter(Boolean).slice(0, 4), n = wrap(c.note || '', SA, 20, w * 0.36).filter(Boolean).slice(0, 4); if (!p.length && !n.length) return ''; const y = H - 66 - (Math.max(p.length, n.length) - 1) * 28; return ('') + (p.length ? T(c.words[9], x, y - 32, 18, soft) : '') + p.map((t, i) => T(t, x, y + i * 28, 20, ink, { w: 600 })).join('') + n.map((t, i) => T(t, x + w, y + i * 28, 20, soft, { a: 'end' })).join(''); };
  return { D, async draw(o) {
    const c = { words: ['Item', 'Qty', 'Price', 'Amount', 'Bill to', 'Date', 'Due', 'Total', 'From', 'Pay to'], title: 'Invoice', due_line: 'Due ' + o.due, note: '', pay: '', sums: [], items: [], ...o }, d = D[o.design] || D.amount, all = JSON.stringify(c);
    await Promise.all(['400 40px Sans', '600 40px Sans', '700 40px Sans', '400 40px Shoulders', ...(/[\u0900-\u097f]/.test(all) ? ['500 40px Khand', '700 40px Khand'] : [])].map(f => document.fonts.load(f, all).catch(() => 0)));
    return { H, svg: () => sheet(d.draw(c, d.tones[((o.tone % 3) + 3) % 3]), H) };
  } };
})();
