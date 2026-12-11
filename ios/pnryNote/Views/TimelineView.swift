import FirebaseAuth
import SwiftUI

private struct ScrollOffsetPreferenceKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

struct TimelineView: View {
    let user: User
    let authManager: AuthManager

    @State private var viewModel = TimelineViewModel()
    @State private var isSearchVisible = false
    @State private var isShowingComposer = false
    @State private var isShowingUserSheet = false
    @State private var isFloatingBarVisible = true
    @State private var lastScrollY: CGFloat = 0
    @FocusState private var isSearchFocused: Bool

    var body: some View {
        NavigationStack {
            ScrollViewReader { scrollProxy in
                ScrollView {
                    LazyVStack(spacing: 0) {
                        GeometryReader { geo in
                            Color.clear
                                .preference(
                                    key: ScrollOffsetPreferenceKey.self,
                                    value: geo.frame(in: .named("timelineScroll")).minY
                                )
                        }
                        .frame(height: 0)
                        .id("feedTop")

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
                                        ? "Tap Post below to write a note, paste a URL, or attach a screenshot."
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

                            if viewModel.isLoadingMore {
                                ProgressView()
                                    .padding(.vertical, 20)
                            } else if viewModel.hasMore {
                                Color.clear
                                    .frame(height: 1)
                                    .onAppear {
                                        Task { await viewModel.loadMore(uid: user.uid) }
                                    }
                            } else if viewModel.notes.count > AppConstants.notesPageSize {
                                Text("All notes loaded")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .padding(.vertical, 16)
                            }
                        }
                    }
                    .padding(.bottom, 92)
                }
                .coordinateSpace(name: "timelineScroll")
                .onPreferenceChange(ScrollOffsetPreferenceKey.self) { offsetY in
                    handleScrollOffset(offsetY)
                }
                .safeAreaInset(edge: .top, spacing: 0) {
                    if isSearchVisible {
                        searchBar
                    }
                }
                .overlay(alignment: .bottom) {
                    FloatingBottomBar(
                        isSearchActive: isSearchVisible,
                        onHome: {
                            if isSearchVisible {
                                isSearchVisible = false
                                isSearchFocused = false
                                viewModel.searchText = ""
                            }
                            withAnimation(.easeInOut(duration: 0.25)) {
                                scrollProxy.scrollTo("feedTop", anchor: .top)
                            }
                        },
                        onSearch: {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                isSearchVisible.toggle()
                            }
                            if isSearchVisible {
                                isSearchFocused = true
                            } else {
                                isSearchFocused = false
                                viewModel.searchText = ""
                            }
                        },
                        onPost: {
                            isShowingComposer = true
                        },
                        onUser: {
                            isShowingUserSheet = true
                        }
                    )
                    .padding(.bottom, 10)
                    .offset(y: isFloatingBarVisible ? 0 : 120)
                    .opacity(isFloatingBarVisible ? 1 : 0)
                    .allowsHitTesting(isFloatingBarVisible)
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .task(id: user.uid) {
                viewModel.startListening(uid: user.uid)
            }
            .onDisappear {
                viewModel.stopListening()
            }
            .sheet(isPresented: $isShowingComposer) {
                ComposerSheetView(viewModel: viewModel, uid: user.uid)
            }
            .sheet(isPresented: $isShowingUserSheet) {
                UserAccountSheet(
                    user: user,
                    notesCount: viewModel.notes.count,
                    onSignOut: {
                        isShowingUserSheet = false
                        authManager.signOut()
                    }
                )
                .presentationDetents([.medium])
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

    private func handleScrollOffset(_ offsetY: CGFloat) {
        if offsetY >= -16 {
            if !isFloatingBarVisible {
                withAnimation(.spring(duration: 0.28, bounce: 0.1)) {
                    isFloatingBarVisible = true
                }
            }
            lastScrollY = offsetY
            return
        }

        let delta = offsetY - lastScrollY
        if delta < -12 {
            if isFloatingBarVisible {
                withAnimation(.spring(duration: 0.28, bounce: 0.1)) {
                    isFloatingBarVisible = false
                }
            }
            lastScrollY = offsetY
        } else if delta > 12 {
            if !isFloatingBarVisible {
                withAnimation(.spring(duration: 0.28, bounce: 0.1)) {
                    isFloatingBarVisible = true
                }
            }
            lastScrollY = offsetY
        }
    }

    private var searchBar: some View {
        HStack(spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                    .font(.subheadline)

                TextField("Search notes, URLs, #tags", text: $viewModel.searchText)
                    .textFieldStyle(.plain)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .focused($isSearchFocused)

                if !viewModel.searchText.isEmpty {
                    Button {
                        viewModel.searchText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(.ultraThinMaterial, in: Capsule())

            Button("Done") {
                withAnimation(.easeInOut(duration: 0.2)) {
                    isSearchVisible = false
                    isSearchFocused = false
                    viewModel.searchText = ""
                }
            }
            .font(.subheadline.weight(.semibold))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(.bar)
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

private struct FloatingBottomBar: View {
    let isSearchActive: Bool
    let onHome: () -> Void
    let onSearch: () -> Void
    let onPost: () -> Void
    let onUser: () -> Void

    var body: some View {
        HStack(spacing: 4) {
            FloatingBarButton(
                title: "Home",
                systemImage: isSearchActive ? "house" : "house.fill",
                isActive: !isSearchActive,
                action: onHome
            )

            FloatingBarButton(
                title: "Search",
                systemImage: "magnifyingglass",
                isActive: isSearchActive,
                action: onSearch
            )

            FloatingBarButton(
                title: "Post",
                systemImage: "square.and.pencil",
                isActive: false,
                action: onPost
            )

            FloatingBarButton(
                title: "User",
                systemImage: "person",
                isActive: false,
                action: onUser
            )
        }
        .padding(5)
        .background(.ultraThinMaterial, in: Capsule())
        .background(Color.primary.opacity(0.06), in: Capsule())
        .overlay(
            Capsule()
                .stroke(
                    LinearGradient(
                        colors: [Color.white.opacity(0.35), Color.white.opacity(0.08)],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 0.75
                )
        )
        .shadow(color: Color.black.opacity(0.25), radius: 16, y: 6)
        .padding(.horizontal, 20)
    }
}

private struct FloatingBarButton: View {
    let title: String
    let systemImage: String
    let isActive: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Image(systemName: systemImage)
                    .font(.system(size: 17, weight: isActive ? .semibold : .regular))
                Text(title)
                    .font(.system(size: 11, weight: isActive ? .semibold : .medium))
            }
            .foregroundStyle(isActive ? Color.primary : Color.secondary)
            .frame(minWidth: 68)
            .padding(.vertical, 7)
            .padding(.horizontal, 6)
            .background(
                isActive ? Color.primary.opacity(0.12) : Color.clear,
                in: Capsule()
            )
        }
        .buttonStyle(.plain)
    }
}

private struct UserAccountSheet: View {
    let user: User
    let notesCount: Int
    let onSignOut: () -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack(spacing: 12) {
                        Image(systemName: "person.crop.circle.fill")
                            .font(.system(size: 40))
                            .foregroundStyle(Color.accentColor)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(user.displayName ?? "Signed In")
                                .font(.headline)
                            if let email = user.email {
                                Text(email)
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .padding(.vertical, 4)
                }

                Section {
                    LabeledContent("Loaded Notes", value: "\(notesCount)")
                }

                Section {
                    Button(role: .destructive, action: onSignOut) {
                        Label("Sign Out", systemImage: "rectangle.portrait.and.arrow.right")
                    }
                }
            }
            .navigationTitle("Account")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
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
