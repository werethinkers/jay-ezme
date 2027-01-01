// KeyDo cards with a photo in the middle of the idea: Flowers, Photo booth, Cover star and Sticker.
// Drawn by code like the others: the name decides the flowers, flat inks, no gradients. Without a photo a bouquet takes its place.
{
  const hearty = (x, y, z, f, rot = 0) => `<path transform="translate(${n1(x)} ${n1(y)}) rotate(${n1(rot)}) scale(${z})" d="M0 30C-46 -2 -40 -38 -16 -38C-6 -38 0 -30 0 -22C0 -30 6 -38 16 -38C40 -38 46 -2 0 30Z" fill="${f}"/>`;
  const starry = (x, y, R, f, rot = 0, n = 4, k = 0.3) => path(poly(Array.from({ length: n * 2 }, (_, i) => { const a = rot + i * Math.PI / n, q = i % 2 ? R * k : R; return [x + Math.cos(a) * q, y + Math.sin(a) * q]; })), f, 'stroke-linejoin="round"');
  /// One flower, seen from the front. Four kinds.
  const flower = (r, x, y, R, kind, a, b) => {
    const turn = r() * 360; let s = '';
    if (kind === 0) { const n = 11; for (let i = 0; i < n; i++) s += `<ellipse cx="0" cy="${n1(-R * 0.62)}" rx="${n1(R * 0.17)}" ry="${n1(R * (0.36 + r() * 0.05))}" transform="rotate(${n1(i * 360 / n + r() * 6)})" fill="${a}"/>`; s += `<circle r="${n1(R * 0.27)}" fill="${b}"/>`; }
    else if (kind === 1) { for (let i = 0; i < 5; i++) s += `<path transform="rotate(${i * 72 + r() * 6})" d="M0 0C${n1(-R * 0.66)} ${n1(-R * 0.34)} ${n1(-R * 0.5)} ${n1(-R * 1.04)} 0 ${n1(-R * 0.9)}C${n1(R * 0.5)} ${n1(-R * 1.04)} ${n1(R * 0.66)} ${n1(-R * 0.34)} 0 0Z" fill="${a}"/>`; for (let i = 0; i < 5; i++) s += line(`M0 ${n1(-R * 0.2)}V${n1(-R * 0.52)}`, b, R * 0.05, `transform="rotate(${i * 72})"`); s += `<circle r="${n1(R * 0.16)}" fill="${b}"/>`; }
    else if (kind === 2) { for (const [q, n, f] of [[1, 9, a], [0.68, 7, b], [0.4, 5, a]]) { const p = Array.from({ length: n * 6 }, (_, i) => { const t = i / (n * 6), v = R * q * (0.86 + 0.14 * Math.abs(Math.sin(t * Math.PI * n))); return [Math.cos(t * TAU) * v, Math.sin(t * TAU) * v]; }); s += path(curve(p, true), f); } s += `<circle r="${n1(R * 0.13)}" fill="${b}"/>`; }
    else { for (let i = 0; i < 8; i++) s += `<path transform="rotate(${i * 45 + r() * 5})" d="M0 0C${n1(-R * 0.3)} ${n1(-R * 0.4)} ${n1(-R * 0.34)} ${n1(-R * 0.82)} ${n1(-R * 0.14)} ${n1(-R * 0.96)}L0 ${n1(-R * 0.84)}L${n1(R * 0.14)} ${n1(-R * 0.96)}C${n1(R * 0.34)} ${n1(-R * 0.82)} ${n1(R * 0.3)} ${n1(-R * 0.4)} 0 0Z" fill="${a}"/>`; s += `<circle r="${n1(R * 0.24)}" fill="${b}"/>` + Array.from({ length: 7 }, (_, i) => `<circle cx="${n1(Math.cos(i * 0.9) * R * 0.14)}" cy="${n1(Math.sin(i * 0.9) * R * 0.14)}" r="${n1(R * 0.03)}" fill="${a}"/>`).join(''); }
    return `<g transform="translate(${n1(x)} ${n1(y)}) rotate(${n1(turn)})">${s}</g>`;
  };
  const leaf = (x, y, L, deg, f, vein) => `<g transform="translate(${n1(x)} ${n1(y)}) rotate(${n1(deg)})"><path d="M0 0C${n1(-L * 0.34)} ${n1(-L * 0.3)} ${n1(-L * 0.26)} ${n1(-L * 0.78)} 0 ${n1(-L)}C${n1(L * 0.26)} ${n1(-L * 0.78)} ${n1(L * 0.34)} ${n1(-L * 0.3)} 0 0Z" fill="${f}"/>${line(`M0 ${n1(-L * 0.08)}V${n1(-L * 0.8)}`, vein, Math.max(2, L * 0.025))}</g>`;
  /// The photo in a box, with the face where the box wants it. `at` is where the middle of the face goes, from 0 to 1.
  const shot = (c, x, y, w, h, id, o = {}) => {
    const pw = c.photoSize[0] || 3, ph = c.photoSize[1] || 4; let k = Math.max(w / pw, h / ph) * (o.zoom || 1), ox, oy; const at = o.at || [0.5, 0.42];
    if (c.face) { const [fx, fy, fw, fh] = c.face, want = (o.head || 0.34) * h / Math.max(0.01, fh * ph); k = Math.max(Math.max(w / pw, h / ph), Math.min(want, k * 3)); ox = at[0] * w - (fx + fw / 2) * pw * k; oy = at[1] * h - (fy + fh / 2) * ph * k; }
    else { ox = (w - pw * k) / 2; oy = (h - ph * k) * 0.3; }
    ox = Math.max(w - pw * k, Math.min(0, ox)); oy = Math.max(h - ph * k, Math.min(0, oy));
    return `<g clip-path="url(#${id})"><image href="${c.photo}" x="${n1(x + ox)}" y="${n1(y + oy)}" width="${n1(pw * k)}" height="${n1(ph * k)}" preserveAspectRatio="none" ${o.filter ? `filter="url(#${o.filter})"` : ''}/></g>`;
  };
  /// Two inks instead of all colours.
  const duo = (id, dark, light) => { const q = [1, 3, 5].map(i => [parseInt(dark.substr(i, 2), 16) / 255, parseInt(light.substr(i, 2), 16) / 255].map(v => v.toFixed(3)).join(' ')); return `<filter id="${id}" color-interpolation-filters="sRGB"><feColorMatrix type="matrix" values=".34 .55 .11 0 0 .34 .55 .11 0 0 .34 .55 .11 0 0 0 0 0 1 0"/><feComponentTransfer>${['R', 'G', 'B'].map((n, i) => `<feFunc${n} type="table" tableValues="${q[i]}"/>`).join('')}</feComponentTransfer></filter>`; };
  const bunch = (r, cx, cy, R, inks, leafs, count = 15) => { let s = ''; for (let i = 0; i < 12; i++) { const a = i * TAU / 12 + r() * 0.3; s += leaf(cx + Math.cos(a) * R * 0.66, cy + Math.sin(a) * R * 0.66, R * 0.52, a * 57.3 + 90, leafs[i % leafs.length], leafs[(i + 1) % leafs.length]); } const at = []; for (let i = 0; i < 400 && at.length < count; i++) { const a = r() * TAU, d = Math.sqrt(r()) * R * 0.74, q = R * (0.2 + r() * 0.13), x = cx + Math.cos(a) * d, y = cy + Math.sin(a) * d; if (at.every(v => Math.hypot(v[0] - x, v[1] - y) > (v[2] + q) * 0.72)) at.push([x, y, q]); } at.forEach((v, i) => { const a = inks[i % inks.length], b = inks[(i + 2) % inks.length]; s += flower(r, v[0], v[1], v[2], Math.floor(r() * 4), a, b); }); return s; };
  const nameRows = (c, font, max, room, wt = 400) => { const name = c.name || c.greet, one = sized(name, font, max, room, wt); if (one > max * 0.52 || !/\s/.test(name)) return { rows: [name], size: one }; return block(name, font, max * 0.72, room, 2, wt); };

  // ---------- 9. Flowers: the photo stands in an arch, and flowers grow around it ----------
  DESIGNS.bloom = {
    always: true,
    own: ['Here are flowers that never need water. Like you, they only need attention.', 'ये फूल कभी नहीं मुरझाएँगे।'],
    faces: [['Grace', 400], ['Inknut', 400], ['Kalam', 400]],
    tones: [['#FBEFE3', '#E4572E', '#F4A7B9', '#F2B705', '#2F5D43', '#7FA36B', '#3A1F1A'], ['#DCE8F7', '#2D4FA2', '#FFFFFF', '#F7C948', '#1E4D45', '#6FA08B', '#14213D'], ['#F7D9E3', '#B5174B', '#FFF4EA', '#F49D37', '#3C5A2A', '#93A85B', '#4A0E27']],
    draw(c, p, H, r) {
      const [ground, a, b, d, g1, g2, ink] = p, sq = H < 1200, tall = H > 1500, font = F.grace; let s = rect(0, 0, W, H, ground), defs = '';
      const aw = sq ? 430 : 560, top = sq ? 64 : tall ? 220 : 84, ah = sq ? 540 : tall ? 900 : 710, x = (W - aw) / 2, base = top + ah, inks = [a, b, d];
      const arch = (m) => `M${x - m} ${base + m}V${top + aw / 2}A${aw / 2 + m} ${aw / 2 + m} 0 0 1 ${x + aw + m} ${top + aw / 2}V${base + m}Z`;
      // Behind the arch: stems and leaves, leaning out.
      for (const side of [-1, 1]) for (let i = 0; i < 9; i++) { const t = i / 8, px = W / 2 + side * (aw / 2 + 14), py = base - t * ah * 0.94; s += leaf(px, py, (sq ? 120 : 165) * (0.75 + r() * 0.5), side * (38 + t * 20 + r() * 26), i % 2 ? g1 : g2, i % 2 ? g2 : g1); }
      s += path(arch(16), b === '#FFFFFF' || b === '#FFF4EA' ? a : b);
      if (c.photo) { defs += `<clipPath id="ar"><path d="${arch(0)}"/></clipPath>`; s += shot(c, x, top, aw, ah, 'ar', { head: 0.3, at: [0.5, 0.42] }); }
      else s += path(arch(0), ink) + bunch(r, W / 2, top + ah * 0.48, aw * 0.44, inks, [g2, g1], 13);
      // Flowers climb up both sides, big at the foot, and never over the face.
      for (const side of [-1, 1]) { let y = base + 6, i = 0; const end = top + (side < 0 ? ah * 0.3 : ah * 0.52); while (y > end) { const t = (base - y) / ah, R = (sq ? 84 : 112) * (1.06 - t * 0.72) * (0.84 + r() * 0.3); s += flower(r, W / 2 + side * (aw / 2 + 20 + (i % 2 ? 46 : -8) * (sq ? 0.8 : 1)), y, R, (i + (side > 0 ? 2 : 0) + hash(c.name) % 4) % 4, inks[(i + (side > 0 ? 1 : 0)) % 3], inks[(i + 2 + (side > 0 ? 1 : 0)) % 3]); y -= R * 1.02; i++; } }
      for (let i = 0; i < 4; i++) s += flower(r, x + aw * (0.16 + i * 0.226), base + 16 + (i % 2) * 14, (sq ? 50 : 66) * (0.85 + r() * 0.35), Math.floor(r() * 4), inks[(i + 1) % 3], inks[i % 3]);
      const q = nameRows(c, font, sq ? 170 : tall ? 290 : 220, 940), y = base + (sq ? 84 : 112) + q.size * 0.74; s += says(q, W / 2, y, 0.86, font, ink, { a: 'middle' });
      let yy = y + (q.rows.length - 1) * q.size * 0.86 + (sq ? 50 : 66); const m = block((c.name ? c.greet + '. ' : '') + c.msg, F.inknut, sq ? 26 : tall ? 40 : 33, c.from ? 760 : 840, sq ? 2 : 3); s += says(m, W / 2, yy, 1.5, F.inknut, ink, { a: 'middle' });
      if (c.from) s += say(c.from, W - 54, H - (sq ? 34 : tall ? 150 : 48), sized(c.from, font, sq ? 50 : 66, 260), font, a, { a: 'end' });
      return sheet(s, H, defs);
    },
  };

  // ---------- 10. Photo booth: four prints of one photo, each in its own colour, with a flower stuck on ----------
  DESIGNS.booth = {
    always: true,
    own: ['Four flowers. None of them will ask how old you are.', 'चार फूल। कोई उम्र नहीं पूछेगा।'], ownPhoto: ['Four photos. In all of them you look a year younger.', 'चार तस्वीरें। हर एक में एक साल छोटे।'],
    faces: [['Londrina', 900], ['Londrina', 400], ['Modak', 400], ['Khand', 700]],
    tones: [['#F6D743', '#E23D28', '#1D3B8B', '#FFFDF4', '#F29BB7'], ['#F4B6C8', '#7A1E48', '#1E6B52', '#FFF8F0', '#F6C445'], ['#BFD8C2', '#C7401F', '#1F3A5F', '#FFFEF6', '#F3A712']],
    draw(c, p, H, r) {
      const [ground, a, b, white, d] = p, sq = H < 1200, tall = H > 1500, font = F.londrina, body = F.londrinaText; let s = rect(0, 0, W, H, ground), defs = duo('k0', a, white) + duo('k1', b, white) + duo('k2', '#1B1612', white);
      const name = nameRows(c, font, sq ? 200 : tall ? 330 : 270, 980, 900), nh = name.rows.length * name.size * 0.84, foot = sq ? 176 : tall ? 360 : 246, top = (sq ? 30 : tall ? 210 : 52) + nh + (sq ? 24 : 40), gap = 20, side = Math.min((W - 108 - gap) / 2, (H - top - foot - gap - 44) / 2 / 0.98), pw = side, ph = (H - top - foot - gap - 44) / 2;
      s += says(name, 54, (sq ? 30 : tall ? 210 : 52) + name.size * 0.8, 0.84, font, a, { w: 900 });
      const w = pw * 2 + gap + 44, x0 = (W - w) / 2, lean = (r() - 0.5) * 2.4; let g = rect(x0, top, w, ph * 2 + gap + 44, white);
      [[0, 0], [1, 0], [0, 1], [1, 1]].forEach(([i, j], n) => { const x = x0 + 22 + i * (pw + gap), y = top + 22 + j * (ph + gap), id = 'b' + n; defs += `<clipPath id="${id}"><rect x="${n1(x)}" y="${n1(y)}" width="${n1(pw)}" height="${n1(ph)}"/></clipPath>`;
        if (c.photo) g += shot(c, x, y, pw, ph, id, { head: [0.5, 0.36, 0.72, 0.44][n], at: [[0.5, 0.46], [0.42, 0.44], [0.56, 0.5], [0.5, 0.42]][n], filter: ['', 'k0', 'k1', ''][n] });
        else g += rect(x, y, pw, ph, [d, a, b, d][n]) + flower(r, x + pw / 2, y + ph / 2, Math.min(pw, ph) * 0.4, n, n % 3 ? d : a, n % 3 ? white : b); });
      const bx = x0 + w - 30, by = top + 40; g += flower(r, bx, by, sq ? 70 : 92, hash(c.name) % 4, d, b) + flower(r, x0 + 26, top + ph * 2 + gap + 20, sq ? 62 : 84, (hash(c.name) + 2) % 4, a, white) + hearty(x0 + 22 + pw + gap / 2, top + 22 + ph + gap / 2 + 4, sq ? 1.5 : 2, a, -8) + starry(x0 + w - 60, top + ph * 2 + gap + 4, sq ? 46 : 60, b, 0.3, 5, 0.46);
      s += `<g transform="rotate(${n1(lean)} 540 ${n1(top + ph)})">${g}</g>`;
      const m = block((c.name ? c.greet + '! ' : '') + c.msg, body, sq ? 42 : tall ? 66 : 54, c.from ? 700 : 970, tall ? 3 : 2); let y = H - foot + (sq ? 88 : tall ? 130 : 112); s += says(m, 54, y, 1.06, body, b); if (c.from) s += say(c.from, W - 54, H - (sq ? 30 : tall ? 120 : 50), sized(c.from, font, sq ? 54 : 70, 300, 900), font, a, { w: 900, a: 'end' });
      return sheet(s, H, defs);
    },
  };

  // ---------- 11. Cover star: today the magazine is about one person ----------
  DESIGNS.cover = {
    always: true,
    own: ['Every year better: how do they do it?', 'हर साल और बेहतर: राज़ क्या है?'],
    faces: [['Rozha', 400], ['Inknut', 400], ['Inknut', 600], ['Khand', 700]],
    tones: [['#D9482B', '#FFF6E6', '#F7D34A', '#241512'], ['#F3B8CB', '#3A0F2B', '#D81E5B', '#3A0F2B'], ['#27476E', '#FFF6E6', '#F6B93B', '#101D2E']],
    draw(c, p, H, r) {
      const [ground, ink, pop, dark] = p, sq = H < 1200, tall = H > 1500, font = F.rozha, txt = F.inknut; let s = rect(0, 0, W, H, ground), defs = `<clipPath id="all"><rect width="${W}" height="${H}"/></clipPath>`;
      const name = (c.name || c.greet), first = sized(name, font, sq ? 250 : 330, 984), m = first < 130 ? block(name, font, sq ? 170 : 230, 984, 2) : { rows: [name], size: first }, y0 = tall ? 170 : sq ? 40 : 56, base = y0 + m.size * 0.78, bottom = base + (m.rows.length - 1) * m.size * 0.86;
      if (c.photo) { // The face has to stay clear of the name on top.
        const from = bottom + 78; defs += `<clipPath id="lower"><rect y="${n1(from)}" width="${W}" height="${n1(H - from)}"/></clipPath>`; s += shot(c, 0, from, W, H - from, 'lower', { head: sq ? 0.46 : 0.4, at: [0.58, 0.36] });
      } else s += bunch(r, 560, bottom + (H - bottom) * 0.44, sq ? 300 : 410, [pop, ink, '#FFFFFF'], ['#3E6B4A', '#7FA36B'], 15);
      s += says(m, W / 2, base, 0.86, font, ink, { a: 'middle' });
      const d = c.date, when = d.toLocaleDateString(c.hi ? 'hi-IN' : 'en-GB', { day: 'numeric', month: 'long', year: 'numeric' }), by = bottom + 34; s += rect(0, by, W, 44, dark) + say(c.hi ? 'जन्मदिन विशेषांक' : 'The ' + c.greet.replace(/^Happy /, '').toLowerCase() + ' issue', 54, by + 31, 25, txt, '#FFFFFF') + say(when, W - 54, by + 31, 25, txt, '#FFFFFF', { a: 'end' });
      // The headline sits on its own block at the bottom left, other stories under it.
      const hl = block(c.msg, font, c.photo ? (tall ? 74 : 58) : sq ? 62 : 84, c.photo && !tall ? 600 : 640, 3), bh = hl.rows.length * hl.size * 1.02 + (c.from ? 150 : 92), hx = 54, hy = H - (tall ? 190 : sq ? 40 : 54) - bh; s += rect(hx, hy, 740, bh, pop) + says(hl, hx + 34, hy + 34 + hl.size * 0.8, 1.02, font, dark === '#3A0F2B' ? '#FFFFFF' : dark); if (c.from) s += say((c.hi ? 'लेखक: ' : 'Words by ') + c.from, hx + 36, hy + bh - 40, 32, txt, dark === '#3A0F2B' ? '#FFFFFF' : dark);
      // The price sticker every magazine has.
      const R = sq ? 92 : 118, sx = W - 54 - R * 0.9, sy = hy + bh - R * 1.02; s += path(poly(Array.from({ length: 36 }, (_, i) => { const a = i * TAU / 36, q = i % 2 ? R : R * 0.89; return [sx + Math.cos(a) * q, sy + Math.sin(a) * q]; })), '#FFFFFF') + `<g transform="rotate(-10 ${n1(sx)} ${n1(sy)})">` + say(c.hi ? 'मुफ़्त' : 'Free', sx, sy - R * 0.02, R * 0.46, font, dark, { a: 'middle' }) + say(c.hi ? 'केक साथ में' : 'cake inside', sx, sy + R * 0.34, R * 0.245, txt, dark, { a: 'middle' }) + '</g>';
      return sheet(s, H, defs);
    },
  };

  // ---------- 12. Sticker: cut out, with a thick white edge, on a picnic cloth ----------
  DESIGNS.sticker = {
    always: true,
    own: ['Limited edition. There is only one of you.', 'सीमित संस्करण। आप जैसा एक ही है।'],
    faces: [['Bowlby', 400], ['Modak', 400], ['Marker', 400], ['Kalam', 700]],
    tones: [['#FDF3F0', '#F58FA8', '#D61F4E', '#FFD23F', '#2C6E49'], ['#F1F6FD', '#8DB7F0', '#2447B8', '#FF7F50', '#1F7A5C'], ['#FFFBE8', '#F7CE46', '#E4501E', '#F48FB1', '#33691E']],
    draw(c, p, H, r) {
      const [white, soft, ink, pop, green] = p, sq = H < 1200, tall = H > 1500, font = F.bowlby, hand = F.marker; let s = rect(0, 0, W, H, white), defs = ''; const step = 90;
      for (let x = 0; x < W; x += step * 2) s += rect(x, 0, step, H, soft, 'opacity=".45"'); for (let y = 0; y < H; y += step * 2) s += rect(0, y, W, step, soft, 'opacity=".45"');
      const name = nameRows(c, font, sq ? 150 : tall ? 236 : 190, 900), nh = name.rows.length * name.size * 0.98, low = H - (tall ? 190 : sq ? 36 : 54), strip = nh + (sq ? 112 : 158), top = tall ? 200 : sq ? 40 : 60, h = low - strip - top + (sq ? 40 : 60), cx = W / 2;
      if (c.photo) {
        const pw = c.photoSize[0] || 3, ph = c.photoSize[1] || 4, k = Math.min((c.cut ? 900 : 720) / pw, h / ph), w = pw * k, hh = ph * k, x = cx - w / 2, y = top + h - hh, lean = (r() - 0.5) * 5;
        if (c.cut) { defs += `<filter id="edge" x="-12%" y="-12%" width="124%" height="124%" color-interpolation-filters="sRGB"><feMorphology in="SourceAlpha" operator="dilate" radius="13" result="f"/><feGaussianBlur in="f" stdDeviation="3" result="g"/><feComponentTransfer in="g" result="h"><feFuncA type="linear" slope="6" intercept="-2.4"/></feComponentTransfer><feFlood flood-color="#FFFFFF"/><feComposite in2="h" operator="in" result="e"/><feMerge><feMergeNode in="e"/><feMergeNode in="SourceGraphic"/></feMerge></filter>`; s += `<g transform="rotate(${n1(lean)} ${cx} ${n1(y + hh / 2)})"><image href="${c.photo}" x="${n1(x)}" y="${n1(y)}" width="${n1(w)}" height="${n1(hh)}" filter="url(#edge)"/></g>`; }
        else { const w1 = Math.min(720, h * 0.86), x1 = cx - w1 / 2; defs += `<clipPath id="st"><rect x="${n1(x1)}" y="${top}" width="${n1(w1)}" height="${n1(h)}" rx="${n1(w1 / 2)}"/></clipPath>`; s += `<g transform="rotate(${n1(lean)} ${cx} ${n1(top + h / 2)})">${rect(x1 - 20, top - 20, w1 + 40, h + 40, '#FFFFFF', `rx="${n1(w1 / 2 + 20)}"`)}${shot(c, x1, top, w1, h, 'st', { head: 0.36, at: [0.5, 0.45] })}</g>`; }
      } else s += bunch(r, cx, top + h * 0.5, h * 0.46, [ink, pop, soft], [green, '#7FA36B'], 15);
      // Stickers around the edge, never in the middle.
      const edge = [[120, 0.1], [960, 0.07], [90, 0.42], [985, 0.36], [150, 0.72], [940, 0.66]]; edge.forEach(([x, t], i) => { const y = top + h * t + (r() - 0.5) * 60, z = sq ? 0.8 : 1, rot = (r() - 0.5) * 40; s += i % 3 === 0 ? `<g>${flower(r, x, y, 92 * z, 5, '#FFFFFF', '#FFFFFF')}${flower(r, x, y, 78 * z, (hash(c.name) + i) % 4, i ? ink : pop, i ? pop : ink)}</g>` : i % 3 === 1 ? hearty(x, y, 2.5 * z, '#FFFFFF', rot) + hearty(x, y - 1, 1.95 * z, ink, rot) : starry(x, y, 84 * z, '#FFFFFF', rot / 57, 5, 0.52) + starry(x, y, 62 * z, pop, rot / 57, 5, 0.5); });
      // The name on a label across the foot.
      const ly = low - strip; s += `<g transform="rotate(-1.6 540 ${n1(ly + strip / 2)})">${rect(44, ly - 12, W - 88, strip + 24, '#FFFFFF', 'rx="34"')}${rect(58, ly + 2, W - 116, strip - 4, ink, 'rx="24"')}`; s += says(name, cx, ly + name.size * 0.92 + (sq ? 8 : 16), 0.98, font, '#FFFFFF', { a: 'middle' });
      const said = (c.name ? c.greet + '. ' : '') + c.msg + (c.from ? (c.hi ? '  ' : '  Love, ') + c.from : ''), m = block(said, hand, sq ? 40 : 50, 860, 2); s += says(m, cx, ly + strip - (sq ? 24 : 34) - (m.rows.length - 1) * m.size, 1, hand, '#FFFFFF', { a: 'middle' }) + '</g>';
      return sheet(s, H, defs);
    },
  };
  KeyDoCard.designs = Object.keys(DESIGNS);
}
