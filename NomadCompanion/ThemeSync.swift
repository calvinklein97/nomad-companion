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

      // die Akzentfarbe des aktiven Themes (hell und dunkel haben je eine eigene)
      function accent() {
        try {
          var t = document.createElement('div');
          t.style.cssText = 'position:absolute;width:0;height:0;background:var(--primary)';
          (document.body || document.documentElement).appendChild(t);
          var c = solid(getComputedStyle(t).backgroundColor);
          t.remove();
          return c;
        } catch (e) { return null; }
      }

      // Farbe direkt unter der Statusleiste: das oberste Element am oberen Seitenrand, das
      // eine eigene Farbe hat (bei den meisten Nomad-Seiten die Kopfleiste). Hat es nur einen
      // Verlauf oder ein Bild, nehmen wir die Akzentfarbe des Themes.
      function pickTop() {
        if (!document.elementsFromPoint) return null;
        var xs = [0.5, 0.2, 0.8];
        for (var i = 0; i < xs.length; i++) {
          var els = document.elementsFromPoint(Math.max(1, window.innerWidth * xs[i]), 2);
          for (var j = 0; j < els.length; j++) {
            var cs = getComputedStyle(els[j]);
            var c = solid(cs.backgroundColor);
            if (c) return c;
            if (cs.backgroundImage && cs.backgroundImage !== 'none') return accent();
          }
        }
        return null;
      }

      function pick() {
        var c = pickTop();
        if (c) return c;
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
      window.addEventListener('scroll', send, { passive: true });
      window.addEventListener('resize', send);
      setInterval(send, 800);    // fängt Theme-Wechsel per Stylesheet ab
      send();
    })();
    """#
}
