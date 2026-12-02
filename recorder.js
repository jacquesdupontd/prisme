/* PRISME · moteur d'enregistrement — source, débit, format, dossier, bibliothèque
   L'app native (dossier mac/) fait la même chose avec ScreenCaptureKit : l'audio
   système y est capté nativement, sans périphérique agrégé, sans limite de durée. */
(function () {
  const $ = s => document.querySelector(s), $$ = s => [...document.querySelectorAll(s)];
  const el = {
    srcName: $('#srcName'), preview: $('#preview'), void: $('#void'), ov: $('#ov'),
    ovRes: $('#ovRes'), ovFps: $('#ovFps'), ovSurface: $('#ovSurface'), meter: $('#meter'),
    segSrc: $('#segSrc'), btnPick: $('#btnPick'), chipsRes: $('#chipsRes'), bitrate: $('#bitrate'),
    brVal: $('#brVal'), chipsBr: $('#chipsBr'), chipsFps: $('#chipsFps'), chipsFmt: $('#chipsFmt'),
    estSize: $('#estSize'), optSys: $('#optSys'), optMic: $('#optMic'), micLabel: $('#micLabel'),
    micDev: $('#micDev'), btnMicTest: $('#btnMicTest'), audioState: $('#audioState'),
    btnFolder: $('#btnFolder'), folderName: $('#folderName'), optCd: $('#optCd'), optCursor: $('#optCursor'),
    btnRec: $('#btnRec'), recLbl: $('#recLbl'), tElapsed: $('#tElapsed'), tSize: $('#tSize'),
    tFps: $('#tFps'), tSrc: $('#tSrc'), lib: $('#lib'), libEmpty: $('#libEmpty'), libCount: $('#libCount'),
    libMeta: $('#libMeta'), chipsSort: $('#chipsSort'), btnClear: $('#btnClear'), sysChip: $('#sysChip'),
    cd: $('#cd'), cdN: $('#cdN'), toasts: $('#toasts'),
    rov: $('#rov'), rpill: $('#rpill'), roTime: $('#roTime'), roSize: $('#roSize'),
    roFps: $('#roFps'), roMeter: $('#roMeter'), roStop: $('#roStop'), roHide: $('#roHide'),
    roMin: $('#roMin'), rpillT: $('#rpillT')
  };

  const S = load('prisme.settings', {
    src: 'window', w: 2560, h: 1440, br: 26, fps: 30, fmt: null,
    sysAudio: true, mic: false, micId: '', countdown: true, cursor: true
  });
  let sortKey = 'day';

  /* ── utilitaires ──────────────────────────────────────── */
  function load(k, d) { try { return Object.assign({}, d, JSON.parse(localStorage.getItem(k) || '{}')); } catch (e) { return d; } }
  function save(k, v) { try { localStorage.setItem(k, JSON.stringify(v)); } catch (e) { } }
  const pad = n => String(n).padStart(2, '0');
  function hms(ms) { const s = Math.floor(ms / 1000); return pad(Math.floor(s / 60)) + ':' + pad(s % 60); }
  function hmsf(ms) { return hms(ms) + '.' + pad(Math.floor((ms % 1000) / 100)); }
  function mbytes(b) { const m = b / 1048576; return (m >= 1024 ? (m / 1024).toFixed(2) + ' Go' : m.toFixed(m < 10 ? 1 : 0) + ' Mo'); }
  function stamp() { const d = new Date(); return d.getFullYear() + pad(d.getMonth() + 1) + pad(d.getDate()) + '-' + pad(d.getHours()) + pad(d.getMinutes()) + pad(d.getSeconds()); }
  function toast(msg, warn) {
    const n = document.createElement('div'); n.className = 'toast' + (warn ? ' warn' : ''); n.textContent = msg;
    el.toasts.appendChild(n);
    setTimeout(() => { n.classList.add('out'); setTimeout(() => n.remove(), 320); }, warn ? 4200 : 2600);
  }
  window.PRI_toast = toast;

  /* ── formats réellement disponibles ici ───────────────── */
  const FORMATS = [
    { id: 'vp9', mime: 'video/webm;codecs=vp9,opus', label: 'VP9', box: 'WEBM', ext: 'webm', q: 'le meilleur rapport qualité/débit' },
    { id: 'av1', mime: 'video/webm;codecs=av1,opus', label: 'AV1', box: 'WEBM', ext: 'webm', q: 'le plus léger, plus lent à décoder' },
    { id: 'vp8', mime: 'video/webm;codecs=vp8,opus', label: 'VP8', box: 'WEBM', ext: 'webm', q: 'compatible partout' },
    { id: 'h264mkv', mime: 'video/x-matroska;codecs=avc1.640028,opus', label: 'H.264', box: 'MKV', ext: 'mkv', q: 'montage / lecture rapide' },
    { id: 'mp4', mime: 'video/mp4;codecs=avc1.640028,mp4a.40.2', label: 'H.264', box: 'MP4', ext: 'mp4', q: 'lisible dans QuickTime' }
  ];
  const supported = FORMATS.filter(f => { try { return window.MediaRecorder && MediaRecorder.isTypeSupported(f.mime); } catch (e) { return false; } });
  function fmtById(id) { return supported.find(f => f.id === id) || supported[0]; }
  if (!window.MediaRecorder) toast("MediaRecorder indisponible : utilise Chrome ou Edge.", true);

  /* ── bibliothèque : IndexedDB ─────────────────────────── */
  let db = null;
  const openDB = () => new Promise(res => {
    if (db) return res(db);
    const r = indexedDB.open('prisme', 1);
    r.onupgradeneeded = () => {
      const d = r.result;
      if (!d.objectStoreNames.contains('clips')) d.createObjectStore('clips', { keyPath: 'id' });
      if (!d.objectStoreNames.contains('kv')) d.createObjectStore('kv');
    };
    r.onsuccess = () => { db = r.result; res(db); };
    r.onerror = () => res(null);
  });
  const tx = (store, mode) => openDB().then(d => d && d.transaction(store, mode).objectStore(store));
  function idbPut(store, val, key) {
    return tx(store, 'readwrite').then(s => new Promise(res => {
      if (!s) return res(null);
      const q = key !== undefined ? s.put(val, key) : s.put(val);
      q.onsuccess = () => res(q.result); q.onerror = () => res(null);
    }));
  }
  function idbAll() {
    return tx('clips', 'readonly').then(s => new Promise(res => {
      if (!s) return res([]);
      const q = s.getAll(); q.onsuccess = () => res(q.result || []); q.onerror = () => res([]);
    }));
  }
  const idbGet = key => tx('kv', 'readonly').then(s => new Promise(res => {
    if (!s) return res(null); const q = s.get(key); q.onsuccess = () => res(q.result || null); q.onerror = () => res(null);
  }));

  /* ── état ─────────────────────────────────────────────── */
  let stream = null, rec = null, chunks = [], startedAt = 0, tickTimer = 0, bytes = 0;
  let ac = null, mixer = null, analyser = null, micStream = null, folderHandle = null, folderName_ = '';
  let fpsCount = 0, fpsTimer = 0, srcLabel = '';
  window.PRI_state = () => ({ recording: !!rec, paused: rec && rec.state === 'paused', stream: !!stream, settings: S, formats: supported });

  /* ── navigation ───────────────────────────────────────── */
  $$('#tabs .tab').forEach(b => b.addEventListener('click', () => go(b.dataset.view)));
  function go(v) {
    $$('#tabs .tab').forEach(b => b.classList.toggle('is-on', b.dataset.view === v));
    $$('.view').forEach(s => s.classList.toggle('is-on', s.id === 'view-' + v));
    if (v === 'library') renderLib();
  }

  /* ── réglages ─────────────────────────────────────────── */
  function syncChips(container, on, attr, val) {
    [...container.querySelectorAll('[data-' + attr + ']')].forEach(b =>
      b.classList.toggle('is-on', String(b.dataset[attr === 'w' ? 'w' : attr]) === String(val)));
  }
  const PICK_LABEL = { window: 'Choisir une fenêtre', screen: 'Choisir le bureau', all: 'Choisir tout l’écran' };
  function paintPick() {
    $$('#segSrc .sg').forEach(x => x.classList.toggle('is-on', x.dataset.src === S.src));
    if (!stream && !rec) el.btnPick.textContent = PICK_LABEL[S.src] || 'Choisir la source';
  }
  el.segSrc.addEventListener('click', e => {
    const b = e.target.closest('.sg'); if (!b) return;
    S.src = b.dataset.src; save('prisme.settings', S); paintPick();
    if (!rec) pick();          // un clic = la fenêtre de partage s’ouvre : pas de cul-de-sac
  });
  el.chipsRes.addEventListener('click', e => {
    const b = e.target.closest('.chip'); if (!b) return;
    S.w = +b.dataset.w; S.h = +b.dataset.h;
    if (!userTunedBr) { S.br = +b.dataset.br; el.bitrate.value = S.br; }
    paintRes(); paintBr(); save('prisme.settings', S);
  });
  let userTunedBr = false;
  function paintRes() {
    $$('#chipsRes .chip').forEach(b => b.classList.toggle('is-on', +b.dataset.w === S.w && +b.dataset.h === S.h));
    updateEst();
  }
  function updateEst() { el.estSize.textContent = '≈ ' + Math.round(S.br * 7.5) + ' Mo/min'; }
  el.bitrate.addEventListener('input', () => {
    userTunedBr = true; S.br = +el.bitrate.value;
    $$('#chipsBr .chip').forEach(b => b.classList.toggle('is-on', +b.dataset.br === S.br));
    paintBr(); updateEst(); save('prisme.settings', S);
  });
  function paintBr() { el.brVal.textContent = S.br + ' Mb/s'; el.bitrate.value = Math.max(2, Math.min(160, S.br)); }
  el.chipsBr.addEventListener('click', e => {
    const b = e.target.closest('.chip'); if (!b) return;
    userTunedBr = true; S.br = +b.dataset.br; el.bitrate.value = S.br;
    $$('#chipsBr .chip').forEach(x => x.classList.toggle('is-on', x === b));
    paintBr(); updateEst(); save('prisme.settings', S);
  });
  el.chipsFps.addEventListener('click', e => {
    const b = e.target.closest('.chip'); if (!b) return;
    S.fps = +b.dataset.fps; $$('#chipsFps .chip').forEach(x => x.classList.toggle('is-on', x === b));
    save('prisme.settings', S);
  });
  function buildFmt() {
    el.chipsFmt.innerHTML = '';
    if (!supported.length) { el.chipsFmt.innerHTML = '<span class="lb">aucun codec ici</span>'; return; }
    supported.forEach(f => {
      const b = document.createElement('button');
      b.className = 'chip xs fmt'; b.dataset.fmt = f.id;
      b.innerHTML = f.label + '<b class="box">' + f.box + '</b>';
      b.title = f.q;
      el.chipsFmt.appendChild(b);
    });
    if (!supported.some(f => f.id === S.fmt)) S.fmt = supported[0].id;
    paintFmt();
  }
  function paintFmt() { $$('#chipsFmt .chip').forEach(b => b.classList.toggle('is-on', b.dataset.fmt === S.fmt)); }
  el.chipsFmt.addEventListener('click', e => {
    const b = e.target.closest('.chip'); if (!b) return;
    S.fmt = b.dataset.fmt; paintFmt(); save('prisme.settings', S);
  });

  el.optSys.addEventListener('change', () => { S.sysAudio = el.optSys.checked; save('prisme.settings', S); if (stream) rebuildAudio(); });
  el.optMic.addEventListener('change', async () => {
    S.mic = el.optMic.checked; save('prisme.settings', S);
    if (S.mic && !micStream) {
      try {
        micStream = await navigator.mediaDevices.getUserMedia({ audio: { deviceId: S.micId ? { exact: S.micId } : undefined, echoCancellation: false, noiseSuppression: false } });
        await listMics();
      } catch (e) { S.mic = false; el.optMic.checked = false; toast('Micro refusé : ' + e.name, true); }
    }
    if (!S.mic && micStream) { micStream.getTracks().forEach(t => t.stop()); micStream = null; }
    rebuildAudio();
  });
  el.micDev.addEventListener('change', async () => { S.micId = el.micDev.value; save('prisme.settings', S); if (S.mic) { el.optMic.checked = false; S.mic = false; await el.optMic.dispatchEvent(new Event('change')); } });
  el.btnMicTest.addEventListener('click', async () => {
    try {
      const m = await navigator.mediaDevices.getUserMedia({ audio: true });
      toast('Micro OK · ' + (m.getAudioTracks()[0].label || 'périphérique par défaut'));
      m.getTracks().forEach(t => t.stop());
    } catch (e) { toast('Micro indisponible : ' + e.name, true); }
  });
  el.optCd.addEventListener('change', () => { S.countdown = el.optCd.checked; save('prisme.settings', S); });
  el.optCursor.addEventListener('change', () => { S.cursor = el.optCursor.checked; save('prisme.settings', S); });

  async function listMics() {
    try {
      const d = await navigator.mediaDevices.enumerateDevices();
      const mic = d.filter(x => x.kind === 'audioinput');
      el.micDev.innerHTML = '';
      mic.forEach(m => { const o = document.createElement('option'); o.value = m.deviceId; o.textContent = m.label || 'Microphone'; el.micDev.appendChild(o); });
      if (S.micId) el.micDev.value = S.micId;
    } catch (e) { }
  }

  /* ── dossier de sortie ────────────────────────────────── */
  el.btnFolder.addEventListener('click', async () => {
    if (!window.showDirectoryPicker) { toast('Sélecteur de dossier non disponible ici → les clips sont gardés dans la bibliothèque et téléchargeables.'); return; }
    try {
      folderHandle = await showDirectoryPicker({ mode: 'readwrite' });
      folderName_ = folderHandle.name;
      el.folderName.textContent = folderName_;
      idbPut('kv', folderHandle, 'folder');
      toast('Dossier : ' + folderName_);
    } catch (e) { if (e.name !== 'AbortError') toast('Dossier refusé : ' + e.name, true); }
  });
  async function restoreFolder() {
    const h = await idbGet('folder'); if (!h) return;
    try {
      if (h.queryPermission) {
        let p = await h.queryPermission({ mode: 'readwrite' });
        if (p !== 'granted') p = await h.requestPermission({ mode: 'readwrite' });
        if (p !== 'granted') return;
      }
      folderHandle = h; folderName_ = h.name; el.folderName.textContent = h.name;
    } catch (e) { }
  }
  async function writeToFolder(name, blob) {
    if (!folderHandle) return false;
    const fh = await folderHandle.getFileHandle(name, { create: true });
    const w = await fh.createWritable(); await w.write(blob); await w.close();
    return true;
  }

  /* ── source ───────────────────────────────────────────── */
  el.btnPick.addEventListener('click', pick);
  async function pick() {
    if (!navigator.mediaDevices || !navigator.mediaDevices.getDisplayMedia) { toast('getDisplayMedia indisponible : utilise Chrome ou Edge.', true); return; }
    if (rec) { toast('Arrive l’enregistrement d’abord.', true); return; }
    const v = { frameRate: { ideal: S.fps }, width: {}, height: {}, displaySurface: S.src === 'window' ? 'window' : 'screen' };
    if (S.w) { v.width.ideal = S.w; v.height.ideal = S.h; }
    const opt = { video: v, audio: S.sysAudio ? { echoCancellation: false, noiseSuppression: false, autoGainControl: false } : false, preferCurrentTab: false, selfBrowserSurface: 'exclude' };
    try {
      const st = await navigator.mediaDevices.getDisplayMedia(opt);
      attach(st);
    } catch (e) {
      if (e.name === 'NotAllowedError') { toast('Partage annulé.'); return; }
      // retente sans hints si le navigateur refuse une contrainte
      try {
        const st = await navigator.mediaDevices.getDisplayMedia({ video: { frameRate: { ideal: S.fps } }, audio: S.sysAudio });
        attach(st);
      } catch (e2) { toast('Source impossible : ' + e2.name, true); }
    }
  }
  function niceLabel(label, surface) {
    const surf = { window: 'fenêtre', screen: 'écran', browser: 'onglet' }[surface] || 'source';
    let l = String(label || '').replace(/[<>#{}]|object\s+MediaStream/gi, '').replace(/\s+/g, ' ').trim();
    if (!l || l.length > 46 || /^[0-9a-f]{8,}$/i.test(l)) l = surf;
    return l || surf;
  }
  function attach(st) {
    if (stream) { stream.getTracks().forEach(t => t.stop()); }
    stream = st;
    const vt = st.getVideoTracks()[0];
    const s = vt ? vt.getSettings() : {};
    srcLabel = niceLabel(vt && vt.label, s.displaySurface);
    el.srcName.textContent = srcLabel;
    el.tSrc.textContent = ({ window: 'fenêtre', screen: 'écran', monitor: 'écran', browser: 'onglet' })[s.displaySurface] || 'source';
    el.preview.srcObject = stream; el.preview.muted = true;
    el.preview.play().catch(() => { });
    el.void.style.display = 'none'; el.ov.classList.add('on');
    el.btnPick.textContent = 'Changer de source';
    el.ovRes.textContent = (s.width || '?') + '×' + (s.height || '?');
    el.ovSurface.textContent = ({ window: 'fenêtre', screen: 'écran', browser: 'onglet' })[s.displaySurface] || '—';
    vt.onended = () => { if (rec) stop(); detachSource(); };
    rebuildAudio();
    countFps();
    if (S.sysAudio && !st.getAudioTracks().length) {
      const surf = s.displaySurface;
      toast(surf === 'browser'
        ? 'Pas de piste audio : partage l’onglet avec « Partager l’audio de l’onglet ».'
        : 'Le navigateur ne transmet pas l’audio d’un écran. L’app native (onglet App macOS) le capte sans périphérique agrégé.', true);
    }
  }
  function detachSource() {
    stream = null; el.preview.srcObject = null;
    el.void.style.display = ''; el.ov.classList.remove('on');
    el.srcName.textContent = 'aucune source'; el.tSrc.textContent = '—';
    el.btnPick.textContent = 'Choisir la source'; el.ovRes.textContent = '—'; el.ovFps.textContent = '—'; el.ovSurface.textContent = '—';
    el.meter.getContext('2d').clearRect(0, 0, 220, 18);
  }

  /* ── mixage audio + vumètre ───────────────────────────── */
  function rebuildAudio() {
    const sysT = stream ? stream.getAudioTracks() : [];
    const micT = micStream ? micStream.getAudioTracks() : [];
    if (!sysT.length && !micT.length) {
      if (ac) { try { ac.close(); } catch (e) { } ac = null; }
      mixer = null; analyser = null;
      el.audioState.textContent = S.sysAudio ? 'aucune piste reçue' : 'coupé';
      return;
    }
    if (!ac) ac = new (window.AudioContext || window.webkitAudioContext)();
    if (ac.state === 'suspended') ac.resume();
    const g = ac.createGain(); g.gain.value = 1;
    const an = ac.createAnalyser(); an.fftSize = 512; an.smoothingTimeConstant = .8;
    const dest = ac.createMediaStreamDestination();
    sysT.forEach(t => { try { ac.createMediaStreamSource(new MediaStream([t])).connect(g); } catch (e) { } });
    micT.forEach(t => { try { const s = ac.createMediaStreamSource(new MediaStream([t])); const gg = ac.createGain(); gg.gain.value = 1.25; s.connect(gg).connect(g); } catch (e) { } });
    g.connect(an); g.connect(dest);
    mixer = dest; analyser = an;
    el.audioState.textContent = (sysT.length ? 'sortie système' : '') + (sysT.length && micT.length ? ' + micro' : (micT.length && !sysT.length ? 'micro seul' : ''));
    drawMeter();
  }

  const mctx = el.meter.getContext('2d');
  const rctx = el.roMeter ? el.roMeter.getContext('2d') : null;
  let meterRaf = 0, buf = null;
  function drawMeter() {
    cancelAnimationFrame(meterRaf);
    const w = 220, h = 18, n = 22;
    const step = () => {
      meterRaf = requestAnimationFrame(step);
      if (!analyser) return;
      if (!buf) buf = new Uint8Array(analyser.fftSize);
      analyser.getByteTimeDomainData(buf);
      let peak = 0; for (let i = 0; i < buf.length; i++) { const v = Math.abs(buf[i] - 128) / 128; if (v > peak) peak = v; }
      const lvl = Math.min(1, peak * 1.9);
      mctx.clearRect(0, 0, w, h);
      for (let i = 0; i < n; i++) {
        const on = (i + 1) / n <= lvl;
        const hot = i / n > .82;
        mctx.fillStyle = on ? (hot ? '#E0512F' : '#EDE6D9') : 'rgba(237,230,217,.10)';
        mctx.fillRect(i * (w / n), 3, w / n - 3, h - 6);
      }
      if (rctx && !el.rov.hidden) {
        const rw = 150, rh = 14, rn = 16;
        rctx.clearRect(0, 0, rw, rh);
        for (let i = 0; i < rn; i++) {
          const on2 = (i + 1) / rn <= lvl, hot2 = i / rn > .82;
          rctx.fillStyle = on2 ? (hot2 ? '#E0512F' : '#EDE6D9') : 'rgba(237,230,217,.10)';
          rctx.fillRect(i * (rw / rn), 3, rw / rn - 2.5, rh - 6);
        }
      }
    };
    step();
  }

  /* ── i/s réels ────────────────────────────────────────── */
  function countFps() {
    const v = el.preview;
    fpsCount = 0;
    if (!v.requestVideoFrameCallback) return;
    const cb = () => { fpsCount++; if (!stream) return; v.requestVideoFrameCallback(cb); };
    v.requestVideoFrameCallback(cb);
  }

  /* ── enregistrer / arrêter ────────────────────────────── */
  el.btnRec.addEventListener('click', () => { rec ? stop() : start(); });

  /* ── overlay d'enregistrement ─────────────────────────── */
  function showRov() { el.rpill.hidden = true; el.rov.hidden = false; }
  function hideRov() { el.rov.hidden = true; el.rpill.hidden = true; }
  el.roStop.addEventListener('click', () => stop());
  el.roMin.addEventListener('click', () => { el.rov.hidden = true; el.rpill.hidden = false; });
  el.rpill.addEventListener('click', () => { el.rpill.hidden = true; el.rov.hidden = false; });
  el.roHide.addEventListener('click', () => { hideRov(); toast('Overlay masqué — ⌘/Ctrl + ⇧ + R pour arrêter.'); });

  async function countdown() {
    if (!S.countdown) return true;
    el.cd.hidden = false;
    for (let n = 3; n >= 1; n--) {
      el.cdN.textContent = n;
      el.cdN.style.animation = 'none'; void el.cdN.offsetWidth; el.cdN.style.animation = '';
      await new Promise(r => setTimeout(r, 800));
    }
    el.cd.hidden = true; return true;
  }

  async function start() {
    if (!stream) {   // pas de source : on ouvre le partage, on ne gronde pas le visiteur
      const p = document.querySelector('.stage');
      if (p) { p.classList.add('need'); setTimeout(() => p.classList.remove('need'), 1400); }
      el.srcName.textContent = 'à choisir ci-dessous';
      pick(); return;
    }
    if (!supported.length) { toast('Aucun codec vidéo disponible dans ce navigateur.', true); return; }
    if (!(await countdown())) return;
    const f = fmtById(S.fmt);
    const vt = stream.getVideoTracks();
    const tracks = [...vt];
    if (mixer && mixer.stream.getAudioTracks().length) tracks.push(mixer.stream.getAudioTracks()[0]);
    else if (stream.getAudioTracks().length) tracks.push(stream.getAudioTracks()[0]);
    const media = new MediaStream(tracks);

    chunks = []; bytes = 0;
    try {
      rec = new MediaRecorder(media, {
        mimeType: f.mime,
        videoBitsPerSecond: Math.round(S.br * 1_000_000),
        audioBitsPerSecond: 256_000
      });
    } catch (e) { toast('Ce format n’est pas accepté ici : ' + e.name, true); rec = null; return; }

    rec.ondataavailable = e => { if (e.data && e.data.size) { chunks.push(e.data); bytes += e.data.size; el.tSize.textContent = mbytes(bytes); } };
    rec.onstop = () => finish(f);
    rec.onerror = () => { toast('Erreur du média-recorder.', true); };

    rec.start(1000);
    startedAt = performance.now();
    document.body.classList.add('rec');
    el.recLbl.textContent = 'Arrêter';
    el.sysChip.innerHTML = '<i></i>enregistrement';
    el.sysChip.classList.add('on', 'rec');
    window.PRISME_BG && window.PRISME_BG.pulse(1);
    tickTimer = setInterval(tick, 250);
    tick();
    showRov();
    try { el.btnRec.setPointerCapture; } catch (e) { }
  }

  function tick() {
    const ms = performance.now() - startedAt;
    el.tElapsed.textContent = hms(ms);
    document.title = (rec ? '● ' : '') + hms(ms) + ' · Prisme';
    el.tFps.textContent = el.preview.requestVideoFrameCallback ? fpsCount : Math.round(el.preview.getVideoPlaybackQuality?.().totalVideoFrames || 0);
    fpsCount = 0;
    if (!el.rov.hidden || !el.rpill.hidden) {
      el.roTime.textContent = hms(ms); el.rpillT.textContent = hms(ms);
      el.roSize.textContent = el.tSize.textContent;
      el.roFps.textContent = el.tFps.textContent + ' i/s';
    }
  }

  function stop() { if (rec) { try { rec.stop(); } catch (e) { } } }

  async function finish(f) {
    clearInterval(tickTimer);
    const ms = performance.now() - startedAt;
    document.body.classList.remove('rec');
    el.sysChip.classList.remove('on', 'rec');
    el.sysChip.innerHTML = '<i></i>prêt';
    window.PRISME_BG && window.PRISME_BG.pulse(0);
    el.recLbl.textContent = 'Enregistrer';
    rec = null;
    el.tElapsed.textContent = '00:00'; el.tSize.textContent = '0 Mo'; el.tFps.textContent = '—';
    hideRov();
    document.title = 'PRISME — capture';

    if (!chunks.length || ms < 500) { toast('Clip trop court, rien n’a été écrit.', true); return; }
    const blob = new Blob(chunks, { type: f.mime.split(';')[0] });
    const name = 'Prisme ' + stamp();
    const file = name + '.' + f.ext;
    const thumb = makeThumb(S.w && el.preview.videoWidth ? S.w : el.preview.videoWidth);
    const meta = {
      id: name, name, createdAt: Date.now(), durationMs: ms, size: blob.size,
      w: el.preview.videoWidth || S.w, h: el.preview.videoHeight || S.h,
      fps: S.fps, mime: f.mime, ext: f.ext, label: f.label, box: f.box, thumb, src: srcLabel
    };
    try { await idbPut('clips', Object.assign({ blob }, meta)); } catch (e) { toast('Stockage local saturant : clip non gardé en mémoire.', true); }
    let saved = false;
    try { saved = await writeToFolder(file, blob); } catch (e) { }
    if (!saved) download(blob, file);
    toast(saved ? 'Écrit dans ' + folderName_ + ' · ' + file : 'Clip dans la bibliothèque · ' + mbytes(blob.size));
    renderLib();
  }

  function makeThumb(maxW) {
    const v = el.preview;
    const ar = (v.videoWidth && v.videoHeight) ? v.videoWidth / v.videoHeight : 16 / 9;
    const w = 320, h = Math.round(320 / ar);
    const c = document.createElement('canvas'); c.width = w; c.height = h;
    try { c.getContext('2d').drawImage(v, 0, 0, w, h); return c.toDataURL('image/jpeg', .62); }
    catch (e) { return ''; }
  }
  function download(blob, name) {
    const a = document.createElement('a'); a.href = URL.createObjectURL(blob); a.download = name;
    document.body.appendChild(a); a.click(); a.remove(); setTimeout(() => URL.revokeObjectURL(a.href), 9000);
  }
  window.PRI_download = download;

  /* ── bibliothèque ─────────────────────────────────────── */
  el.chipsSort.addEventListener('click', e => {
    const b = e.target.closest('.chip'); if (!b) return;
    sortKey = b.dataset.sort;
    $$('#chipsSort .chip').forEach(x => x.classList.toggle('is-on', x === b));
    renderLib();
  });
  el.btnClear.addEventListener('click', async () => {
    if (!el.btnClear.dataset.armed) { el.btnClear.dataset.armed = '1'; el.btnClear.textContent = 'Confirmer ?'; setTimeout(() => { el.btnClear.dataset.armed = ''; el.btnClear.textContent = 'Vider'; }, 2600); return; }
    const clips = await idbAll();
    for (const c of clips) await tx('clips', 'readwrite').then(s => s && s.delete(c.id));
    el.btnClear.dataset.armed = ''; el.btnClear.textContent = 'Vider';
    toast('Bibliothèque vidée.'); renderLib();
  });

  async function renderLib() {
    const clips = await idbAll();
    clips.sort((a, b) => sortKey === 'size' ? b.size - a.size : sortKey === 'duration' ? b.durationMs - a.durationMs : b.createdAt - a.createdAt);
    el.libCount.textContent = clips.length;
    el.libEmpty.classList.toggle('on', !clips.length);
    const total = clips.reduce((s, c) => s + (c.size || 0), 0);
    el.libMeta.textContent = clips.length ? ' · ' + clips.length + ' · ' + mbytes(total) : ' · vide';
    el.lib.innerHTML = '';
    const d = new Date();
    clips.forEach(c => {
      const card = document.createElement('article'); card.className = 'card';
      const sameDay = new Date(c.createdAt).toDateString() === d.toDateString();
      card.innerHTML =
        '<div class="thumb">' + (c.thumb ? '<img src="' + c.thumb + '" alt="">' : '') +
        '<span class="dur">' + hms(c.durationMs) + '</span><span class="go">Ouvrir</span></div>' +
        '<div class="meta"><div class="nm">' + c.name + '</div>' +
        '<div class="mt"><span>' + c.w + '×' + c.h + '</span><span>' + c.label + '/' + c.box + '</span><span>' + mbytes(c.size) + '</span><span>' + (sameDay ? 'aujourd’hui' : new Date(c.createdAt).toLocaleDateString('fr-FR')) + '</span></div>' +
        '<div class="acts"></div></div>';
      card.querySelector('.thumb').addEventListener('click', () => window.PRI_edit(c));
      const acts = card.querySelector('.acts');
      acts.appendChild(icon('▶', 'Lire', () => window.PRI_edit(c)));
      acts.appendChild(icon('↓', 'Télécharger', async () => { const full = await idbAll(); const f = full.find(x => x.id === c.id); if (f && f.blob) download(f.blob, c.name + '.' + c.ext); }));
      acts.appendChild(icon('✕', 'Supprimer', async () => { await tx('clips', 'readwrite').then(s => s && s.delete(c.id)); toast('Supprimé · ' + c.name); renderLib(); }));
      el.lib.appendChild(card);
    });
  }
  function icon(txt, title, fn) { const b = document.createElement('button'); b.className = 'icobtn'; b.textContent = txt; b.title = title; b.addEventListener('click', fn); return b; }

  /* ── clavier ──────────────────────────────────────────── */
  addEventListener('keydown', e => {
    if (e.target.matches('input,select,textarea')) return;
    if (!document.getElementById('editor').hidden) return;   // le banc de montage reprend la main
    if (e.key === 'r' || e.key === 'R') {
      if ((e.metaKey || e.ctrlKey) && e.shiftKey) { e.preventDefault(); rec ? stop() : start(); return; }
      if (!e.metaKey && !e.ctrlKey && !e.altKey) { e.preventDefault(); rec ? stop() : start(); }
    }
    if (['1', '2', '3'].includes(e.key)) go(['capture', 'library', 'install'][+e.key - 1]);
  });

  /* ── onglet App macOS : copier la commande ────────────── */
  const cc = document.getElementById('btnCopyCmd');
  if (cc) cc.addEventListener('click', async () => {
    const cmd = 'bash mac/build_dmg.sh';
    try { await navigator.clipboard.writeText(cmd); cc.textContent = 'Copié'; }
    catch (e) { cc.textContent = cmd; }
    setTimeout(() => cc.textContent = 'Copier', 1800);
  });

  /* ── hook de test (stream injecté : canvas + son) ─────── */
  window.PRI_feed = async function (st) { attach(st); return true; };

  /* ── démo : un clip de contrôle, pour ne pas ouvrir un écran vide ── */
  window.PRI_demo = async function (secs) {
    secs = secs || 3;
    const c = document.createElement('canvas'); c.width = 640; c.height = 360;
    const g = c.getContext('2d');
    const ac2 = new (window.AudioContext || window.webkitAudioContext)();
    const osc = ac2.createOscillator(); osc.frequency.value = 432; const gn = ac2.createGain(); gn.gain.value = .12;
    const dst = ac2.createMediaStreamDestination(); osc.connect(gn).connect(dst); osc.start();
    const st = new MediaStream([...c.captureStream(30).getVideoTracks(), ...dst.stream.getAudioTracks()]);
    let t0 = performance.now();
    (function loop() {
      const t = (performance.now() - t0) / 1000;
      g.fillStyle = '#080C0E'; g.fillRect(0, 0, 640, 360);
      for (let i = 0; i < 26; i++) {
        const x = ((i * 97 + t * 40) % 720) - 40, y = 40 + (i % 7) * 42, s = 26 + (i % 5) * 9;
        g.beginPath(); g.moveTo(x, y); g.lineTo(x + s, y + s * .9); g.lineTo(x - s * .5, y + s); g.closePath();
        g.fillStyle = i % 5 === 0 ? 'rgba(224,81,47,.75)' : 'rgba(237,230,217,.18)'; g.fill();
      }
      g.fillStyle = '#EDE6D9'; g.font = '600 22px "SF Mono", ui-monospace, monospace';
      g.fillText(t.toFixed(1) + ' s', 26, 330);
      if (t < secs + .2) requestAnimationFrame(loop); else { osc.stop(); try { ac2.close(); } catch (e) { } }
    })();
    await window.PRI_feed(st);
    el.optCd && (S.countdown = false);
    await new Promise(r => setTimeout(r, 250));
    start();
    setTimeout(() => { stop(); S.countdown = el.optCd.checked; }, secs * 1000);
    return true;
  };

  /* ── init ─────────────────────────────────────────────── */
  paintPick();
  const lg = document.getElementById('libGo');
  if (lg) lg.addEventListener('click', () => { go('capture'); pick(); });

  /* filet de sécurité : sur une composition capricieuse, les couches fixes peuvent ne pas
     être peintes (fond visible, interface absente). On repasse une fois, jamais en boucle. */
  setTimeout(() => {
    const t = document.getElementById('top'), m = document.getElementById('main');
    const dead = !t || !m || !t.clientHeight || !m.clientHeight ||
                 t.getBoundingClientRect().bottom <= 0 || m.getBoundingClientRect().height <= 0;
    if (!dead) { try { sessionStorage.removeItem('prisme.healed'); } catch (e) { } return; }
    let done = false; try { done = sessionStorage.getItem('prisme.healed') === '1'; } catch (e) { }
    if (done) { document.body.insertAdjacentHTML('beforeend',
      '<div style="position:fixed;left:50%;top:50%;transform:translate(-50%,-50%);z-index:99;' +
      'background:#EDE6D9;color:#080C0E;font:13px system-ui;padding:12px 16px;border-radius:3px;' +
      'max-width:80vw">Affichage non peint par le navigateur — recharge la page (⌘R).</div>'); return; }
    try { sessionStorage.setItem('prisme.healed', '1'); } catch (e) { }
    location.reload();
  }, 900);
  paintRes(); paintBr(); updateEst(); buildFmt();
  $$('#chipsFps .chip').forEach(b => b.classList.toggle('is-on', +b.dataset.fps === S.fps));
  $$('#chipsBr .chip').forEach(b => b.classList.toggle('is-on', +b.dataset.br === S.br));
  el.optSys.checked = S.sysAudio; el.optMic.checked = S.mic; el.optCd.checked = S.countdown; el.optCursor.checked = S.cursor;
  listMics(); restoreFolder(); renderLib();
  window.PRI_go = go;
  /* passerelle vers le banc de montage */
  window.PRI_clips = idbAll;
  window.PRI_lib = renderLib;
  window.PRI_save = async m => { await idbPut('clips', m); renderLib(); };
  window.PRI_delete = async id => { await tx('clips', 'readwrite').then(s => s && s.delete(id)); renderLib(); };
  window.PRI_rename = async (id, name) => {
    const all = await idbAll(); const c = all.find(x => x.id === id); if (!c) return;
    c.id = name; c.name = name; await idbPut('clips', c); renderLib();
  };
})();
