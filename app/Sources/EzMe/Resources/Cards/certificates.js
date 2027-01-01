// KeyDo certificates, landscape: Seal, Poster and Ribbon. The card fields are used as they are: name, message (what for), from (who signs) and the day.
{
  SIZES.wide = 764;
  OCCASIONS.certificate = { greet: 'Certificate', day: 'Certificate', hi: ['प्रमाण पत्र', 'प्रमाण पत्र'], lines: { any: ['for work that made everybody else look up.'], hi: ['शानदार काम के लिए।'] } };
  const when = c => c.date.toLocaleDateString(c.hi ? 'hi-IN' : 'en-GB', { day: 'numeric', month: 'long', year: 'numeric' });
  const petals = (x, y, R, n, f) => path(curve(Array.from({ length: n * 4 }, (_, i) => { const a = i * TAU / (n * 4), q = R * (i % 4 < 2 ? 1 : 0.9); return [x + Math.cos(a) * q, y + Math.sin(a) * q]; }), true), f);
  const star = (x, y, R, f) => path(poly(Array.from({ length: 10 }, (_, i) => { const a = -Math.PI / 2 + i * Math.PI / 5, q = i % 2 ? R * 0.46 : R; return [x + Math.cos(a) * q, y + Math.sin(a) * q]; })), f);
  const reason = c => c.hi ? c.msg : /^(for|who|in|as)\b/i.test(c.msg) ? c.msg : 'for ' + c.msg.charAt(0).toLowerCase() + c.msg.slice(1);
  const sign = (c, x, y, ink, a, room = 300) => c.from ? say(c.from, x, y - 16, sized(c.from, F.grace, 62, room - 20), F.grace, ink, { a }) + rect(a === 'end' ? x - room : a === 'middle' ? x - room / 2 : x, y, room, 2.5, ink) + say(c.hi ? 'हस्ताक्षर' : 'Signed', x, y + 32, 20, F.inknut, ink, { a }) : '';
  const dated = (c, x, y, ink, a, room = 300) => say(when(c), x, y - 18, sized(when(c), F.inknut, 27, room - 10), F.inknut, ink, { a }) + rect(a === 'end' ? x - room : a === 'middle' ? x - room / 2 : x, y, room, 2.5, ink) + say(c.hi ? 'दिनांक' : 'Date', x, y + 32, 20, F.inknut, ink, { a });
  const faces = [['Rozha', 400], ['Inknut', 400], ['Grace', 400], ['Kalam', 400]];

  DESIGNS.certseal = {
    always: true, own: ['for work that made everybody else look up.', 'शानदार काम के लिए।'], faces,
    tones: [['#FBF6EA', '#1F3B2C', '#C9992E', '#E8D9B0'], ['#FFFFFF', '#1B2A57', '#D2492A', '#DCE3F4'], ['#F9EFEA', '#5A1A2B', '#B98A2F', '#EBD3CB']],
    draw(c, p, H) {
      const [paper, ink, gold, pale] = p; let s = rect(0, 0, W, H, paper);
      // A border of one woven line, like a banknote.
      const weave = (x0, y0, x1, y1, n, phase) => { const L = Math.hypot(x1 - x0, y1 - y0), dx = (x1 - x0) / L, dy = (y1 - y0) / L; return Array.from({ length: n + 1 }, (_, i) => { const t = i / n, o = Math.sin(t * Math.PI * Math.round(L / 27) + phase) * 9; return [x0 + (x1 - x0) * t - dy * o, y0 + (y1 - y0) * t + dx * o]; }); };
      const b = 40; for (const f of [0, Math.PI]) for (const e of [[b, b, W - b, b], [W - b, b, W - b, H - b], [W - b, H - b, b, H - b], [b, H - b, b, b]]) s += line(curve(weave(...e, Math.round(Math.hypot(e[2] - e[0], e[3] - e[1]) / 7), f)), ink, 3);
      for (const [x, y] of [[b, b], [W - b, b], [W - b, H - b], [b, H - b]]) s += petals(x, y, 25, 8, paper) + petals(x, y, 20, 8, gold);
      s += rect(64, 64, W - 128, H - 128, 'none', `stroke="${pale}" stroke-width="3"`);
      s += say(c.hi ? 'प्रमाण पत्र' : 'Certificate', W / 2, 172, 88, F.rozha, ink, { a: 'middle' }) + say(c.hi ? 'यह सम्मान दिया जाता है' : 'This one belongs to', W / 2, 226, 25, F.inknut, ink, { a: 'middle' });
      const name = c.name || (c.hi ? 'नाम' : 'Your name'), ns = sized(name, F.grace, 150, 840); s += say(name, W / 2, 360, ns, F.grace, gold === '#D2492A' ? gold : ink, { a: 'middle' }) + rect(200, 384, 680, 3, gold);
      const m = block(reason(c), F.inknut, 31, 780, 2); s += says(m, W / 2, 444, 1.45, F.inknut, ink, { a: 'middle' });
      s += dated(c, 110, 628, ink, 'start', 280) + sign(c, W - 110, 628, ink, 'end', 280);
      s += path(poly([[500, 620], [474, 716], [506, 700], [530, 724], [546, 640]]), ink) + path(poly([[580, 620], [606, 716], [574, 700], [550, 724], [534, 640]]), ink) + petals(W / 2, 604, 66, 16, gold) + `<circle cx="${W / 2}" cy="604" r="46" fill="none" stroke="${paper}" stroke-width="3"/>` + star(W / 2, 604, 30, paper);
      return sheet(s, H);
    },
  };

  DESIGNS.certposter = {
    always: true, own: ['for work that made everybody else look up.', 'शानदार काम के लिए।'], faces: [...faces, ['Bowlby', 400], ['Modak', 400], ['Londrina', 400], ['Khand', 500]],
    tones: [['#F4B6C8', '#D33A2C', '#FFF8EE', '#3A1420'], ['#BFE0D2', '#1C4B8F', '#FFFDF4', '#12264A'], ['#F7CF46', '#1E6B52', '#FFFBEA', '#17352B']],
    draw(c, p, H, r) {
      const [ground, a, white, ink] = p; let s = rect(0, 0, W, H, ground);
      // Rays from the lower right corner, the sun behind the winner.
      for (let i = 0; i < 9; i++) { const t0 = Math.PI + i * 0.1745, t1 = t0 + 0.0873; s += path(poly([[W, H], [W + Math.cos(t0) * 1500, H + Math.sin(t0) * 1500], [W + Math.cos(t1) * 1500, H + Math.sin(t1) * 1500]]), white, 'opacity=".55"'); }
      const name = c.name || 'Your name', b = block(name, F.bowlby, 150, 950, 2); s += say(c.hi ? 'प्रमाण पत्र' : 'Certificate for', 60, 108, 50, F.londrinaText, ink);
      let y = 128 + b.size * 0.86; s += says(b, 56, y, 0.98, F.bowlby, a); y += (b.rows.length - 1) * b.size * 0.98 + 74; const m = block(reason(c), F.londrinaText, 50, 700, 3); s += says(m, 60, y, 1.08, F.londrinaText, ink);
      s += dated(c, 60, H - 84, ink, 'start', 270) + sign(c, 380, H - 84, ink, 'start', 270);
      // A big medal with a face, because winning is fun.
      const x = W - 180, yy = H - 190, R = 128; s += petals(x, yy, R + 22, 14, white) + petals(x, yy, R, 14, a) + `<circle cx="${x - 40}" cy="${yy - 22}" r="11" fill="${white}"/><circle cx="${x + 40}" cy="${yy - 22}" r="11" fill="${white}"/>` + line(`M${x - 54} ${yy + 22}C${x - 30} ${yy + 66} ${x + 30} ${yy + 66} ${x + 54} ${yy + 22}`, white, 12);
      return sheet(s, H);
    },
  };

  DESIGNS.certribbon = {
    always: true, own: ['for work that made everybody else look up.', 'शानदार काम के लिए।'], faces,
    tones: [['#FFFFFF', '#F0532D', '#1A1918', '#F7E7DF'], ['#F5F1E6', '#2F4FC2', '#14183A', '#E2E4F2'], ['#F3F6EF', '#1F7A57', '#14291F', '#DCEBDD']],
    draw(c, p, H) {
      const [paper, a, ink, pale] = p; let s = rect(0, 0, W, H, paper);
      // One wide band runs down the left side and folds into the seal.
      s += rect(70, 0, 200, H - 150, a) + path(poly([[70, H - 150], [270, H - 150], [270, H - 60], [170, H - 130], [70, H - 60]]), a) + petals(170, H - 300, 126, 18, paper) + petals(170, H - 300, 108, 18, ink) + star(170, H - 300, 54, paper);
      s += `<g transform="translate(190 322) rotate(-90)">${say(c.hi ? 'प्रमाण पत्र' : 'Certificate', 0, 0, c.hi ? 60 : 56, F.rozha, paper)}</g>`;
      const x = 340, name = c.name || 'Your name'; s += rect(x, 96, 680, 3, ink) + say(c.hi ? 'यह सम्मान मिला' : 'Presented to', x, 152, 28, F.inknut, ink); const b = block(name, F.rozha, 112, 680, 2); let y = 176 + b.size * 0.82; s += says(b, x - 4, y, 0.95, F.rozha, a); y += (b.rows.length - 1) * b.size * 0.95 + 72;
      const m = block(reason(c), F.inknut, 31, 660, 3); s += says(m, x, y, 1.45, F.inknut, ink) + dated(c, x, H - 110, ink, 'start', 290) + sign(c, 1020, H - 110, ink, 'end', 330);
      return sheet(s, H);
    },
  };
  KeyDoCard.designs = Object.keys(DESIGNS);
  // The three are landscape whatever size was asked for.
  const before = KeyDoCard.set;
  KeyDoCard.set = function (o) { return before.call(this, /^cert/.test(o.design || '') ? { ...o, size: 'wide' } : o); };
}
