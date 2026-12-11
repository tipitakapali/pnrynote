import FirebaseFirestore
import Foundation
import Observation
import UIKit

@MainActor
@Observable
final class TimelineViewModel {
    var notes: [Note] = []
    var searchText = ""
    var selectedTag: String?
    var showPinnedOnly = false

    var composerText = ""
    var selectedImages: [UIImage] = []
    var isPosting = false
    var isLoading = true
    var errorMessage: String?

    var editingNote: Note?
    var lightboxImageSource: String?

    private let repository = NotesRepository()
    private var listener: ListenerRegistration?

    var allTags: [(tag: String, count: Int)] {
        var counts: [String: Int] = [:]
        for note in notes {
            for tag in note.tags {
                counts[tag, default: 0] += 1
            }
        }
        return counts
            .map { (tag: $0.key, count: $0.value) }
            .sorted {
                if $0.count != $1.count { return $0.count > $1.count }
                return $0.tag < $1.tag
            }
    }

    var filteredNotes: [Note] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        var pinned: [Note] = []
        var unpinned: [Note] = []

        for note in notes {
            if showPinnedOnly, !note.isPinned { continue }
            if let selectedTag, !note.tags.contains(selectedTag) { continue }

            if !query.isEmpty {
                let haystack = (
                    [note.text, note.linkTitle ?? ""]
                    + note.urls
                    + note.tags.map { "#\($0)" }
                ).joined(separator: " ").lowercased()
                if !haystack.contains(query) { continue }
            }

            if note.isPinned {
                pinned.append(note)
            } else {
                unpinned.append(note)
            }
        }
        return pinned + unpinned
    }

    func startListening(uid: String) {
        stopListening()
        isLoading = true
        listener = repository.listenNotes(
            uid: uid,
            onChange: { [weak self] notes in
                Task { @MainActor in
                    self?.notes = notes
                    self?.isLoading = false
                }
            },
            onError: { [weak self] error in
                Task { @MainActor in
                    self?.errorMessage = error.localizedDescription
                    self?.isLoading = false
                }
            }
        )
    }

    func stopListening() {
        listener?.remove()
        listener = nil
    }

    func postNote(uid: String) async {
        let trimmed = composerText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty || !selectedImages.isEmpty else { return }
        guard !isPosting else { return }

        isPosting = true
        errorMessage = nil
        defer { isPosting = false }

        do {
            try await repository.createNote(
                uid: uid,
                text: trimmed,
                images: selectedImages,
                source: .ios
            )
            composerText = ""
            selectedImages = []
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func saveEdit(uid: String, note: Note, newText: String) async {
        guard let noteID = note.id else { return }
        do {
            try await repository.updateNote(uid: uid, noteID: noteID, newText: newText)
            editingNote = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func togglePin(uid: String, note: Note) async {
        guard let noteID = note.id else { return }
        do {
            try await repository.togglePin(uid: uid, noteID: noteID, isPinned: !note.isPinned)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func deleteNote(uid: String, note: Note) async {
        do {
            try await repository.deleteNote(uid: uid, note: note)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
