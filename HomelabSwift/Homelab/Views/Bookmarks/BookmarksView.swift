import SwiftUI
import UniformTypeIdentifiers

struct BookmarksView: View {
    @Environment(Localizer.self) private var localizer
    @Bindable private var bookmarkManager = BookmarkManager.shared

    @State private var editingCategory: BookmarkCategory?
    @State private var showingAddCategory = false
    @State private var categoryToDelete: BookmarkCategory?

    @State private var editingBookmark: Bookmark?
    @State private var showingAddBookmark = false
    @State private var preselectedCategoryIdForNewBookmark: UUID?

    @State private var searchText = ""
    @State private var showingReorderSheet = false
    @State private var collapsedCategories: Set<UUID> = []

    @AppStorage("bookmarksLayoutGridView") private var isGridView = false

    var body: some View {
        NavigationStack {
            ZStack {
                AppTheme.background.ignoresSafeArea()

                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 16) {
                        topBar
                        searchSection

                        if bookmarkManager.categories.isEmpty {
                            emptyStateView
                                .padding(.top, 16)
                        } else {
                            ForEach(bookmarkManager.categories) { category in
                                let bookmarks = filteredBookmarks(for: category)

                                let isCollapsed = collapsedCategories.contains(category.id)
                                if !bookmarks.isEmpty || searchText.isEmpty {
                                    VStack(alignment: .leading, spacing: 4) {
                                        categoryHeader(category, visibleCount: bookmarks.count, isCollapsed: isCollapsed) {
                                            withAnimation(AppTheme.motion) {
                                                if collapsedCategories.contains(category.id) {
                                                    collapsedCategories.remove(category.id)
                                                } else {
                                                    collapsedCategories.insert(category.id)
                                                }
                                            }
                                        }

                                        if !bookmarks.isEmpty && !isCollapsed {
                                            bookmarkList(bookmarks, tint: category.categoryColor)
                                        }
                                    }
                                }
                            }
                        }
                    }
                    .padding(.horizontal, AppTheme.padding)
                    .padding(.top, 8)
                    .padding(.bottom, 32)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .navigationBarHidden(true)
            .sheet(isPresented: $showingReorderSheet) {
                BookmarksReorderView(bookmarkManager: bookmarkManager)
            }
            .sheet(isPresented: $showingAddCategory) {
                EditCategoryView { name, icon, color in
                    bookmarkManager.addCategory(name: name, icon: icon, color: color)
                }
            }
            .sheet(item: $editingCategory) { category in
                EditCategoryView(editingCategory: category) { name, icon, color in
                    bookmarkManager.updateCategory(category, newName: name, newIcon: icon, newColor: color)
                }
            }
            .sheet(isPresented: $showingAddBookmark) {
                EditBookmarkView(
                    categories: bookmarkManager.categories,
                    preselectedCategory: preselectedCategoryIdForNewBookmark
                ) { title, desc, url, catId, type, val_, tags in
                    bookmarkManager.addBookmark(title: title, description: desc, url: url, categoryId: catId, iconType: type, iconValue: val_, tags: tags)
                }
            }
            .sheet(item: $editingBookmark) { bookmark in
                EditBookmarkView(
                    categories: bookmarkManager.categories,
                    editingBookmark: bookmark
                ) { title, desc, url, catId, type, val_, tags in
                    bookmarkManager.updateBookmark(bookmark, newTitle: title, newDescription: desc, newUrl: url, newCategoryId: catId, newIconType: type, newIconValue: val_, newTags: tags)
                }
            }
            .alert(localizer.t.categoryDelete, isPresented: .init(
                get: { categoryToDelete != nil },
                set: { if !$0 { categoryToDelete = nil } }
            )) {
                Button(localizer.t.cancel, role: .cancel) { }
                Button(localizer.t.delete, role: .destructive) {
                    if let category = categoryToDelete {
                        bookmarkManager.deleteCategory(category)
                    }
                    categoryToDelete = nil
                }
            } message: {
                Text(localizer.t.categoryDeleteConfirm)
            }
        }
    }

