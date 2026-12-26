import UIKit

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {}

final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?
    private let server = Server()
    private let screen = ScreenServer()

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        guard let scene = scene as? UIWindowScene else { return }
        let window = UIWindow(windowScene: scene)
        window.rootViewController = CanvasController(server: server, screen: screen)
        window.makeKeyAndVisible()
        self.window = window
    }

    func sceneWillEnterForeground(_ scene: UIScene) {
        UIApplication.shared.isIdleTimerDisabled = true
        server.start()
        screen.queue.async { [screen] in screen.start() }
    }

    func sceneDidEnterBackground(_ scene: UIScene) {
        server.stop()
        screen.queue.sync { screen.stop() }     // prima che iPadOS sospenda l'app
    }
}
