/* CircuitPilot AI - app shell
   Gives the web app a native-app layout (sidebar on desktop, bottom tab bar
   on phones), tab icons, an "Open in MATLAB" button and an install button.
   Other modules add their tabs with CPShell.addTab(). */
(function () {
  'use strict';
  const REPO = 'amo99vfx/mlproject';
  const MATLAB_URL = 'https://matlab.mathworks.com/open/github/v1?repo=' + REPO + '&file=matlab/RUN_ALL.m';
  const ICON = {
    ask: '<path d="M4 5h16v11H8l-4 4z"/>',
    studio: '<path d="M4 6h10M18 6h2M4 12h4M12 12h8M4 18h12M20 18h0"/><circle cx="16" cy="6" r="2"/><circle cx="10" cy="12" r="2"/><circle cx="18" cy="18" r="2"/>',
    design: '<rect x="6" y="6" width="12" height="12" rx="2"/><path d="M9 2v4M15 2v4M9 18v4M15 18v4M2 9h4M2 15h4M18 9h4M18 15h4"/>',
    verify: '<path d="M9 3h6M10 3v6l-5 9a2 2 0 0 0 2 3h10a2 2 0 0 0 2-3l-5-9V3"/><path d="M7.5 14h9"/>',
    validation: '<path d="M4 20V10M10 20V4M16 20v-7M22 20H2"/>',
    models: '<path d="M12 3l9 5-9 5-9-5z"/><path d="M3 13l9 5 9-5"/>',
    data: '<rect x="3" y="4" width="18" height="16" rx="2"/><path d="M3 10h18M3 15h18M9 4v16"/>',
    how: '<circle cx="12" cy="12" r="9"/><path d="M12 11v6M12 7.5v.5"/>',
    guide: '<path d="M3 4h18v12H3z"/><path d="M8 20h8M12 16v4"/><path d="M7 9l3 2-3 2"/>'
  };
  const svg = k => '<svg class="ic" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">' + (ICON[k] || ICON.how) + '</svg>';
  const SHORT = { ask: 'Ask', studio: 'Studio', design: 'Designer', verify: 'Verify', validation: 'Validation', models: 'Models', data: 'Data', how: 'About', guide: 'Demo' };

  const css = `
  :root{--bg:#0c0d10;--surface:#15171c;--surface-2:#1d2027;--line:#262a33;--radius:16px;
    font-family:-apple-system,BlinkMacSystemFont,"SF Pro Text","Segoe UI Variable","Segoe UI",Roboto,Inter,system-ui,sans-serif}
  html{-webkit-tap-highlight-color:transparent}
  body{background:var(--bg);-webkit-font-smoothing:antialiased}
  .card{border-radius:var(--radius);box-shadow:0 1px 0 rgba(255,255,255,.03) inset,0 8px 24px rgba(0,0,0,.25);border-color:#22262e}
  .btn,button{transition:transform .08s ease,filter .15s ease}
  .btn:active,nav button:active{transform:scale(.97)}
  .page.on{animation:cpfade .22s ease}
  @keyframes cpfade{from{opacity:0;transform:translateY(4px)}to{opacity:1;transform:none}}
  header{position:sticky;top:0;z-index:30;background:rgba(12,13,16,.78)!important;backdrop-filter:saturate(180%) blur(18px);-webkit-backdrop-filter:saturate(180%) blur(18px)}
  header .hact{display:flex;gap:8px;align-items:center;flex-wrap:wrap}
  .cpb{display:inline-flex;align-items:center;gap:7px;border:1px solid var(--line);background:var(--surface-2);color:var(--text);
    border-radius:999px;padding:7px 13px;font:inherit;font-size:12.5px;font-weight:600;text-decoration:none;cursor:pointer}
  .cpb:hover{filter:brightness(1.15)} .cpb.acc{background:var(--accent);border-color:var(--accent);color:#fff}
  nav button{display:flex;align-items:center;gap:10px}
  nav .ic{width:19px;height:19px;flex:none}
  @media (min-width:980px){
    body{padding-left:236px}
    nav{position:fixed;left:0;top:0;bottom:0;width:236px;flex-direction:column;gap:2px;padding:18px 12px;border-right:1px solid var(--line);
      border-bottom:0;background:#101216;overflow-y:auto;z-index:40}
    nav::before{content:"CircuitPilot AI";display:block;font-weight:800;font-size:15px;color:var(--text);padding:6px 12px 16px}
    nav button{border:0!important;border-radius:10px;padding:10px 12px;color:var(--text-2);width:100%;text-align:left}
    nav button:hover{background:#181b21;color:var(--text)}
    nav button.on{background:var(--accent-soft);color:var(--text)}
    nav button.on .ic{color:var(--accent)}
    nav .lbl-s{display:none}
  }
  @media (max-width:979px){
    header{padding:10px 14px!important}
    header .brand p,#badge{display:none}
    header .brand h1{font-size:16px}
    nav{position:fixed;left:0;right:0;bottom:0;z-index:40;justify-content:flex-start;gap:0;padding:6px 4px calc(6px + env(safe-area-inset-bottom));
      border-top:1px solid var(--line);border-bottom:0;background:rgba(16,18,22,.92);backdrop-filter:blur(18px);-webkit-backdrop-filter:blur(18px)}
    nav button{flex-direction:column;gap:3px;min-width:68px;flex:1 0 auto;padding:6px 6px;border:0!important;font-size:10.5px;border-radius:10px}
    nav button.on{color:var(--accent)}
    nav .lbl-l{display:none}
    main{padding-bottom:96px!important}
    footer{padding-bottom:90px}
  }`;

  function decorate(b) {
    if (b.dataset.cpd) return;
    const k = b.dataset.p, label = b.textContent.trim();
    b.dataset.cpd = '1'; b.title = label;
    b.innerHTML = svg(k) + '<span class="lbl-l">' + label + '</span><span class="lbl-s">' + (SHORT[k] || label) + '</span>';
  }

  function show(key) {
    document.querySelectorAll('#nav button').forEach(x => x.classList.toggle('on', x.dataset.p === key));
    document.querySelectorAll('.page').forEach(p => p.classList.toggle('on', p.id === 'p-' + key));
    try { history.replaceState(null, '', '#' + key); } catch (_) {}
    window.scrollTo({ top: 0, behavior: 'instant' in window ? 'instant' : 'auto' });
  }

  function addTab(key, label, before) {
    const nav = document.getElementById('nav'), app = document.getElementById('app');
    if (!nav || !app) return null;
    let sec = document.getElementById('p-' + key);
    if (sec) return sec;
    const b = document.createElement('button');
    b.dataset.p = key; b.textContent = label;
    const ref = before ? nav.querySelector('[data-p="' + before + '"]') : null;
    ref ? nav.insertBefore(b, ref) : nav.appendChild(b);
    decorate(b);
    sec = document.createElement('section');
    sec.className = 'page'; sec.id = 'p-' + key;
    app.appendChild(sec);
    return sec;
  }

  function init() {
    const st = document.createElement('style'); st.textContent = css; document.head.appendChild(st);
    const nav = document.getElementById('nav');
    if (!nav) return;
    nav.addEventListener('click', e => { const b = e.target.closest('button[data-p]'); if (b) show(b.dataset.p); });
    nav.querySelectorAll('button').forEach(decorate);
    new MutationObserver(() => nav.querySelectorAll('button').forEach(decorate)).observe(nav, { childList: true });

    const hdr = document.querySelector('header');
    if (hdr && !document.getElementById('cpHdr')) {
      const box = document.createElement('div'); box.className = 'hact'; box.id = 'cpHdr';
      const badge = document.getElementById('badge'); if (badge) box.appendChild(badge);
      box.insertAdjacentHTML('beforeend',
        '<a class="cpb" target="_blank" rel="noopener" href="' + MATLAB_URL + '" title="Opens the MATLAB backend (training + validation scripts) in MATLAB Online">' +
        '<svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><path d="M3 17l6-10 4 6 3-4 5 8"/></svg>Retrain in MATLAB</a>' +
        '<button class="cpb acc" id="cpInstall" hidden>Install app</button>');
      hdr.appendChild(box);
    }
    let deferred = null;
    window.addEventListener('beforeinstallprompt', e => { e.preventDefault(); deferred = e; const b = document.getElementById('cpInstall'); if (b) b.hidden = false; });
    document.addEventListener('click', e => {
      if (e.target.id === 'cpInstall' && deferred) { deferred.prompt(); deferred.userChoice.finally(() => { deferred = null; e.target.hidden = true; }); }
    });
    window.addEventListener('hashchange', () => { const k = location.hash.slice(1); if (document.getElementById('p-' + k)) show(k); });
    const h = (location.hash || '').slice(1);
    if (h) setTimeout(() => { if (document.getElementById('p-' + h)) show(h); }, 400);
  }

  window.CPShell = { addTab, show, matlabUrl: MATLAB_URL, repo: REPO };
  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', init); else init();
})();
