// language: Swift 5.9, file: FeedViews.swift, target: iOS 16+
import SwiftUI

extension Notification.Name {
    static let feedContentChanged = Notification.Name("feed.contentChanged")
}

// MARK: - Article card

struct ArticleCard: View {
    let article: Article
    var onChanged: (() -> Void)? = nil
    @EnvironmentObject private var session: Session
    @Environment(\.palette) private var p
    @State private var likeBusy = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            NavigationLink(value: Route.article(article.id)) {
                main
            }
            .buttonStyle(.plain)
            actions
        }
        .padding(12)
        .background(p.secondaryBg, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    @ViewBuilder
    private var header: some View {
        HStack(spacing: 8) {
            if let ch = article.channel {
                NavigationLink(value: Route.channel(ch.id)) {
                    AvatarView(url: ch.avatar, size: 34)
                }
                .buttonStyle(.plain)
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 4) {
                        NavigationLink(value: Route.channel(ch.id)) {
                            Text(ch.title)
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundColor(p.textPrimary)
                                .lineLimit(1)
                        }
                        .buttonStyle(.plain)
                        if ch.isVerified {
                            Image(systemName: "checkmark.seal.fill").font(.system(size: 11)).foregroundColor(p.link)
                        }
                    }
                    HStack(spacing: 6) {
                        Text(timeAgo(article.creationDate)).font(.system(size: 11)).foregroundColor(p.textTertiary)
                        if article.isPinned {
                            Label("Закреплено", systemImage: "pin.fill").font(.system(size: 10)).foregroundColor(p.textTertiary)
                        }
                        if article.isSigned {
                            Text("· подписано").font(.system(size: 10)).foregroundColor(p.textTertiary)
                        }
                    }
                }
            } else if let a = article.author {
                NavigationLink(value: Route.profile(a.id)) {
                    HStack(spacing: 8) {
                        AvatarView(url: a.avatar, size: 34)
                        Text(a.login).font(.system(size: 14, weight: .semibold)).foregroundColor(p.textPrimary)
                    }
                }
                .buttonStyle(.plain)
                Text(timeAgo(article.creationDate)).font(.system(size: 11)).foregroundColor(p.textTertiary)
            }
            Spacer(minLength: 0)
        }
    }

    @ViewBuilder
    private var main: some View {
        VStack(alignment: .leading, spacing: 8) {
            if article.isDeleted {
                Text("Запись удалена").font(.system(size: 13)).italic().foregroundColor(p.textTertiary)
            } else {
                if !article.titleText.isEmpty {
                    Text(article.titleText.articleText)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(p.textPrimary)
                        .lineLimit(3)
                        .multilineTextAlignment(.leading)
                }
                let bodyText = article.plainText.articleText
                if !bodyText.isEmpty && bodyText != article.titleText.articleText {
                    Text(Self.stripTitle(bodyText, title: article.titleText.articleText))
                        .font(.system(size: 13))
                        .foregroundColor(p.textSecondary)
                        .lineLimit(article.previewImage.isEmpty ? 8 : 3)
                        .multilineTextAlignment(.leading)
                }
                if article.repostArticleRaw.int("id") != 0 {
                    let source = Article(article.repostArticleRaw)
                    Label(source.titleText.isEmpty ? "Репост" : source.titleText.articleText, systemImage: "arrow.2.squarepath")
                        .font(.subheadline).lineLimit(3).foregroundColor(p.textSecondary)
                }
                if !article.previewImage.isEmpty {
                    RemoteImage(url: article.previewImage)
                        .frame(maxWidth: .infinity)
                        .frame(height: 180)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    static func stripTitle(_ text: String, title: String) -> String {
        var t = text
        if t.hasPrefix(title) { t = String(t.dropFirst(title.count)) }
        return t.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var actions: some View {
        HStack(spacing: 16) {
            Button {
                guard !likeBusy else { return }
                guard session.requireAuth(reason: "Войдите, чтобы оценивать записи") else { return }
                likeBusy = true
                Task {
                    do {
                        _ = try await APIClient.shared.articleVote(id: article.id, vote: 1)
                        onChanged?()
                    } catch { session.handleError(error) }
                    likeBusy = false
                }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: article.vote == 1 ? "hand.thumbsup.fill" : "hand.thumbsup").font(.system(size: 13))
                    Text("\(article.voteCount)").font(.system(size: 12, weight: .medium))
                }
                .foregroundColor(article.vote == 1 ? p.accent : p.textSecondary)
            }
            .buttonStyle(.plain)

            NavigationLink(value: Route.comments(.article, article.id, "Комментарии")) {
                HStack(spacing: 5) {
                    Image(systemName: "bubble.right").font(.system(size: 13))
                    Text("\(article.commentCount)").font(.system(size: 12, weight: .medium))
                }
                .foregroundColor(p.textSecondary)
            }
            .buttonStyle(.plain)

            if article.repostCount > 0 {
                HStack(spacing: 5) {
                    Image(systemName: "arrow.2.squarepath").font(.system(size: 12))
                    Text("\(article.repostCount)").font(.system(size: 12, weight: .medium))
                }
                .foregroundColor(p.textSecondary)
            }
            Spacer()
        }
    }
}

// MARK: - Paged articles list

struct PagedArticlesView: View {
    @ObservedObject var feed: PagedFeed<Article>
    var emptyTitle: String = "Ой, а тут ничего нет!"
    var emptyMessage: String? = nil
    @Environment(\.palette) private var p

    var body: some View {
        ScrollView {
            if feed.isLoading && feed.items.isEmpty {
                LoadingView(text: "Загружаем ленту...").frame(minHeight: 360)
            } else if let err = feed.error, feed.items.isEmpty {
                ErrorRetryView(message: err) { Task { await feed.reload() } }.frame(minHeight: 360)
            } else if feed.items.isEmpty && feed.loadedOnce {
                EmptyStateView(icon: "doc.text", title: emptyTitle, message: emptyMessage).frame(minHeight: 360)
            } else {
                LazyVStack(spacing: 10) {
                    ForEach(feed.items) { a in
                        ArticleCard(article: a) {
                            Task { await feed.reload() }
                        }
                        .onAppear { Task { await feed.loadMoreIfNeeded(current: a) } }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.top, 8)
                PageFooter(feed: feed)
            }
        }
        .refreshable { await feed.reload() }
        .task { await feed.loadFirstIfNeeded() }
        .onReceive(NotificationCenter.default.publisher(for: .feedContentChanged)) { _ in
            Task { await feed.reload() }
        }
    }
}

// MARK: - Feed (Лента)

struct FeedView: View {
    enum FeedTab: Int, CaseIterable, Identifiable {
        case my, latest, managed
        var id: Int { rawValue }
        var title: String {
            switch self {
            case .my: return "Моя лента"
            case .latest: return "Свежее"
            case .managed: return "Управляемые"
            }
        }
    }

    @EnvironmentObject private var session: Session
    @Environment(\.palette) private var p
    @State private var tab: FeedTab = .my
    @State private var date = 0
    @State private var createPost = false
    @State private var createChannel = false

    var body: some View {
        VStack(spacing: 0) {
            MainHeader()
            HStack(spacing: 6) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(FeedTab.allCases) { t in
                            let active = tab == t
                            Button { tab = t } label: {
                                Text(t.title)
                                    .font(.system(size: 14, weight: active ? .semibold : .medium))
                                    .foregroundColor(active ? p.textPrimary : p.textSecondary)
                                    .padding(.horizontal, 14).padding(.vertical, 9)
                                    .background(Capsule().fill(active ? p.navActivePill : Color.clear))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 12)
                }
                if session.isAuthorized {
                    NavigationLink(value: Route.feedDetail(.search)) {
                        Image(systemName: "magnifyingglass").frame(width: 34, height: 40)
                    }.accessibilityLabel("Поиск по ленте")
                    Menu {
                        Button { createPost = true } label: { Label("Написать", systemImage: "square.and.pencil") }
                        Button { createChannel = true } label: { Label("Создать канал", systemImage: "plus") }
                        Divider()
                        NavigationLink(value: Route.feedDetail(.muted)) { Label("Скрытые каналы", systemImage: "eye.slash") }
                        NavigationLink(value: Route.feedDetail(.silent)) { Label("Без уведомлений", systemImage: "bell.slash") }
                    } label: { Image(systemName: "plus.circle.fill").font(.title2).frame(width: 38, height: 40) }
                    .accessibilityLabel("Создать и настроить")
                    .padding(.trailing, 6)
                }
                if tab == .my {
                    Menu {
                        Button("За всё время") { date = 5 }
                        Button("За день") { date = 1 }
                        Button("За неделю") { date = 2 }
                        Button("За месяц") { date = 3 }
                        Button("За год") { date = 4 }
                        Button("Без фильтра") { date = 0 }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "calendar").font(.system(size: 13))
                            if date != 0 { Text(dateTitle).font(.system(size: 12, weight: .medium)) }
                            Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold))
                        }
                        .foregroundColor(date == 0 ? p.textSecondary : p.accent)
                        .padding(.trailing, 14)
                    }
                }
            }
            .padding(.vertical, 4)
            Divider().background(p.separator)

            content
        }
        .background(p.bg.ignoresSafeArea())
        .navigationBarHidden(true)
        .sheet(isPresented: $createPost) {
            ArticleEditor(source: nil) { NotificationCenter.default.post(name: .feedContentChanged, object: nil) }
        }
        .sheet(isPresented: $createChannel, onDismiss: {
            NotificationCenter.default.post(name: .feedContentChanged, object: nil)
        }) {
            ChannelEditor { channel in if channel != nil { tab = .managed } }
        }
    }

    private var dateTitle: String {
        switch date {
        case 1: return "День"
        case 2: return "Неделя"
        case 3: return "Месяц"
        case 4: return "Год"
        case 5: return "Всё время"
        default: return ""
        }
    }

    @ViewBuilder
    private var content: some View {
        if !session.isAuthorized {
            NeedAuthPane(title: "Лента", message: "Войдите, чтобы читать записи каналов и блогов, на которые вы подписаны.")
        } else if tab == .managed {
            ChannelsBrowseView(initialTab: 1).id(session.profileId)
        } else {
            FeedArticlesPane(tab: tab, date: date)
                .id("\(tab.rawValue)-\(date)-\(session.profileId)")
        }
    }
}

