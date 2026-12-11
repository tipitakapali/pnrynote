import PhotosUI
import SwiftUI
import UIKit

struct ComposerSheetView: View {
    @Bindable var viewModel: TimelineViewModel
    let uid: String

    @Environment(\.dismiss) private var dismiss
    @FocusState private var isFocused: Bool
    @State private var pickerItems: [PhotosPickerItem] = []

    private var canPost: Bool {
        !viewModel.isPosting
            && (!viewModel.composerText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                || !viewModel.selectedImages.isEmpty)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        TextField(
                            "Write a quick note, paste a URL, or add #tags...",
                            text: $viewModel.composerText,
                            axis: .vertical
                        )
                        .lineLimit(5...16)
                        .font(.body)
                        .focused($isFocused)

                        if !viewModel.selectedImages.isEmpty {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    ForEach(Array(viewModel.selectedImages.enumerated()), id: \.offset) { index, image in
                                        ZStack(alignment: .topTrailing) {
                                            Image(uiImage: image)
                                                .resizable()
                                                .scaledToFill()
                                                .frame(width: 88, height: 88)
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
                    }
                    .padding(16)
                }

                Divider()

                HStack(spacing: 16) {
                    PhotosPicker(
                        selection: $pickerItems,
                        maxSelectionCount: max(1, AppConstants.maxImagesPerNote - viewModel.selectedImages.count),
                        matching: .images
                    ) {
                        Label("Photos", systemImage: "photo")
                            .font(.subheadline.weight(.medium))
                    }
                    .disabled(viewModel.selectedImages.count >= AppConstants.maxImagesPerNote)

                    Button {
                        pasteFromClipboard()
                    } label: {
                        Label("Paste", systemImage: "doc.on.clipboard")
                            .font(.subheadline.weight(.medium))
                    }

                    Spacer()
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(.bar)
            }
            .navigationTitle("New Note")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        Task {
                            await viewModel.postNote(uid: uid)
                            if viewModel.errorMessage == nil {
                                dismiss()
                            }
                        }
                    } label: {
                        if viewModel.isPosting {
                            ProgressView()
                                .controlSize(.small)
                        } else {
                            Text("Post").bold()
                        }
                    }
                    .disabled(!canPost)
                }
            }
            .onAppear {
                isFocused = true
            }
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
