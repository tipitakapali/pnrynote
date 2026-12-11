import FirebaseAuth
import FirebaseCore
import FirebaseFirestore
import Foundation

enum FirebaseBootstrap {
    private(set) static var isConfigured = false

    static var hasValidPlist: Bool {
        guard let path = Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist"),
              let dict = NSDictionary(contentsOfFile: path) as? [String: Any],
              let apiKey = dict["API_KEY"] as? String,
              let appID = dict["GOOGLE_APP_ID"] as? String
        else {
            return false
        }
        return !apiKey.isEmpty
            && !appID.isEmpty
            && !apiKey.contains("REPLACE_WITH")
            && !appID.contains("REPLACE_WITH")
    }

    static func configureIfPossible() {
        guard !isConfigured else { return }
        guard hasValidPlist else {
            isConfigured = false
            return
        }

        if FirebaseApp.app() == nil {
            FirebaseApp.configure()
        }

        let settings = Firestore.firestore().settings
        settings.cacheSettings = PersistentCacheSettings()
        Firestore.firestore().settings = settings

        if let prefix = Bundle.main.object(forInfoDictionaryKey: "AppIdentifierPrefix") as? String,
           !prefix.isEmpty,
           !prefix.contains("$(")
        {
            let accessGroup = "\(prefix)\(AppConstants.keychainAccessGroupSuffix)"
            try? Auth.auth().useUserAccessGroup(accessGroup)
        }

        isConfigured = true
    }
}