struct FeedArticlesPane: View {
    let tab: FeedView.FeedTab
    let date: Int
    @StateObject private var feed: PagedFeed<Article>
    @Environment(\.palette) private var p

    init(tab: FeedView.FeedTab, date: Int) {
        self.tab = tab
        self.date = date
        _feed = StateObject(wrappedValue: PagedFeed<Article>(source: { page in
            if tab == .latest {
                return try await APIClient.shared.feedLatestAll(page: page)
            }
            return try await APIClient.shared.feed(page: page, channelId: nil, date: date)
        }))
    }

    var body: some View {
        if tab == .latest {
            PagedArticlesView(feed: feed, emptyTitle: "Записей пока нет", emptyMessage: "Свежие записи каналов и блогов появятся здесь")
        } else {
            PagedArticlesView(feed: feed, emptyTitle: "Ой, а подписок-то нет!", emptyMessage: "Подпишитесь на каналы и блоги, чтобы видеть их записи здесь")
        }
    }
}

// MARK: - Article screen

struct ArticleView: View {
    let articleId: Int
    @State private var article: Article?
    @State private var loading = true
    @State private var error: String?
    @Environment(\.dismiss) private var dismiss
    @State private var edit = false
    @State private var repost = false
    @State private var confirmDelete = false
    @State private var saving = false
    @State private var likeBusy = false
    @EnvironmentObject private var session: Session
    @Environment(\.palette) private var p

