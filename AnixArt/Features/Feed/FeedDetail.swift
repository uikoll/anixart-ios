import SwiftUI

enum FeedDetail: Hashable {
    case search, channelSearch(Int), subscribers(Int), votes(Int), reposts(Int)
    case suggestions(Int), permissions(Int), blocked(Int), muted, silent

    var title: String {
        switch self {
        case .search: return "Поиск по ленте"
        case .channelSearch: return "Записи канала"
        case .subscribers: return "Подписчики"
        case .votes: return "Оценки"
        case .reposts: return "Репосты"
        case .suggestions: return "Предложенные записи"
        case .permissions: return "Администраторы"
        case .blocked: return "Блоклист канала"
        case .muted: return "Скрытые каналы"
        case .silent: return "Без уведомлений"
        }
    }

    var needsQuery: Bool {
        switch self { case .search, .channelSearch: return true; default: return false }
    }
    var channelId: Int? {
        switch self {
        case .subscribers(let id), .permissions(let id), .blocked(let id), .suggestions(let id): return id
        default: return nil
        }
    }
}

struct FeedDetailView: View {
    let detail: FeedDetail
    @Environment(\.palette) private var p
    @State private var input = ""
    @State private var query = ""
    @State private var scope = 0

    var body: some View {
        VStack {
            if detail == .search {
                Picker("Раздел", selection: $scope) {
                    Text("Записи").tag(0)
                    Text("Каналы").tag(1)
                    Text("Блоги").tag(2)
                }.pickerStyle(.segmented).padding(.horizontal)
            }
            if detail.needsQuery || isSubscribers {
                TextField(isSubscribers ? "Логин подписчика" : "Введите запрос", text: $input)
                    .textInputAutocapitalization(.never).autocorrectionDisabled().textFieldStyle(.roundedBorder)
                    .padding(.horizontal)
            }
            if query.isEmpty && detail.needsQuery {
                Spacer()
                EmptyStateView(icon: "magnifyingglass", title: "Введите запрос", message: nil)
                Spacer()
            } else {
                FeedDetailResults(detail: detail, query: query, scope: scope)
                    .id("\(scope).\(query)")
            }
        }
        .background(p.bg.ignoresSafeArea())
        .navigationTitle(detail.title)
        .navigationBarTitleDisplayMode(.inline)
        .task(id: input) {
            if !input.isEmpty { try? await Task.sleep(nanoseconds: 300_000_000) }
            if !Task.isCancelled { query = input.trimmedPostText }
        }
    }

    private var isSubscribers: Bool { if case .subscribers = detail { return true }; return false }
}

private enum FeedEntry: Hashable, Identifiable {
    case article(Article), profile(ProfileFull), channel(Channel)

    var id: Int {
        switch self {
        case .article(let article): return article.id
        case .profile(let profile): return profile.id
        case .channel(let channel): return channel.id
        }
    }
}

// One query returns a single kind of entry. The silent list uses an alphabetical cursor.
private actor FeedDetailLoader {
    let detail: FeedDetail
    let query: String
    let scope: Int
    var cursors: [Int: (String, Int)] = [:]

    init(detail: FeedDetail, query: String, scope: Int) {
        self.detail = detail
        self.query = query
        self.scope = scope
    }

    func read(_ page: Int) async throws -> PageResult<FeedEntry> {
        let api = APIClient.shared
        let search: JSON = ["query": .string(query), "searchBy": 0]
        var result: JSON
        let kind: (JSON) -> FeedEntry
        let article: (JSON) -> FeedEntry = { .article(Article($0)) }
        let profile: (JSON) -> FeedEntry = { .profile(ProfileFull($0)) }
        let channel: (JSON) -> FeedEntry = { .channel(Channel($0)) }
        var size = 25
        switch detail {
        case .search:
            let response = try await api.postOK("search/feed/\(page)", body: search)
            result = response[["articles", "channels", "blogs"][scope]]
            kind = scope == 0 ? article : channel
            size = scope == 0 ? 25 : 10
        case .channelSearch(let id):
            let result = try await api.searchArticles(page: page, query: query, channelId: id)
            return PageResult(items: result.items.map(FeedEntry.article), hasMore: result.hasMore)
        case .votes(let id):
            let result = try await api.articleVotes(id: id, page: page, sort: 0)
            return PageResult(items: result.items.map(FeedEntry.profile), hasMore: result.hasMore)
        case .reposts(let id):
            let result = try await api.articleReposts(id: id, page: page, sort: 1)
            return PageResult(items: result.items.map(FeedEntry.article), hasMore: result.hasMore)
        case .subscribers(let id):
            result = try await api.postOK("search/channel/\(id)/subscribers/\(page)", body: search)
            kind = profile
        case .permissions(let id):
            result = try await api.postOK("channel/\(id)/permission/all/\(page)", body: ["permission": 1])
            kind = profile
        case .blocked(let id):
            result = try await api.getOK("channel/\(id)/block/all/\(page)")
            kind = profile
        case .suggestions(let id):
            result = try await api.postOK("article/suggestion/all/\(page)", body: ["channel_id": .num(id)])
            kind = article
        case .muted:
            result = try await api.getOK("channel/mute/all/\(page)")
            kind = channel
        case .silent:
            var params = [String: String?]()
            if let (title, id) = cursors[page] {
                params["after_title"] = title
                params["after_id"] = String(id)
            }
            result = try await api.getOK("channel/notifications/disabled", query: params)
            if let last = result.arr("content").last { cursors[page + 1] = (last.str("title"), last.int("id")) }
            kind = channel
        }
        let items = result.arr("content").filter { $0.int("id") > 0 }.map(kind)
        return PageResult(items: items, hasMore: items.count >= size)
    }
}

