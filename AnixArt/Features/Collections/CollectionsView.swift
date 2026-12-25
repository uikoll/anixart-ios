// language: Swift 5.9, file: CollectionsView.swift, target: iOS 16+
import SwiftUI

// MARK: - Hub

struct CollectionsHubView: View {
    @EnvironmentObject private var session: Session
    @Environment(\.palette) private var p
    @State private var hub: JSON?
    @State private var loading = true
    @State private var error: String?
    @State private var showCreate = false

    var body: some View {
        ScrollView {
            if loading && hub == nil {
                LoadingView(text: "Загружаем коллекции...").frame(minHeight: 400)
            } else if let error, hub == nil {
                ErrorRetryView(message: error) { Task { await load() } }.frame(minHeight: 400)
            } else if let hub {
                VStack(alignment: .leading, spacing: 22) {
                    let my = hub.arr("my").filter { $0.int("id") != 0 }.map { Collection($0) }
                    let recommended = hub.arr("recommended").filter { $0.int("id") != 0 }.map { Collection($0) }
                    let weekly = hub.arr("weekly").filter { $0.int("id") != 0 }.map { Collection($0) }

                    section(title: "Созданные вами", collections: my, seeAll: nil)
                    if my.isEmpty {
                        Button {
                            if session.requireAuth(reason: "Войдите, чтобы создавать коллекции") { showCreate = true }
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: "plus.circle.fill").font(.system(size: 20)).foregroundColor(p.accent)
                                Text("Создать свою коллекцию").font(.system(size: 14, weight: .medium)).foregroundColor(p.textPrimary)
                                Spacer()
                            }
                            .padding(14)
                            .background(p.secondaryBg, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .padding(.horizontal, 16)
                        }
                        .buttonStyle(.plain)
                    }
                    if !recommended.isEmpty {
                        section(title: "Под ваш вкус", collections: recommended, seeAll: nil)
                    }
                    section(title: "Популярные за неделю", collections: weekly, seeAll: Route.collectionsList(title: "Популярные за неделю", whereId: 0, sort: 0))
                    NavigationLink(value: Route.collectionsList(title: "Все коллекции", whereId: 0, sort: 0)) {
                        HStack {
                            Image(systemName: "rectangle.stack").foregroundColor(p.accent)
                            Text("Все коллекции").font(.system(size: 15, weight: .medium)).foregroundColor(p.textPrimary)
                            Spacer()
                            Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundColor(p.textTertiary)
                        }
                        .padding(14)
                        .background(p.secondaryBg, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .padding(.horizontal, 16)
                    }
                    .buttonStyle(.plain)
                    NavigationLink(value: Route.collectionsList(title: "Избранные коллекции", whereId: 1, sort: 0)) {
                        HStack {
                            Image(systemName: "heart").foregroundColor(Color(hex: 0xFFD468))
                            Text("Избранные коллекции").font(.system(size: 15, weight: .medium)).foregroundColor(p.textPrimary)
                            Spacer()
                            Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundColor(p.textTertiary)
                        }
                        .padding(14)
                        .background(p.secondaryBg, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .padding(.horizontal, 16)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.vertical, 10)
            }
        }
        .refreshable { await load() }
        .background(p.bg.ignoresSafeArea())
        .navigationTitle("Коллекции")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    if session.requireAuth(reason: "Войдите, чтобы создавать коллекции") { showCreate = true }
                } label: {
                    Image(systemName: "plus").font(.system(size: 16, weight: .semibold)).foregroundColor(p.accent)
                }
            }
        }
        .task { if hub == nil { await load() } }
        .sheet(isPresented: $showCreate) {
            CollectionEditorView(existing: nil, presetReleases: []) { _ in Task { await load() } }
        }
    }

    private func load() async {
        if hub == nil { loading = true }
        error = nil
        do {
            hub = try await APIClient.shared.collectionHub()
            loading = false
        } catch {
            loading = false
            self.error = errorMessage(error)
        }
    }

    @ViewBuilder
    private func section(title: String, collections: [Collection], seeAll: Route?) -> some View {
        if !collections.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(title).font(.system(size: 18, weight: .bold)).foregroundColor(p.textPrimary)
                    Spacer()
                    if let seeAll {
                        NavigationLink(value: seeAll) {
                            HStack(spacing: 2) {
                                Text("Показать все").font(.system(size: 13, weight: .medium))
                                Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold))
                            }
                            .foregroundColor(p.accent)
                        }
                    }
                }
                .padding(.horizontal, 16)
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(alignment: .top, spacing: 12) {
                        ForEach(collections) { c in
                            NavigationLink(value: Route.collection(c.id)) {
                                CollectionCardView(collection: c).frame(width: 190)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 16)
                }
            }
        }
    }
}