    init(articleId: Int, initial: Article? = nil) {
        self.articleId = articleId
        self._article = State(initialValue: initial)
    }

    var body: some View {
        ScrollView {
            if loading && article == nil {
                LoadingView(text: "Загружаем запись...").frame(minHeight: 500)
            } else if let error, article == nil {
                ErrorRetryView(message: error) { Task { await load() } }.frame(minHeight: 500)
            } else if let a = article {
                content(a)
            }
        }
        .background(p.bg.ignoresSafeArea())
        .navigationTitle(article?.channel?.title ?? (article?.author?.login ?? "Запись"))
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
        .refreshable { await load() }
        .toolbar {
            if let article, !article.isDeleted {
                ToolbarItem(placement: .navigationBarTrailing) { articleMenu(article) }
            }
        }
        .sheet(isPresented: $edit) {
            if let article, let channel = article.channel {
                ArticleEditor(source: channel, article: article) { changed() }
            }
        }
        .sheet(isPresented: $repost) {
            if let article {
                ArticleEditor(source: nil, repost: article) { changed() }
            }
        }
        .alert("Удалить запись?", isPresented: $confirmDelete) {
            Button("Удалить", role: .destructive) {
                Task { await update(deleting: true) { try await APIClient.shared.postOK("article/delete/\(articleId)") } }
            }
            Button("Отмена", role: .cancel) {}
        }
    }

    private func articleMenu(_ a: Article) -> some View {
        Menu {
            if let url = URL(string: "https://anixart.tv/article/\(a.id)") {
                ShareLink(item: url) { Label("Поделиться", systemImage: "square.and.arrow.up") }
            }
            NavigationLink(value: Route.feedDetail(.votes(a.id))) { Label("Оценки", systemImage: "hand.thumbsup") }
            if session.isAuthorized {
                Button { repost = true } label: { Label("Сделать репост", systemImage: "arrow.2.squarepath") }
                if a.repostCount > 0 {
                    NavigationLink(value: Route.feedDetail(.reposts(a.id))) { Label("Репосты", systemImage: "list.bullet") }
                }
                Button {
                    Task { await update { try await APIClient.shared.articleMute(id: a.id, muted: !a.isMuted) } }
                } label: { Label(a.isMuted ? "Показывать в ленте" : "Скрыть из ленты", systemImage: a.isMuted ? "eye" : "eye.slash") }
                NavigationLink(value: Route.report("article", a.id)) { Label("Пожаловаться", systemImage: "flag") }
                if let ch = a.channel, ch.canPublish {
                    Divider()
                    if a.raw["payload"].int("block_count") <= a.blocks.count {
                        Button { edit = true } label: { Label("Изменить", systemImage: "pencil") }
                    }
                    Button {
                        Task { await update { try await APIClient.shared.getOK("article/edit/pinned/\(a.id)", query: ["is_pinned": String(!a.isPinned)]) } }
                    } label: { Label(a.isPinned ? "Открепить" : "Закрепить", systemImage: "pin") }
                    Button(role: .destructive) { confirmDelete = true } label: { Label("Удалить", systemImage: "trash") }
                }
            }
        } label: { Image(systemName: "ellipsis.circle") }
        .disabled(saving)
    }

