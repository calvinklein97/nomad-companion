import Foundation

/// Liest die Hintergrundfarbe der Nomad-Seite aus und meldet sie an die App.
/// Die App färbt damit den Bereich hinter der Statusleiste und wählt hellen oder
/// dunklen Statusleisten-Text. Wechselt man das Theme im Nomad, zieht die Farbe nach.
enum ThemeSync {
    static let source: String = #"""
    (function () {
      if (window.__nomadThemeSync) return;
      window.__nomadThemeSync = true;
      var lastSent = '';

      function solid(c) {
        var m = c && c.match(/rgba?\(([^)]+)\)/);
        if (!m) return null;
        var p = m[1].split(/[ ,\/]+/).filter(Boolean).map(parseFloat);
        if (p.length < 3) return null;
        var a = p.length > 3 ? p[3] : 1;
        return a > 0.5 ? [p[0], p[1], p[2]] : null;
      }

      function pick() {
        var c = null;
        try {
          var meta = document.querySelector('meta[name="theme-color"]');
          if (meta) {
            var t = document.createElement('div');
            t.style.color = meta.content;
            document.documentElement.appendChild(t);
            c = solid(getComputedStyle(t).color);
            t.remove();
          }
        } catch (e) {}
        if (!c && document.body) c = solid(getComputedStyle(document.body).backgroundColor);
        if (!c) c = solid(getComputedStyle(document.documentElement).backgroundColor);
        return c;
      }

      function send() {
        var c = pick();
        if (!c) return;
        var s = c.map(Math.round).join(',');
        if (s === lastSent) return;
        lastSent = s;
        try { window.webkit.messageHandlers.nomadTheme.postMessage({ rgb: c }); } catch (e) {}
      }

      document.addEventListener('DOMContentLoaded', send);
      window.addEventListener('load', send);
      document.addEventListener('visibilitychange', send);
      try {
        var mo = new MutationObserver(send);
        var start = function () {
          mo.observe(document.documentElement, { attributes: true, attributeFilter: ['class', 'style', 'data-theme'] });
          if (document.body) mo.observe(document.body, { attributes: true, attributeFilter: ['class', 'style', 'data-theme'] });
        };
        if (document.body) start(); else document.addEventListener('DOMContentLoaded', start);
      } catch (e) {}
      setInterval(send, 1500);   // fängt Theme-Wechsel per Stylesheet ab
      send();
    })();
    """#
}
