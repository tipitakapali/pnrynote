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
                MarkdownNoteView(text: note.text, fontSize: noteFontSize)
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

private enum MarkdownBlock: Identifiable {
    case paragraph(id: Int, text: String)
    case heading(id: Int, level: Int, text: String)
    case codeBlock(id: Int, text: String)
    case blockquote(id: Int, text: String)
    case taskItem(id: Int, checked: Bool, text: String)
    case bulletItem(id: Int, text: String)
    case orderedItem(id: Int, number: String, text: String)
    case divider(id: Int)

    var id: Int {
        switch self {
        case .paragraph(let id, _),
             .heading(let id, _, _),
             .codeBlock(let id, _),
             .blockquote(let id, _),
             .taskItem(let id, _, _),
             .bulletItem(let id, _),
             .orderedItem(let id, _, _),
             .divider(let id):
            return id
        }
    }
}

private struct MarkdownNoteView: View {
    let text: String
    let fontSize: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(parseBlocks(text)) { block in
                switch block {
                case .paragraph(_, let content):
                    Text(inlineAttributed(content))
                        .font(.system(size: fontSize))
                        .textSelection(.enabled)

                case .heading(_, let level, let content):
                    let scale: Double = level == 1 ? 1.35 : (level == 2 ? 1.2 : 1.08)
                    Text(inlineAttributed(content))
                        .font(.system(size: fontSize * scale, weight: .bold))
                        .textSelection(.enabled)

                case .codeBlock(_, let code):
                    ScrollView(.horizontal, showsIndicators: false) {
                        Text(code)
                            .font(.system(size: max(11, fontSize * 0.86), design: .monospaced))
                            .textSelection(.enabled)
                            .padding(10)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 10))

                case .blockquote(_, let content):
                    HStack(alignment: .top, spacing: 10) {
                        RoundedRectangle(cornerRadius: 1.5)
                            .fill(Color.accentColor)
                            .frame(width: 3)
                        Text(inlineAttributed(content))
                            .font(.system(size: fontSize))
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                    }
                    .padding(.vertical, 2)

                case .taskItem(_, let checked, let content):
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: checked ? "checkmark.square.fill" : "square")
                            .font(.system(size: max(14, fontSize * 0.95)))
                            .foregroundStyle(checked ? Color.accentColor : Color.secondary)
                            .padding(.top, 2)
                        Text(inlineAttributed(content))
                            .font(.system(size: fontSize))
                            .strikethrough(checked, color: .secondary)
                            .foregroundStyle(checked ? .secondary : .primary)
                            .textSelection(.enabled)
                    }

                case .bulletItem(_, let content):
                    HStack(alignment: .top, spacing: 8) {
                        Text("•")
                            .font(.system(size: fontSize, weight: .bold))
                            .foregroundStyle(.secondary)
                        Text(inlineAttributed(content))
                            .font(.system(size: fontSize))
                            .textSelection(.enabled)
                    }

                case .orderedItem(_, let number, let content):
                    HStack(alignment: .top, spacing: 6) {
                        Text("\(number).")
                            .font(.system(size: fontSize, weight: .medium))
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                        Text(inlineAttributed(content))
                            .font(.system(size: fontSize))
                            .textSelection(.enabled)
                    }

                case .divider:
                    Divider()
                        .padding(.vertical, 4)
                }
            }
        }
    }

    private func inlineAttributed(_ raw: String) -> AttributedString {
        var attributed: AttributedString
        if let parsed = try? AttributedString(
            markdown: raw,
            options: AttributedString.MarkdownParsingOptions(
                interpretedSyntax: .inlineOnlyPreservingWhitespace
            )
        ) {
            attributed = parsed
        } else {
            attributed = AttributedString(raw)
        }

        for run in attributed.runs {
            if let intent = run.inlinePresentationIntent, intent.contains(.code) {
                attributed[run.range].font = .system(size: max(11, fontSize * 0.88), design: .monospaced)
                attributed[run.range].backgroundColor = Color.secondary.opacity(0.14)
            }
            if run.link != nil {
                attributed[run.range].foregroundColor = .accentColor
            }
        }

        let plain = String(attributed.characters)
        for urlString in NoteParser.extractURLs(from: plain) {
            if let range = attributed.range(of: urlString),
               attributed[range].link == nil,
               let url = URL(string: urlString)
            {
                attributed[range].link = url
                attributed[range].foregroundColor = .accentColor
            }
        }

        for tag in NoteParser.extractTags(from: plain) {
            let token = "#\(tag)"
            var searchStart = attributed.startIndex
            while searchStart < attributed.endIndex,
                  let range = attributed[searchStart..<attributed.endIndex].range(of: token, options: .caseInsensitive)
            {
                attributed[range].foregroundColor = .accentColor
                searchStart = range.upperBound
            }
        }

        return attributed
    }

    private func parseBlocks(_ raw: String) -> [MarkdownBlock] {
        let lines = raw.replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .components(separatedBy: "\n")
        var blocks: [MarkdownBlock] = []
        var i = 0
        var nextID = 0

        func makeID() -> Int {
            defer { nextID += 1 }
            return nextID
        }

        while i < lines.count {
            let line = lines[i]
            let trimmed = line.trimmingCharacters(in: .whitespaces)

            if trimmed.hasPrefix("```") {
                var codeLines: [String] = []
                i += 1
                while i < lines.count && !lines[i].trimmingCharacters(in: .whitespaces).hasPrefix("```") {
                    codeLines.append(lines[i])
                    i += 1
                }
                if i < lines.count { i += 1 }
                blocks.append(.codeBlock(id: makeID(), text: codeLines.joined(separator: "\n")))
                continue
            }

            if trimmed.isEmpty {
                i += 1
                continue
            }

            if let (level, content) = matchHeading(line) {
                blocks.append(.heading(id: makeID(), level: level, text: content))
                i += 1
                continue
            }

            if isDivider(trimmed) {
                blocks.append(.divider(id: makeID()))
                i += 1
                continue
            }

            if line.hasPrefix(">") {
                var quoteLines: [String] = []
                while i < lines.count && lines[i].hasPrefix(">") {
                    var q = String(lines[i].dropFirst())
                    if q.hasPrefix(" ") { q.removeFirst() }
                    quoteLines.append(q)
                    i += 1
                }
                blocks.append(.blockquote(id: makeID(), text: quoteLines.joined(separator: "\n")))
                continue
            }

            if let (checked, content) = matchTask(line) {
                blocks.append(.taskItem(id: makeID(), checked: checked, text: content))
                i += 1
                continue
            }

            if let content = matchBullet(line) {
                blocks.append(.bulletItem(id: makeID(), text: content))
                i += 1
                continue
            }

            if let (number, content) = matchOrdered(line) {
                blocks.append(.orderedItem(id: makeID(), number: number, text: content))
                i += 1
                continue
            }

            var paraLines: [String] = []
            while i < lines.count {
                let current = lines[i]
                let currentTrimmed = current.trimmingCharacters(in: .whitespaces)
                if currentTrimmed.isEmpty
                    || currentTrimmed.hasPrefix("```")
                    || matchHeading(current) != nil
                    || isDivider(currentTrimmed)
                    || current.hasPrefix(">")
                    || matchTask(current) != nil
                    || matchBullet(current) != nil
                    || matchOrdered(current) != nil
                {
                    break
                }
                paraLines.append(current)
                i += 1
            }
            blocks.append(.paragraph(id: makeID(), text: paraLines.joined(separator: "\n")))
        }

        return blocks
    }

    private func matchHeading(_ line: String) -> (Int, String)? {
        for level in [3, 2, 1] {
            let prefix = String(repeating: "#", count: level) + " "
            if line.hasPrefix(prefix) {
                let content = String(line.dropFirst(prefix.count)).trimmingCharacters(in: .whitespaces)
                if !content.isEmpty { return (level, content) }
            }
        }
        return nil
    }

    private func isDivider(_ trimmed: String) -> Bool {
        guard trimmed.count >= 3 else { return false }
        return trimmed.allSatisfy { $0 == "-" }
            || trimmed.allSatisfy { $0 == "*" }
            || trimmed.allSatisfy { $0 == "_" }
    }

    private func matchTask(_ line: String) -> (Bool, String)? {
        for prefix in ["- [ ] ", "* [ ] "] {
            if line.hasPrefix(prefix) {
                return (false, String(line.dropFirst(prefix.count)))
            }
        }
        for prefix in ["- [x] ", "- [X] ", "* [x] ", "* [X] "] {
            if line.hasPrefix(prefix) {
                return (true, String(line.dropFirst(prefix.count)))
            }
        }
        return nil
    }

    private func matchBullet(_ line: String) -> String? {
        if line.hasPrefix("- ") { return String(line.dropFirst(2)) }
        if line.hasPrefix("* ") { return String(line.dropFirst(2)) }
        return nil
    }

    private func matchOrdered(_ line: String) -> (String, String)? {
        guard let dotIndex = line.firstIndex(of: ".") else { return nil }
        let numPart = String(line[..<dotIndex])
        guard !numPart.isEmpty, numPart.allSatisfy(\.isNumber) else { return nil }
        let afterDot = line.index(after: dotIndex)
        guard afterDot < line.endIndex, line[afterDot] == " " else { return nil }
        return (numPart, String(line[line.index(after: afterDot)...]))
    }
}