    private var topBar: some View {
        HStack(spacing: AppTheme.tileSpacing) {
            Text(localizer.t.tabBookmarks)
                .font(.largeTitle.weight(.semibold))
                .foregroundStyle(AppTheme.text)
                .lineLimit(1)
                .minimumScaleFactor(0.72)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
            HStack(spacing: 0) {
                Button {
                    showingReorderSheet = true
                } label: {
                    topBarIcon("arrow.up.arrow.down")
                }
                .buttonStyle(.plain)
                .accessibilityLabel(localizer.t.bookmarkReorder)
                Button {
                    withAnimation(AppTheme.motion) {
                        isGridView.toggle()
                    }
                } label: {
                    topBarIcon(isGridView ? "list.bullet" : "square.grid.2x2")
                }
                .buttonStyle(.plain)
                .accessibilityLabel(localizer.t.bookmarkToggleView)
                Menu {
                    Button {
                        preselectedCategoryIdForNewBookmark = bookmarkManager.categories.first?.id
                        showingAddBookmark = true
                    } label: {
                        Label(localizer.t.bookmarkAdd, systemImage: "bookmark")
                    }
                    Button {
                        showingAddCategory = true
                    } label: {
                        Label(localizer.t.categoryAdd, systemImage: "folder.badge.plus")
                    }
                } label: {
                    topBarIcon("plus")
                }
                .accessibilityLabel(localizer.t.bookmarkAdd)
            }
        }
    }

    private func topBarIcon(_ name: String) -> some View {
        Image(systemName: name)
            .font(.body.weight(.medium))
            .foregroundStyle(AppTheme.accent)
            .frame(width: AppTheme.minTarget, height: AppTheme.minTarget)
            .contentShape(Rectangle())
    }

    private var searchSection: some View {
        SearchField(prompt: localizer.t.bookmarkSearchPrompt, text: $searchText)
    }

    private func filteredBookmarks(for category: BookmarkCategory) -> [Bookmark] {
        bookmarkManager.getBookmarks(for: category.id).filter { bookmark in
            if searchText.isEmpty { return true }
            let matchTitle = bookmark.title.localizedCaseInsensitiveContains(searchText)
            let matchTags = bookmark.tags.contains { $0.localizedCaseInsensitiveContains(searchText) }
            let matchUrl = bookmark.url.localizedCaseInsensitiveContains(searchText)
            return matchTitle || matchTags || matchUrl
        }
    }

    private var emptyStateView: some View {
        StateMessage(icon: "bookmark", title: localizer.t.categoryEmpty) {
            Button {
                showingAddCategory = true
            } label: {
                Label(localizer.t.categoryAdd, systemImage: "folder.badge.plus")
            }
            .buttonStyle(.filled)
        }
    }

    @ViewBuilder
    private func bookmarkList(_ bookmarks: [Bookmark], tint: Color) -> some View {
        if isGridView {
            LazyVGrid(columns: twoColumnGrid, spacing: AppTheme.tileSpacing) {
                ForEach(bookmarks) { bookmark in
                    bookmarkItem(bookmark, tint: tint)
                }
            }
        } else {
            HomelabPanel {
                PanelRows(bookmarks) { bookmark in
                    bookmarkItem(bookmark, tint: tint)
                }
            }
        }
    }

    private func bookmarkItem(_ bookmark: Bookmark, tint: Color) -> some View {
        BookmarkRow(bookmark: bookmark, accentColor: tint, isGrid: isGridView).contextMenu {
            Button {
                editingBookmark = bookmark
            } label: {
                Label(localizer.t.bookmarkEdit, systemImage: "pencil")
            }
            Button(role: .destructive) {
                bookmarkManager.deleteBookmark(bookmark)
            } label: {
                Label(localizer.t.delete, systemImage: "trash")
            }
        }
    }

