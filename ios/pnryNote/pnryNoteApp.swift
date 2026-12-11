import GoogleSignIn
import SwiftUI

@main
struct pnryNoteApp: App {
    @State private var authManager: AuthManager

    init() {
        FirebaseBootstrap.configureIfPossible()
        _authManager = State(initialValue: AuthManager())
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
            .onOpenURL { url in
                GIDSignIn.sharedInstance.handle(url)
            }
        }
    }
}
