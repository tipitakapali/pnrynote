import PhotosUI
import SwiftUI
import UIKit

struct ComposerCardView: View {
    @Bindable var viewModel: TimelineViewModel
    let uid: String

    @State private var pickerItems: [PhotosPickerItem] = []

    private var canPost: Bool {
        !viewModel.isPosting
            && (!viewModel.composerText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                || !viewModel.selectedImages.isEmpty)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            TextField(
                "Write a quick note, paste a URL, or add #tags...",
                text: $viewModel.composerText,
                axis: .vertical
            )
            .lineLimit(3...8)
            .font(.body)

            if !viewModel.selectedImages.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(Array(viewModel.selectedImages.enumerated()), id: \.offset) { index, image in
                            ZStack(alignment: .topTrailing) {
                                Image(uiImage: image)
                                    .resizable()
                                    .scaledToFill()
                                    .frame(width: 80, height: 80)
                                    .clipShape(RoundedRectangle(cornerRadius: 10))

                                Button {
                                    viewModel.selectedImages.remove(at: index)
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .foregroundStyle(.white, .black.opacity(0.75))
                                }
                                .padding(4)
                            }
                        }
                    }
                }
            }

            HStack {
                PhotosPicker(
                    selection: $pickerItems,
                    maxSelectionCount: max(1, AppConstants.maxImagesPerNote - viewModel.selectedImages.count),
                    matching: .images
                ) {
                    Image(systemName: "photo")
                        .font(.body)
                }
                .disabled(viewModel.selectedImages.count >= AppConstants.maxImagesPerNote)

                Button {
                    pasteFromClipboard()
                } label: {
                    Image(systemName: "doc.on.clipboard")
                        .font(.body)
                }

                Spacer()

                Button {
                    Task { await viewModel.postNote(uid: uid) }
                } label: {
                    if viewModel.isPosting {
                        ProgressView()
                            .controlSize(.small)
                            .padding(.horizontal, 12)
                    } else {
                        Text("Post")
                            .fontWeight(.semibold)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 6)
                    }
                }
                .buttonStyle(.borderedProminent)
                .clipShape(Capsule())
                .disabled(!canPost)
            }
        }
        .padding(16)
        .onChange(of: pickerItems) { _, newItems in
            Task {
                for item in newItems {
                    if viewModel.selectedImages.count >= AppConstants.maxImagesPerNote { break }
                    if let data = try? await item.loadTransferable(type: Data.self),
                       let image = UIImage(data: data)
                    {
                        viewModel.selectedImages.append(image)
                    }
                }
                pickerItems = []
            }
        }
    }

    private func pasteFromClipboard() {
        let pasteboard = UIPasteboard.general
        if let image = pasteboard.image, viewModel.selectedImages.count < AppConstants.maxImagesPerNote {
            viewModel.selectedImages.append(image)
        }
        if let text = pasteboard.string, !text.isEmpty {
            if viewModel.composerText.isEmpty {
                viewModel.composerText = text
            } else {
                viewModel.composerText += "\n" + text
            }
        }
    }
}