// MARK: - Collections list (all / favorites)

struct CollectionsListView: View {
    let title: String
    let whereId: Int
    let sort: Int
    @Environment(\.palette) private var p
    @State private var feed: PagedFeed<Collection>?

    var body: some View {
        Group {
            if let feed {
                PagedCollectionsView(feed: feed)
            } else {
                LoadingView()
            }
        }
        .background(p.bg.ignoresSafeArea())
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if feed == nil {
                if whereId == 1 {
                    feed = PagedFeed<Collection>(source: { page in try await APIClient.shared.favoriteCollections(page: page) })
                } else {
                    feed = PagedFeed<Collection>(source: { page in
                        try await APIClient.shared.collections(page: page, previousPage: page - 1, where: whereId, sort: sort)
                    })
                }
            }
        }
    }
}

// MARK: - Collection page

struct CollectionView: View {
    let collectionId: Int
    @EnvironmentObject private var session: Session
    @Environment(\.palette) private var p
    @Environment(\.dismiss) private var dismiss

    @State private var collection: Collection?
    @State private var releases: [Release] = []
    @State private var loading = true
    @State private var error: String?
    @State private var page = 1
    @State private var hasMore = true
    @State private var loadingMore = false
    @State private var editing = false
    @State private var showDeleteConfirm = false
    @State private var shareItem: ShareSheetItem?
    @State private var externalURL: URL?

    private var isOwner: Bool {
        session.isAuthorized && collection?.creator?.id == session.profileId
    }

