import Combine
import SwiftUI
import UIKit

/// Eigener Einstieg statt SwiftUI-`App`: So lässt sich die Farbe der Statusleisten-Schrift
/// setzen, ohne das Erscheinungsbild der App (hell/dunkel) zu verändern. Das ist wichtig,
/// weil die Nomad-Seite per `prefers-color-scheme` das Gerät abfragt ("Match device").
@main
final class AppDelegate: UIResponder, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        true
    }
}

final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        guard let windowScene = scene as? UIWindowScene else { return }
        let window = UIWindow(windowScene: windowScene)
        window.rootViewController = RootController()
        window.makeKeyAndVisible()
        self.window = window
    }
}

/// Zeigt die ContentView und richtet die Statusleisten-Schrift nach der Seitenfarbe.
final class RootController: UIHostingController<ContentView> {
    private let browser: BrowserController
    private var cancellable: AnyCancellable?
    private var lightText = true   // helle Schrift auf dunkler Seite

    init() {
        let browser = MainActor.assumeIsolated { BrowserController() }
        self.browser = browser
        super.init(rootView: ContentView(browser: browser))
        cancellable = browser.$topIsDark
            .receive(on: DispatchQueue.main)
            .sink { [weak self] dark in
                self?.lightText = dark
                self?.setNeedsStatusBarAppearanceUpdate()
            }
    }

    @available(*, unavailable)
    required dynamic init?(coder aDecoder: NSCoder) { fatalError("init(coder:) not used") }

    override var preferredStatusBarStyle: UIStatusBarStyle {
        lightText ? .lightContent : .darkContent
    }
}
