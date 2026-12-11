import SwiftUI

struct SetupRequiredView: View {
    var body: some View {
        NavigationStack {
            VStack(spacing: 18) {
                Image(systemName: "wrench.and.screwdriver.fill")
                    .font(.system(size: 48))
                    .foregroundStyle(.tint)

                Text("Firebase Setup Required")
                    .font(.title2.bold())

                Text("Replace ios/pnryNote/GoogleService-Info.plist with the file downloaded from your Firebase Console, and update REVERSED_CLIENT_ID in Info.plist.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)

                VStack(alignment: .leading, spacing: 8) {
                    Label("Bundle ID: com.pnrynote.app", systemImage: "app.badge")
                    Label("Enable Google Sign-In in Firebase Auth", systemImage: "person.badge.key")
                    Label("Create Cloud Firestore database (free Spark plan)", systemImage: "externaldrive.connected.to.line.below")
                }
                .font(.footnote)
                .padding()
                .background(.secondary.opacity(0.1), in: RoundedRectangle(cornerRadius: 12))
            }
            .padding()
            .navigationTitle("pnryNote")
        }
    }
}