    private func changed() {
        NotificationCenter.default.post(name: .feedContentChanged, object: nil)
        Task { await load() }
    }

    @MainActor private func update(deleting: Bool = false, action: () async throws -> JSON) async {
        guard !saving, session.isAuthorized else { return }
        saving = true
        defer { saving = false }
        do {
            _ = try await action()
            if deleting {
                NotificationCenter.default.post(name: .feedContentChanged, object: nil)
                dismiss()
            } else { changed() }
        } catch { session.handleError(error) }
    }

    private func content(_ a: Article) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            if let ch = a.channel {
                HStack(spacing: 10) {
                    NavigationLink(value: Route.channel(ch.id)) {
                        AvatarView(url: ch.avatar, size: 40)
                    }
                    .buttonStyle(.plain)
                    VStack(alignment: .leading, spacing: 2) {
                        NavigationLink(value: Route.channel(ch.id)) {
                            HStack(spacing: 4) {
                                Text(ch.title).font(.system(size: 15, weight: .semibold)).foregroundColor(p.textPrimary)
                                if ch.isVerified { Image(systemName: "checkmark.seal.fill").font(.system(size: 11)).foregroundColor(p.link) }
                            }
                        }
                        .buttonStyle(.plain)
                        Text(timeAgo(a.creationDate)).font(.system(size: 11)).foregroundColor(p.textTertiary)
                    }
                    Spacer()
                }
                .padding(.horizontal, 16)
            } else if let au = a.author {
                HStack(spacing: 10) {
                    NavigationLink(value: Route.profile(au.id)) { AvatarView(url: au.avatar, size: 40) }.buttonStyle(.plain)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(au.login).font(.system(size: 15, weight: .semibold)).foregroundColor(p.textPrimary)
                        Text(timeAgo(a.creationDate)).font(.system(size: 11)).foregroundColor(p.textTertiary)
                    }
                    Spacer()
                }
                .padding(.horizontal, 16)
            }

            if a.isDeleted {
                EmptyStateView(icon: "trash", title: "Запись удалена", message: "Возможно, она больше недоступна")
            } else {
                ArticleBody(blocks: a.blocks).padding(.horizontal, 16)
                if a.repostArticleRaw.int("id") > 0 {
                    let original = Article(a.repostArticleRaw)
                    NavigationLink(value: Route.article(original.id)) {
                        Label(original.titleText.isEmpty ? "Открыть оригинал" : original.titleText.articleText, systemImage: "arrow.2.squarepath")
                            .lineLimit(4).frame(maxWidth: .infinity, alignment: .leading)
                            .padding(12).background(p.secondaryBg, in: RoundedRectangle(cornerRadius: 12))
                    }.padding(.horizontal, 16)
                }
            }

            Divider().background(p.separator).padding(.horizontal, 16)

            HStack(spacing: 16) {
                Button {
                    like(a, vote: 1)
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: a.vote == 1 ? "hand.thumbsup.fill" : "hand.thumbsup")
                        Text("\(a.voteCount)").font(.system(size: 13, weight: .medium))
                    }
                    .foregroundColor(a.vote == 1 ? p.accent : p.textSecondary)
                }
                .buttonStyle(.plain)
                .disabled(likeBusy)

                Button { like(a, vote: 2) } label: {
                    Image(systemName: a.vote == 2 ? "hand.thumbsdown.fill" : "hand.thumbsdown")
                        .foregroundColor(a.vote == 2 ? p.danger : p.textSecondary)
                }.disabled(likeBusy).accessibilityLabel("Не нравится")

                NavigationLink(value: Route.comments(.article, a.id, "Комментарии")) {
                    HStack(spacing: 6) {
                        Image(systemName: "bubble.right")
                        Text("Комментарии · \(a.commentCount)").font(.system(size: 13, weight: .medium))
                    }
                    .foregroundColor(p.textSecondary)
                }
                .buttonStyle(.plain)

                Spacer()
                Text("\(formatCount(a.voteCount)) голосов").font(.system(size: 11)).foregroundColor(p.textTertiary)
            }
            .font(.system(size: 14))
            .padding(.horizontal, 16)

            if a.commentCount > 0 {
                NavigationLink(value: Route.comments(.article, a.id, "Комментарии")) {
                    HStack {
                        Image(systemName: "bubble.left.and.bubble.right").foregroundColor(p.accent)
                        Text("Читать комментарии (\(a.commentCount))").font(.system(size: 14, weight: .semibold)).foregroundColor(p.accent)
                        Spacer()
                        Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).foregroundColor(p.accent)
                    }
                    .padding(12)
                    .background(p.accentSoft, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .padding(.horizontal, 16)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.vertical, 12)
    }

    private func like(_ a: Article, vote: Int) {
        guard !likeBusy else { return }
        guard session.requireAuth(reason: "Войдите, чтобы оценивать записи") else { return }
        likeBusy = true
        Task {
            do {
                _ = try await APIClient.shared.articleVote(id: a.id, vote: vote)
                await load()
                NotificationCenter.default.post(name: .feedContentChanged, object: nil)
            } catch { session.handleError(error) }
            likeBusy = false
        }
    }

    private func load() async {
        if article == nil { loading = true }
        error = nil
        do {
            let a = try await APIClient.shared.article(id: articleId)
            await MainActor.run {
                article = a
                loading = false
            }
            if !a.isDeleted {
                _ = try? await APIClient.shared.articleEvent(ids: [articleId], type: "READ", entryPoint: "ARTICLE")
            }
        } catch {
            await MainActor.run {
                loading = false
                if case APIError.server(code: 2, message: _) = error {
                    self.article = nil
                    self.error = "Запись удалена или недоступна"
                } else { self.error = errorMessage(error) }
            }
        }
    }
}

