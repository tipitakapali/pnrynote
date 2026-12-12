import SwiftUI
import UIKit

struct NoteRowView: View {
    @AppStorage("noteFontSize") private var noteFontSize: Double = 16

    let note: Note
    let onTogglePin: () -> Void
    let onEdit: () -> Void
    let onDelete: () -> Void
    let onSelectTag: (String) -> Void
    let onTapImage: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            headerRow

            if !note.text.isEmpty {
                Text(attributedBody)
                    .font(.system(size: noteFontSize))
                    .textSelection(.enabled)
            }

            if !note.tags.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(note.tags, id: \.self) { tag in
                            Button("#\(tag)") {
                                onSelectTag(tag)
                            }
                            .font(.caption.weight(.medium))
                            .foregroundStyle(Color.accentColor)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Color.accentColor.opacity(0.1), in: Capsule())
                            .buttonStyle(.plain)
                        }
                    }
                }
            }

            if let firstURLString = note.urls.first, let url = URL(string: firstURLString) {
                LinkPreviewCardView(url: url, fallbackTitle: note.linkTitle)
            }

            if !note.imageUrls.isEmpty {
                imageGrid
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private var headerRow: some View {
        HStack(spacing: 8) {
            if note.isPinned {
                Label("Pinned", systemImage: "pin.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.accentColor)
            }

            Text(note.createdAt, style: .relative)
                .font(.caption)
                .foregroundStyle(.secondary)

            if note.source != .ios {
                Text(note.source == .iosShare ? "Share" : "Web")
                    .font(.caption2.weight(.medium))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(.secondary.opacity(0.14), in: Capsule())
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Menu {
                Button(action: onTogglePin) {
                    Label(note.isPinned ? "Unpin" : "Pin", systemImage: note.isPinned ? "pin.slash" : "pin")
                }
                Button {
                    UIPasteboard.general.string = note.text
                } label: {
                    Label("Copy Text", systemImage: "doc.on.doc")
                }
                Button(action: onEdit) {
                    Label("Edit", systemImage: "pencil")
                }
                Button(role: .destructive, action: onDelete) {
                    Label("Delete", systemImage: "trash")
                }
            } label: {
                Image(systemName: "ellipsis")
                    .foregroundStyle(.secondary)
                    .padding(6)
            }
        }
    }

    private var attributedBody: AttributedString {
        var attributed = AttributedString(note.text)
        for urlString in note.urls {
            if let range = attributed.range(of: urlString), let url = URL(string: urlString) {
                attributed[range].link = url
                attributed[range].foregroundColor = .accentColor
            }
        }
        return attributed
    }

    private var imageGrid: some View {
        let sources = note.imageUrls
        let columns = sources.count == 1 ? [GridItem(.flexible())] : [GridItem(.flexible()), GridItem(.flexible())]

        return LazyVGrid(columns: columns, spacing: 4) {
            ForEach(Array(sources.enumerated()), id: \.offset) { _, source in
                Button {
                    onTapImage(source)
                } label: {
                    Color.secondary.opacity(0.1)
                        .frame(maxWidth: .infinity)
                        .frame(height: sources.count == 1 ? 220 : 140)
                        .overlay {
                            NoteImageView(source: source, contentMode: .fill)
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                        .contentShape(RoundedRectangle(cornerRadius: 10))
                }
                .buttonStyle(.plain)
            }
        }
    }
}
