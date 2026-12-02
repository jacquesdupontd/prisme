/* PRISME · fond facetté — 3 couleurs, une seule géométrie animée */
(function () {
  const cv = document.getElementById('bg');
  const ctx = cv.getContext('2d', { alpha: false });
  const reduce = matchMedia('(prefers-reduced-motion: reduce)').matches;

  const INK = [8, 12, 14], BONE = [237, 230, 217], SIG = [224, 81, 47];
  let W = 0, H = 0, DPR = 1, pts = [], tris = [], glow = 0, tGlow = 0;
  const mouse = { x: .5, y: .45, tx: .5, ty: .45 };

  function build() {
    const cell = Math.max(86, Math.min(150, Math.round(Math.max(innerWidth, innerHeight) / 9)));
    const cols = Math.ceil(innerWidth / cell) + 3;
    const rows = Math.ceil(innerHeight / cell) + 3;
    pts = [];
    for (let r = 0; r <= rows; r++) {
      for (let c = 0; c <= cols; c++) {
        const jx = (Math.random() - .5) * cell * .62;
        const jy = (Math.random() - .5) * cell * .62;
        pts.push({
          x: (c - 1.5) * cell + jx, y: (r - 1.5) * cell + jy,
          bx: (c - 1.5) * cell + jx, by: (r - 1.5) * cell + jy,
          a: Math.random() * 6.283, s: .18 + Math.random() * .3,
          amp: cell * (.06 + Math.random() * .1)
        });
      }
    }
    tris = [];
    const w = cols + 1;
    for (let r = 0; r < rows; r++) {
      for (let c = 0; c < cols; c++) {
        const i = r * w + c;
        const flip = (r + c) % 2 === 0;
        if (flip) {
          tris.push([i, i + 1, i + w + 1], [i, i + w + 1, i + w]);
        } else {
          tris.push([i, i + 1, i + w], [i + 1, i + w + 1, i + w]);
        }
      }
    }
    // quelques facettes d'accent, rares et fixes
    tris.forEach((t, k) => { t.sig = Math.random() < .034 ? (0.10 + Math.random() * .26) : 0; t.k = k; });
  }

  function size() {
    DPR = Math.min(2, devicePixelRatio || 1);
    W = innerWidth; H = innerHeight;
    cv.width = Math.round(W * DPR); cv.height = Math.round(H * DPR);
    cv.style.width = W + 'px'; cv.style.height = H + 'px';
    ctx.setTransform(DPR, 0, 0, DPR, 0, 0);
    build();
  }

  const mix = (a, b, t) => a + (b - a) * t;
  function rgb(r, g, b, alpha) {
    return 'rgba(' + (r | 0) + ',' + (g | 0) + ',' + (b | 0) + ',' + alpha + ')';
  }

  let t0 = performance.now(), last = t0, lastDraw = 0;
  const FRAME = 1000 / 24;   // plafonné : le fond n'a pas besoin de 60 i/s, et ne doit pas concurrencer l'encodage
  function frame(now) {
    requestAnimationFrame(frame);
    if (document.hidden) return;                                   // onglet en arrière-plan : rien à peindre
    if (document.body.classList.contains('rec')) return;            // pendant l'enregistrement, la scène le couvre
    if (now - lastDraw < FRAME) return;
    lastDraw = now;
    const t = (now - t0) / 1000;
    const dt = Math.min(.05, (now - last) / 1000); last = now;
    tGlow += (glow - tGlow) * Math.min(1, dt * 2.2);

    mouse.x += (mouse.tx - mouse.x) * Math.min(1, dt * 1.6);
    mouse.y += (mouse.ty - mouse.y) * Math.min(1, dt * 1.6);

    // fond : dégradé vertical d'encre, garde la profondeur
    const gr = ctx.createLinearGradient(0, 0, 0, H);
    gr.addColorStop(0, rgb(10, 15, 18, 1));
    gr.addColorStop(.55, rgb(8, 12, 14, 1));
    gr.addColorStop(1, rgb(5, 8, 10, 1));
    ctx.fillStyle = gr; ctx.fillRect(0, 0, W, H);

    const lx = mouse.x * W, ly = mouse.y * H;
    const drift = reduce ? 0 : 1;

    for (let i = 0; i < pts.length; i++) {
      const p = pts[i];
      if (drift) {
        p.x = p.bx + Math.sin(t * p.s + p.a) * p.amp;
        p.y = p.by + Math.cos(t * p.s * .82 - p.a * 1.4) * p.amp;
      }
    }

    ctx.lineJoin = 'round';
    for (let i = 0; i < tris.length; i++) {
      const tr = tris[i];
      const a = pts[tr[0]], b = pts[tr[1]], c = pts[tr[2]];
      const cx = (a.x + b.x + c.x) / 3, cy = (a.y + b.y + c.y) / 3;

      // lumière : halo de la souris + respiration lente + onde diagonale
      const d = Math.hypot(cx - lx, cy - ly) / Math.max(W, H);
      const halo = Math.max(0, 1 - d * 1.7) ** 2;
      const wave = .5 + .5 * Math.sin((cx + cy) * .0022 - t * .2);
      const depth = 1 - (cy / H) * .35;
      let lum = (.030 + halo * .085 + wave * .040 + tGlow * .06 * (1 - d)) * depth;
      lum = Math.min(.24, lum);

      let fill, edge;
      if (tr.sig) {
        const s = tr.sig * (.5 + halo * 1.15 + tGlow * .7);
        fill = rgb(mix(INK[0], SIG[0], s), mix(INK[1], SIG[1], s), mix(INK[2], SIG[2], s), 1);
        edge = rgb(mix(INK[0], SIG[0], Math.min(1, s * 1.7)), mix(INK[1], SIG[1], Math.min(1, s * 1.7)), mix(INK[2], SIG[2], Math.min(1, s * 1.7)), 1);
      } else {
        fill = rgb(mix(INK[0], BONE[0], lum), mix(INK[1], BONE[1], lum), mix(INK[2], BONE[2], lum), 1);
        edge = rgb(mix(INK[0], BONE[0], Math.min(.30, lum * 1.55 + .022)), mix(INK[1], BONE[1], Math.min(.30, lum * 1.55 + .022)), mix(INK[2], BONE[2], Math.min(.30, lum * 1.55 + .022)), 1);
      }
      ctx.fillStyle = fill; ctx.strokeStyle = edge; ctx.lineWidth = 1;
      ctx.beginPath();
      ctx.moveTo(a.x, a.y); ctx.lineTo(b.x, b.y); ctx.lineTo(c.x, c.y);
      ctx.closePath(); ctx.fill(); ctx.stroke();
    }

    // vignettage doux, pour poser l'interface sans éteindre les facettes
    const vg = ctx.createRadialGradient(W * .5, H * .40, Math.min(W, H) * .34, W * .5, H * .5, Math.max(W, H) * .92);
    vg.addColorStop(0, 'rgba(0,0,0,0)');
    vg.addColorStop(1, 'rgba(0,0,0,.34)');
    ctx.fillStyle = vg; ctx.fillRect(0, 0, W, H);
  }

  addEventListener('resize', size, { passive: true });
  addEventListener('orientationchange', () => setTimeout(size, 220));
  addEventListener('pointermove', e => { mouse.tx = e.clientX / innerWidth; mouse.ty = e.clientY / innerHeight; }, { passive: true });

  size();
  requestAnimationFrame(frame);

  // le moteur d'enregistrement intensifie très légèrement les facettes
  window.PRISME_BG = { pulse: v => { glow = v ? 1 : 0; } };
})();
