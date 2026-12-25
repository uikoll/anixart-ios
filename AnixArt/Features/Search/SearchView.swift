// language: Swift 5.9, file: SearchView.swift, target: iOS 16+
import SwiftUI

enum SearchScope: String, CaseIterable, Identifiable {
    case releases = "Релизы"
    case collections = "Коллекции"
    case channels = "Каналы"
    case profiles = "Профили"
    case articles = "Записи"
    var id: String { rawValue }
}

struct SearchView: View {
    @EnvironmentObject private var session: Session
    @Environment(\.palette) private var p
    @Environment(\.dismiss) private var dismiss

    @State private var query = ""
    @State private var debounced = ""
    @State private var scope: SearchScope = .releases
    @State private var history: [String] = Prefs.searchHistory
    @FocusState private var focused: Bool

    var body: some View {
        VStack(spacing: 0) {
            searchBar
            scopeChips
            Divider().background(p.separator)
            if debounced.isEmpty {
                historyView
            } else {
                resultsView
                    .id("\(scope.rawValue)|\(debounced)")
            }
        }
        .background(p.bg.ignoresSafeArea())
        .navigationBarHidden(true)
        .onAppear {
            history = Prefs.searchHistory
            if query.isEmpty {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { focused = true }
            }
        }
        .task(id: query) {
            let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
            if q.isEmpty {
                debounced = ""
                return
            }
            try? await Task.sleep(nanoseconds: 380_000_000)
            guard !Task.isCancelled else { return }
            debounced = q
        }
    }

