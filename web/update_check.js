// Two jobs, both about the ten-minute max-age Pages puts on index.html.
//
// 1. Boot guard. A stale index.html asks the loader for the previous build's pack name, that pack is
//    gone, and the page dies with "Failed loading file" before anything is drawn - a working build
//    that looks broken. So before the engine starts, ask version.json which commit is live and, when
//    it differs from the commit this page was built from, reload on ?v=<commit>. That URL is a
//    different document, so Pages hands back the current index.html and page and pack always match.
// 2. Banner. A page that was already open when a new build landed is not reloaded under the player;
//    it gets a tap-to-reload bar instead.
(function () {
  var mine = (window.__COMMIT || '').slice(0, 7);

  // Boot guard: synchronous, so it finishes before the loader starts the engine. It compares the
  // page against the commit that is live right now, never against the ?v= in its own address: a
  // pinned link such as ?v=<old commit> used to satisfy that check, so the page stayed on a build
  // whose pack had already been deleted and the loader died on a 404.
  try {
    var xhr = new XMLHttpRequest();
    xhr.open('GET', 'version.json?t=' + Date.now(), false);
    xhr.send(null);
    var live = (JSON.parse(xhr.responseText).commit || '').slice(0, 7);
    if (live && mine && live === mine) {
      sessionStorage.removeItem('raad_guard_tries');
    } else if (live && mine && live !== mine) {
      var tries = Number(sessionStorage.getItem('raad_guard_tries') || '0');
      if (tries < 2) {
        sessionStorage.setItem('raad_guard_tries', String(tries + 1));
        location.replace(location.pathname + '?v=' + live + (location.hash || ''));
        return;
      }
    }
  } catch (e) {}

  var bar = null;
  function show(commit) {
    if (bar) return;
    bar = document.createElement('div');
    bar.textContent = 'New build available - tap to reload';
    bar.style.cssText = 'position:fixed;top:0;left:0;right:0;z-index:99999;background:#1b1207;color:#ffe9b8;font:16px/44px sans-serif;text-align:center;cursor:pointer;border-bottom:2px solid #8a2a22';
    bar.onclick = function () { location.replace(location.pathname + '?v=' + commit); };
    document.body.appendChild(bar);
  }
  function check() {
    fetch('version.json?t=' + Date.now(), { cache: 'no-store' })
      .then(function (r) { return r.json(); })
      .then(function (j) {
        var cur = (window.__COMMIT || '').slice(0, 7);
        var theirs = (j.commit || '').slice(0, 7);
        if (cur && theirs && cur !== theirs) show(theirs);
      })
      .catch(function () {});
  }

  // A transfer can stall without failing: the loader sits at some percentage forever and the player
  // sees a dead page with no explanation. Watch the progress bar, retry once on our own, then say so.
  var stall = null;
  var lastValue = -1;
  var lastMove = Date.now();
  var retried = sessionStorage.getItem('raad_stall_retry') === '1';
  function stallBar(text, withButton) {
    if (stall) { stall.textContent = text; return; }
    stall = document.createElement('div');
    stall.textContent = text;
    stall.style.cssText = 'position:fixed;bottom:0;left:0;right:0;z-index:99999;background:#1b1207;color:#ffe9b8;font:15px/46px sans-serif;text-align:center;border-top:2px solid #8a2a22';
    if (withButton) {
      stall.style.cursor = 'pointer';
      stall.onclick = function () { sessionStorage.removeItem('raad_stall_retry'); location.reload(); };
    }
    document.body.appendChild(stall);
  }
  function watchProgress() {
    if (window.__RAAD) { if (stall) { stall.remove(); stall = null; } return; }
    var p = document.getElementById('status-progress');
    if (p) {
      var v = Number(p.value) || 0;
      if (v !== lastValue) { lastValue = v; lastMove = Date.now(); }
      else if (Date.now() - lastMove > 20000) {
        if (!retried) {
          retried = true;
          sessionStorage.setItem('raad_stall_retry', '1');
          stallBar('التحميل واقف - بجرب تاني\u2026 / Loading stalled - retrying\u2026', false);
          setTimeout(function () { location.reload(); }, 1200);
          return;
        }
        stallBar('التحميل واقف. اضغط لإعادة المحاولة / Loading stalled. Tap to retry', true);
      }
    }
    setTimeout(watchProgress, 1000);
  }
  // Keep the wasm and the pack across visits; see sw.js for why it revalidates instead of
  // serving whatever it cached first.
  if ('serviceWorker' in navigator) {
    navigator.serviceWorker.register('sw.js').catch(function () {});
  }
  setTimeout(watchProgress, 1500);
  setTimeout(check, 4000);
  setInterval(check, 60000);
})();
