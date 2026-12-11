import LinkPresentation
import SwiftUI
import UIKit
import UniformTypeIdentifiers

private struct LinkPreviewData {
    let title: String?
    let image: UIImage?
}

@MainActor
private final class LinkPreviewCache {
    static let shared = LinkPreviewCache()
    private var cache: [URL: LinkPreviewData] = [:]

    func preview(for url: URL) async -> LinkPreviewData? {
        if let existing = cache[url] {
            return existing
        }
        let provider = LPMetadataProvider()
        guard let metadata = try? await provider.startFetchingMetadata(for: url) else {
            return nil
        }

        let imageProvider = metadata.imageProvider ?? metadata.iconProvider
        let image = await loadImage(from: imageProvider)
        let data = LinkPreviewData(title: metadata.title, image: image)
        cache[url] = data
        return data
    }

    private func loadImage(from provider: NSItemProvider?) async -> UIImage? {
        guard let provider else { return nil }
        if provider.canLoadObject(ofClass: UIImage.self) {
            return await withCheckedContinuation { continuation in
                provider.loadObject(ofClass: UIImage.self) { object, _ in
                    continuation.resume(returning: object as? UIImage)
                }
            }
        }
        if provider.hasItemConformingToTypeIdentifier(UTType.image.identifier) {
            return await withCheckedContinuation { continuation in
                provider.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { data, _ in
                    continuation.resume(returning: data.flatMap(UIImage.init(data:)))
                }
            }
        }
        return nil
    }
}

struct LinkPreviewCardView: View {
    let url: URL
    let fallbackTitle: String?

    @State private var preview: LinkPreviewData?

    var body: some View {
        Link(destination: url) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(preview?.title ?? fallbackTitle ?? url.host() ?? url.absoluteString)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)

                    HStack(spacing: 4) {
                        Image(systemName: "link")
                            .font(.caption2)
                        Text(url.host() ?? url.absoluteString)
                            .font(.caption)
                            .lineLimit(1)
                    }
                    .foregroundStyle(.secondary)
                }

                Spacer(minLength: 0)

                Color.secondary.opacity(0.12)
                    .frame(width: 68, height: 68)
                    .overlay {
                        if let image = preview?.image {
                            Image(uiImage: image)
                                .resizable()
                                .scaledToFill()
                        } else {
                            Image(systemName: "globe")
                                .foregroundStyle(.secondary)
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .contentShape(RoundedRectangle(cornerRadius: 8))
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(Color.primary.opacity(0.08), lineWidth: 0.5)
            )
            .clipped()
        }
        .buttonStyle(.plain)
        .task(id: url) {
            preview = await LinkPreviewCache.shared.preview(for: url)
        }
    }
}