    private var searchBar: some View {
        HStack(spacing: 6) {
            Button { dismiss() } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(p.textPrimary)
                    .frame(width: 40, height: 44)
            }
            .buttonStyle(PressableStyle())

            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 15))
                    .foregroundColor(p.textSecondary)
                TextField("Поиск аниме", text: $query)
                    .font(.system(size: 16))
                    .foregroundColor(p.textPrimary)
                    .focused($focused)
                    .submitLabel(.search)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .onSubmit { submit() }
                if !query.isEmpty {
                    Button {
                        query = ""
                        debounced = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill").font(.system(size: 15)).foregroundColor(p.textTertiary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 12)
            .frame(height: 44)
            .background(p.secondaryBg, in: Capsule())
            .overlay(Capsule().stroke(p.separator, lineWidth: 0.6))
        }
        .padding(.leading, 6)
        .padding(.trailing, 14)
        .padding(.vertical, 6)
    }

    private var scopeChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(SearchScope.allCases) { s in
                    let active = scope == s
                    Button {
                        scope = s
                    } label: {
                        Text(s.rawValue)
                            .font(.system(size: 13, weight: active ? .semibold : .medium))
                            .foregroundColor(active ? p.textPrimary : p.textSecondary)
                            .padding(.horizontal, 13).frame(height: 34)
                            .background(Capsule().fill(active ? p.navActivePill : p.secondaryBg))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
        }
        .padding(.bottom, 8)
    }

    private var historyView: some View {
        ScrollView {
            if history.isEmpty {
                EmptyStateView(icon: "clock", title: "История поиска пуста", message: "Введите название релиза, коллекции, канала или логин пользователя")
                    .frame(minHeight: 320)
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        Text("История поиска").font(.system(size: 14, weight: .semibold)).foregroundColor(p.textSecondary)
                        Spacer()
                        Button("Очистить") {
                            Prefs.searchHistory = []
                            history = []
                        }
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(p.accent)
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
                    .padding(.bottom, 4)
                    ForEach(history, id: \.self) { h in
                        Button {
                            query = h
                            debounced = h
                            Prefs.addSearchHistory(h)
                            history = Prefs.searchHistory
                            focused = false
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: "clock.arrow.circlepath").font(.system(size: 14)).foregroundColor(p.textTertiary)
                                Text(h).font(.system(size: 15)).foregroundColor(p.textPrimary).lineLimit(1)
                                Spacer()
                                Image(systemName: "arrow.up.left").font(.system(size: 11, weight: .semibold)).foregroundColor(p.textTertiary)
                            }
                            .padding(.horizontal, 16).padding(.vertical, 12)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var resultsView: some View {
        switch scope {
        case .releases:
            SearchReleasesPane(query: debounced)
        case .collections:
            SearchCollectionsPane(query: debounced)
        case .channels:
            SearchChannelsPane(query: debounced)
        case .profiles:
            SearchProfilesPane(query: debounced)
        case .articles:
            SearchArticlesPane(query: debounced)
        }
    }

    private func submit() {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard q.count >= 2 else { return }
        Prefs.addSearchHistory(q)
        history = Prefs.searchHistory
        debounced = q
        focused = false
    }
}

// MARK: - Result panes

struct SearchReleasesPane: View {
    let query: String
    @StateObject private var feed: PagedFeed<Release>

    init(query: String) {
        self.query = query
        _feed = StateObject(wrappedValue: PagedFeed<Release>(source: { page in
            try await APIClient.shared.searchReleases(page: page, query: query)
        }))
    }

    var body: some View {
        PagedReleasesView(feed: feed, emptyTitle: "По Вашему запросу ничего не найдено", emptyMessage: "Попробуйте изменить запрос или поискать в другом разделе")
    }
}

struct SearchCollectionsPane: View {
    let query: String
    @StateObject private var feed: PagedFeed<Collection>

    init(query: String) {
        self.query = query
        _feed = StateObject(wrappedValue: PagedFeed<Collection>(source: { page in
            try await APIClient.shared.searchCollections(page: page, query: query)
        }))
    }

    var body: some View {
        PagedCollectionsView(feed: feed, emptyTitle: "Коллекции не найдены")
    }
}

struct SearchProfilesPane: View {
    let query: String
    @StateObject private var feed: PagedFeed<ProfileFull>

    init(query: String) {
        self.query = query
        _feed = StateObject(wrappedValue: PagedFeed<ProfileFull>(source: { page in
            try await APIClient.shared.searchProfiles(page: page, query: query)
        }))
    }

    var body: some View {
        PagedProfilesView(feed: feed, emptyTitle: "Пользователи не найдены")
    }
}

struct SearchArticlesPane: View {
    let query: String
    @StateObject private var feed: PagedFeed<Article>

    init(query: String) {
        self.query = query
        _feed = StateObject(wrappedValue: PagedFeed<Article>(source: { page in
            try await APIClient.shared.searchArticles(page: page, query: query)
        }))
    }

    var body: some View {
        PagedArticlesView(feed: feed, emptyTitle: "Записи не найдены")
    }
}

struct SearchChannelsPane: View {
    let query: String
    @EnvironmentObject private var session: Session
    @Environment(\.palette) private var p
    @StateObject private var feed: PagedFeed<Channel>
    @State private var busyIds: Set<Int> = []

    init(query: String) {
        self.query = query
        _feed = StateObject(wrappedValue: PagedFeed<Channel>(source: { page in
            try await APIClient.shared.searchChannels(page: page, query: query)
        }))
    }

    var body: some View {
        ScrollView {
            if feed.isLoading && feed.items.isEmpty {
                LoadingView(text: "Ищем каналы...").frame(minHeight: 300)
            } else if let err = feed.error, feed.items.isEmpty {
                ErrorRetryView(message: err) { Task { await feed.reload() } }.frame(minHeight: 300)
            } else if feed.items.isEmpty && feed.loadedOnce {
                EmptyStateView(icon: "megaphone", title: "Каналы не найдены").frame(minHeight: 300)
            } else {
                LazyVStack(spacing: 0) {
                    ForEach(feed.items) { ch in
                        HStack(spacing: 8) {
                            NavigationLink(value: Route.channel(ch.id)) {
                                HStack(spacing: 10) {
                                    AvatarView(url: ch.avatar, size: 44)
                                    VStack(alignment: .leading, spacing: 2) {
                                        HStack(spacing: 4) {
                                            Text(ch.title).font(.system(size: 15, weight: .semibold)).foregroundColor(p.textPrimary).lineLimit(1)
                                            if ch.isVerified { Image(systemName: "checkmark.seal.fill").font(.system(size: 11)).foregroundColor(p.link) }
                                        }
                                        Text("\(formatCount(ch.subscriberCount)) подписчиков").font(.system(size: 12)).foregroundColor(p.textSecondary)
                                    }
                                    Spacer(minLength: 0)
                                }
                                .padding(.vertical, 10)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            if session.isAuthorized {
                                Button {
                                    Task { await toggle(ch) }
                                } label: {
                                    if busyIds.contains(ch.id) { ProgressView().tint(p.accent) }
                                    else {
                                        Text(ch.isSubscribed ? "Отписаться" : "Подписаться")
                                            .font(.system(size: 12, weight: .semibold))
                                            .foregroundColor(ch.isSubscribed ? p.textSecondary : p.accent)
                                            .padding(.horizontal, 10).frame(height: 32)
                                            .background(Capsule().fill(ch.isSubscribed ? p.secondaryBg : p.accentSoft))
                                    }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 16)
                        .onAppear { Task { await feed.loadMoreIfNeeded(current: ch) } }
                        Divider().background(p.separator).padding(.leading, 70)
                    }
                }
                LoadingMoreRow(isLoading: feed.isLoadingMore)
            }
        }
        .refreshable { await feed.reload() }
        .task { await feed.loadFirstIfNeeded() }
    }

    private func toggle(_ ch: Channel) async {
        guard session.requireAuth(reason: "Войдите, чтобы подписываться на каналы") else { return }
        busyIds.insert(ch.id)
        do {
            _ = try await APIClient.shared.subscribeChannel(id: ch.id, subscribe: !ch.isSubscribed)
            await feed.reload()
        } catch { session.handleError(error) }
        busyIds.remove(ch.id)
    }
}
