# Nomad Companion

Kleine iOS-App für das [Jcorp Nomad](https://github.com/Jstudner/jcorp-nomad). Sie zeigt das Webinterface des Nomad in einer eigenen Hülle (WKWebView) und löst damit ein Problem von Safari: Der Nomad läuft über `http`, und Safari gibt den Standort nur an `https`-Seiten weiter. Die App liefert den Standort stattdessen selbst per CoreLocation an die Karte.

**Stand: Version 0.1, ungetestet.** Gebaut wurde sie ohne Zugriff auf ein iPhone. Ob die Standort-Brücke auf deinem Gerät funktioniert, zeigt die Debug-Ansicht (siehe unten).

## Was sie kann

- Lädt `http://192.168.4.1` (Nomad-Hotspot). Die Adresse lässt sich über das Menü (⋯ unten links) ändern, z. B. auf `nomad.local` oder die IP eines Simulators im Heimnetz.
- Ersetzt `navigator.geolocation` in der Seite durch CoreLocation. Die Karten-Seite bekommt so deine Live-Position und kann navigieren.
- Setzt `window.isSecureContext` auf `true`, aber nur auf den Karten-Seiten (`/maps*`).
- Bildschirm bleibt an, solange die Karte den Standort verfolgt.
- JavaScript-Dialoge (`alert`, `confirm`, `prompt`) funktionieren, z. B. auf der Admin-Seite.
- Fehlerseite mit "Erneut versuchen", wenn der Nomad nicht erreichbar ist.

## Was noch nicht geht

- Standort bei gesperrtem Bildschirm oder im Hintergrund.
- Dateien herunterladen (Download-Links der Seiten).
- Live-Aktivität, eigener Videoplayer, CarPlay.

## Bauen

Der Build läuft auf GitHub Actions (macOS-Runner), `.github/workflows/build.yml`:

1. Repo → **Actions** → **Build IPA** → **Run workflow** (oder jeder Push auf `main`).
2. Ergebnis: eine **unsignierte** `NomadCompanion.ipa`, als Artefakt des Laufs und als Release **latest**.
3. Die IPA mit dem üblichen Sideload-Weg signieren und installieren.

Das Xcode-Projekt wird aus `project.yml` mit [XcodeGen](https://github.com/yonaskolb/XcodeGen) erzeugt und nicht eingecheckt. Lokal: `brew install xcodegen && xcodegen generate`.

## Prüfen, ob der Standort durchkommt

1. App starten, mit dem Nomad-WLAN verbinden, Karte öffnen.
2. Beim ersten Mal die Standort-Abfrage von iOS bestätigen ("Beim Verwenden der App").
3. In der Karte den Standort-Knopf antippen.
4. Menü → **Standort-Debug** zeigt Berechtigung, empfangene Positionen und den Zustand der Brücke in der Seite:
   - `secureNow: true` und `geoIsShim: true` heißt, die Brücke sitzt.
   - `secureNow: false` heißt, WebKit lässt das Überschreiben von `isSecureContext` nicht zu. Dann muss die Seite beim Laden umgeschrieben werden (nächster Schritt).

## Lizenz

Noch offen. Das Nomad-Projekt steht unter GPL-3.0. Solange hier kein Code daraus übernommen wird, ist die App davon unabhängig.