    var body: some View {
        ScrollView {
            if loading && collection == nil {
                LoadingView().frame(minHeight: 500)
            } else if let error, collection == nil {
                ErrorRetryView(message: error) { Task { await load() } }.frame(minHeight: 500)
            } else if let c = collection {
                VStack(alignment: .leading, spacing: 18) {
                    hero(c)
                    if !c.description.isEmpty {
                        ExpandableText(text: c.description).padding(.horizontal, 16)
                    }
                    if !releases.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Релизы").font(.system(size: 19, weight: .bold)).foregroundColor(p.textPrimary).padding(.horizontal, 16)
                            LazyVStack(spacing: 0) {
                                ForEach(releases) { r in
                                    NavigationLink(value: Route.release(r.id)) { ReleaseRow(release: r) }.buttonStyle(.plain)
                                        .padding(.horizontal, 16)
                                        .onAppear {
                                            if r.id == releases.last?.id { Task { await loadMore() } }
                                        }
                                    Divider().background(p.separator).padding(.horizontal, 16)
                                }
                            }
                            LoadingMoreRow(isLoading: loadingMore)
                        }
                    } else {
                        EmptyStateView(icon: "rectangle.stack", title: "В коллекции пока нет релизов")
                    }
                }
                .padding(.bottom, 24)
            }
        }
        .refreshable { await load() }
        .background(p.bg.ignoresSafeArea())
        .navigationTitle(collection?.title ?? "Коллекция")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("Поделиться") {
                        shareItem = ShareSheetItem(text: collection?.title ?? "", url: URL(string: "https://anixart.tv/collection/\(collectionId)"))
                    }
                    Button("Скопировать ссылку") {
                        UIPasteboard.general.string = "https://anixart.tv/collection/\(collectionId)"
                        session.showToast("Ссылка скопирована")
                    }
                    if isOwner {
                        Button("Редактировать") { editing = true }
                        Button("Удалить", role: .destructive) { showDeleteConfirm = true }
                    }
                } label: {
                    Image(systemName: "ellipsis").font(.system(size: 16, weight: .semibold)).foregroundColor(p.textPrimary)
                }
            }
        }
        .task { if collection == nil { await load() } }
        .sheet(isPresented: $editing) {
            if let c = collection {
                CollectionEditorView(existing: c, presetReleases: releases) { _ in Task { await load() } }
            }
        }
        .sheet(item: $shareItem) { item in
            ShareSheet(items: item.items)
        }
        .confirmationDialog("Удалить коллекцию?", isPresented: $showDeleteConfirm, titleVisibility: .visible) {
            Button("Удалить", role: .destructive) { deleteCollection() }
            Button("Отмена", role: .cancel) {}
        }
    }

    private func hero(_ c: Collection) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            ZStack(alignment: .topTrailing) {
                RemoteImage(url: c.image)
                    .frame(maxWidth: .infinity)
                    .frame(height: 200)
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                if c.isPrivate {
                    Label("Приватная", systemImage: "lock.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 9).padding(.vertical, 5)
                        .background(Capsule().fill(Color.black.opacity(0.55)))
                        .padding(10)
                }
            }
            .padding(.horizontal, 16)

            Text(c.title)
                .font(.system(size: 22, weight: .bold))
                .foregroundColor(p.textPrimary)
                .padding(.horizontal, 16)

            if let creator = c.creator {
                NavigationLink(value: Route.profile(creator.id)) {
                    HStack(spacing: 8) {
                        AvatarView(url: creator.avatar, size: 30)
                        Text(creator.login).font(.system(size: 14, weight: .medium)).foregroundColor(p.textPrimary)
                        Spacer()
                        Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).foregroundColor(p.textTertiary)
                    }
                    .padding(.horizontal, 16)
                }
                .buttonStyle(.plain)
            }

            Text("\(c.releaseCount) релизов · изменена \(timeAgo(c.lastUpdateDate)) · создана \(formatDate(c.creationDate, "d MMM yyyy"))")
                .font(.system(size: 12))
                .foregroundColor(p.textSecondary)
                .padding(.horizontal, 16)

            HStack(spacing: 10) {
                Button {
                    toggleFavorite(c)
                } label: {
                    tile(icon: c.isFavorite ? "heart.fill" : "heart", text: "\(c.favoritesCount)", active: c.isFavorite, tint: Color(hex: 0xFFD468))
                }
                .buttonStyle(.plain)
                NavigationLink(value: Route.comments(.collection, collectionId, "Комментарии")) {
                    tile(icon: "bubble.right", text: "\(c.commentCount)", active: false, tint: p.textPrimary)
                }
                .buttonStyle(.plain)
                Button {
                    shareItem = ShareSheetItem(text: c.title, url: URL(string: "https://anixart.tv/collection/\(collectionId)"))
                } label: {
                    tile(icon: "square.and.arrow.up", text: "Поделиться", active: false, tint: p.textPrimary)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 16)
        }
    }

    private func tile(icon: String, text: String, active: Bool, tint: Color) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon).font(.system(size: 14, weight: .medium))
            Text(text).font(.system(size: 13, weight: .medium))
        }
        .foregroundColor(active ? p.accent : p.textPrimary)
        .padding(.horizontal, 12)
        .frame(height: 42)
        .frame(maxWidth: .infinity)
        .background(p.secondaryBg, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func toggleFavorite(_ c: Collection) {
        guard session.requireAuth(reason: "Войдите, чтобы добавлять коллекции в избранное") else { return }
        Task {
            do {
                if c.isFavorite { _ = try await APIClient.shared.collectionFavoriteDelete(id: collectionId) }
                else { _ = try await APIClient.shared.collectionFavoriteAdd(id: collectionId) }
                await load()
            } catch { session.handleError(error) }
        }
    }

    private func deleteCollection() {
        Task {
            do {
                _ = try await APIClient.shared.deleteCollection(id: collectionId)
                session.showToast("Коллекция удалена")
                dismiss()
            } catch { session.handleError(error) }
        }
    }

    private func load() async {
        if collection == nil { loading = true }
        error = nil
        do {
            let j = try await APIClient.shared.collection(id: collectionId)
            collection = Collection(j["collection"])
            let r = try await APIClient.shared.collectionReleases(id: collectionId, page: 0)
            releases = r.items
            page = 0
            hasMore = r.hasMore
            loading = false
        } catch {
            loading = false
            self.error = errorMessage(error)
        }
    }

    private func loadMore() async {
        guard hasMore, !loadingMore, collection != nil else { return }
        loadingMore = true
        do {
            let r = try await APIClient.shared.collectionReleases(id: collectionId, page: page + 1)
            let existing = Set(releases.map { $0.id })
            let fresh = r.items.filter { !existing.contains($0.id) }
            releases.append(contentsOf: fresh)
            page += 1
            hasMore = r.hasMore && !fresh.isEmpty
        } catch { hasMore = false }
        loadingMore = false
    }
}

