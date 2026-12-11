import FirebaseAuth
import FirebaseCore
import GoogleSignIn
import Observation
import UIKit

@MainActor
@Observable
final class AuthManager {
    var user: User?
    var isLoading = false
    var errorMessage: String?
    let isConfigured: Bool

    private var authStateHandle: AuthStateDidChangeListenerHandle?

    init() {
        self.isConfigured = FirebaseBootstrap.isConfigured
        guard isConfigured else { return }

        self.user = Auth.auth().currentUser
        self.authStateHandle = Auth.auth().addStateDidChangeListener { [weak self] _, user in
            Task { @MainActor in
                self?.user = user
            }
        }
    }

    func signInWithGoogle() async {
        guard isConfigured else { return }
        guard let clientID = FirebaseApp.app()?.options.clientID else {
            errorMessage = "Missing CLIENT_ID in GoogleService-Info.plist."
            return
        }
        guard hasRegisteredGoogleURLScheme() else {
            errorMessage = "Missing REVERSED_CLIENT_ID URL scheme in Info.plist."
            return
        }
        guard let rootViewController = topViewController() else {
            errorMessage = "Could not find active window to present Google Sign-In."
            return
        }

        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            GIDSignIn.sharedInstance.configuration = GIDConfiguration(clientID: clientID)
            let result = try await GIDSignIn.sharedInstance.signIn(withPresenting: rootViewController)
            guard let idToken = result.user.idToken?.tokenString else {
                errorMessage = "Google Sign-In did not return an ID token."
                return
            }
            let credential = GoogleAuthProvider.credential(
                withIDToken: idToken,
                accessToken: result.user.accessToken.tokenString
            )
            let authResult = try await Auth.auth().signIn(with: credential)
            self.user = authResult.user
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func signOut() {
        guard isConfigured else { return }
        GIDSignIn.sharedInstance.signOut()
        try? Auth.auth().signOut()
        user = nil
    }

    private func hasRegisteredGoogleURLScheme() -> Bool {
        guard let urlTypes = Bundle.main.object(forInfoDictionaryKey: "CFBundleURLTypes") as? [[String: Any]] else {
            return false
        }
        let schemes = urlTypes.flatMap { $0["CFBundleURLSchemes"] as? [String] ?? [] }
        return schemes.contains { $0.hasPrefix("com.googleusercontent.apps.") }
    }

    private func topViewController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let keyWindow = scenes.flatMap(\.windows).first(where: \.isKeyWindow)
        var top = keyWindow?.rootViewController
        while let presented = top?.presentedViewController {
            top = presented
        }
        return top
    }
}