private struct FeedDetailResults: View {
    let detail: FeedDetail
    @StateObject private var feed: PagedFeed<FeedEntry>
    @State private var channel: Channel?
    @State private var member: ProfileFull?
    @EnvironmentObject private var session: Session
    @Environment(\.palette) private var p

    init(detail: FeedDetail, query: String, scope: Int) {
        self.detail = detail
        let loader = FeedDetailLoader(detail: detail, query: query, scope: scope)
        _feed = StateObject(wrappedValue: PagedFeed<FeedEntry>(source: { page in try await loader.read(page) }))
    }

    var body: some View {
        ScrollView {
            if feed.isLoading && feed.items.isEmpty {
                LoadingView().frame(minHeight: 240)
            } else if let problem = feed.error, feed.items.isEmpty {
                ErrorRetryView(message: problem) { Task { await feed.reload() } }.frame(minHeight: 280)
            } else if feed.loadedOnce && feed.items.isEmpty {
                EmptyStateView(icon: "tray", title: "Здесь пока пусто", message: nil).frame(minHeight: 260)
            } else {
                LazyVStack(spacing: 10) {
                    ForEach(feed.items) { entry in
                        row(entry).onAppear { Task { await feed.loadMoreIfNeeded(current: entry) } }
                    }
                    LoadingMoreRow(isLoading: feed.isLoadingMore)
                }
                .padding()
            }
        }
        .refreshable {
            await feed.reload()
            await loadChannel()
        }
        .task {
            await loadChannel()
            await feed.loadFirstIfNeeded()
        }
        .onReceive(NotificationCenter.default.publisher(for: .feedContentChanged)) { _ in
            Task {
                await feed.reload()
                await loadChannel()
            }
        }
        .sheet(item: $member) { member in
            if let channel {
                ChannelMemberSheet(channel: channel, member: member) {
                    Task {
                        await feed.reload()
                        await loadChannel()
                    }
                }
            }
        }
    }

    @MainActor private func loadChannel() async {
        guard let id = detail.channelId, session.isAuthorized else { return }
        if let loaded = try? await APIClient.shared.channel(id: id) { channel = loaded }
    }

    @ViewBuilder private func row(_ entry: FeedEntry) -> some View {
        switch entry {
        case .article(let article):
            if case .suggestions = detail, let channel, channel.canPublish {
                SuggestionRow(channel: channel, article: article) { feed.remove { $0.id == article.id } }
            } else {
                ArticleCard(article: article) { Task { await feed.reload() } }
            }
        case .profile(let user):
            HStack {
                NavigationLink(value: Route.profile(user.id)) { ProfileRowView(profile: user) }.buttonStyle(.plain)
                if let channel, channel.canPublish, user.id != session.profileId, user.raw.int("permission") < channel.permission {
                    Button { member = user } label: { Image(systemName: "ellipsis.circle") }
                        .accessibilityLabel("Настроить права")
                }
            }
        case .channel(let item):
            HStack {
                NavigationLink(value: Route.channel(item.id)) {
                    HStack {
                        AvatarView(url: item.avatar, size: 44)
                        Text(item.title).foregroundColor(p.textPrimary)
                        Spacer()
                    }
                }
                .buttonStyle(.plain)
                if detail == .silent || detail == .muted {
                    Button(detail == .silent ? "Включить" : "Показывать") {
                        Task { await restore(item) }
                    }.font(.subheadline)
                }
            }
        }
    }

    @MainActor private func restore(_ item: Channel) async {
        do {
            if detail == .silent {
                _ = try await APIClient.shared.postOK("channel/notifications/enable/\(item.id)")
            } else {
                _ = try await APIClient.shared.channelMute(id: item.id, muted: false)
            }
            feed.remove { $0.id == item.id }
        } catch { session.handleError(error) }
    }
}

