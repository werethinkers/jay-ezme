// KeyDo films: words and the poster drawings, moving. No network and no AI. One picture for any moment, so a film always comes out the same.
// KeyDoFilm.set({scenes:[{big, small, theme}], palette:0, brand, logo, ground, main}) then KeyDoFilm.at(seconds)
const KeyDoFilm = (() => {
  const W = 1080, H = 1920, LONG = 2.6, SH = 'Shoulders,Khand,sans-serif', SA = 'Sans,Khand,sans-serif';
  const SETS = [
    [['#F9C80E', '#E4351F', '#12355B'], ['#12355B', '#F9C80E', '#FFF6DE'], ['#E4351F', '#FFF6DE', '#FFF6DE'], ['#FFF6DE', '#E4351F', '#16181B']],
    [['#F3B8C4', '#0E6B4F', '#7A1330'], ['#0E6B4F', '#F3B8C4', '#FFF4EC'], ['#FFF4EC', '#0E6B4F', '#16181B'], ['#7A1330', '#F3B8C4', '#FFF4EC']],
    [['#BFE0EC', '#E8482C', '#14213D'], ['#14213D', '#BFE0EC', '#FFFFFF'], ['#E8482C', '#14213D', '#FFFFFF'], ['#FFFFFF', '#E8482C', '#14213D']],
  ];
  let film = null, set = null;
  const out = x => 1 - Math.pow(1 - Math.min(1, Math.max(0, x)), 4), over = x => { x = Math.min(1, Math.max(0, x)); const q = x - 1; return 1 + 2.4 * q * q * q + 1.4 * q * q; };
  const lum = h => { const v = [1, 3, 5].map(i => parseInt(h.slice(i, i + 2), 16) / 255).map(x => x <= 0.03928 ? x / 12.92 : ((x + 0.055) / 1.055) ** 2.4); return 0.2126 * v[0] + 0.7152 * v[1] + 0.0722 * v[2]; };
  const lines = (text, size, max) => wrap(text.toUpperCase(), SH, size, max);
  const fit = text => { for (let size = 330; size > 90; size -= 10) { const l = lines(text, size, 940); if (l.length <= 4 && l.length * size * 0.86 <= 860 && l.every(x => wide(x, SH, size) <= 944)) return { size, l }; } return { size: 90, l: lines(text, 90, 940).slice(0, 5) }; };
  function scene(s, i, t) {
    const [bg, a, ink] = set[i % set.length], move = out(t / 0.55), { size, l } = fit(s.big), step = size * 0.86, top = 250;
    let o = rect(0, 0, W, H, bg), word = 0;
    // The drawing comes in with a small overshoot, then keeps drifting, so nothing on the screen stands still.
    const k = 1.42 * over((t - 0.12) / 0.7), low = top + l.length * step, y = low + (H - 380 - low) / 2 + 40, side = i % 2 ? 330 : 750;
    if (H - 340 - low > 330) o += `<g transform="translate(${n1(side + Math.sin(t * 0.9 + i) * 14)} ${n1(y - t * 16)}) rotate(${n1((i % 2 ? -10 : 12) + t * 3.4)}) scale(${Math.max(0.001, k * Math.min(1, (H - 340 - low) / 760)).toFixed(3)})">${(KDPosters.ART[s.theme] || KDPosters.ART.any)(a, lum(bg) > 0.4 ? '#FFFFFF' : bg === '#FFFFFF' ? ink : bg, bg)}</g>`;
    l.forEach((line, n) => { const go = out((t - 0.05 - n * 0.11) / 0.5), base = top + n * step + size * 0.74; o += `<clipPath id="f${i}${n}"><rect x="0" y="${n1(base - size * 0.8)}" width="${W}" height="${n1(size * 0.94)}"/></clipPath><g clip-path="url(#f${i}${n})"><text x="68" y="${n1(base + (1 - go) * size)}" font-family="${SH}" font-size="${size}" fill="${ink}">${esc(line)}</text></g>`; word++; });
    const g = out((t - 0.55) / 0.5); wrap(s.small || '', SA, 50, 900).slice(0, 3).forEach((line, n, all) => { o += `<text x="72" y="${n1(H - 170 - (all.length - 1 - n) * 64 + (1 - g) * 40)}" opacity="${g.toFixed(3)}" font-family="${SA}" font-weight="600" font-size="50" fill="${ink}">${esc(line)}</text>`; });
    return { o, move };
  }
  return {
    LONG,
    async set(f) {
      film = f; const hex = /^#[0-9a-f]{6}$/i;
      if (hex.test(f.ground || '') && hex.test(f.main || '')) { const on = c => lum(c) > 0.22 ? '#16181B' : '#FFF9EC'; set = [[f.ground, f.main, on(f.ground)], [f.main, f.ground, on(f.main)], ['#FFF9EC', f.main, '#16181B']]; } else set = SETS[(f.palette || 0) % SETS.length];
      const all = f.scenes.map(s => s.big.toUpperCase() + s.small).join('') + (f.brand || '');
      await Promise.all(['400 40px Shoulders', '600 40px Sans', '700 40px Sans', '700 40px Khand'].map(q => document.fonts.load(q, all).catch(() => 0)));
      document.getElementById('card').style.height = H + 'px'; return f.scenes.length * LONG;
    },
    at(time) {
      const n = film.scenes.length, i = Math.min(n - 1, Math.floor(time / LONG)), t = time - i * LONG; let o = '';
      // The next colour wipes up over the last picture.
      if (i > 0 && t < 0.45) { const last = scene(film.scenes[i - 1], i - 1, LONG + t), up = out(t / 0.42); o = `${last.o}<clipPath id="wipe"><rect x="0" y="${n1(H * (1 - up))}" width="${W}" height="${H}"/></clipPath><g clip-path="url(#wipe)">${scene(film.scenes[i], i, t).o}</g>`; } else o = scene(film.scenes[i], i, t).o;
      if (film.brand) { const ink = set[i % set.length][2]; o += `<text x="72" y="150" font-family="${SA}" font-weight="700" font-size="44" fill="${t < 0.3 && i > 0 ? set[(i - 1) % set.length][2] : ink}">${esc(film.brand)}</text>`; }
      document.getElementById('card').innerHTML = sheet(o, H, ''); return true;
    },
  };
})();
