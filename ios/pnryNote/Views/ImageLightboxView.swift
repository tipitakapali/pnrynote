import SwiftUI

struct NoteImageView: View {
    let source: String
    let contentMode: ContentMode

    var body: some View {
        if source.hasPrefix("data:") {
            if let uiImage = ImageCompressor.decodeImage(from: source) {
                Image(uiImage: uiImage)
                    .resizable()
                    .aspectRatio(contentMode: contentMode)
            } else {
                Color.secondary.opacity(0.15)
                    .overlay(Image(systemName: "photo").foregroundStyle(.secondary))
            }
        } else {
            AsyncImage(url: URL(string: source)) { phase in
                switch phase {
                case .success(let image):
                    image
                        .resizable()
                        .aspectRatio(contentMode: contentMode)
                case .failure:
                    Color.secondary.opacity(0.15)
                        .overlay(Image(systemName: "photo").foregroundStyle(.secondary))
                default:
                    Color.secondary.opacity(0.1)
                        .overlay(ProgressView())
                }
            }
        }
    }
}

struct ImageLightboxView: View {
    let source: String
    let onDismiss: () -> Void

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.black.ignoresSafeArea()

            NoteImageView(source: source, contentMode: .fit)
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            Button(action: onDismiss) {
                Image(systemName: "xmark.circle.fill")
                    .font(.title)
                    .foregroundStyle(.white, .black.opacity(0.6))
            }
            .padding(20)
        }
    }
}
