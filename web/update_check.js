// A page that has been open a while can be older than the deployed build: Pages serves index.html
// with max-age=600. This asks version.json (cache: no-store) which commit is live, compares it with
// the commit the page was built from, and offers a reload when they differ.
(function () {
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
        var mine = (window.__COMMIT || '').slice(0, 7);
        var theirs = (j.commit || '').slice(0, 7);
        if (mine && theirs && mine !== theirs) show(theirs);
      })
      .catch(function () {});
  }
  setTimeout(check, 4000);
  setInterval(check, 60000);
})();
