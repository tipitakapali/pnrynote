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

    var hasMore = false
    var isLoadingMore = false

    private let repository = NotesRepository()
    private var pinnedNotes: [Note] = []
    private var liveNotes: [Note] = []
    private var olderNotes: [Note] = []
    private var lastCursorDocument: DocumentSnapshot?
    private var hasLoadedOlderPages = false
    private var pinnedListener: ListenerRegistration?
    private var recentListener: ListenerRegistration?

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

    private func rebuildMergedNotes() {
        var seen = Set<String>()
        var merged: [Note] = []

        let sortedPinned = pinnedNotes.sorted { $0.createdAt > $1.createdAt }
        for note in sortedPinned + liveNotes + olderNotes {
            let key = note.id ?? UUID().uuidString
            if seen.insert(key).inserted {
                merged.append(note)
            }
        }
        notes = merged
    }

    func startListening(uid: String) {
        stopListening()
        isLoading = true
        pinnedNotes = []
        liveNotes = []
        olderNotes = []
        lastCursorDocument = nil
        hasMore = false
        hasLoadedOlderPages = false

        pinnedListener = repository.listenPinnedNotes(
            uid: uid,
            onChange: { [weak self] notes in
                Task { @MainActor in
                    self?.pinnedNotes = notes
                    self?.rebuildMergedNotes()
                }
            },
            onError: { [weak self] error in
                Task { @MainActor in
                    self?.errorMessage = error.localizedDescription
                }
            }
        )

        recentListener = repository.listenRecentNotes(
            uid: uid,
            limit: AppConstants.notesPageSize,
            onChange: { [weak self] notes, lastDoc, hasMore in
                Task { @MainActor in
                    guard let self else { return }
                    self.liveNotes = notes
                    if !self.hasLoadedOlderPages {
                        self.lastCursorDocument = lastDoc
                        self.hasMore = hasMore
                    }
                    self.rebuildMergedNotes()
                    self.isLoading = false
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
        pinnedListener?.remove()
        pinnedListener = nil
        recentListener?.remove()
        recentListener = nil
    }

    func loadMore(uid: String) async {
        guard hasMore, !isLoadingMore, let cursor = lastCursorDocument else { return }
        isLoadingMore = true
        defer { isLoadingMore = false }

        do {
            let page = try await repository.fetchOlderNotes(
                uid: uid,
                after: cursor,
                limit: AppConstants.notesPageSize
            )
            let existingIDs = Set(olderNotes.compactMap(\.id))
            for note in page.notes {
                if let id = note.id, !existingIDs.contains(id) {
                    olderNotes.append(note)
                }
            }
            if let nextCursor = page.lastDocument {
                lastCursorDocument = nextCursor
            }
            hasMore = page.hasMore
            hasLoadedOlderPages = true
            rebuildMergedNotes()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func postNote(uid: String) async {
        let trimmed = composerText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty || !selectedImages.isEmpty else { return }
        guard !isPosting else { return }

        isPosting = true
        errorMessage = nil
        defer { isPosting = false }

        if hasLoadedOlderPages, liveNotes.count >= AppConstants.notesPageSize {
            let tailNote = liveNotes[AppConstants.notesPageSize - 1]
            if let tailID = tailNote.id, !olderNotes.contains(where: { $0.id == tailID }) {
                olderNotes.insert(tailNote, at: 0)
            }
        }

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
            if let idx = olderNotes.firstIndex(where: { $0.id == noteID }) {
                let trimmed = newText.trimmingCharacters(in: .whitespacesAndNewlines)
                olderNotes[idx].text = trimmed
                olderNotes[idx].urls = NoteParser.extractURLs(from: trimmed)
                olderNotes[idx].tags = NoteParser.extractTags(from: trimmed)
                olderNotes[idx].updatedAt = Date()
                rebuildMergedNotes()
            }
            editingNote = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func togglePin(uid: String, note: Note) async {
        guard let noteID = note.id else { return }
        let nextPinned = !note.isPinned
        do {
            try await repository.togglePin(uid: uid, noteID: noteID, isPinned: nextPinned)
            if let idx = olderNotes.firstIndex(where: { $0.id == noteID }) {
                olderNotes[idx].isPinned = nextPinned
                rebuildMergedNotes()
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func deleteNote(uid: String, note: Note) async {
        do {
            try await repository.deleteNote(uid: uid, note: note)
            if let noteID = note.id {
                let beforeCount = olderNotes.count
                olderNotes.removeAll { $0.id == noteID }
                if olderNotes.count != beforeCount {
                    rebuildMergedNotes()
                }
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
