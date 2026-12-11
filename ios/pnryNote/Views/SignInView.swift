import SwiftUI

struct SignInView: View {
    let authManager: AuthManager

    var body: some View {
        VStack(spacing: 24) {
            Spacer()

            VStack(spacing: 12) {
                Image(systemName: "bookmark.square.fill")
                    .font(.system(size: 64))
                    .foregroundStyle(Color.accentColor)

                Text("pnryNote")
                    .font(.largeTitle.bold())

                Text("Your private timeline for quick notes, saved URLs, and screenshots.")
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 28)
            }

            Button {
                Task { await authManager.signInWithGoogle() }
            } label: {
                HStack(spacing: 10) {
                    if authManager.isLoading {
                        ProgressView()
                            .tint(.white)
                    } else {
                        Image(systemName: "g.circle.fill")
                            .font(.title3)
                    }
                    Text("Sign in with Google")
                        .fontWeight(.semibold)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
            }
            .buttonStyle(.borderedProminent)
            .clipShape(Capsule())
            .disabled(authManager.isLoading)
            .padding(.horizontal, 32)

            if let error = authManager.errorMessage {
                Text(error)
                    .font(.footnote)
                    .foregroundStyle(.red)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)
            }

            Spacer()
        }
    }
}
