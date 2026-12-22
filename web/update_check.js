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
  var asked = /[?&]v=([^&]+)/.exec(location.search);

  // Boot guard: synchronous, so it finishes before the loader starts the engine.
  try {
    if (mine && !(asked && asked[1] === mine)) {
      var xhr = new XMLHttpRequest();
      xhr.open('GET', 'version.json?t=' + Date.now(), false);
      xhr.send(null);
      var live = (JSON.parse(xhr.responseText).commit || '').slice(0, 7);
      if (live && live !== mine) {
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
  setTimeout(check, 4000);
  setInterval(check, 60000);
})();
