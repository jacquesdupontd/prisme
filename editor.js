/* PRISME · banc de montage — lecture, repères A/B, coupe ré-encodée, image fixe */
(function () {
  const $ = s => document.querySelector(s);
  const el = {
    root: $('#editor'), player: $('#player'), edName: $('#edName'), edClose: $('#edClose'),
    edNow: $('#edNow'), edDur: $('#edDur'), edMeta: $('#edMeta'), edExport: $('#edExport'),
    edShot: $('#edShot'), edDl: $('#edDl'), edDel: $('#edDel'), edNote: $('#edNote'),
    strip: $('#strip'), tl: $('#tl'), hA: $('#hA'), hB: $('#hB'), ph: $('#ph'),
    btnPlay: $('#btnPlay'), btnA: $('#btnA'), btnB: $('#btnB'), btnAB: $('#btnAB'),
    btnReset: $('#btnReset'), abInfo: $('#abInfo')
  };
  const pad = n => String(n).padStart(2, '0');
  const hmsf = ms => { ms = Math.max(0, ms); const s = Math.floor(ms / 1000); return pad(Math.floor(s / 60)) + ':' + pad(s % 60) + '.' + pad(Math.floor((ms % 1000) / 100)); };
  const hms = ms => { const s = Math.floor(Math.max(0, ms) / 1000); return pad(Math.floor(s / 60)) + ':' + pad(s % 60); };
  const mbytes = b => (b / 1048576 >= 1024 ? (b / 1073741824).toFixed(2) + ' Go' : (b / 1048576).toFixed(1) + ' Mo');

  let clip = null, blob = null, url = null, a = 0, b = 0, dur = 0;
  let raf = 0, base = null, acEl = null, acx = null, busy = false;

  /* Chrome annonce duration = Infinity pour un WebM de MediaRecorder tant qu'on
     n'a pas cherché au-delà de la fin : on répare, sinon on garde la durée mesurée. */
  async function fixDur(v, fallbackMs) {
    if (isFinite(v.duration) && v.duration > 0) return v.duration * 1000;
    const ms = await new Promise(res => {
      let done = false;
      const fin = () => { if (done) return; done = true; res((isFinite(v.duration) && v.duration > 0 ? v.duration * 1000 : fallbackMs) || 0); };
      const on = () => { if (isFinite(v.duration) && v.duration > 0) { v.removeEventListener('timeupdate', on); fin(); } };
      v.addEventListener('timeupdate', on);
      try { v.currentTime = 1e101; } catch (e) { fin(); }
      setTimeout(fin, 1800);
    });
    try { v.currentTime = 0; } catch (e) { }
    return ms || fallbackMs || 0;
  }

  /* ── ouverture / fermeture ────────────────────────────── */
  window.PRI_edit = async function (meta) {
    const full = await window.PRI_clips();
    const c = full.find(x => x.id === meta.id); if (!c) return;
    close();
    clip = c; blob = c.blob;
    if (!blob) { window.PRI_toast('Ce clip n’a pas de données en mémoire (il est sur ton disque).', true); return; }
    url = URL.createObjectURL(blob);
    el.root.hidden = false;
    el.edName.value = c.name;
    el.edNote.textContent = '';
    el.player.src = url;
    el.player.currentTime = 0;
    await new Promise(res => {
      if (el.player.readyState >= 1) return res();
      el.player.addEventListener('loadedmetadata', res, { once: true });
    });
    dur = await fixDur(el.player, c.durationMs);
    if (!(dur > 0)) dur = (isFinite(el.player.duration) ? el.player.duration * 1000 : 0) || c.durationMs || 0;
    a = 0; b = dur;
    el.edDur.textContent = hmsf(dur);
    paintMeta(); paintTrim(); buildStrip();
    loopTime();
    el.player.play().catch(() => { });
  };

  function close() {
    cancelAnimationFrame(raf);
    try { el.player.pause(); } catch (e) { }
    if (url) { URL.revokeObjectURL(url); url = null; }
    el.root.hidden = true;
    el.player.removeAttribute('src'); try { el.player.load(); } catch (e) { }
    clip = null; blob = null; base = null;
  }
  el.edClose.addEventListener('click', close);
  el.root.addEventListener('pointerdown', e => { if (e.target === el.root) close(); });

  /* ── métadonnées ──────────────────────────────────────── */
  function paintMeta() {
    const rows = [
      ['fichier', clip.name + '.' + clip.ext],
      ['durée', hms(dur)],
      ['poids', mbytes(blob ? blob.size : clip.size)],
      ['image', clip.w + '×' + clip.h + ' · ' + clip.fps + ' i/s'],
      ['codec', clip.label + ' · ' + clip.box],
      ['source', clip.src || '—'],
      ['créé', new Date(clip.createdAt).toLocaleString('fr-FR')]
    ];
    el.edMeta.innerHTML = rows.map(r => '<dt>' + r[0] + '</dt><dd>' + r[1] + '</dd>').join('');
  }

  /* ── piste + repères ──────────────────────────────────── */
  function paintTrim() {
    const w = el.tl.clientWidth || 1, D = dur || 1;
    const xa = a / D * w, xb = b / D * w;
    el.hA.style.left = xa + 'px'; el.hB.style.left = xb + 'px';
    const inn = el.tl.querySelector('.tl-in'), oL = el.tl.querySelector('.tl-out.l'), oR = el.tl.querySelector('.tl-out.r');
    inn.style.left = xa + 'px'; inn.style.width = Math.max(0, xb - xa) + 'px';
    oL.style.left = 0; oL.style.width = xa + 'px';
    oR.style.left = xb + 'px'; oR.style.width = Math.max(0, w - xb) + 'px';
    el.abInfo.textContent = 'A ' + hmsf(a) + ' — B ' + hmsf(b) + ' · ' + hmsf(b - a);
    paintStrip();
  }
  function paintStrip() {
    const cv = el.strip, dpr = Math.min(2, devicePixelRatio || 1);
    const W = cv.clientWidth || 600, H = 72;
    if (cv.width !== Math.round(W * dpr)) { cv.width = Math.round(W * dpr); cv.height = Math.round(H * dpr); }
    const g = cv.getContext('2d');
    g.setTransform(dpr, 0, 0, dpr, 0, 0);
    g.clearRect(0, 0, W, H);
    if (base) g.drawImage(base, 0, 0, W, H);
    const D = dur || 1, xa = a / D * W, xb = b / D * W;
    g.fillStyle = 'rgba(4,7,8,.78)';
    g.fillRect(0, 0, xa, H); g.fillRect(xb, 0, W - xb, H);
    g.strokeStyle = '#E0512F'; g.lineWidth = 2;
    g.beginPath(); g.moveTo(xa, 0); g.lineTo(xa, H); g.moveTo(xb, 0); g.lineTo(xb, H); g.stroke();
  }

  async function buildStrip() {
    const cv = el.strip, W = cv.clientWidth || 600, H = 72;
    base = document.createElement('canvas'); base.width = W; base.height = H;
    const g = base.getContext('2d');
    const v = document.createElement('video');
    v.src = url; v.muted = true; v.playsInline = true; v.preload = 'auto';
    await new Promise(res => { v.addEventListener('loadeddata', res, { once: true }); v.load(); });
    const dMs = await fixDur(v, dur);
    const T = Math.max(.2, dMs / 1000);
    const n = Math.max(8, Math.min(24, Math.round(W / 96)));
    const cw = W / n;
    const vw = v.videoWidth || 640, vh = v.videoHeight || 360;
    const ar = vw / vh, th = cw * ar > H ? H : cw * ar;
    for (let i = 0; i < n; i++) {
      const t = (i + .5) / n * T;
      await new Promise(res => {
        let done = false; const fin = () => { if (done) return; done = true; v.removeEventListener('seeked', fin); setTimeout(res, 20); };
        v.addEventListener('seeked', fin);
        try { v.currentTime = Math.min(T - .05, t); } catch (e) { fin(); }
        setTimeout(fin, 900);
      });
      try { g.drawImage(v, i * cw + (cw - cw) / 2, (cw * ar > H ? (cw * ar - H) / 2 : 0), cw, cw * ar > H ? H : cw * ar); } catch (e) { }
      g.fillStyle = 'rgba(8,12,14,.85)';
      if (i % 4 === 0) {
        g.fillRect(i * cw, H - 13, 42, 13);
        g.fillStyle = '#EDE6D9'; g.font = '9px ui-monospace, monospace';
        g.fillText(hms(t * 1000), i * cw + 4, H - 3);
      }
    }
    try { v.pause(); v.removeAttribute('src'); v.load(); } catch (e) { }
    paintStrip();
  }

  /* ── drag des poignées + seeking ──────────────────────── */
  function timeAt(clientX) {
    const r = el.tl.getBoundingClientRect();
    return Math.max(0, Math.min(dur, (clientX - r.left) / r.width * dur));
  }
  function dragHandle(which) {
    return e => {
      e.preventDefault();
      const move = ev => {
        const cx = ev.touches ? ev.touches[0].clientX : ev.clientX;
        const t = timeAt(cx);
        if (which === 'A') a = Math.max(0, Math.min(b - 100, t)); else b = Math.min(dur, Math.max(a + 100, t));
        seek(t); paintTrim();
      };
      const up = () => { removeEventListener('pointermove', move); removeEventListener('pointerup', up); };
      addEventListener('pointermove', move); addEventListener('pointerup', up);
    };
  }
  el.hA.addEventListener('pointerdown', dragHandle('A'));
  el.hB.addEventListener('pointerdown', dragHandle('B'));
  el.tl.addEventListener('pointerdown', e => {
    if (e.target === el.hA || e.target === el.hB || el.hA.contains(e.target) || el.hB.contains(e.target)) return;
    seek(timeAt(e.clientX)); paintTrim();
  });
  [el.hA, el.hB].forEach(h => h.addEventListener('keydown', e => {
    const d = (e.shiftKey ? 1000 : 100) * (e.key === 'ArrowRight' ? 1 : -1);
    if (!['ArrowLeft', 'ArrowRight'].includes(e.key)) return;
    e.preventDefault();
    if (h === el.hA) a = Math.max(0, Math.min(b - 100, a + d)); else b = Math.min(dur, Math.max(a + 100, b + d));
    paintTrim();
  }));

  function seek(ms) { try { el.player.currentTime = ms / 1000; } catch (e) { } }

  function loopTime() {
    cancelAnimationFrame(raf);
    const step = () => {
      raf = requestAnimationFrame(step);
      if (!url) return;
      const t = (el.player.currentTime || 0) * 1000;
      el.edNow.textContent = hmsf(t);
      const w = el.tl.clientWidth || 1;
      el.ph.style.left = (t / (dur || 1) * w) + 'px';
      if (!el.btnAB.dataset.armed && !el.player.paused && t > b + 8) { el.player.pause(); seek(b); }
    };
    step();
  }

  /* ── transport ────────────────────────────────────────── */
  function toggle() { if (!url) return; if (el.player.paused) { if (el.player.currentTime * 1000 < a - 200 || el.player.currentTime * 1000 > b) seek(a); el.player.play().catch(() => { }); } else el.player.pause(); }
  el.btnPlay.addEventListener('click', toggle);
  el.player.addEventListener('click', toggle);
  el.btnA.addEventListener('click', () => { a = Math.min(el.player.currentTime * 1000, b - 100); paintTrim(); });
  el.btnB.addEventListener('click', () => { b = Math.max(el.player.currentTime * 1000, a + 100); paintTrim(); });
  el.btnReset.addEventListener('click', () => { a = 0; b = dur; seek(0); paintTrim(); });
  el.btnAB.addEventListener('click', () => { seek(a); el.player.play().catch(() => { }); });

  /* ── export de la coupe (ré-encodage au même format) ──── */
  el.edExport.addEventListener('click', async () => {
    if (busy || !url) return;
    const from = a / 1000, to = b / 1000;
    if (to - from < .25) { el.edNote.textContent = 'Sélection trop courte.'; return; }
    busy = true; el.edExport.disabled = true;
    const st = window.PRI_state();
    const f = (st.formats || []).find(x => x.mime === clip.mime) || (st.formats || [])[0];
    const w = clip.w || el.player.videoWidth, h = clip.h || el.player.videoHeight;
    const cv = document.createElement('canvas'); cv.width = w; cv.height = h;
    const cx = cv.getContext('2d');
    const fps = clip.fps || 30;
    const cs = cv.captureStream(fps);
    try {
      if (!acx) acx = new (window.AudioContext || window.webkitAudioContext)();
      if (acx.state === 'suspended') await acx.resume();
      if (!acEl) acEl = acx.createMediaElementSource(el.player);
      const dst = acx.createMediaStreamDestination();
      acEl.connect(dst);
      const tracks = [...cs.getVideoTracks(), ...dst.stream.getAudioTracks()];
      const media = new MediaStream(tracks);
      const br = Math.round((st.settings.br || 45) * 1e6);
      const rec = new MediaRecorder(media, { mimeType: f.mime, videoBitsPerSecond: br, audioBitsPerSecond: 256000 });
      const chunks = [];
      rec.ondataavailable = e => { if (e.data && e.data.size) chunks.push(e.data); };
      el.player.muted = false;
      seek(a); await new Promise(r => setTimeout(r, 80));
      const done = new Promise(res => rec.onstop = res);
      rec.start(700);
      el.player.currentTime = from;
      await el.player.play();
      let pct = 0;
      await new Promise(res => {
        (function draw() {
          if (el.player.paused || el.player.ended) return res();
          try { cx.drawImage(el.player, 0, 0, w, h); } catch (e) { }
          pct = Math.min(1, (el.player.currentTime - from) / (to - from));
          el.edNote.textContent = 'Coupe en cours… ' + Math.round(pct * 100) + ' %';
          if (el.player.currentTime >= to - .01) { try { cx.drawImage(el.player, 0, 0, w, h); } catch (e) { } return res(); }
          requestAnimationFrame(draw);
        })();
      });
      el.player.pause();
      try { rec.stop(); } catch (e) { }
      await done;
      try { acEl.disconnect(dst); } catch (e) { }
      const out = new Blob(chunks, { type: f.mime.split(';')[0] });
      const name = clip.name + ' · coupe';
      // vignette sur une frame de la coupe
      seek((a + b) / 2); await new Promise(r => setTimeout(r, 120));
      const tc = document.createElement('canvas'); tc.width = 320; tc.height = Math.round(320 * h / w);
      try { tc.getContext('2d').drawImage(el.player, 0, 0, tc.width, tc.height); } catch (e) { }
      await window.PRI_save({
        id: name + ' ' + Date.now(), name, createdAt: Date.now(),
        durationMs: (to - from) * 1000, size: out.size, w, h, fps,
        mime: f.mime, ext: f.ext, label: f.label, box: f.box,
        thumb: tc.toDataURL('image/jpeg', .62), src: clip.src, blob: out
      });
      el.edNote.textContent = 'Coupe enregistrée · ' + mbytes(out.size) + ' · ' + hmsf(b - a);
      window.PRI_toast('Coupe ajoutée à la bibliothèque.');
    } catch (e) {
      el.edNote.textContent = 'Échec de la coupe : ' + (e.name || e.message);
      window.PRI_toast('Coupe impossible : ' + (e.name || e.message), true);
    } finally {
      try { el.player.muted = true; } catch (e) { }
      busy = false; el.edExport.disabled = false;
      paintTrim();
    }
  });

  /* ── image fixe, téléchargement, suppression, renommage ─ */
  el.edShot.addEventListener('click', () => {
    if (!url) return;
    const w = clip.w || el.player.videoWidth, h = clip.h || el.player.videoHeight;
    const cv = document.createElement('canvas'); cv.width = w; cv.height = h;
    try { cv.getContext('2d').drawImage(el.player, 0, 0, w, h); } catch (e) { }
    cv.toBlob(b2 => { window.PRI_download(b2, clip.name + ' · ' + hmsf(el.player.currentTime * 1000) + '.png'); window.PRI_toast('Image fixe extraite.'); }, 'image/png');
  });
  el.edDl.addEventListener('click', () => { if (blob) window.PRI_download(blob, clip.name + '.' + clip.ext); });
  el.edDel.addEventListener('click', async () => {
    if (!el.edDel.dataset.armed) { el.edDel.dataset.armed = '1'; el.edDel.textContent = 'Confirmer ?'; setTimeout(() => { el.edDel.dataset.armed = ''; el.edDel.textContent = 'Supprimer'; }, 2600); return; }
    el.edDel.dataset.armed = ''; el.edDel.textContent = 'Supprimer';
    const id = clip.id; close(); await window.PRI_delete(id);
    window.PRI_toast('Clip supprimé.');
  });
  el.edName.addEventListener('change', async () => {
    if (!clip) return;
    const v = el.edName.value.trim() || clip.name;
    const old = clip.id;
    await window.PRI_rename(old, v);
    clip.name = v; clip.id = v; paintMeta(); window.PRI_toast('Renommé.');
  });

  /* ── clavier ──────────────────────────────────────────── */
  addEventListener('keydown', e => {
    if (el.root.hidden) return;
    if (e.target.matches('input,select,textarea') && e.key !== 'Escape') return;
    if (e.key === ' ') { e.preventDefault(); toggle(); }
    else if (e.key === 'i' || e.key === 'I') el.btnA.click();
    else if (e.key === 'o' || e.key === 'O') el.btnB.click();
    else if (e.key === 'r' || e.key === 'R') { e.preventDefault(); el.btnReset.click(); }
    else if (e.key === 'ArrowLeft') { e.preventDefault(); seek((el.player.currentTime * 1000) - (e.shiftKey ? 1000 : 100)); }
    else if (e.key === 'ArrowRight') { e.preventDefault(); seek((el.player.currentTime * 1000) + (e.shiftKey ? 1000 : 100)); }
    else if (e.key === 'Escape') close();
  });
  addEventListener('resize', () => { if (!el.root.hidden) { buildStrip(); paintTrim(); } });
})();