// MARK: - Collection editor

struct CollectionEditorView: View {
    @EnvironmentObject private var session: Session
    @Environment(\.palette) private var p
    @Environment(\.dismiss) private var dismiss

    let existing: Collection?
    let onSaved: (Collection?) -> Void
    private let initialReleaseIds: [Int]
    @State private var titleText: String
    @State private var descriptionText: String
    @State private var isPrivate: Bool
    @State private var selected: [Release]
    @State private var pickerShown = false
    @State private var busy = false
    @State private var error: String?
    @State private var showDeleteConfirm = false
    @State private var saved = false

    init(existing: Collection?, presetReleases: [Release], onSaved: @escaping (Collection?) -> Void) {
        self.existing = existing
        self.onSaved = onSaved
        self.initialReleaseIds = presetReleases.map { $0.id }
        self._titleText = State(initialValue: existing?.title ?? "")
        self._descriptionText = State(initialValue: existing?.description ?? "")
        self._isPrivate = State(initialValue: existing?.isPrivate ?? false)
        self._selected = State(initialValue: presetReleases.filter { $0.id != 0 })
    }

    private var canSave: Bool {
        let t = titleText.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.count >= 10 && t.count <= 60 && !selected.isEmpty && !busy
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let error { ErrorBanner(message: error) }

                    VStack(alignment: .leading, spacing: 6) {
                        Text("Название").font(.system(size: 13, weight: .medium)).foregroundColor(p.textSecondary)
                        TextField("От 10 до 60 символов", text: $titleText)
                            .textFieldStyle(AnixTextFieldStyle())
                        Text("\(titleText.count) / 60").font(.system(size: 11)).foregroundColor(p.textTertiary).frame(maxWidth: .infinity, alignment: .trailing)
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text("Описание").font(.system(size: 13, weight: .medium)).foregroundColor(p.textSecondary)
                        TextEditor(text: $descriptionText)
                            .font(.system(size: 15))
                            .foregroundColor(p.textPrimary)
                            .scrollContentBackground(.hidden)
                            .padding(8)
                            .frame(minHeight: 130)
                            .background(p.secondaryBg, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }

                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Приватная").font(.system(size: 15, weight: .medium)).foregroundColor(p.textPrimary)
                            Text("Другие не смогут открыть коллекцию").font(.system(size: 11)).foregroundColor(p.textTertiary)
                        }
                        Spacer()
                        Toggle("", isOn: $isPrivate).labelsHidden().tint(p.accent)
                    }
                    .padding(12)
                    .background(p.secondaryBg, in: RoundedRectangle(cornerRadius: 14, style: .continuous))

                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Релизы").font(.system(size: 16, weight: .bold)).foregroundColor(p.textPrimary)
                            Text("\(selected.count)").font(.system(size: 13, weight: .medium)).foregroundColor(p.textSecondary)
                            Spacer()
                            Button {
                                pickerShown = true
                            } label: {
                                Label("Добавить", systemImage: "plus")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundColor(p.accent)
                            }
                        }
                        if selected.isEmpty {
                            Text("Добавьте хотя бы один релиз").font(.system(size: 13)).foregroundColor(p.textTertiary).padding(.vertical, 10)
                        }
                        ForEach(Array(selected.enumerated()), id: \.element.id) { idx, r in
                            HStack(spacing: 10) {
                                RemoteImage(url: r.image)
                                    .frame(width: 44, height: 64)
                                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                                Text(r.title).font(.system(size: 14, weight: .medium)).foregroundColor(p.textPrimary).lineLimit(2)
                                Spacer()
                                Button {
                                    selected.removeAll { $0.id == r.id }
                                } label: {
                                    Image(systemName: "minus.circle.fill").foregroundColor(p.danger).font(.system(size: 20))
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(8)
                            .background(p.secondaryBg, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                    }

                    if existing != nil {
                        Button("Удалить коллекцию") { showDeleteConfirm = true }
                            .font(.system(size: 14, weight: .medium))
                            .foregroundColor(p.danger)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                    }
                }
                .padding(16)
            }
            .background(p.bg.ignoresSafeArea())
            .navigationTitle(existing == nil ? "Создание коллекции" : "Редактирование коллекции")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Отмена") { dismiss() }.foregroundColor(p.textSecondary)
                }
            }
            .safeAreaInset(edge: .bottom) {
                Button(action: save) {
                    if busy { ProgressView().tint(p.onAccent) } else { Text(existing == nil ? "Создать коллекцию" : "Сохранить") }
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(!canSave)
                .opacity(canSave ? 1 : 0.55)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(p.bg.opacity(0.97))
            }
            .sheet(isPresented: $pickerShown) {
                ReleasePickerSheet(selected: $selected)
            }
            .confirmationDialog("Удалить коллекцию?", isPresented: $showDeleteConfirm, titleVisibility: .visible) {
                Button("Удалить", role: .destructive) { deleteExisting() }
                Button("Отмена", role: .cancel) {}
            }
            .interactiveDismissDisabled(hasChanges && !saved)
        }
    }

    private var hasChanges: Bool {
        guard let e = existing else { return false }
        return e.title != titleText || e.description != descriptionText || e.isPrivate != isPrivate
    }

    private func save() {
        guard canSave else { return }
        busy = true
        error = nil
        let ids = selected.map { $0.id }
        let idsChanged = Set(ids) != Set(initialReleaseIds)
        Task {
            do {
                let j: JSON
                if let e = existing {
                    // Only send the releases list when the selection actually changed, so an
                    // incompletely loaded list can never drop releases on the server.
                    j = try await APIClient.shared.editCollection(id: e.id, title: titleText, description: descriptionText, isPrivate: isPrivate, releaseIds: idsChanged ? ids : nil)
                } else {
                    j = try await APIClient.shared.createCollection(title: titleText, description: descriptionText, isPrivate: isPrivate, releaseIds: ids)
                }
                let savedCollection = j["collection"].objectValue != nil ? Collection(j["collection"]) : nil
                await MainActor.run {
                    busy = false
                    saved = true
                    onSaved(savedCollection)
                    dismiss()
                }
            } catch {
                await MainActor.run {
                    busy = false
                    self.error = errorMessage(error)
                }
            }
        }
    }

    private func deleteExisting() {
        guard let e = existing else { return }
        Task {
            do {
                _ = try await APIClient.shared.deleteCollection(id: e.id)
                await MainActor.run {
                    saved = true
                    onSaved(nil)
                    dismiss()
                }
            } catch { session.handleError(error) }
        }
    }
}