    private func categoryHeader(_ category: BookmarkCategory, visibleCount: Int, isCollapsed: Bool, onToggle: @escaping () -> Void) -> some View {
        HStack(spacing: AppTheme.tileSpacing) {
            Button(action: onToggle) {
                HStack(spacing: AppTheme.tileSpacing) {
                    Image(systemName: categoryIcon(category))
                        .font(.subheadline)
                        .foregroundStyle(category.categoryColor)
                        .frame(width: 24)
                        .accessibilityHidden(true)
                    Text(category.name)
                        .font(.headline)
                        .foregroundStyle(AppTheme.text)
                        .lineLimit(1)
                    HeaderCount(value: visibleCount)
                    Image(systemName: "chevron.down")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AppTheme.textMuted)
                        .rotationEffect(.degrees(isCollapsed ? -90 : 0))
                        .accessibilityHidden(true)
                }
                .frame(maxWidth: .infinity, minHeight: AppTheme.minTarget, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(category.name)
            .accessibilityValue(String(visibleCount))
            .accessibilityHint(isCollapsed ? localizer.t.bookmarkExpandCategory : localizer.t.bookmarkCollapseCategory)

            Menu {
                Button {
                    preselectedCategoryIdForNewBookmark = category.id
                    showingAddBookmark = true
                } label: {
                    Label(localizer.t.bookmarkAdd, systemImage: "plus")
                }
                Button {
                    editingCategory = category
                } label: {
                    Label(localizer.t.categoryEdit, systemImage: "pencil")
                }
                Button(role: .destructive) {
                    categoryToDelete = category
                } label: {
                    Label(localizer.t.delete, systemImage: "trash")
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.body)
                    .foregroundStyle(AppTheme.textMuted)
                    .frame(width: AppTheme.minTarget, height: AppTheme.minTarget)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(localizer.t.categoryActions)
        }
    }

    private func categoryIcon(_ category: BookmarkCategory) -> String {
        guard let icon = category.icon, !icon.isEmpty else { return "folder.fill" }
        return icon
    }
}

// MARK: - BookmarkRow

struct BookmarkRow: View {
    let bookmark: Bookmark
    var accentColor: Color = AppTheme.info
    var isGrid: Bool

    var body: some View {
        Button {
            openBookmark(bookmark)
        } label: {
            if isGrid {
                gridLayout
            } else {
                listLayout
            }
        }
        .buttonStyle(.plain)
    }

    private var gridLayout: some View {
        VStack(alignment: .leading, spacing: AppTheme.tileSpacing) {
            HStack(alignment: .top) {
                iconTile
                Spacer()
                openMark
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(bookmark.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(AppTheme.text)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                if let domain = bookmark.domain {
                    Text(domain)
                        .font(.caption)
                        .foregroundStyle(AppTheme.textMuted)
                        .lineLimit(1)
                }
            }
            if !bookmark.tags.isEmpty {
                tagsView
            }
        }
        .padding(AppTheme.innerPadding)
        .frame(maxWidth: .infinity, minHeight: 128, alignment: .topLeading)
        .panelSurface()
        .contentShape(Rectangle())
    }

    private var iconTile: some View {
        iconView.frame(width: 40, height: 40).iconTileBackground().accessibilityHidden(true)
    }

    private var openMark: some View {
        Image(systemName: "arrow.up.right")
            .font(.caption.weight(.semibold))
            .foregroundStyle(AppTheme.textMuted)
            .accessibilityHidden(true)
    }

    private var listLayout: some View {
        HStack(spacing: AppTheme.innerPadding) {
            iconTile
            VStack(alignment: .leading, spacing: 2) {
                Text(bookmark.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(AppTheme.text)
                    .lineLimit(1)
                if let desc = bookmark.description, !desc.isEmpty {
                    Text(desc)
                        .font(.caption)
                        .foregroundStyle(AppTheme.textMuted)
                        .lineLimit(1)
                }
                if let domain = bookmark.domain {
                    Text(domain)
                        .font(.caption)
                        .foregroundStyle(AppTheme.textMuted)
                        .lineLimit(1)
                }
                if !bookmark.tags.isEmpty {
                    tagsView.padding(.top, 4)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            openMark
        }
        .padding(.vertical, AppTheme.tileSpacing)
        .contentShape(Rectangle())
    }

    private var tagsView: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 4) {
                ForEach(bookmark.tags, id: \.self) { tag in
                    Tag(tag)
                }
            }
        }
    }

    @ViewBuilder
    private var iconView: some View {
        switch bookmark.iconType {
        case .systemSymbol:
            if let customImage = bookmark.customImageUrl {
                AsyncImage(url: customImage) { phase in
                    switch phase {
                    case .success(let image):
                        image
                            .resizable()
                            .scaledToFit()
                    case .failure:
                        legacySymbolFallback
                    default:
                        Color.clear
                    }
                }
                .frame(width: 24, height: 24)
                .clipShape(RoundedRectangle(cornerRadius: AppTheme.markRadius, style: .continuous))
            } else {
                legacySymbolFallback
            }

        case .selfhst:
            if let selfhstUrl = bookmark.selfhstIconUrl {
                AsyncImage(url: selfhstUrl) { phase in
                    switch phase {
                    case .success(let image):
                        image
                            .resizable()
                            .scaledToFit()
                    case .failure:
                        Image(systemName: "bookmark.fill")
                            .font(.body)
                            .foregroundStyle(accentColor)
                    default:
                        Color.clear
                    }
                }
                .frame(width: 24, height: 24)
                .clipShape(RoundedRectangle(cornerRadius: AppTheme.markRadius, style: .continuous))
            } else {
                Image(systemName: "bookmark.fill")
                    .font(.body)
                    .foregroundStyle(accentColor)
            }

        case .favicon:
            if !bookmark.faviconCandidates.isEmpty {
                MultiSourceBookmarkIconView(urls: bookmark.faviconCandidates, fallbackSystemImage: "globe", tint: accentColor)
                    .id(bookmark.faviconCandidates.map(\.absoluteString).joined(separator: "|"))
            } else {
                Image(systemName: "globe")
                    .font(.body)
                    .foregroundStyle(accentColor)
            }
        }
    }

    private var legacySymbolFallback: some View {
        let legacyValue = bookmark.iconValue.trimmingCharacters(in: .whitespacesAndNewlines)
        let systemName: String
        if legacyValue.isEmpty {
            systemName = "photo"
        } else if Bookmark.normalizeRemoteImageUrl(legacyValue) != nil {
            // URL-based custom icon failed to load: keep a deterministic fallback symbol.
            systemName = "photo"
        } else {
            // Backward compatibility for old bookmarks that used SF Symbol names.
            systemName = legacyValue
        }

        return Image(systemName: systemName)
            .font(.body)
            .foregroundStyle(accentColor)
    }

    private func openBookmark(_ bookmark: Bookmark) {
        let raw = bookmark.url.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalized = raw.lowercased().hasPrefix("http") ? raw : "https://\(raw)"
        if let url = URL(string: normalized) {
            UIApplication.shared.open(url)
        }
    }
}

private struct MultiSourceBookmarkIconView: View {
    let urls: [URL]
    let fallbackSystemImage: String
    let tint: Color

    @State private var index: Int = 0

    var body: some View {
        ZStack {
            if urls.indices.contains(index) {
                AsyncImage(url: urls[index]) { phase in
                    switch phase {
                    case .success(let image):
                        image
                            .resizable()
                            .scaledToFit()
                    case .failure:
                        if index < urls.count - 1 {
                            Color.clear
                                .onAppear {
                                    index += 1
                                }
                        } else {
                            fallbackView
                        }
                    default:
                        Color.clear
                    }
                }
                .id(index)
            } else {
                fallbackView
            }
        }
        .frame(width: 24, height: 24)
        .clipShape(RoundedRectangle(cornerRadius: AppTheme.markRadius, style: .continuous))
    }

    private var fallbackView: some View {
        Image(systemName: fallbackSystemImage)
            .font(.body)
            .foregroundStyle(tint)
    }
}

private struct BookmarksReorderView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(Localizer.self) private var localizer
    @Bindable var bookmarkManager: BookmarkManager

    @State private var editMode: EditMode = .active
    @State private var draggedBookmarkId: UUID?

    var body: some View {
        NavigationStack {
            List {
                ForEach(bookmarkManager.categories) { category in
                    Section {
                        ForEach(bookmarkManager.getBookmarks(for: category.id)) { bookmark in
                            HStack(spacing: 10) {
                                Text(bookmark.title)
                                    .font(.subheadline)
                                    .foregroundStyle(AppTheme.text)
                                    .lineLimit(1)
                                Tag(localizer.t.bookmarkReorderBookmarkLabel)
                                Spacer()

                                if bookmarkManager.categories.count > 1 {
                                    Menu {
                                        ForEach(bookmarkManager.categories.filter { $0.id != category.id }) { targetCategory in
                                            Button {
                                                bookmarkManager.moveBookmarkToCategory(bookmark, targetCategoryId: targetCategory.id)
                                            } label: {
                                                Label(targetCategory.name, systemImage: "folder")
                                            }
                                        }
                                    } label: {
                                        Image(systemName: "folder.badge.plus").font(.subheadline).foregroundStyle(AppTheme.accent).frame(width: AppTheme.minTarget, height: AppTheme.minTarget).contentShape(Rectangle())
                                    }
                                    .accessibilityLabel(localizer.t.bookmarkMoveToCategory)
                                }
                            }
                            .listRowBackground(AppTheme.surface)
                            .onDrag {
                                draggedBookmarkId = bookmark.id
                                return NSItemProvider(object: bookmark.id.uuidString as NSString)
                            }
                            .onDrop(of: [.text], isTargeted: nil) { _ in
                                guard let draggedId = draggedBookmarkId else { return false }
                                bookmarkManager.moveBookmark(draggedId: draggedId, to: bookmark.id)
                                draggedBookmarkId = nil
                                return true
                            }
                        }
                        .onMove { source, destination in
                            bookmarkManager.moveBookmark(categoryId: category.id, from: source, to: destination)
                        }
                    } header: {
                        HStack(spacing: 8) {
                            if let icon = category.icon, !icon.isEmpty {
                                Image(systemName: icon)
                                    .foregroundStyle(category.categoryColor)
                            }
                            Text(category.name)
                                .font(.headline)
                                .foregroundStyle(AppTheme.text)
                            Tag(localizer.t.bookmarkReorderCategoryLabel)

                            Spacer()

                            if let categoryIndex = bookmarkManager.categories.firstIndex(where: { $0.id == category.id }) {
                                Button {
                                    moveCategory(categoryIndex, by: -1)
                                } label: {
                                    Image(systemName: "chevron.up").font(.subheadline.weight(.semibold)).foregroundStyle(AppTheme.accent).frame(width: 40, height: AppTheme.minTarget).contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(localizer.t.settingsMoveUp)
                                .disabled(categoryIndex == 0)
                                .opacity(categoryIndex == 0 ? 0.3 : 0.85)

                                Button {
                                    moveCategory(categoryIndex, by: 1)
                                } label: {
                                    Image(systemName: "chevron.down").font(.subheadline.weight(.semibold)).foregroundStyle(AppTheme.accent).frame(width: 40, height: AppTheme.minTarget).contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(localizer.t.settingsMoveDown)
                                .disabled(categoryIndex == bookmarkManager.categories.count - 1)
                                .opacity(categoryIndex == bookmarkManager.categories.count - 1 ? 0.3 : 0.85)
                            }
                        }
                        .textCase(nil)
                        .onDrop(of: [.text], isTargeted: nil) { _ in
                            guard let draggedId = draggedBookmarkId,
                                  let dragged = bookmarkManager.bookmarks.first(where: { $0.id == draggedId }) else { return false }
                            bookmarkManager.moveBookmarkToCategory(dragged, targetCategoryId: category.id)
                            draggedBookmarkId = nil
                            return true
                        }
                    }
                }
                .onMove { source, destination in
                    bookmarkManager.moveCategory(from: source, to: destination)
                }
            }
            .listStyle(.insetGrouped)
            .pageBackground()
            .environment(\.editMode, $editMode)
            .navigationTitle(localizer.t.bookmarkReorder)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(localizer.t.close) {
                        dismiss()
                    }
                }
            }
        }
    }

    private func moveCategory(_ currentIndex: Int, by direction: Int) {
        let newIndex = currentIndex + direction
        guard newIndex >= 0, newIndex < bookmarkManager.categories.count else { return }

        let source = IndexSet(integer: currentIndex)
        let destination = direction > 0 ? newIndex + 1 : newIndex
        bookmarkManager.moveCategory(from: source, to: destination)
    }

}