private struct ChannelMemberSheet: View {
    let channel: Channel
    let member: ProfileFull
    let onChange: () -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.palette) private var p
    @State private var busy = false
    @State private var reason = ""
    @State private var showReason = true
    @State private var permanent = false
    @State private var days = 1
    @State private var confirmRole = false
    @State private var confirmBlock = false
    @State private var problem: String?
    private var admin: Bool { member.raw.int("permission") == 1 }
    private var blocked: Bool { member.isBlocked || member.raw.bool("is_perm_blocked") }
    private var reasonValid: Bool { blocked || (5...250).contains(reason.trimmedPostText.count) }

    var body: some View {
        NavigationStack {
            Form {
                if channel.isCreator {
                    Button(admin ? "Снять права администратора" : "Назначить администратором") { confirmRole = true }
                        .alert("Изменить права \(member.login)?", isPresented: $confirmRole) {
                            Button("Подтвердить") { Task { await save(role: true) } }
                            Button("Отмена", role: .cancel) {}
                        }
                }
                if !admin {
                    if !blocked {
                        TextField("Причина блокировки", text: $reason, axis: .vertical)
                        if !reasonValid {
                            Text("Причина — от 5 до 250 символов").font(.footnote).foregroundColor(.secondary)
                        }
                        Toggle("Показывать причину", isOn: $showReason)
                        Toggle("Навсегда", isOn: $permanent)
                        if !permanent { Stepper("Дней · \(days)", value: $days, in: 1...365) }
                    }
                    Button(blocked ? "Разблокировать" : "Заблокировать", role: .destructive) { confirmBlock = true }
                        .disabled(!reasonValid)
                        .alert(blocked ? "Разблокировать \(member.login)?" : "Заблокировать \(member.login)?", isPresented: $confirmBlock) {
                            Button("Подтвердить", role: .destructive) { Task { await save(role: false) } }
                            Button("Отмена", role: .cancel) {}
                        }
                }
                if let problem { Text(problem).foregroundColor(p.danger) }
            }
            .disabled(busy)
            .navigationTitle(member.login)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Закрыть") { dismiss() }.disabled(busy) } }
        }
        .interactiveDismissDisabled(busy)
    }

    @MainActor private func save(role: Bool) async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        do {
            var body: [String: JSON] = ["target_profile_id": .num(member.id)]
            if role {
                body["permission"] = admin ? .null : 1
            } else {
                body["is_blocked"] = .bool(!blocked)
                body["is_perm_blocked"] = .bool(!blocked && permanent)
                body["is_reason_showing_enabled"] = .bool(showReason)
                body["reason"] = blocked ? .null : .string(reason.trimmedPostText)
                body["expire_date"] = blocked || permanent ? .null : .num(Int(Date().timeIntervalSince1970) + days * 86400)
            }
            let api = APIClient.shared
            let kind = role ? "permission" : "block"
            let response = try await api.post("channel/\(channel.id)/\(kind)/manage", body: .object(body))
            _ = try api.editorResponse(response, messages: role
                ? [2: "Недопустимый уровень прав", 3: "Профиль не найден", 4: "Канал не найден", 5: "Нет прав для этого действия"]
                : [3: "Проверьте причину", 4: "Проверьте срок блокировки", 5: "Профиль не найден", 6: "Канал не найден", 7: "Нет прав для этого действия"])
            onChange()
            dismiss()
        } catch { problem = errorMessage(error) }
    }
}

private struct SuggestionRow: View {
    let channel: Channel
    let article: Article
    let onRemove: () -> Void
    @EnvironmentObject private var session: Session
    @Environment(\.palette) private var p
    @State private var busy = false
    @State private var signed = false
    @State private var askDelete = false
    @State private var askPublish = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let author = article.author {
                NavigationLink(value: Route.profile(author.id)) { Text(author.login).font(.headline) }
            }
            ArticleBody(blocks: article.blocks)
            Toggle("Подписать запись", isOn: $signed)
            HStack {
                Button("Опубликовать") { askPublish = true }
                    .alert("Опубликовать в «\(channel.title)»?", isPresented: $askPublish) {
                        Button("Опубликовать") { Task { await submit(publish: true) } }
                        Button("Отмена", role: .cancel) {}
                    }
                Spacer()
                Button("Отклонить", role: .destructive) { askDelete = true }
                    .alert("Удалить предложение?", isPresented: $askDelete) {
                        Button("Удалить", role: .destructive) { Task { await submit(publish: false) } }
                        Button("Отмена", role: .cancel) {}
                    }
            }
        }
        .padding()
        .background(p.secondaryBg, in: RoundedRectangle(cornerRadius: 16))
        .disabled(busy)
    }

    @MainActor private func submit(publish: Bool) async {
        guard !busy, session.isAuthorized else { return }
        busy = true
        defer { busy = false }
        do {
            let action = publish ? "publish" : "delete"
            _ = try await APIClient.shared.postOK("article/suggestion/\(action)/\(article.id)", query: publish ? ["is_signed": String(signed)] : [:])
            onRemove()
            if publish { NotificationCenter.default.post(name: .feedContentChanged, object: nil) }
        } catch { session.handleError(error) }
    }
}
