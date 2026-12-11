import FirebaseAuth
import SwiftUI

struct TimelineView: View {
    let user: User
    let authManager: AuthManager

    @State private var viewModel = TimelineViewModel()

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 0) {
                    ComposerCardView(viewModel: viewModel, uid: user.uid)
                    Divider()

                    filterStrip
                    Divider()

                    if viewModel.isLoading && viewModel.notes.isEmpty {
                        ProgressView("Loading notes...")
                            .padding(.vertical, 48)
                    } else if viewModel.filteredNotes.isEmpty {
                        ContentUnavailableView(
                            viewModel.notes.isEmpty ? "No Notes Yet" : "No Matching Notes",
                            systemImage: viewModel.notes.isEmpty ? "note.text" : "magnifyingglass",
                            description: Text(
                                viewModel.notes.isEmpty
                                    ? "Write a quick note, paste a URL, or attach a screenshot above."
                                    : "Try clearing your search or hashtag filter."
                            )
                        )
                        .padding(.vertical, 48)
                    } else {
                        ForEach(viewModel.filteredNotes) { note in
                            NoteRowView(
                                note: note,
                                onTogglePin: {
                                    Task { await viewModel.togglePin(uid: user.uid, note: note) }
                                },
                                onEdit: {
                                    viewModel.editingNote = note
                                },
                                onDelete: {
                                    Task { await viewModel.deleteNote(uid: user.uid, note: note) }
                                },
                                onSelectTag: { tag in
                                    viewModel.selectedTag = viewModel.selectedTag == tag ? nil : tag
                                },
                                onTapImage: { source in
                                    viewModel.lightboxImageSource = source
                                }
                            )
                            Divider()
                        }
                    }
                }
            }
            .navigationTitle("pnryNote")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $viewModel.searchText, prompt: "Search notes, URLs, #tags")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        if let email = user.email {
                            Text(email)
                        }
                        Button(role: .destructive) {
                            authManager.signOut()
                        } label: {
                            Label("Sign Out", systemImage: "rectangle.portrait.and.arrow.right")
                        }
                    } label: {
                        Image(systemName: "person.crop.circle")
                    }
                }
            }
            .task(id: user.uid) {
                viewModel.startListening(uid: user.uid)
            }
            .onDisappear {
                viewModel.stopListening()
            }
            .sheet(item: $viewModel.editingNote) { note in
                EditNoteSheet(note: note) { updatedText in
                    await viewModel.saveEdit(uid: user.uid, note: note, newText: updatedText)
                }
            }
            .fullScreenCover(
                isPresented: Binding(
                    get: { viewModel.lightboxImageSource != nil },
                    set: { if !$0 { viewModel.lightboxImageSource = nil } }
                )
            ) {
                if let source = viewModel.lightboxImageSource {
                    ImageLightboxView(source: source) {
                        viewModel.lightboxImageSource = nil
                    }
                }
            }
            .alert(
                "Error",
                isPresented: Binding(
                    get: { viewModel.errorMessage != nil },
                    set: { if !$0 { viewModel.errorMessage = nil } }
                )
            ) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(viewModel.errorMessage ?? "")
            }
        }
    }

    private var filterStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                FilterPill(
                    title: "All",
                    isSelected: !viewModel.showPinnedOnly && viewModel.selectedTag == nil
                ) {
                    viewModel.showPinnedOnly = false
                    viewModel.selectedTag = nil
                }

                FilterPill(
                    title: "Pinned",
                    isSelected: viewModel.showPinnedOnly && viewModel.selectedTag == nil
                ) {
                    viewModel.showPinnedOnly.toggle()
                    viewModel.selectedTag = nil
                }

                ForEach(viewModel.allTags, id: \.tag) { item in
                    FilterPill(
                        title: "#\(item.tag) (\(item.count))",
                        isSelected: viewModel.selectedTag == item.tag
                    ) {
                        viewModel.selectedTag = viewModel.selectedTag == item.tag ? nil : item.tag
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
        }
    }
}

private struct FilterPill: View {
    let title: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(.medium))
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(isSelected ? Color.primary : Color.clear, in: Capsule())
                .foregroundStyle(isSelected ? Color(uiColor: .systemBackground) : Color.secondary)
                .overlay(
                    Capsule()
                        .stroke(isSelected ? Color.clear : Color.secondary.opacity(0.3), lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
    }
}