struct ArticleBody: View {
    let blocks: [ArticleBlock]
    @Environment(\.palette) private var p
    @State private var externalURL: URLBox?

    struct URLBox: Identifiable {
        let url: URL
        var id: String { url.absoluteString }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { index, block in
                blockView(block, isFirst: index == 0)
            }
        }
        .sheet(item: $externalURL) { box in WebSheet(url: box.url) }
    }

    @ViewBuilder
    private func blockView(_ b: ArticleBlock, isFirst: Bool) -> some View {
        switch b.type {
        case "header", "title":
            Text(b.text.articleText)
                .font(.system(size: isFirst ? 21 : 18, weight: .bold))
                .foregroundColor(p.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
        case "paragraph":
            if !b.text.isEmpty {
                Text(b.text.articleText)
                    .font(.system(size: 15))
                    .foregroundColor(p.textPrimary)
                    .lineSpacing(4)
                    .fixedSize(horizontal: false, vertical: true)
            }
        case "quote":
            HStack(alignment: .top, spacing: 10) {
                Rectangle().fill(p.accent).frame(width: 3)
                Text(b.text.articleText).font(.system(size: 15)).italic().foregroundColor(p.textSecondary).fixedSize(horizontal: false, vertical: true)
            }
            if let caption = b.raw["data"].optStr("caption"), !caption.isEmpty {
                Text(caption.articleText).font(.footnote).foregroundColor(p.textSecondary)
            }
        case "delimiter":
            HStack(spacing: 8) {
                Rectangle().fill(p.separator).frame(height: 1)
                Image(systemName: "circle.fill").font(.system(size: 5)).foregroundColor(p.textTertiary)
                Rectangle().fill(p.separator).frame(height: 1)
            }
        case "list":
            VStack(alignment: .leading, spacing: 6) {
                ForEach(Array(b.items.enumerated()), id: \.offset) { idx, item in
                    HStack(alignment: .top, spacing: 8) {
                        Text(b.raw["data"].str("style") == "unordered" ? "•" : "\(idx + 1).").font(.system(size: 14, weight: .semibold)).foregroundColor(p.textSecondary)
                        Text(item.articleText).font(.system(size: 15)).foregroundColor(p.textPrimary).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        case "media":
            let images = b.raw["data"].arr("items").compactMap { $0.optStr("url") }
            ForEach(Array((images.isEmpty ? [b.image] : images).enumerated()), id: \.offset) { _, image in
                if !image.isEmpty {
                    let src = image.hasPrefix("http") ? image : "https://s.anixmirai.com/articles/\(image)"
                    Button { if let url = URL(string: src), url.scheme == "https" { externalURL = URLBox(url: url) } } label: {
                        RemoteImage(url: src).frame(maxWidth: .infinity).frame(height: 220)
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }.buttonStyle(.plain)
                }
            }
        case "embed":
            if let url = URL(string: b.url), ["https", "http"].contains(url.scheme ?? "") {
                Button {
                    externalURL = URLBox(url: url)
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "play.rectangle.fill").foregroundColor(p.accent)
                        Text(b.url).font(.system(size: 13, weight: .medium)).foregroundColor(p.accent).lineLimit(1)
                        Spacer()
                        Image(systemName: "arrow.up.right").font(.system(size: 11)).foregroundColor(p.textTertiary)
                    }
                    .padding(12)
                    .background(p.secondaryBg, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        case "unsupported":
            HStack(spacing: 8) {
                Image(systemName: "square.dashed").foregroundColor(p.textTertiary)
                Text("Неподдерживаемый блок").font(.system(size: 13, weight: .medium)).foregroundColor(p.textSecondary)
                Spacer(minLength: 0)
            }
            .padding(12)
            .background(p.secondaryBg, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        default:
            if !b.text.isEmpty {
                Text(b.text.articleText).font(.system(size: 14)).foregroundColor(p.textPrimary).fixedSize(horizontal: false, vertical: true)
            } else {
                Text("Неподдерживаемый блок")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(p.textSecondary)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(p.secondaryBg, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
        }
    }

}

extension Channel {
    var canPublish: Bool { isAdminOrHigher || permission >= 1 || isCreator }
}

// MARK: - Channel screen

struct ChannelView: View {
    let channelId: Int
    @Environment(\.dismiss) private var dismiss
    @State private var editing = false
    @State private var writing = false
    @State private var deleted = false
    @State private var channel: Channel?
    @State private var loading = true
    @State private var error: String?
    @State private var subscribeBusy = false
    @State private var feed: PagedFeed<Article>?
    @State private var shareItem: ShareSheetItem?
    @EnvironmentObject private var session: Session
    @Environment(\.palette) private var p

    init(channelId: Int, initial: Channel? = nil) {
        self.channelId = channelId
        self._channel = State(initialValue: initial)
    }

    var body: some View {
        ScrollView {
            if loading && channel == nil {
                LoadingView(text: "Загружаем канал...").frame(minHeight: 500)
            } else if let error, channel == nil {
                ErrorRetryView(message: error) { Task { await load() } }.frame(minHeight: 500)
            } else if let ch = channel {
                content(ch)
            }
        }
        .refreshable { await load() }
        .background(p.bg.ignoresSafeArea())
        .navigationTitle(channel?.title ?? "Канал")
        .navigationBarTitleDisplayMode(.inline)
        .task { if feed == nil { await load() } }
        .onReceive(NotificationCenter.default.publisher(for: .feedContentChanged)) { _ in
            Task { await load() }
        }
        .toolbar {
            if let channel {
                ToolbarItem(placement: .navigationBarTrailing) { channelMenu(channel) }
            }
        }
        .sheet(isPresented: $editing, onDismiss: {
            if deleted { dismiss() }
            NotificationCenter.default.post(name: .feedContentChanged, object: nil)
        }) {
            ChannelEditor(channel: channel) { updated in
                if let updated { self.channel = updated } else { deleted = true }
            }
        }
        .sheet(isPresented: $writing) {
            if let channel {
                ArticleEditor(source: channel, suggestion: !channel.canPublish) {
                    NotificationCenter.default.post(name: .feedContentChanged, object: nil)
                }
            }
        }
        .sheet(item: $shareItem) { item in ShareSheet(items: item.items) }
    }

    private func channelMenu(_ channel: Channel) -> some View {
        Menu {
            NavigationLink(value: Route.feedDetail(.channelSearch(channel.id))) {
                Label("Поиск по записям", systemImage: "magnifyingglass")
            }
            NavigationLink(value: Route.feedDetail(.subscribers(channel.id))) {
                Label("Подписчики", systemImage: "person.2")
            }
            if session.isAuthorized {
                if channel.canPublish {
                    Button { editing = true } label: { Label("Настройки канала", systemImage: "gearshape") }
                    NavigationLink(value: Route.feedDetail(.suggestions(channel.id))) {
                        Label("Предложенные записи", systemImage: "tray")
                    }
                    NavigationLink(value: Route.feedDetail(.blocked(channel.id))) {
                        Label("Блоклист", systemImage: "person.crop.circle.badge.xmark")
                    }
                    if channel.isCreator {
                        NavigationLink(value: Route.feedDetail(.permissions(channel.id))) {
                            Label("Администраторы", systemImage: "person.badge.key")
                        }
                    }
                }
                Button { Task { await toggleMute(channel) } } label: {
                    Label(channel.isMuted ? "Показывать в ленте" : "Скрыть из ленты", systemImage: channel.isMuted ? "eye" : "eye.slash")
                }
                NavigationLink(value: Route.report("channel", channel.id)) { Label("Пожаловаться", systemImage: "flag") }
            }
        } label: { Image(systemName: "ellipsis.circle") }
        .disabled(subscribeBusy)
    }

    private func content(_ ch: Channel) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 10) {
                if !ch.cover.isEmpty {
                    RemoteImage(url: ch.cover)
                        .frame(maxWidth: .infinity)
                        .frame(height: 130)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                HStack(alignment: .top, spacing: 12) {
                    AvatarView(url: ch.avatar, size: 62)
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 4) {
                            Text(ch.title).font(.system(size: 18, weight: .bold)).foregroundColor(p.textPrimary).lineLimit(2)
                            if ch.isVerified { Image(systemName: "checkmark.seal.fill").font(.system(size: 13)).foregroundColor(p.link) }
                        }
                        Text("\(formatCount(ch.subscriberCount)) подписчиков · \(ch.articleCount) записей")
                            .font(.system(size: 12)).foregroundColor(p.textSecondary)
                        if let badge = ch.badgeName {
                            Text(badge).font(.system(size: 11, weight: .medium)).foregroundColor(p.accent)
                        }
                    }
                    Spacer(minLength: 0)
                }
                if !ch.description.isEmpty {
                    ExpandableText(text: ch.description, collapsedLines: 4)
                }
                HStack(spacing: 8) {
                    Button {
                        Task { await toggleSubscribe(ch) }
                    } label: {
                        HStack(spacing: 6) {
                            if subscribeBusy { ProgressView().tint(p.onAccent) }
                            else { Image(systemName: ch.isSubscribed ? "checkmark" : "plus") }
                            Text(ch.isSubscribed ? "Вы подписаны" : "Подписаться")
                        }
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(ch.isSubscribed ? p.textPrimary : p.onAccent)
                        .padding(.horizontal, 16).frame(height: 42)
                        .background(ch.isSubscribed ? p.tertiaryBg : p.accent, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .disabled(subscribeBusy)

                    if ch.isSubscribed {
                        Button {
                            Task { await toggleNotifications(ch) }
                        } label: {
                            Image(systemName: ch.raw.bool("is_notifications_enabled") ? "bell" : "bell.slash")
                                .font(.system(size: 15, weight: .medium))
                                .foregroundColor(ch.raw.bool("is_notifications_enabled") ? p.accent : p.textSecondary)
                                .frame(width: 42, height: 42)
                                .background(p.secondaryBg, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .disabled(subscribeBusy)
                        .accessibilityLabel(ch.raw.bool("is_notifications_enabled") ? "Выключить уведомления" : "Включить уведомления")
                    }

                    Button {
                        shareItem = ShareSheetItem(text: ch.title, url: URL(string: "https://anixart.tv/channel/\(ch.id)"))
                    } label: {
                        Image(systemName: "square.and.arrow.up")
                            .font(.system(size: 15, weight: .medium))
                            .foregroundColor(p.textPrimary)
                            .frame(width: 42, height: 42)
                            .background(p.secondaryBg, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    Spacer()
                }
                if session.isAuthorized && (ch.canPublish || (ch.isSuggestionEnabled && !ch.isBlocked && !ch.isPermBlocked)) {
                    Button { writing = true } label: {
                        Label(ch.canPublish ? "Написать" : "Предложить запись", systemImage: "square.and.pencil")
                    }.font(.subheadline.weight(.semibold))
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)

            Divider().background(p.separator)

            if let feed {
                ChannelArticlesFeed(feed: feed)
            } else {
                LoadingView().frame(height: 160)
            }
        }
        .padding(.bottom, 24)
    }

    private func toggleSubscribe(_ ch: Channel) async {
        guard session.requireAuth(reason: "Войдите, чтобы подписываться на каналы") else { return }
        subscribeBusy = true
        do {
            _ = try await APIClient.shared.subscribeChannel(id: ch.id, subscribe: !ch.isSubscribed)
            await load()
        } catch { session.handleError(error) }
        subscribeBusy = false
    }

    private func toggleNotifications(_ ch: Channel) async {
        guard !subscribeBusy, session.isAuthorized else { return }
        subscribeBusy = true
        defer { subscribeBusy = false }
        do {
            let action = ch.raw.bool("is_notifications_enabled") ? "disable" : "enable"
            _ = try await APIClient.shared.postOK("channel/notifications/\(action)/\(ch.id)")
            await load()
        } catch { session.handleError(error) }
    }

    private func toggleMute(_ ch: Channel) async {
        guard !subscribeBusy, session.isAuthorized else { return }
        subscribeBusy = true
        defer { subscribeBusy = false }
        do {
            _ = try await APIClient.shared.channelMute(id: ch.id, muted: !ch.isMuted)
            await load()
        } catch { session.handleError(error) }
    }

    private func load() async {
        if channel == nil { loading = true }
        error = nil
        do {
            let ch = try await APIClient.shared.channel(id: channelId)
            if let feed { await feed.reload() }
            await MainActor.run {
                channel = ch
                loading = false
                if feed == nil {
                    feed = PagedFeed<Article>(source: { page in
                        try await APIClient.shared.channelArticles(channelId: channelId, page: page)
                    })
                }
            }
        } catch {
            await MainActor.run {
                loading = false
                if case APIError.server(code: 2, message: _) = error {
                    self.channel = nil
                    self.error = "Канал не найден"
                } else { self.error = errorMessage(error) }
            }
        }
    }
}

struct ChannelArticlesFeed: View {
    @ObservedObject var feed: PagedFeed<Article>

    var body: some View {
        LazyVStack(spacing: 10) {
            if feed.isLoading && feed.items.isEmpty {
                LoadingView(text: "Загружаем записи...").frame(minHeight: 220)
            } else {
                ForEach(feed.items) { a in
                    ArticleCard(article: a) { Task { await feed.reload() } }
                        .onAppear { Task { await feed.loadMoreIfNeeded(current: a) } }
                }
                if let problem = feed.error, feed.items.isEmpty {
                    ErrorRetryView(message: problem) { Task { await feed.reload() } }
                } else if feed.items.isEmpty && feed.loadedOnce {
                    EmptyStateView(icon: "doc.text", title: "Записей пока нет", message: "Канал ещё не публиковал записи").frame(minHeight: 220)
                }
                PageFooter(feed: feed)
            }
        }
        .padding(.horizontal, 12)
        .task { await feed.loadFirstIfNeeded() }
    }
}

// MARK: - Channels browse (subscriptions / managed / all)

struct ChannelsBrowseView: View {
    @State private var tab: Int

    init(initialTab: Int = 0) { _tab = State(initialValue: initialTab) }
    @EnvironmentObject private var session: Session
    @Environment(\.palette) private var p

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                tabButton("Подписки", 0)
                tabButton("Управляемые", 1)
                tabButton("Все каналы", 2)
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)

            if tab < 2 && !session.isAuthorized {
                NeedAuthPane(title: "Подписки", message: "Войдите, чтобы видеть каналы, на которые вы подписаны.")
            } else {
                ChannelFeedPane(tab: tab).id("\(tab)-\(session.profileId)")
            }
        }
        .background(p.bg.ignoresSafeArea())
        .navigationTitle("Каналы")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func tabButton(_ title: String, _ idx: Int) -> some View {
        let active = tab == idx
        return Button { tab = idx } label: {
            Text(title)
                .font(.system(size: 13, weight: active ? .semibold : .medium))
                .foregroundColor(active ? p.textPrimary : p.textSecondary)
                .padding(.horizontal, 13).frame(height: 36)
                .background(Capsule().fill(active ? p.navActivePill : p.secondaryBg))
        }
        .buttonStyle(.plain)
    }

    private struct ChannelFeedPane: View {
        let tab: Int
        @StateObject private var feed: PagedFeed<Channel>
        @State private var busyIds: Set<Int> = []
        @EnvironmentObject private var session: Session
        @Environment(\.palette) private var p

        init(tab: Int) {
            self.tab = tab
            _feed = StateObject(wrappedValue: PagedFeed<Channel>(source: { page in
                switch tab {
                case 0: return try await APIClient.shared.channelSubscriptions(page: page)
                case 1: return try await APIClient.shared.managedChannels(page: page)
                default: return try await APIClient.shared.channels(page: page, isBlog: nil, isSubscribed: nil, permission: nil, sort: 1)
                }
            }))
        }

        var body: some View {
            ScrollView {
                if feed.isLoading && feed.items.isEmpty {
                    LoadingView(text: "Загружаем каналы...").frame(minHeight: 320)
                } else if let err = feed.error, feed.items.isEmpty {
                    ErrorRetryView(message: err) { Task { await feed.reload() } }.frame(minHeight: 320)
                } else if feed.items.isEmpty && feed.loadedOnce {
                    EmptyStateView(icon: "megaphone", title: "Каналов нет", message: "Здесь появятся каналы и блоги").frame(minHeight: 320)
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
                                            Text("\(formatCount(ch.subscriberCount)) подписчиков" + (ch.description.isEmpty ? "" : " · \(ch.description)"))
                                                .font(.system(size: 12)).foregroundColor(p.textSecondary).lineLimit(1)
                                        }
                                        Spacer(minLength: 0)
                                    }
                                    .padding(.vertical, 10)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)

                                if tab != 0 && tab != 1 && session.isAuthorized {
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
            .onReceive(NotificationCenter.default.publisher(for: .feedContentChanged)) { _ in
                Task { await feed.reload() }
            }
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
}
