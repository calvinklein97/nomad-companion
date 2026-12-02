import Foundation

/// JavaScript, das bei jedem Seitenaufruf vor allem anderen Skript der Seite läuft.
///
/// Safari gibt den Standort nur an "sichere" Seiten (https) weiter. Die Nomad-Seiten
/// kommen über http. Dieses Skript ersetzt deshalb `navigator.geolocation` durch eine
/// Brücke zu CoreLocation (siehe `LocationBridge`). Die Seite selbst merkt davon nichts.
///
/// Die Karten-Seite fragt zusätzlich `window.isSecureContext` ab, bevor sie den Standort
/// benutzt. Das überschreiben wir, aber nur auf den Karten-Seiten (/maps*), damit andere
/// Seiten (z. B. Archiv mit Service Worker) ihr bisheriges Verhalten behalten.
enum GeoShim {
    static let source: String = #"""
    (function () {
      if (window.__nomadGeoShim) return;
      window.__nomadGeoShim = true;

      var info = {
        secureBefore: window.isSecureContext,
        secureHow: 'unverändert',
        geoHow: 'unverändert',
        fixes: 0,
        errors: 0,
        lastError: null
      };

      function post(m) {
        try { window.webkit.messageHandlers.nomadGeo.postMessage(m); } catch (e) {}
      }

      // 1) isSecureContext: nur auf /maps* auf true setzen
      var origSecure = window.isSecureContext === true;
      if (!origSecure) {
        var getter = function () { return /^\/maps/.test(location.pathname); };
        var targets = [[window, 'window'], [Window.prototype, 'Window.prototype']];
        for (var i = 0; i < targets.length; i++) {
          try {
            Object.defineProperty(targets[i][0], 'isSecureContext', { get: getter, configurable: true });
            if (getter() === window.isSecureContext) { info.secureHow = targets[i][1]; break; }
          } catch (e) {
            info.secureHow = 'Fehler bei ' + targets[i][1] + ': ' + e;
          }
        }
      }

      // 2) navigator.geolocation durch die Brücke ersetzen
      var watchers = {}, nextId = 1, once = [], last = null;

      function pos(p) {
        return {
          coords: {
            latitude: p.lat, longitude: p.lon, accuracy: p.acc,
            altitude: p.alt, altitudeAccuracy: p.altAcc,
            heading: p.hdg, speed: p.spd
          },
          timestamp: p.ts
        };
      }
      function perr(code, msg) {
        return { code: code, message: msg, PERMISSION_DENIED: 1, POSITION_UNAVAILABLE: 2, TIMEOUT: 3 };
      }
      function anyActive() { return Object.keys(watchers).length > 0 || once.length > 0; }

      window.__nomadGeoFix = function (p) {
        last = p;
        info.fixes++;
        var r = pos(p);
        Object.keys(watchers).forEach(function (id) { try { watchers[id].ok(r); } catch (e) {} });
        var o = once; once = [];
        o.forEach(function (c) { try { c.ok(r); } catch (e) {} });
        if (!anyActive()) post({ cmd: 'stop' });
      };

      window.__nomadGeoErr = function (code, msg) {
        info.errors++;
        info.lastError = code + ': ' + msg;
        var e = perr(code, msg);
        Object.keys(watchers).forEach(function (id) {
          try { if (watchers[id].err) watchers[id].err(e); } catch (x) {}
        });
        var o = once; once = [];
        o.forEach(function (c) { try { if (c.err) c.err(e); } catch (x) {} });
      };

      var geo = {
        getCurrentPosition: function (ok, err) {
          if (typeof ok !== 'function') throw new TypeError('success callback required');
          if (last && Date.now() - last.ts < 5000) {
            setTimeout(function () { ok(pos(last)); }, 0);
            return;
          }
          once.push({ ok: ok, err: err });
          post({ cmd: 'start' });
        },
        watchPosition: function (ok, err) {
          if (typeof ok !== 'function') throw new TypeError('success callback required');
          var id = nextId++;
          watchers[id] = { ok: ok, err: err };
          post({ cmd: 'start' });
          if (last && Date.now() - last.ts < 10000) {
            setTimeout(function () { if (watchers[id]) ok(pos(last)); }, 0);
          }
          return id;
        },
        clearWatch: function (id) {
          delete watchers[id];
          if (!anyActive()) post({ cmd: 'stop' });
        }
      };

      var def = function (target, label) {
        Object.defineProperty(target, 'geolocation', { get: function () { return geo; }, configurable: true });
        info.geoHow = label;
      };
      try { def(navigator, 'navigator'); }
      catch (e) {
        try { def(Navigator.prototype, 'Navigator.prototype'); }
        catch (e2) { info.geoHow = 'Fehler: ' + e2; }
      }

      window.__nomadGeoDebug = function () {
        var d = {};
        for (var k in info) d[k] = info[k];
        d.secureNow = window.isSecureContext;
        d.path = location.pathname;
        d.watchers = Object.keys(watchers).length;
        d.geoIsShim = (navigator.geolocation === geo);
        return d;
      };
    })();
    """#
}
