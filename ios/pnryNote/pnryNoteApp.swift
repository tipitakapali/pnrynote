import GoogleSignIn
import SwiftUI

@main
struct pnryNoteApp: App {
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