// MARK: - Release picker

struct ReleasePickerSheet: View {
    @Binding var selected: [Release]
    @Environment(\.palette) private var p
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var results: [Release] = []
    @State private var searching = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                TextField("Поиск аниме", text: $query)
                    .textFieldStyle(AnixTextFieldStyle())
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                ScrollView {
                    if searching {
                        LoadingView().frame(height: 160)
                    } else if results.isEmpty {
                        Text(query.isEmpty ? "Введите название релиза" : "Ничего не найдено")
                            .font(.system(size: 14)).foregroundColor(p.textSecondary).padding(.top, 40)
                    } else {
                        LazyVStack(spacing: 0) {
                            ForEach(results) { r in
                                Button { toggle(r) } label: {
                                    HStack(spacing: 10) {
                                        RemoteImage(url: r.image).frame(width: 46, height: 68).clipShape(RoundedRectangle(cornerRadius: 6))
                                        VStack(alignment: .leading, spacing: 3) {
                                            Text(r.title).font(.system(size: 14, weight: .medium)).foregroundColor(p.textPrimary).lineLimit(2).multilineTextAlignment(.leading)
                                            Text("\(r.year) · \(r.categoryName)").font(.system(size: 12)).foregroundColor(p.textSecondary)
                                        }
                                        Spacer()
                                        Image(systemName: isSelected(r) ? "checkmark.circle.fill" : "plus.circle")
                                            .font(.system(size: 22))
                                            .foregroundColor(isSelected(r) ? p.accent : p.textSecondary)
                                    }
                                    .padding(.horizontal, 16).padding(.vertical, 8)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                Divider().background(p.separator).padding(.leading, 72)
                            }
                        }
                    }
                }
            }
            .background(p.bg.ignoresSafeArea())
            .navigationTitle("Добавить релиз")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Готово") { dismiss() }.font(.system(size: 15, weight: .semibold)).foregroundColor(p.accent)
                }
            }
            .task(id: query) {
                let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
                if q.count < 2 { results = []; searching = false; return }
                searching = true
                try? await Task.sleep(nanoseconds: 400_000_000)
                guard !Task.isCancelled else { return }
                do {
                    let r = try await APIClient.shared.searchReleases(page: 1, query: q)
                    if !Task.isCancelled { results = r.items; searching = false }
                } catch {
                    if !Task.isCancelled { results = []; searching = false }
                }
            }
        }
    }

    private func isSelected(_ r: Release) -> Bool {
        selected.contains { $0.id == r.id }
    }

    private func toggle(_ r: Release) {
        if isSelected(r) { selected.removeAll { $0.id == r.id } } else { selected.append(r) }
    }
}

