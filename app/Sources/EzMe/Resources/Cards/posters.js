// KeyDo posters. Six ideas for any subject, drawn in code, no network. The subject picks the thing that is drawn.
// KeyDoCard.set({kind:'poster', design, title, line, foot, theme, size, tone, seed})
const KDPosters = (() => {
  const SH = 'Shoulders,Khand,sans-serif', SA = 'Sans,Khand,sans-serif', BR = 'Marker,Kalam,cursive';
  const T = (t, x, y, s, f, c, o = {}) => `<text x="${n1(x)}" y="${n1(y)}" font-family="${f}" font-size="${n1(s)}" fill="${c}" font-weight="${o.w || 400}" text-anchor="${o.a || 'start'}" ${o.more || ''}>${esc(t)}</text>`;
  const circ = (x, y, r, f, m = '') => `<circle cx="${n1(x)}" cy="${n1(y)}" r="${n1(r)}" fill="${f}" ${m}/>`;
  const ray = (n, a, b, turn = 0) => poly(Array.from({ length: n * 2 }, (_, i) => { const q = TAU * i / n / 2 + turn, r = i % 2 ? b : a; return [Math.cos(q) * r, Math.sin(q) * r]; }));
  const spin = (n, part) => Array.from({ length: n }, (_, i) => `<g transform="rotate(${n1(360 * i / n)})">${part}</g>`).join('');

  // Two colours a person chose become a whole set. Letters are always the dark or the light ink, whichever can be read.
  const rgb = h => [1, 3, 5].map(i => parseInt(h.slice(i, i + 2), 16)), light = h => { const [r, g, b] = rgb(h).map(v => (v /= 255) <= 0.03928 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4); return 0.2126 * r + 0.7152 * g + 0.0722 * b; };
  const inkOn = h => light(h) > 0.22 ? '#16181B' : '#FFF9EC', mix = (h, t, k) => '#' + rgb(h).map((v, i) => Math.round(v + (rgb(t)[i] - v) * k).toString(16).padStart(2, '0')).join('');
  const own = (design, g, m) => { const ink = inkOn(g); return { huge: [g, m, ink, inkOn(m)], pull: [g, ink, ink], water: [g, Math.abs(light(ink) - light(m)) > 0.16 ? m : mix(m, light(ink) > 0.5 ? '#16181B' : '#FFFFFF', 0.5), '#FFF9EC', mix(g, '#0A1420', 0.78), ink], paper: [g, m, mix(m, g, 0.45), light(g) > 0.22 ? '#16181B' : mix(g, '#000000', 0.55)], round: [g, m, ink, mix(m, ink, 0.5)], paint: [g, ink, Math.abs(light(g) - light(m)) > 0.12 ? m : ink, m], logo: [g, m, ink] }[design]; };
  // One flat thing for each subject, about 600 across, middle at 0,0. a is the main ink, b the second, g the ground behind it.
  const ART = {
    summer: (a, b, g) => rect(-34, 150, 68, 190, b, 'rx="34"') + `<path d="M-170 180V-130A170 170 0 0 1 170 -130V180A26 26 0 0 1 144 206H-144A26 26 0 0 1 -170 180Z" fill="${a}"/>` + rect(-98, -140, 46, 250, g, 'rx="23"') + rect(-14, -140, 46, 250, g, 'rx="23"') + circ(176, -214, 64, g) + circ(112, -286, 58, g),
    winter: (a) => spin(6, `<path d="M0 0V-290M0 -120L-74 -186M0 -120L74 -186M0 -210L-54 -262M0 -210L54 -262" stroke="${a}" stroke-width="38" stroke-linecap="round" fill="none"/>`),
    spring: (a, b, g) => spin(8, `<ellipse cx="0" cy="-184" rx="74" ry="120" fill="${a}"/>`) + circ(0, 0, 92, b) + circ(0, 0, 34, g),
    autumn: (a, b) => `<path d="M0 -300C180 -210 250 -40 150 110C100 184 30 200 0 200C-30 200 -100 184 -150 110C-250 -40 -180 -210 0 -300Z" fill="${a}"/><path d="M0 320V-190M0 90L-104 4M0 90L104 4M0 -30L-92 -110M0 -30L92 -110" stroke="${b}" stroke-width="24" stroke-linecap="round" fill="none"/>`,
    coffee: (a, b, g) => `<path d="M-210 -110H170V60A150 150 0 0 1 20 210H-60A150 150 0 0 1 -210 60Z" fill="${a}"/><path d="M168 -64H200A84 84 0 0 1 200 104H150" stroke="${a}" stroke-width="44" fill="none"/>` + rect(-280, 238, 520, 44, b, 'rx="22"') + [-120, -20, 80].map(x => `<path d="M${x} -160C${x - 44} -206 ${x + 44} -240 ${x} -294" stroke="${b}" stroke-width="26" stroke-linecap="round" fill="none"/>`).join('') + rect(-166, -62, 40, 130, g, 'rx="20"'),
    music: (a, b, g) => circ(0, 0, 300, a) + [250, 206, 162].map(r => `<circle r="${r}" fill="none" stroke="${g}" stroke-width="7"/>`).join('') + circ(0, 0, 108, b) + circ(0, 0, 20, g),
    sale: (a, b, g) => `<g transform="rotate(-14)"><path d="M-290 -40L-130 -200H270A30 30 0 0 1 300 -170V170A30 30 0 0 1 270 200H-130L-290 40A56 56 0 0 1 -290 -40Z" fill="${a}"/>` + circ(-206, 0, 34, g) + circ(-10, -72, 50, 'none', `stroke="${b}" stroke-width="34"`) + circ(170, 72, 50, 'none', `stroke="${b}" stroke-width="34"`) + `<path d="M178 -128L-18 128" stroke="${b}" stroke-width="36" stroke-linecap="round"/></g>`,
    wintersale: (a, b, g) => `<g transform="rotate(-14)"><path d="M-290 -40L-130 -200H270A30 30 0 0 1 300 -170V170A30 30 0 0 1 270 200H-130L-290 40A56 56 0 0 1 -290 -40Z" fill="${a}"/>` + circ(-206, 0, 34, g) + `<g transform="translate(76 0) scale(0.56)">${spin(6, `<path d="M0 0V-280M0 -120L-74 -186M0 -120L74 -186M0 -206L-54 -258M0 -206L54 -258" stroke="${b}" stroke-width="42" stroke-linecap="round" fill="none"/>`)}</g></g>` + [[-250, -250, 24], [250, 262, 30], [-190, 268, 18], [300, -262, 16]].map(q => circ(q[0], q[1], q[2], b)).join(''),
    fitness: (a, b) => rect(-190, -26, 380, 52, b) + [-1, 1].map(s => rect(s * 190 - 45, -190, 90, 380, a, 'rx="26"') + rect(s * 274 - 32, -120, 64, 240, a, 'rx="22"')).join(''),
    food: (a, b, g) => `<path d="M-250 -190Q0 -300 250 -190L20 290Q0 320 -20 290Z" fill="${a}"/><path d="M-272 -214Q0 -336 272 -214" stroke="${b}" stroke-width="66" stroke-linecap="round" fill="none"/>` + circ(-88, -96, 50, g) + circ(82, -70, 50, g) + circ(-6, 78, 50, g),
    party: (a, b) => `<path d="M150 -20C130 110 40 160 60 330" stroke="${b}" stroke-width="12" fill="none"/><path d="M-120 60C-120 180 0 200 -20 330" stroke="${b}" stroke-width="12" fill="none"/><ellipse cx="140" cy="-140" rx="140" ry="170" fill="${b}"/><path d="M110 60L170 60L140 18Z" fill="${b}"/><ellipse cx="-110" cy="-70" rx="160" ry="194" fill="${a}"/><path d="M-146 156L-74 156L-110 104Z" fill="${a}"/>`,
    learn: (a, b) => `<path d="M0 -150C-90 -230 -210 -230 -300 -190V170C-210 130 -90 130 0 210C90 130 210 130 300 170V-190C210 -230 90 -230 0 -150Z" fill="${a}"/><path d="M0 -150V210" stroke="${b}" stroke-width="16"/>` + [-90, -10, 70].map(y => `<path d="M-236 ${y}Q-150 ${y - 26} -64 ${y + 16}M236 ${y}Q150 ${y - 26} 64 ${y + 16}" stroke="${b}" stroke-width="16" stroke-linecap="round" fill="none"/>`).join(''),
    sport: (a, b) => circ(0, 0, 290, a) + `<path d="M-290 0H290M0 -290V290M-206 -206C-70 -90 -70 90 -206 206M206 -206C70 -90 70 90 206 206" stroke="${b}" stroke-width="20" fill="none"/>`,
    travel: (a, b) => `<g transform="rotate(-28)"><path d="M300 0C300 40 250 52 200 52H70L-60 250H-130L-70 52H-190L-250 120H-300L-270 0L-300 -120H-250L-190 -52H-70L-130 -250H-60L70 -52H200C250 -52 300 -40 300 0Z" fill="${a}"/><path d="M190 0H-150" stroke="${b}" stroke-width="16" stroke-dasharray="2 44" stroke-linecap="round"/></g>`,
    any: (a, b, g) => path(ray(14, 300, 176), a) + circ(0, 0, 104, b) + circ(0, 0, 40, g),
  };
  const art = (c, a, b, g, x, y, k, turn = 0) => `<g transform="translate(${n1(x)} ${n1(y)}) scale(${n1(k * 100) / 100}) rotate(${turn})">${c.photo ? '<use href="#kdph"/>' : (ART[c.theme] || ART.any)(a, b, g)}</g>`;

  /// The title in one to four rows that fill the width together.
  const rows = title => {
    const w = title.split(' '); if (w.length < 2) return w;
    const most = Math.max(...w.map(v => v.length)), out = []; let row = '';
    for (const v of w) { const n = row ? row + ' ' + v : v; if (row && n.length > Math.max(most, 8)) { out.push(row); row = v; } else row = n; }
    out.push(row); while (out.length > 4) out.splice(out.length - 2, 2, out.slice(-2).join(' ')); return out;
  };
  /// Rows of one size, as large as the room allows. Capitals are 0.8 of the size in Shoulders.
  const stack = (list, room, high, most) => { let s = most; for (const r of list) s = Math.min(s, sized(r, SH, most, room)); return Math.min(s, high / (list.length * 0.8)); };
  const foot = (c, x, y, ink, room, s = 40, o = {}) => { const l = wrap(c.foot, SA, s, room, 600).slice(0, 2); return l.map((r, i) => T(r, x, y - (l.length - 1 - i) * s * 1.2, s, SA, ink, { w: 600, ...o })).join(''); };

  const D = {
    // The thing itself, far too large, coming in from the corner.
    huge: { tones: [['#F9C80E', '#E4351F', '#12355B', '#FFF6DE'], ['#F3B8C4', '#0E6B4F', '#A3172B', '#FFF4EC'], ['#BFE0EC', '#E8482C', '#14213D', '#FFFFFF']], draw(c, [bg, a, ink, light], H) {
      const l = rows(c.title.toUpperCase()), s = stack(l, 960, H * 0.42, 400), top = 60 + s * 0.8; let o = rect(0, 0, W, H, bg);
      const free = H - (60 + l.length * s * 0.84), k = Math.max(1.15, Math.min(1.9, free / 560)); o += c.photo ? art(c, a, light, bg, 830, H - free * 0.46, Math.min(1.15, k), 6) : art(c, a, light, bg, 760, H - free * 0.44, k, 12);
      l.forEach((r, i) => { o += T(r, 56, top + i * s * 0.84, s, SH, ink); });
      const y = H - 64, b = wrap(c.line, SA, 52, 420, 700).slice(0, 4), f = c.foot ? wrap(c.foot, SA, 36, 420, 600).slice(0, 2) : [], h = b.length * 58 + (f.length ? 18 + f.length * 44 : 0);
      b.forEach((r, i) => { o += T(r, 60, y - h + 48 + i * 58, 52, SA, ink, { w: 700 }); }); f.forEach((r, i) => { o += T(r, 60, y - (f.length - 1 - i) * 44, 36, SA, ink, { w: 600 }); }); return o;
    } },
    // Nothing but letters, pulled until they fill the sheet.
    pull: { tones: [['#E8361D', '#FFE9D6', '#17120F'], ['#1C3FD1', '#F6F1E4', '#FFD400'], ['#0F5B43', '#F8D7DE', '#F6C21C']], draw(c, [bg, ink, spot], H, r) {
      const l = rows(c.title.toUpperCase()), low = 178, room = H - low - 56 - (l.length - 1) * 26; let o = rect(0, 0, W, H, bg), y = 56;
      const share = l.map((_, i) => l.length === 1 ? 1 : 1 + (i === (hash(c.title) + c.seed) % l.length ? 0.7 : 0)), all = share.reduce((a, b) => a + b, 0);
      l.forEach((t, i) => { const h = room * share[i] / all, w = wide(t, SH, 100), kx = 968 / w * 1, ky = h / 80; o += `<g transform="translate(56 ${n1(y + h)}) scale(${kx.toFixed(4)} ${ky.toFixed(4)})">${T(t, 0, 0, 100, SH, i % 2 && l.length > 2 ? spot : ink)}</g>`; y += h + 26; });
      const q = wide(c.line, SA, 46, 700) > (c.foot ? 560 : 960) ? 36 : 46, b = wrap(c.line, SA, q, c.foot ? 540 : 960, 700).slice(0, 2); b.forEach((t, i) => { o += T(t, 58, H - 68 - (b.length - 1 - i) * q * 1.2, q, SA, spot, { w: 700 }); }); if (c.foot) o += foot(c, W - 58, H - 68, ink, 380, 34, { a: 'end' }); return o;
    } },
    // The horizon: the title stands on the water and its reflection breaks up.
    water: { tones: [['#F6A21E', '#D7263D', '#FFF3D6', '#14365C'], ['#F4B6C2', '#F2545B', '#FFF7F0', '#19535F'], ['#0E2A47', '#C8402B', '#F4F1E8', '#0A1B2E']], draw(c, [sky, sun, light, sea, own], H) {
      const l = rows(c.title.toUpperCase()), line = H * 0.6, s = stack(l, 960, H * 0.4, 380), ink = own || light; let o = rect(0, 0, W, H, sky) + circ(W / 2, line, Math.min(430, line - 70), sun) + rect(0, line, W, H - line, sea);
      const up = l.map((t, i) => T(t, W / 2, line - 8 - (l.length - 1 - i) * s * 0.84, s, SH, ink, { a: 'middle' })).join(''); o += up;
      const last = l[l.length - 1], deep = Math.min(s * 0.8, H - line - 230); let bars = ''; for (let y = 0, k = 0; y < deep; k++) { const h = 20 - k * 0.7; if (h < 5) break; bars += rect(0, line + 10 + y, W, h, '#fff'); y += h + 7 + k * 2.4; }
      o += `<defs><clipPath id="wv">${bars}</clipPath></defs><g clip-path="url(#wv)"><g transform="translate(0 ${n1(line * 2 + 8)}) scale(1 -1)"><g opacity="1">${circ(W / 2, line, Math.min(430, line - 70), sun)}${T(last, W / 2, line - 8, s, SH, ink, { a: 'middle' })}</g></g></g>`;
      const f = c.foot ? 60 : 0; o += T(c.line, W / 2, H - 66 - f, sized(c.line, SA, 54, 940, 700), SA, light, { w: 700, a: 'middle' }); if (c.foot) o += T(c.foot, W / 2, H - 62, sized(c.foot, SA, 36, 940, 600), SA, light, { w: 600, a: 'middle' }); return o;
    } },
    // A shop's wrapping paper, with the notice pasted over it.
    paper: { tones: [['#F6EFDF', '#E4351F', '#1F5FA8', '#17120F'], ['#D9EAD3', '#0F5B43', '#F28C28', '#0B2E23'], ['#FBD5DB', '#A3172B', '#F6B820', '#3B0A14']], draw(c, [bg, a, b, ink], H, r) {
      let o = rect(0, 0, W, H, bg); const g = 270, on = light(bg) > 0.22 ? bg : '#FFF9EC'; for (let j = 0, y = 135; y < H + g; j++, y += g) for (let i = 0; i < 5; i++) { const x = i * g + (j % 2 ? 0 : g / 2) - 0, f = (i + j) % 2; o += art(c, f ? a : b, f ? b : a, bg, x, y, 0.32, Math.round(r() * 5 - 2.5) * 12); }
      const l = rows(c.title.toUpperCase()), s = stack(l, 700, H * 0.34, 300), sub = wrap(c.line, SA, 46, 700, 700).slice(0, 3), f = c.foot ? wrap(c.foot, SA, 34, 700, 600).slice(0, 2) : [], h = 90 + l.length * s * 0.84 + 34 + sub.length * 54 + (f.length ? 20 + f.length * 42 : 0) + 46, y = (H - h) / 2;
      o += rect(130, y, 820, h, ink); l.forEach((t, i) => { o += T(t, W / 2, y + 70 + s * 0.8 + i * s * 0.84, s, SH, on, { a: 'middle' }); }); let q = y + 70 + l.length * s * 0.84 + 62; sub.forEach(t => { o += T(t, W / 2, q, 46, SA, on, { w: 700, a: 'middle' }); q += 54; }); q += 8; f.forEach(t => { o += T(t, W / 2, q, 34, SA, on, { w: 600, a: 'middle' }); q += 42; }); return o;
    } },
    // The title runs round the thing like a label on a jar lid.
    round: { tones: [['#0F5B43', '#F6C21C', '#F8EBD8', '#E8482C'], ['#F3D9C9', '#C2182B', '#C2182B', '#1F3FA8'], ['#1B1B2F', '#F2545B', '#F7F3E9', '#F9C80E']], draw(c, [bg, a, ink, b], H) {
      const cy = Math.min(H * 0.44, 570), R = Math.min(372, cy - 160), t = c.title.toUpperCase(), full = TAU * R; let s = 190, say = t, w = wide(t, SH, s); if (w > full * 0.86) { s *= full * 0.86 / w; w = wide(t, SH, s); }
      const times = Math.max(1, Math.floor(full / (w + s * 0.42))); say = Array(times).fill(t).join('  \u2022  ') + '  \u2022  ';
      let o = rect(0, 0, W, H, bg) + `<path id="rd" d="M${W / 2 - R} ${cy}A${R} ${R} 0 1 1 ${W / 2 + R} ${cy}A${R} ${R} 0 1 1 ${W / 2 - R} ${cy}" fill="none"/><text font-family="${SH}" font-size="${n1(s)}" fill="${ink}"><textPath href="#rd" textLength="${n1(full - 6)}" lengthAdjust="spacing" xml:space="preserve">${esc(say)}</textPath></text>` + art(c, a, b, bg, W / 2, cy, 0.92 * R / 372);
      const l = wrap(c.line, SA, 58, 900, 700).slice(0, 2), end = H - 66, f = c.foot ? 62 : 0; l.forEach((r, i) => { o += T(r, W / 2, end - f - (l.length - 1 - i) * 66, 58, SA, ink, { w: 700, a: 'middle' }); }); if (c.foot) o += T(c.foot, W / 2, end, sized(c.foot, SA, 38, 940, 600), SA, ink, { w: 600, a: 'middle' }); return o;
    } },
    // A shop window written on with a paint pen.
    paint: { tones: [['#17342B', '#FBF6E6', '#FFD34E', '#FF8E72'], ['#FFF9EC', '#1C3FD1', '#E4351F', '#1C3FD1'], ['#C9241B', '#FFF6E6', '#FFD34E', '#FFF6E6']], draw(c, [bg, ink, spot, thin], H, r) {
      const l = wrap(c.title, BR, 100, 100 * Math.max(4.2, wide(c.title, BR, 1) / 2.3)).slice(0, 4); let s = 360; for (const t of l) s = Math.min(s, sized(t, BR, 360, 930)); s = Math.min(s, H * 0.4 / l.length / 0.8);
      let o = rect(0, 0, W, H, bg); const frame = shaky(r, [[44, 48], [W - 46, 44], [W - 42, H - 46], [48, H - 42], [44, 46]], 5); o += path(pen(frame, 11), thin);
      const y0 = 100 + s * 0.8, f0 = c.foot ? 60 : 0; l.forEach((t, i) => { o += `<g transform="rotate(-3 540 ${n1(y0)})">${T(t, W / 2, y0 + i * s * 0.82 + 20, s, BR, i % 2 ? spot : ink, { a: 'middle' })}</g>`; });
      const y1 = y0 + (l.length - 1) * s * 0.82 + 110, mid = Math.max(y1 + 230, (y1 + H - 260) / 2 + 50), k = Math.min(0.92, (H - 300 - y1 - (wide(c.line, BR, 76) > 880 ? 76 : 0) - f0) / 640); o += path(pen(shaky(r, [[250, y1 - 8], [540, y1 - 28], [836, y1 - 34]], 6), 15), spot);
      if (k > 0.25) { o += art(c, ink, spot, bg, W / 2, (y1 + H - 270 - f0 - (wide(c.line, BR, 76) > 880 ? 76 : 0)) / 2 + 14, k, -8); for (const x of [-1, 1]) for (const q of [-0.5, 0, 0.5]) { const m = (y1 + H - 270 - f0 - (wide(c.line, BR, 76) > 880 ? 76 : 0)) / 2 + 14, e = 360 * k + 40; o += path(pen(shaky(r, [[W / 2 + x * Math.cos(q) * e, m + Math.sin(q) * e], [W / 2 + x * Math.cos(q) * (e + 80), m + Math.sin(q) * (e + 80)]], 3), 14), spot); } }
      const t = wrap(c.line, BR, 76, 880).slice(0, 2), f = c.foot ? 74 : 0; t.forEach((q, i) => { o += T(q, W / 2, H - 100 - f - (t.length - 1 - i) * 76, 76, BR, ink, { a: 'middle' }); }); if (c.foot) o += T(c.foot, W / 2, H - 92, sized(c.foot, BR, 50, 860), BR, spot, { a: 'middle' }); return o;
    } },
    // Only the brand: its logo large on a tile, then its line and address. The logo is loaded before this is drawn.
    logo: { tones: [['#FFF6E6', '#16181B', '#16181B', '#16181B'], ['#12355B', '#F9C80E', '#FFF9EC', '#16181B'], ['#FC774D', '#16181B', '#16181B', '#FFF9EC']], draw(c, [bg, a, ink], H, r) {
      let o = rect(0, 0, W, H, bg); o += rect(0, 0, W, 470, a); const top = 150, box = 640, m = c.mark; o += rect((W - box) / 2, top, box, box, '#FFFFFF', 'rx="56"');
      if (m) { const k = Math.min(500 / m.width, 500 / m.height), w = m.width * k, h = m.height * k; o += `<image href="${m.src}" x="${n1((W - w) / 2)}" y="${n1(top + (box - h) / 2)}" width="${n1(w)}" height="${n1(h)}"/>`; }
      else { const f = c.title.trim().slice(0, 1).toUpperCase(); o += T(f, W / 2, top + 500, 520, SH, '#16181B', { a: 'middle' }); }
      const s = sized(c.title.toUpperCase(), SH, 190, 860); o += T(c.title.toUpperCase(), W / 2, top + box + 50 + s * 0.8, s, SH, ink, { a: 'middle' });
      const l = wrap(c.line, SA, 40, 820, 600).slice(0, 2); l.forEach((t, i) => { o += T(t, W / 2, top + box + 50 + s * 0.8 + 76 + i * 52, 40, SA, ink, { a: 'middle', w: 600 }); });
      return o + T(c.foot, W / 2, H - 78, sized(c.foot, SA, 40, 820, 700), SA, ink, { a: 'middle', w: 700 });
    } },
  };
  return { D, ART, async draw(o) {
    const d = D[o.design] || D.huge, H = SIZES[o.size] || 1350, tone = ((o.tone % 3) + 3) % 3, c = { title: (o.title || 'Hello').trim(), line: (o.line || '').trim(), foot: (o.foot || '').trim(), theme: o.theme || 'any', seed: o.seed || 0, photo: /^data:image/.test(o.photo || '') ? o.photo.replace(/"/g, '') : '' }, hex = /^#[0-9a-f]{6}$/i, set = hex.test(o.ground || '') && hex.test(o.main || '') ? own(D[o.design] ? o.design : 'huge', o.ground, o.main) : d.tones[tone];
    if (c.photo) await new Promise(k => { const m = new Image(); m.onload = k; m.onerror = () => { c.photo = ''; k(); }; m.src = c.photo; });
    const defs = c.photo ? `<clipPath id="kdpc"><rect x="-280" y="-280" width="560" height="560" rx="44"/></clipPath><g id="kdph"><image href="${c.photo}" x="-280" y="-280" width="560" height="560" preserveAspectRatio="xMidYMid slice" clip-path="url(#kdpc)"/></g>` : '';
    const words = c.title.toUpperCase() + c.title + c.line + c.foot;
    await Promise.all(['400 40px Shoulders', '600 40px Sans', '700 40px Sans', '400 40px Marker', ...(/[\u0900-\u097f]/.test(words) ? ['700 40px Khand', '400 40px Kalam'] : [])].map(f => document.fonts.load(f, words).catch(() => 0)));
    // A brand gets a strip of its own at the bottom, so its logo never covers the words of any design.
    let mark = '', room = H;
    if (o.design === 'logo' && o.logo) { const m = new Image(); if (await new Promise(k => { m.onload = () => k(true); m.onerror = () => k(false); m.src = o.logo; }) && m.width) c.mark = m; }
    else if (o.logo || o.brand) {
      const strip = 128, m = new Image(), fine = o.logo ? await new Promise(k => { m.onload = () => k(true); m.onerror = () => k(false); m.src = o.logo; }) : false; room = H - strip;
      let x = 56; mark = rect(0, room, 1080, strip, '#FFFFFF');
      if (fine) { const k = Math.min(300 / m.width, 84 / m.height), w = m.width * k, h = m.height * k; mark += `<image href="${o.logo}" x="${x}" y="${n1(room + (strip - h) / 2)}" width="${n1(w)}" height="${n1(h)}"/>`; x += w + 28; }
      const name = String(o.brand || '').trim(); await document.fonts.load('700 40px Sans', name).catch(() => 0); if (name) mark += T(name, 1024, room + 78, sized(name, SA, 40, 1024 - x - 20), SA, '#16181B', { a: 'end', w: 700 });
    }
    const seed = () => rng('poster' + o.design + c.title + c.seed), k = room / H;
    // The ring needs its full height, so for a brand the whole drawing is made a little smaller.
    const body = () => room < H && o.design === 'round' ? rect(0, 0, 1080, H, set[0]) + `<g transform="translate(${n1(540 * (1 - k))} 0) scale(${k.toFixed(4)})">${d.draw(c, set, H, seed())}</g>` : d.draw(c, set, room, seed());
    return { H, svg: () => sheet(body() + mark, H, defs) };
  } };
})();

// Posters and invoices come through the same door as cards.
{
  const cards = KeyDoCard.set.bind(KeyDoCard);
  KeyDoCard.set = async function (o) {
    const maker = o.kind === 'poster' ? KDPosters : o.kind === 'invoice' ? KDInvoices : null;
    if (!maker) return cards(o);
    this.current = o; const made = await maker.draw(o); if (this.current !== o) return false;
    const box = document.getElementById('card'); box.style.height = made.H + 'px'; box.innerHTML = made.svg(); this.fitWindow(); document.body.dataset.ready = '1'; return true;
  };
}
