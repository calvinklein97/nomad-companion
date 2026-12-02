import CoreLocation
import UIKit

/// Liefert den Standort per CoreLocation und gibt ihn als JSON an die Web-Seite weiter.
@MainActor
final class LocationBridge: NSObject, ObservableObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()

    @Published private(set) var status: CLAuthorizationStatus = .notDetermined
    @Published private(set) var lastFix: CLLocation?
    @Published private(set) var fixCount = 0
    @Published private(set) var tracking = false

    /// JSON-Objekt für `window.__nomadGeoFix(...)`
    var onFix: ((String) -> Void)?
    /// (code, message) für `window.__nomadGeoErr(...)`; code nach W3C: 1 verweigert, 2 nicht verfügbar
    var onError: ((Int, String) -> Void)?

    private var wanted = false

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBestForNavigation
        manager.distanceFilter = kCLDistanceFilterNone
        manager.activityType = .automotiveNavigation
        manager.pausesLocationUpdatesAutomatically = false
        status = manager.authorizationStatus
    }

    var statusText: String {
        switch status {
        case .notDetermined: return "noch nicht gefragt"
        case .restricted: return "eingeschränkt"
        case .denied: return "verweigert (Einstellungen › Datenschutz › Ortungsdienste)"
        case .authorizedWhenInUse: return "beim Verwenden der App"
        case .authorizedAlways: return "immer"
        @unknown default: return "unbekannt"
        }
    }

    func start() {
        wanted = true
        evaluate()
    }

    func stop() {
        wanted = false
        manager.stopUpdatingLocation()
        tracking = false
        UIApplication.shared.isIdleTimerDisabled = false
    }

    private func evaluate() {
        guard wanted else { return }
        switch status {
        case .notDetermined:
            manager.requestWhenInUseAuthorization()
        case .denied, .restricted:
            wanted = false
            onError?(1, "Standort-Zugriff verweigert")
        case .authorizedWhenInUse, .authorizedAlways:
            if !tracking {
                manager.startUpdatingLocation()
                tracking = true
                UIApplication.shared.isIdleTimerDisabled = true
            }
        @unknown default:
            break
        }
    }

    private func handle(_ loc: CLLocation) {
        lastFix = loc
        fixCount += 1
        onFix?(Self.json(for: loc))
    }

    private static func json(for loc: CLLocation) -> String {
        func num(_ v: Double?) -> Any { v.map { $0 as Any } ?? NSNull() }
        let dict: [String: Any] = [
            "lat": loc.coordinate.latitude,
            "lon": loc.coordinate.longitude,
            "acc": loc.horizontalAccuracy,
            "alt": num(loc.verticalAccuracy >= 0 ? loc.altitude : nil),
            "altAcc": num(loc.verticalAccuracy >= 0 ? loc.verticalAccuracy : nil),
            "hdg": num(loc.course >= 0 ? loc.course : nil),
            "spd": num(loc.speed >= 0 ? loc.speed : nil),
            "ts": loc.timestamp.timeIntervalSince1970 * 1000.0
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: dict),
              let s = String(data: data, encoding: .utf8) else { return "{}" }
        return s
    }

    // MARK: CLLocationManagerDelegate (nonisolated, springt auf den Main Actor)

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let loc = locations.last else { return }
        Task { @MainActor in self.handle(loc) }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let s = manager.authorizationStatus
        Task { @MainActor in
            self.status = s
            self.evaluate()
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        let msg = error.localizedDescription
        let denied = (error as? CLError)?.code == .denied
        Task { @MainActor in
            self.onError?(denied ? 1 : 2, msg)
        }
    }
}
