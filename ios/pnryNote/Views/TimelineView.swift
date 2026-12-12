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
    @State private var isBarsVisible = true
    @State private var previousScrollY: CGFloat = 0
    @State private var anchorScrollY: CGFloat = 0
    @FocusState private var isSearchFocused: Bool
    private let quickActionRouter = QuickActionRouter.shared

    var body: some View {
        NavigationStack {
            ScrollViewReader { scrollProxy in
                ScrollView {
                    LazyVStack(spacing: 0) {
                        Color.clear
                            .frame(height: 0)
                            .id("feedTop")

                        filterStrip
                            .padding(.top, isSearchVisible ? 4 : 54)
                        Divider()

                        if viewModel.isLoading && viewModel.notes.isEmpty {
                            ProgressView("Loading notes...")
                                .padding(.vertical, 48)
                        } else if viewModel.filteredNotes.isEmpty && viewModel.isSearchingAll {
                            ProgressView("Searching older notes...")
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

                            if viewModel.isSearchingAll {
                                ProgressView("Searching older notes...")
                                    .padding(.vertical, 16)
                            } else if viewModel.isLoadingMore {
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
                .trackScrollY { scrollY in
                    handleScrollY(scrollY)
                }
                .safeAreaInset(edge: .top, spacing: 0) {
                    if isSearchVisible {
                        searchBar
                    }
                }
                .overlay(alignment: .top) {
                    if !isSearchVisible {
                        topFloatingBar
                            .offset(y: isBarsVisible ? 0 : -140)
                            .opacity(isBarsVisible ? 1 : 0)
                            .allowsHitTesting(isBarsVisible)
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
                        }
                    )
                    .padding(.bottom, 10)
                    .offset(y: isBarsVisible ? 0 : 140)
                    .opacity(isBarsVisible ? 1 : 0)
                    .allowsHitTesting(isBarsVisible)
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .task(id: user.uid) {
                viewModel.startListening(uid: user.uid)
            }
            .task(id: viewModel.searchText) {
                let query = viewModel.searchText.trimmingCharacters(in: .whitespacesAndNewlines)
                guard query.count >= 2, viewModel.hasMore else { return }
                try? await Task.sleep(for: .milliseconds(250))
                guard !Task.isCancelled else { return }
                await viewModel.loadAllForSearch(uid: user.uid)
            }
            .task(id: viewModel.selectedTag) {
                if let tag = viewModel.selectedTag {
                    await viewModel.fetchTagMatchesIfNeeded(uid: user.uid, tag: tag)
                }
            }
            .onAppear {
                consumePendingQuickAction()
            }
            .onChange(of: quickActionRouter.pendingAction) { _, _ in
                consumePendingQuickAction()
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
                .presentationDetents([.medium, .large])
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

    private func consumePendingQuickAction() {
        guard let action = quickActionRouter.pendingAction else { return }
        quickActionRouter.pendingAction = nil
        switch action {
        case .newPost:
            isShowingComposer = true
        case .search:
            withAnimation(.easeInOut(duration: 0.2)) {
                isSearchVisible = true
                isBarsVisible = true
            }
            isSearchFocused = true
        }
    }

    private func handleScrollY(_ scrollY: CGFloat) {
        if scrollY <= 16 {
            if !isBarsVisible {
                withAnimation(.spring(duration: 0.28, bounce: 0.1)) {
                    isBarsVisible = true
                }
            }
            previousScrollY = scrollY
            anchorScrollY = scrollY
            return
        }

        if scrollY > previousScrollY {
            if anchorScrollY > previousScrollY {
                anchorScrollY = previousScrollY
            }
            if scrollY - anchorScrollY >= 16 {
                if isBarsVisible {
                    withAnimation(.spring(duration: 0.28, bounce: 0.1)) {
                        isBarsVisible = false
                    }
                }
                anchorScrollY = scrollY
            }
        } else if scrollY < previousScrollY {
            if anchorScrollY < previousScrollY {
                anchorScrollY = previousScrollY
            }
            if anchorScrollY - scrollY >= 12 {
                if !isBarsVisible {
                    withAnimation(.spring(duration: 0.28, bounce: 0.1)) {
                        isBarsVisible = true
                    }
                }
                anchorScrollY = scrollY
            }
        }
        previousScrollY = scrollY
    }

    private var topFloatingBar: some View {
        HStack {
            Text("pnryNote")
                .font(.headline.weight(.bold))
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .liquidGlassCapsule()

            Spacer()

            Button {
                isShowingUserSheet = true
            } label: {
                Image(systemName: "person.fill")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Color.primary)
                    .frame(width: 38, height: 38)
                    .liquidGlassCircle()
            }
            .buttonStyle(.plain)
            .accessibilityLabel("User & Settings")
        }
        .padding(.horizontal, 16)
        .padding(.top, 6)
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

private extension View {
    @ViewBuilder
    func trackScrollY(_ onChange: @escaping (CGFloat) -> Void) -> some View {
        if #available(iOS 18.0, *) {
            self.onScrollGeometryChange(for: CGFloat.self) { geo in
                geo.contentOffset.y + geo.contentInsets.top
            } action: { _, newValue in
                onChange(newValue)
            }
        } else {
            self
                .coordinateSpace(name: "timelineScroll")
                .background(
                    GeometryReader { geo in
                        Color.clear.preference(
                            key: ScrollOffsetPreferenceKey.self,
                            value: -geo.frame(in: .named("timelineScroll")).minY
                        )
                    }
                )
                .onPreferenceChange(ScrollOffsetPreferenceKey.self, perform: onChange)
        }
    }

    @ViewBuilder
    func liquidGlassCapsule() -> some View {
        if #available(iOS 26.0, *) {
            self.glassEffect(.regular.interactive(), in: Capsule())
        } else {
            self
                .background(.ultraThinMaterial, in: Capsule())
                .background(
                    LinearGradient(
                        colors: [Color.white.opacity(0.22), Color.white.opacity(0.03)],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    in: Capsule()
                )
                .overlay(
                    Capsule()
                        .stroke(
                            LinearGradient(
                                colors: [Color.white.opacity(0.55), Color.white.opacity(0.1)],
                                startPoint: .top,
                                endPoint: .bottom
                            ),
                            lineWidth: 0.85
                        )
                )
                .shadow(color: Color.black.opacity(0.24), radius: 16, y: 6)
        }
    }

    @ViewBuilder
    func liquidGlassCircle() -> some View {
        if #available(iOS 26.0, *) {
            self.glassEffect(.regular.interactive(), in: Circle())
        } else {
            self
                .background(.ultraThinMaterial, in: Circle())
                .background(
                    LinearGradient(
                        colors: [Color.white.opacity(0.22), Color.white.opacity(0.03)],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    in: Circle()
                )
                .overlay(
                    Circle()
                        .stroke(
                            LinearGradient(
                                colors: [Color.white.opacity(0.55), Color.white.opacity(0.1)],
                                startPoint: .top,
                                endPoint: .bottom
                            ),
                            lineWidth: 0.85
                        )
                )
                .shadow(color: Color.black.opacity(0.22), radius: 10, y: 4)
        }
    }
}

private struct FloatingBottomBar: View {
    let isSearchActive: Bool
    let onHome: () -> Void
    let onSearch: () -> Void
    let onPost: () -> Void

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
        }
        .padding(5)
        .liquidGlassCapsule()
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
            .frame(minWidth: 82)
            .padding(.vertical, 7)
            .padding(.horizontal, 8)
            .background(
                isActive ? Color.primary.opacity(0.14) : Color.clear,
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

    @AppStorage("appTheme") private var appTheme = "system"
    @AppStorage("noteFontSize") private var noteFontSize: Double = 16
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

                Section("Appearance") {
                    Picker("Theme", selection: $appTheme) {
                        Text("System").tag("system")
                        Text("Light").tag("light")
                        Text("Dark").tag("dark")
                    }
                    .pickerStyle(.segmented)

                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("Font Size")
                            Spacer()
                            Text("\(Int(noteFontSize)) pt")
                                .monospacedDigit()
                                .fontWeight(.semibold)
                                .foregroundStyle(.secondary)
                            if Int(noteFontSize) != 16 {
                                Button("Reset") {
                                    noteFontSize = 16
                                }
                                .font(.caption.weight(.semibold))
                                .buttonStyle(.borderless)
                            }
                        }

                        HStack(spacing: 12) {
                            Button {
                                noteFontSize = max(12, noteFontSize - 1)
                            } label: {
                                Image(systemName: "minus.circle")
                                    .font(.title3)
                            }
                            .buttonStyle(.borderless)
                            .disabled(noteFontSize <= 12)

                            Slider(value: $noteFontSize, in: 12...48, step: 1)

                            Button {
                                noteFontSize = min(48, noteFontSize + 1)
                            } label: {
                                Image(systemName: "plus.circle")
                                    .font(.title3)
                            }
                            .buttonStyle(.borderless)
                            .disabled(noteFontSize >= 48)
                        }
                    }
                    .padding(.vertical, 4)

                    Text("Preview: Quick notes look like this.")
                        .font(.system(size: noteFontSize))
                        .foregroundStyle(.secondary)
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
            .navigationTitle("User & Settings")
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
