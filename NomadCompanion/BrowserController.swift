import SwiftUI
import UIKit
import WebKit

/// Verhindert, dass der WKUserContentController die Klasse dauerhaft festhält.
final class WeakScriptHandler: NSObject, WKScriptMessageHandler {
    weak var target: WKScriptMessageHandler?

    init(_ target: WKScriptMessageHandler) {
        self.target = target
        super.init()
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        target?.userContentController(userContentController, didReceive: message)
    }
}

/// Besitzt die WKWebView, verbindet sie mit dem Standort und kümmert sich um Dialoge und Fehler.
@MainActor
final class BrowserController: NSObject, ObservableObject {
    private static let noZoomSource = #"""
    (function () {
      function fix() {
        var m = document.querySelector('meta[name="viewport"]');
        var v = 'width=device-width, initial-scale=1, maximum-scale=1, user-scalable=no, viewport-fit=cover';
        if (m) { m.setAttribute('content', v); }
        else if (document.head) {
          m = document.createElement('meta'); m.name = 'viewport'; m.content = v; document.head.appendChild(m);
        }
        if (!document.getElementById('nomad-nozoom')) {
          var st = document.createElement('style'); st.id = 'nomad-nozoom';
          st.textContent = 'html,body,a,button,input,select,textarea,label,summary{touch-action:manipulation}';
          (document.head || document.documentElement).appendChild(st);
        }
      }
      fix();
      document.addEventListener('DOMContentLoaded', fix);
    })();
    """#

    let webView: WKWebView
    let location = LocationBridge()

    @Published var loadError: String?
    @Published var isLoading = false
    @Published var currentURL = ""
    /// Farbe der Seite hinter der Statusleiste (aus dem Nomad-Theme) und ob sie dunkel ist
    @Published var topColor = Color(red: 14 / 255, green: 17 / 255, blue: 22 / 255)
    @Published var topIsDark = true
    /// Farbe der Seite hinter dem Home-Balken (meist der Seitenhintergrund, nicht die Kopfleiste)
    @Published var bottomColor = Color(red: 14 / 255, green: 17 / 255, blue: 22 / 255)

    private(set) var homeURL: URL?

    override init() {
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        config.allowsAirPlayForMediaPlayback = true
        config.allowsPictureInPictureMediaPlayback = true

        let userContent = WKUserContentController()
        userContent.addUserScript(
            WKUserScript(source: GeoShim.source, injectionTime: .atDocumentStart, forMainFrameOnly: true)
        )
        userContent.addUserScript(
            WKUserScript(source: ThemeSync.source, injectionTime: .atDocumentStart, forMainFrameOnly: true)
        )
        userContent.addUserScript(
            WKUserScript(source: BrowserController.noZoomSource, injectionTime: .atDocumentEnd, forMainFrameOnly: true)
        )
        userContent.addUserScript(
            WKUserScript(source: SafeArea.source, injectionTime: .atDocumentEnd, forMainFrameOnly: true)
        )
        config.userContentController = userContent

        webView = WKWebView(frame: .zero, configuration: config)
        super.init()

        userContent.add(WeakScriptHandler(self), name: "nomadGeo")
        userContent.add(WeakScriptHandler(self), name: "nomadTheme")

        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.allowsBackForwardNavigationGestures = true
        // Seiten-Zoom aus (Pinch und Doppeltipp); Karten-Gesten laufen über JavaScript und bleiben
        webView.scrollView.pinchGestureRecognizer?.isEnabled = false
        webView.scrollView.minimumZoomScale = 1
        webView.scrollView.maximumZoomScale = 1
        webView.isInspectable = true
        // Ränder regelt die Seite selbst (viewport-fit=cover + SafeArea), sonst doppelt
        webView.scrollView.contentInsetAdjustmentBehavior = .never

        location.onFix = { [weak self] json in
            self?.webView.evaluateJavaScript("window.__nomadGeoFix && window.__nomadGeoFix(\(json));", completionHandler: nil)
        }
        location.onError = { [weak self] code, message in
            let escaped = message
                .replacingOccurrences(of: "\\", with: "\\\\")
                .replacingOccurrences(of: "'", with: "\\'")
                .replacingOccurrences(of: "\n", with: " ")
            self?.webView.evaluateJavaScript("window.__nomadGeoErr && window.__nomadGeoErr(\(code), '\(escaped)');", completionHandler: nil)
        }
    }

    // MARK: Laden

    /// Nimmt eine Adresse wie "192.168.4.1" oder "http://nomad.local" und lädt sie.
    func load(_ address: String) {
        var text = address.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty { text = "http://192.168.4.1" }
        if !text.contains("://") { text = "http://" + text }
        guard let url = URL(string: text) else {
            loadError = "Ungültige Adresse: \(address)"
            return
        }
        homeURL = url
        loadError = nil
        webView.load(URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData))
    }

    func reload() {
        loadError = nil
        if webView.url != nil {
            webView.reload()
        } else if let homeURL {
            webView.load(URLRequest(url: homeURL))
        }
    }

    func goHome() {
        if let homeURL {
            loadError = nil
            webView.load(URLRequest(url: homeURL))
        }
    }

    /// Fragt das Debug-Objekt des Skripts ab (Ergebnis als JSON-Text).
    func shimDebug() async -> String {
        do {
            let result = try await webView.evaluateJavaScript(
                "window.__nomadGeoDebug ? JSON.stringify(window.__nomadGeoDebug(), null, 2) : 'Skript nicht geladen'"
            )
            return (result as? String) ?? "keine Antwort"
        } catch {
            return "Fehler: \(error.localizedDescription)"
        }
    }

    // MARK: Hilfen für Dialoge

    private func topViewController() -> UIViewController? {
        let scene = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive } ?? UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        var top = scene?.windows.first(where: { $0.isKeyWindow })?.rootViewController ?? scene?.windows.first?.rootViewController
        while let presented = top?.presentedViewController {
            top = presented
        }
        return top
    }

    private func present(_ alert: UIAlertController) -> Bool {
        guard let vc = topViewController() else { return false }
        vc.present(alert, animated: true)
        return true
    }
}

// MARK: - Nachrichten der Seite

extension BrowserController: WKScriptMessageHandler {
    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        if message.name == "nomadTheme" {
            if let body = message.body as? [String: Any],
               let rgb = body["rgb"] as? [Double], rgb.count >= 3 {
                let r = rgb[0] / 255, g = rgb[1] / 255, b = rgb[2] / 255
                topColor = Color(red: r, green: g, blue: b)
                topIsDark = (0.299 * r + 0.587 * g + 0.114 * b) < 0.5
                // unten eigene Farbe; ältere Skriptstände ohne "bottom" nehmen die obere
                var bottom = rgb
                if let b = body["bottom"] as? [Double], b.count >= 3 { bottom = b }
                let br = bottom[0] / 255, bg = bottom[1] / 255, bb = bottom[2] / 255
                bottomColor = Color(red: br, green: bg, blue: bb)
                // die Fläche unter der Seite (Streifen am Home-Balken, Nachziehen beim Scrollen)
                webView.underPageBackgroundColor = UIColor(red: br, green: bg, blue: bb, alpha: 1)
            }
            return
        }
        guard message.name == "nomadGeo",
              let body = message.body as? [String: Any],
              let cmd = body["cmd"] as? String else { return }
        switch cmd {
        case "start": location.start()
        case "stop": location.stop()
        default: break
        }
    }
}

// MARK: - Navigation

extension BrowserController: WKNavigationDelegate {
    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        isLoading = true
    }

    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        loadError = nil
        currentURL = webView.url?.absoluteString ?? ""
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        isLoading = false
        currentURL = webView.url?.absoluteString ?? ""
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        report(error)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        report(error)
    }

    private func report(_ error: Error) {
        isLoading = false
        let ns = error as NSError
        if ns.domain == NSURLErrorDomain && ns.code == NSURLErrorCancelled { return }
        loadError = error.localizedDescription
    }
}

// MARK: - JavaScript-Dialoge (alert/confirm/prompt) und neue Fenster

extension BrowserController: WKUIDelegate {
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        // target="_blank" im selben Fenster öffnen
        if navigationAction.targetFrame == nil {
            webView.load(navigationAction.request)
        }
        return nil
    }

    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo) async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "OK", style: .default) { _ in continuation.resume() })
            if !present(alert) { continuation.resume() }
        }
    }

    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo) async -> Bool {
        await withCheckedContinuation { (continuation: CheckedContinuation<Bool, Never>) in
            let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "Abbrechen", style: .cancel) { _ in continuation.resume(returning: false) })
            alert.addAction(UIAlertAction(title: "OK", style: .default) { _ in continuation.resume(returning: true) })
            if !present(alert) { continuation.resume(returning: false) }
        }
    }

    func webView(_ webView: WKWebView, runJavaScriptTextInputPanelWithPrompt prompt: String,
                 defaultText: String?, initiatedByFrame frame: WKFrameInfo) async -> String? {
        await withCheckedContinuation { (continuation: CheckedContinuation<String?, Never>) in
            let alert = UIAlertController(title: nil, message: prompt, preferredStyle: .alert)
            alert.addTextField { $0.text = defaultText }
            alert.addAction(UIAlertAction(title: "Abbrechen", style: .cancel) { _ in continuation.resume(returning: nil) })
            alert.addAction(UIAlertAction(title: "OK", style: .default) { _ in
                continuation.resume(returning: alert.textFields?.first?.text)
            })
            if !present(alert) { continuation.resume(returning: nil) }
        }
    }
}
