import FirebaseFirestore
import Foundation
import UIKit

enum NotesRepositoryError: LocalizedError {
    case emptyNote
    case imageCompressionFailed

    var errorDescription: String? {
        switch self {
        case .emptyNote:
            return "Note cannot be empty."
        case .imageCompressionFailed:
            return "Could not process one of the selected images."
        }
    }
}

struct NotesPage {
    let notes: [Note]
    let lastDocument: DocumentSnapshot?
    let hasMore: Bool
}

final class NotesRepository {
    private var db: Firestore { Firestore.firestore() }

    private func notesCollection(uid: String) -> CollectionReference {
        db.collection("users").document(uid).collection("notes")
    }

    func listenRecentNotes(
        uid: String,
        limit: Int = AppConstants.notesPageSize,
        onChange: @escaping (_ notes: [Note], _ lastDocument: DocumentSnapshot?, _ hasMore: Bool) -> Void,
        onError: @escaping (Error) -> Void
    ) -> ListenerRegistration {
        notesCollection(uid: uid)
            .order(by: "createdAt", descending: true)
            .limit(to: limit + 1)
            .addSnapshotListener { snapshot, error in
                if let error {
                    onError(error)
                    return
                }
                guard let documents = snapshot?.documents else {
                    onChange([], nil, false)
                    return
                }
                let hasMore = documents.count > limit
                let pageDocs = Array(documents.prefix(limit))
                let notes = pageDocs.compactMap { try? $0.data(as: Note.self) }
                onChange(notes, pageDocs.last, hasMore)
            }
    }

    func listenPinnedNotes(
        uid: String,
        onChange: @escaping ([Note]) -> Void,
        onError: @escaping (Error) -> Void
    ) -> ListenerRegistration {
        notesCollection(uid: uid)
            .whereField("isPinned", isEqualTo: true)
            .addSnapshotListener { snapshot, error in
                if let error {
                    onError(error)
                    return
                }
                guard let documents = snapshot?.documents else {
                    onChange([])
                    return
                }
                let notes = documents.compactMap { try? $0.data(as: Note.self) }
                onChange(notes)
            }
    }

    func fetchOlderNotes(
        uid: String,
        after cursor: DocumentSnapshot,
        limit: Int = AppConstants.notesPageSize
    ) async throws -> NotesPage {
        let snapshot = try await notesCollection(uid: uid)
            .order(by: "createdAt", descending: true)
            .start(afterDocument: cursor)
            .limit(to: limit + 1)
            .getDocuments()

        let hasMore = snapshot.documents.count > limit
        let pageDocs = Array(snapshot.documents.prefix(limit))
        let notes = pageDocs.compactMap { try? $0.data(as: Note.self) }
        return NotesPage(notes: notes, lastDocument: pageDocs.last, hasMore: hasMore)
    }

    func fetchNotes(uid: String, matchingTag tag: String) async throws -> [Note] {
        let snapshot = try await notesCollection(uid: uid)
            .whereField("tags", arrayContains: tag)
            .getDocuments()
        return snapshot.documents.compactMap { try? $0.data(as: Note.self) }
    }

    func createNote(
        uid: String,
        text: String,
        linkTitle: String? = nil,
        images: [UIImage] = [],
        source: NoteSource
    ) async throws {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty || !images.isEmpty else {
            throw NotesRepositoryError.emptyNote
        }

        let docRef = notesCollection(uid: uid).document()
        var imageUrls: [String] = []

        for image in images.prefix(AppConstants.maxImagesPerNote) {
            guard let dataURL = ImageCompressor.compressToDataURL(image) else {
                throw NotesRepositoryError.imageCompressionFailed
            }
            imageUrls.append(dataURL)
        }

        let urls = NoteParser.extractURLs(from: trimmed)
        let tags = NoteParser.extractTags(from: trimmed)

        var payload: [String: Any] = [
            "text": trimmed,
            "urls": urls,
            "tags": tags,
            "imageUrls": imageUrls,
            "isPinned": false,
            "createdAt": FieldValue.serverTimestamp(),
            "updatedAt": FieldValue.serverTimestamp(),
            "source": source.rawValue
        ]
        if let linkTitle, !linkTitle.isEmpty {
            payload["linkTitle"] = linkTitle
        } else {
            payload["linkTitle"] = NSNull()
        }

        try await docRef.setData(payload)
    }

    func updateNote(uid: String, noteID: String, newText: String) async throws {
        let trimmed = newText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw NotesRepositoryError.emptyNote
        }
        let urls = NoteParser.extractURLs(from: trimmed)
        let tags = NoteParser.extractTags(from: trimmed)

        try await notesCollection(uid: uid).document(noteID).updateData([
            "text": trimmed,
            "urls": urls,
            "tags": tags,
            "updatedAt": FieldValue.serverTimestamp()
        ])
    }

    func togglePin(uid: String, noteID: String, isPinned: Bool) async throws {
        try await notesCollection(uid: uid).document(noteID).updateData([
            "isPinned": isPinned,
            "updatedAt": FieldValue.serverTimestamp()
        ])
    }

    func deleteNote(uid: String, note: Note) async throws {
        guard let noteID = note.id else { return }
        try await notesCollection(uid: uid).document(noteID).delete()
    }
}