// MARK: - Add-to-collection picker (release page)

struct CollectionPickerSheet: View {
    let releaseId: Int
    var onChanged: (() -> Void)? = nil
    @EnvironmentObject private var session: Session
    @Environment(\.palette) private var p
    @Environment(\.dismiss) private var dismiss
    @State private var collections: [Collection] = []
    @State private var loading = true
    @State private var busyIds: Set<Int> = []
    @State private var showCreate = false
    @State private var error: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                if loading {
                    LoadingView().frame(minHeight: 200)
                } else if collections.isEmpty {
                    EmptyStateView(icon: "rectangle.stack.badge.plus", title: "У вас ещё нет коллекций", message: "Создайте первую коллекцию и добавьте в неё этот релиз", actionTitle: "Создать коллекцию") {
                        showCreate = true
                    }
                } else {
                    VStack(spacing: 8) {
                        if let error { ErrorBanner(message: error).padding(.horizontal, 16) }
                        ForEach(collections) { c in
                            Button { toggle(c) } label: {
                                HStack(spacing: 10) {
                                    RemoteImage(url: c.image)
                                        .frame(width: 68, height: 42)
                                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(c.title).font(.system(size: 14, weight: .medium)).foregroundColor(p.textPrimary).lineLimit(1)
                                        Text("Заполнена: \(c.releaseCount) релизов").font(.system(size: 11)).foregroundColor(p.textTertiary)
                                    }
                                    Spacer()
                                    if busyIds.contains(c.id) {
                                        ProgressView().tint(p.accent)
                                    } else {
                                        Image(systemName: c.hasRelease == true ? "checkmark.square.fill" : "square")
                                            .font(.system(size: 20))
                                            .foregroundColor(c.hasRelease == true ? p.accent : p.textSecondary)
                                    }
                                }
                                .padding(8)
                                .background(p.secondaryBg, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                }
            }
            .background(p.bg.ignoresSafeArea())
            .navigationTitle("Добавить в коллекцию")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Закрыть") { dismiss() }.foregroundColor(p.textSecondary)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showCreate = true
                    } label: {
                        Label("Создать", systemImage: "plus").font(.system(size: 14, weight: .semibold)).foregroundColor(p.accent)
                    }
                }
            }
            .task { await load() }
            .sheet(isPresented: $showCreate) {
                CollectionEditorView(existing: nil, presetReleases: presetArray) { _ in
                    Task { await load() }
                }
            }
        }
    }

    @State private var presetArray: [Release] = []

    private func load() async {
        loading = true
        do {
            if presetArray.isEmpty, let r = try? await APIClient.shared.release(id: releaseId, extended: false) {
                presetArray = [r]
            }
            let r = try await APIClient.shared.collectionMyForRelease(releaseId: releaseId)
            collections = r.items
            loading = false
        } catch let err {
            loading = false
            error = errorMessage(err)
        }
    }

    private func toggle(_ c: Collection) {
        guard !busyIds.contains(c.id) else { return }
        busyIds.insert(c.id)
        Task {
            do {
                if c.hasRelease == true {
                    _ = try await APIClient.shared.collectionMyReleaseRemove(collectionId: c.id, releaseId: releaseId)
                    session.showToast("Убрано из «\(c.title)»")
                } else {
                    _ = try await APIClient.shared.collectionMyReleaseAdd(collectionId: c.id, releaseId: releaseId)
                    session.showToast("Добавлено в «\(c.title)»")
                }
                onChanged?()
                await load()
            } catch let err {
                // codes 5/6 = the release is already in / not in the collection — resync silently
                if let api = err as? APIError, case .server(let code, _) = api, code == 5 || code == 6 {
                    await load()
                    onChanged?()
                } else {
                    session.handleError(err)
                }
            }
            busyIds.remove(c.id)
        }
    }
}
