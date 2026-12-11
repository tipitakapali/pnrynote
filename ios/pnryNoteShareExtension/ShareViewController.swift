import FirebaseAuth
import LinkPresentation
import SwiftUI
import UIKit
import UniformTypeIdentifiers

@objc(ShareViewController)
final class ShareViewController: UIViewController {
    override func viewDidLoad() {
        super.viewDidLoad()
        FirebaseBootstrap.configureIfPossible()

        let rootView = ShareExtensionView(
            extensionContext: extensionContext,
            onDismiss: { [weak self] in
                self?.extensionContext?.completeRequest(returningItems: nil)
            },
            onCancel: { [weak self] in
                self?.extensionContext?.cancelRequest(
                    withError: NSError(domain: "com.pnrynote.share", code: 0)
                )
            }
        )

        let hosting = UIHostingController(rootView: rootView)
        addChild(hosting)
        hosting.view.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(hosting.view)
        NSLayoutConstraint.activate([
            hosting.view.topAnchor.constraint(equalTo: view.topAnchor),
            hosting.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            hosting.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            hosting.view.trailingAnchor.constraint(equalTo: view.trailingAnchor)
        ])
        hosting.didMove(toParent: self)
    }
}

private struct ShareExtensionView: View {
    let extensionContext: NSExtensionContext?
    let onDismiss: () -> Void
    let onCancel: () -> Void

    @State private var noteText = ""
    @State private var linkTitle: String?
    @State private var images: [UIImage] = []
    @State private var isLoadingItems = true
    @State private var isSaving = false
    @State private var errorMessage: String?

    private let repository = NotesRepository()

    private var currentUID: String? {
        guard FirebaseBootstrap.isConfigured else { return nil }
        return Auth.auth().currentUser?.uid
    }

    var body: some View {
        NavigationStack {
            Group {
                if !FirebaseBootstrap.isConfigured {
                    ContentUnavailableView(
                        "Firebase Not Configured",
                        systemImage: "wrench.and.screwdriver",
                        description: Text("Add GoogleService-Info.plist to pnryNote first.")
                    )
                } else if currentUID == nil {
                    ContentUnavailableView(
                        "Sign In Required",
                        systemImage: "person.crop.circle.badge.exclamationmark",
                        description: Text("Open pnryNote and sign in with Google before saving from Share.")
                    )
                } else if isLoadingItems {
                    ProgressView("Preparing shared content...")
                } else {
                    Form {
                        Section("Note") {
                            TextEditor(text: $noteText)
                                .frame(minHeight: 120)
                        }

                        if let linkTitle, !linkTitle.isEmpty {
                            Section("Page Title") {
                                Text(linkTitle)
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                        }

                        if !images.isEmpty {
                            Section("Images (\(images.count))") {
                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 8) {
                                        ForEach(Array(images.enumerated()), id: \.offset) { _, img in
                                            Image(uiImage: img)
                                                .resizable()
                                                .scaledToFill()
                                                .frame(width: 72, height: 72)
                                                .clipShape(RoundedRectangle(cornerRadius: 8))
                                        }
                                    }
                                }
                            }
                        }

                        if let errorMessage {
                            Section {
                                Text(errorMessage)
                                    .foregroundStyle(.red)
                                    .font(.footnote)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Save to pnryNote")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", action: onCancel)
                }
                if currentUID != nil {
                    ToolbarItem(placement: .confirmationAction) {
                        Button {
                            Task { await saveNote() }
                        } label: {
                            if isSaving {
                                ProgressView()
                            } else {
                                Text("Save").bold()
                            }
                        }
                        .disabled(
                            isSaving
                                || isLoadingItems
                                || (noteText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && images.isEmpty)
                        )
                    }
                }
            }
            .task {
                await loadSharedItems()
            }
        }
    }

    private func loadSharedItems() async {
        defer { isLoadingItems = false }
        guard let items = extensionContext?.inputItems as? [NSExtensionItem] else { return }

        var collectedTexts: [String] = []
        var collectedURLs: [URL] = []
        var collectedImages: [UIImage] = []

        for item in items {
            for provider in item.attachments ?? [] {
                if provider.hasItemConformingToTypeIdentifier(UTType.url.identifier),
                   let url = await loadURL(from: provider)
                {
                    collectedURLs.append(url)
                } else if provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier),
                          let text = await loadText(from: provider)
                {
                    collectedTexts.append(text)
                } else if provider.hasItemConformingToTypeIdentifier(UTType.image.identifier),
                          collectedImages.count < AppConstants.maxImagesPerNote,
                          let image = await loadImage(from: provider)
                {
                    collectedImages.append(image)
                }
            }
        }

        var parts = collectedTexts
        for url in collectedURLs where !parts.contains(where: { $0.contains(url.absoluteString) }) {
            parts.append(url.absoluteString)
        }

        noteText = parts.joined(separator: "\n")
        images = collectedImages

        if let firstURL = collectedURLs.first {
            linkTitle = await fetchTitleWithTimeout(for: firstURL)
        }
    }

    private func saveNote() async {
        guard let uid = currentUID else { return }
        isSaving = true
        errorMessage = nil
        defer { isSaving = false }

        do {
            try await repository.createNote(
                uid: uid,
                text: noteText,
                linkTitle: linkTitle,
                images: images,
                source: .iosShare
            )
            onDismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func loadURL(from provider: NSItemProvider) async -> URL? {
        await withCheckedContinuation { continuation in
            provider.loadItem(forTypeIdentifier: UTType.url.identifier, options: nil) { item, _ in
                if let url = item as? URL {
                    continuation.resume(returning: url)
                } else if let data = item as? Data, let url = URL(dataRepresentation: data, relativeTo: nil) {
                    continuation.resume(returning: url)
                } else {
                    continuation.resume(returning: nil)
                }
            }
        }
    }

    private func loadText(from provider: NSItemProvider) async -> String? {
        await withCheckedContinuation { continuation in
            provider.loadItem(forTypeIdentifier: UTType.plainText.identifier, options: nil) { item, _ in
                continuation.resume(returning: item as? String)
            }
        }
    }

    private func loadImage(from provider: NSItemProvider) async -> UIImage? {
        await withCheckedContinuation { continuation in
            provider.loadItem(forTypeIdentifier: UTType.image.identifier, options: nil) { item, _ in
                if let image = item as? UIImage {
                    continuation.resume(returning: image)
                } else if let url = item as? URL, let data = try? Data(contentsOf: url) {
                    continuation.resume(returning: UIImage(data: data))
                } else if let data = item as? Data {
                    continuation.resume(returning: UIImage(data: data))
                } else {
                    continuation.resume(returning: nil)
                }
            }
        }
    }

    private func fetchTitleWithTimeout(for url: URL) async -> String? {
        await withTaskGroup(of: String?.self) { group in
            group.addTask { @MainActor in
                let provider = LPMetadataProvider()
                let metadata = try? await provider.startFetchingMetadata(for: url)
                return metadata?.title
            }
            group.addTask {
                try? await Task.sleep(for: .seconds(2.5))
                return nil
            }
            let first = await group.next() ?? nil
            group.cancelAll()
            return first
        }
    }
}
