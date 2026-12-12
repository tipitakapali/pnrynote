import GoogleSignIn
import Observation
import SwiftUI
import UIKit

enum AppQuickAction: String {
    case newPost = "com.pnrynote.app.newpost"
    case search = "com.pnrynote.app.search"
}

@MainActor
@Observable
final class QuickActionRouter {
    static let shared = QuickActionRouter()
    var pendingAction: AppQuickAction?

    @discardableResult
    func handle(_ shortcutItem: UIApplicationShortcutItem) -> Bool {
        guard let action = AppQuickAction(rawValue: shortcutItem.type) else { return false }
        pendingAction = action
        return true
    }
}

final class QuickActionAppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        configurationForConnecting connectingSceneSession: UISceneSession,
        options: UIScene.ConnectionOptions
    ) -> UISceneConfiguration {
        if let shortcutItem = options.shortcutItem {
            Task { @MainActor in
                QuickActionRouter.shared.handle(shortcutItem)
            }
        }
        let config = UISceneConfiguration(name: nil, sessionRole: connectingSceneSession.role)
        config.delegateClass = QuickActionSceneDelegate.self
        return config
    }
}

final class QuickActionSceneDelegate: NSObject, UIWindowSceneDelegate {
    func scene(
        _ scene: UIScene,
        willConnectTo session: UISceneSession,
        options connectionOptions: UIScene.ConnectionOptions
    ) {
        if let shortcutItem = connectionOptions.shortcutItem {
            Task { @MainActor in
                QuickActionRouter.shared.handle(shortcutItem)
            }
        }
    }

    func windowScene(
        _ windowScene: UIWindowScene,
        performActionFor shortcutItem: UIApplicationShortcutItem,
        completionHandler: @escaping (Bool) -> Void
    ) {
        let handled = QuickActionRouter.shared.handle(shortcutItem)
        completionHandler(handled)
    }
}

@main
struct pnryNoteApp: App {
    @UIApplicationDelegateAdaptor(QuickActionAppDelegate.self) private var appDelegate
    @AppStorage("appTheme") private var appTheme = "system"
    @State private var authManager: AuthManager

    init() {
        FirebaseBootstrap.configureIfPossible()
        _authManager = State(initialValue: AuthManager())
    }

    private var preferredScheme: ColorScheme? {
        switch appTheme {
        case "light": return .light
        case "dark": return .dark
        default: return nil
        }
    }

    var body: some Scene {
        WindowGroup {
            Group {
                if !authManager.isConfigured {
                    SetupRequiredView()
                } else if let user = authManager.user {
                    TimelineView(user: user, authManager: authManager)
                } else {
                    SignInView(authManager: authManager)
                }
            }
            .preferredColorScheme(preferredScheme)
            .onOpenURL { url in
                GIDSignIn.sharedInstance.handle(url)
            }
        }
    }
}
