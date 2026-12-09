import SwiftUI
import WebKit

struct WebViewContainer: UIViewRepresentable {
    let webView: WKWebView

    func makeUIView(context: Context) -> WKWebView { webView }
    func updateUIView(_ uiView: WKWebView, context: Context) {}
}

struct ContentView: View {
    @ObservedObject var browser: BrowserController
    @AppStorage("baseURL") private var baseURL = "http://192.168.4.1"
    @State private var showSettings = false
    @State private var showDebug = false

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            // oben die Farbe der Kopfleiste (Statusleiste), unten die des Seitenhintergrunds
            // (Home-Balken). Die Seite selbst endet weiter über dem Home-Balken.
            VStack(spacing: 0) {
                browser.topColor.frame(maxHeight: .infinity)
                browser.bottomColor.frame(maxHeight: .infinity)
            }
            .ignoresSafeArea()

            // unten unter den Home-Balken (.container) und nicht der Tastatur ausweichen
            // (.keyboard): sonst staucht SwiftUI das Webfenster auf den Platz über der Tastatur
            // und darunter liegt nur die Hintergrundfläche. So legt sich die Tastatur wie in
            // Safari über die Seite, WebKit schiebt das Eingabefeld selbst hoch.
            WebViewContainer(webView: browser.webView)
                .ignoresSafeArea(.all, edges: .bottom)

            if let error = browser.loadError {
                ErrorOverlay(message: error, address: baseURL,
                             retry: { browser.reload() },
                             settings: { showSettings = true })
            }

            menuButton
        }
        .onAppear { browser.load(baseURL) }
        .sheet(isPresented: $showSettings) {
            SettingsView(baseURL: $baseURL) { browser.load(baseURL) }
        }
        .sheet(isPresented: $showDebug) {
            DebugView(browser: browser, location: browser.location)
        }
    }

    private var menuButton: some View {
        Menu {
            Button { browser.reload() } label: { Label("Neu laden", systemImage: "arrow.clockwise") }
            Button { browser.goHome() } label: { Label("Startseite", systemImage: "house") }
            Button { showSettings = true } label: { Label("Adresse ändern", systemImage: "gearshape") }
            Button { showDebug = true } label: { Label("Standort-Debug", systemImage: "location.viewfinder") }
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 30, height: 30)
                .background(Circle().fill(Color.black.opacity(0.55)))
        }
        .padding(.leading, 8)
        .padding(.bottom, 8)
        .opacity(0.7)
    }
}

struct ErrorOverlay: View {
    let message: String
    let address: String
    let retry: () -> Void
    let settings: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "wifi.exclamationmark")
                .font(.system(size: 40))
            Text("Nomad nicht erreichbar")
                .font(.headline)
            Text(address)
                .font(.subheadline.monospaced())
            Text(message)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Text("Verbinde dich mit dem WLAN des Nomad und versuche es erneut.")
                .font(.footnote)
                .multilineTextAlignment(.center)
            HStack {
                Button("Erneut versuchen", action: retry)
                    .buttonStyle(.borderedProminent)
                Button("Adresse ändern", action: settings)
                    .buttonStyle(.bordered)
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(.systemBackground))
    }
}

struct SettingsView: View {
    @Binding var baseURL: String
    let onSave: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var draft = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("Adresse des Nomad") {
                    TextField("http://192.168.4.1", text: $draft)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                }
                Section("Vorschläge") {
                    Button("Nomad-Hotspot (192.168.4.1)") { draft = "http://192.168.4.1" }
                    Button("nomad.local") { draft = "http://nomad.local" }
                }
                Section {
                    Text("Für den Simulator im Heimnetz: die IP deines Macs, z. B. http://192.168.178.20:8080")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Adresse")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Speichern") {
                        baseURL = draft
                        onSave()
                        dismiss()
                    }
                }
            }
            .onAppear { draft = baseURL }
        }
    }
}

struct DebugView: View {
    @ObservedObject var browser: BrowserController
    @ObservedObject var location: LocationBridge
    @Environment(\.dismiss) private var dismiss
    @State private var shimText = "…"

    var body: some View {
        NavigationStack {
            Form {
                Section("Seite") {
                    Text(browser.currentURL.isEmpty ? "–" : browser.currentURL)
                        .font(.footnote.monospaced())
                }
                Section("Standort (App)") {
                    LabeledContent("Berechtigung", value: location.statusText)
                    LabeledContent("Läuft", value: location.tracking ? "ja" : "nein")
                    LabeledContent("Positionen empfangen", value: "\(location.fixCount)")
                    if let fix = location.lastFix {
                        LabeledContent("Letzte Position",
                                       value: String(format: "%.5f, %.5f", fix.coordinate.latitude, fix.coordinate.longitude))
                        LabeledContent("Genauigkeit", value: String(format: "%.0f m", fix.horizontalAccuracy))
                    }
                }
                Section("Brücke in der Seite") {
                    Text(shimText)
                        .font(.footnote.monospaced())
                        .textSelection(.enabled)
                    Button("Neu abfragen") { Task { shimText = await browser.shimDebug() } }
                }
                Section {
                    Text("Wichtig: 'secureNow' ist nur auf den Karten-Seiten (/maps) true. Öffne zuerst die Karte, dann diese Ansicht.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Standort-Debug")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fertig") { dismiss() }
                }
            }
            .task { shimText = await browser.shimDebug() }
        }
    }
}
