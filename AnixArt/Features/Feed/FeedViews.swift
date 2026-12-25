// language: Swift 5.9, file: FeedViews.swift, target: iOS 16+
import SwiftUI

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
                    Text(article.titleText)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(p.textPrimary)
                        .lineLimit(3)
                        .multilineTextAlignment(.leading)
                }
                let bodyText = article.plainText
                if !bodyText.isEmpty && bodyText != article.titleText {
                    Text(Self.stripTitle(bodyText, title: article.titleText))
                        .font(.system(size: 13))
                        .foregroundColor(p.textSecondary)
                        .lineLimit(article.previewImage.isEmpty ? 8 : 3)
                        .multilineTextAlignment(.leading)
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
                LoadingMoreRow(isLoading: feed.isLoadingMore)
            }
        }
        .refreshable { await feed.reload() }
        .task { await feed.loadFirstIfNeeded() }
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
    @State private var token = UUID()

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
            ChannelsBrowseView(initialTab: 1)
        } else {
            FeedArticlesPane(tab: tab, date: date)
                .id("\(tab.rawValue)-\(date)-\(token.uuidString)")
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
        PagedArticlesView(feed: feed, emptyTitle: "Ой, а подписок-то нет!", emptyMessage: "Подпишитесь на каналы и блоги, чтобы видеть их записи здесь")
    }
}

// MARK: - Article screen

struct ArticleView: View {
    let articleId: Int
    @State private var initial: Article?
    @State private var article: Article?
    @State private var loading = true
    @State private var error: String?
    @State private var externalURL: URL?
    @State private var likeBusy = false
    @EnvironmentObject private var session: Session
    @Environment(\.palette) private var p

    struct URLBox: Identifiable {
        let url: URL
        var id: String { url.absoluteString }
    }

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
        .task { if article == nil || article?.blocks.isEmpty == true { await load() } }
        .sheet(item: Binding(get: { externalURL.map { URLBox(url: $0) } }, set: { externalURL = $0?.url })) { box in
            WebSheet(url: box.url)
        }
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
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(Array(a.blocks.enumerated()), id: \.offset) { _, b in
                        blockView(b, isFirst: b.id == a.blocks.first?.id)
                    }
                }
                .padding(.horizontal, 16)
            }

            Divider().background(p.separator).padding(.horizontal, 16)

            HStack(spacing: 16) {
                Button {
                    like(a)
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: a.vote == 1 ? "hand.thumbsup.fill" : "hand.thumbsup")
                        Text("\(a.voteCount)").font(.system(size: 13, weight: .medium))
                    }
                    .foregroundColor(a.vote == 1 ? p.accent : p.textSecondary)
                }
                .buttonStyle(.plain)
                .disabled(likeBusy)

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

    @ViewBuilder
    private func blockView(_ b: ArticleBlock, isFirst: Bool) -> some View {
        switch b.type {
        case "header", "title":
            Text(b.text)
                .font(.system(size: isFirst ? 21 : 18, weight: .bold))
                .foregroundColor(p.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
        case "paragraph":
            if !b.text.isEmpty {
                Text(b.text)
                    .font(.system(size: 15))
                    .foregroundColor(p.textPrimary)
                    .lineSpacing(4)
                    .fixedSize(horizontal: false, vertical: true)
            }
        case "quote":
            HStack(alignment: .top, spacing: 10) {
                Rectangle().fill(p.accent).frame(width: 3)
                Text(b.text).font(.system(size: 15)).italic().foregroundColor(p.textSecondary).fixedSize(horizontal: false, vertical: true)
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
                        Text("\(idx + 1).").font(.system(size: 14, weight: .semibold)).foregroundColor(p.textSecondary)
                        Text(item).font(.system(size: 15)).foregroundColor(p.textPrimary).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        case "media":
            if !b.image.isEmpty {
                let src = b.image.lowercased().hasPrefix("http") ? b.image : "https://s.anixmirai.com/\(b.image)"
                RemoteImage(url: src)
                    .frame(maxWidth: .infinity)
                    .frame(height: 220)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
        case "embed":
            if let url = URL(string: b.url) {
                Button {
                    externalURL = url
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
        default:
            if !b.text.isEmpty {
                Text(b.text).font(.system(size: 14)).foregroundColor(p.textPrimary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func like(_ a: Article) {
        guard !likeBusy else { return }
        guard session.requireAuth(reason: "Войдите, чтобы оценивать записи") else { return }
        likeBusy = true
        Task {
            do {
                _ = try await APIClient.shared.articleVote(id: a.id, vote: 1)
                await load()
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
        } catch {
            await MainActor.run {
                loading = false
                self.error = errorMessage(error)
            }
        }
    }
}

// MARK: - Channel screen

struct ChannelView: View {
    let channelId: Int
    @State private var initial: Channel?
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
        .task { if channel == nil { await load() } }
        .sheet(item: $shareItem) { item in ShareSheet(items: item.items) }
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
                            Task { await toggleMute(ch) }
                        } label: {
                            Image(systemName: ch.isMuted ? "bell.slash" : "bell")
                                .font(.system(size: 15, weight: .medium))
                                .foregroundColor(ch.isMuted ? p.danger : p.textPrimary)
                                .frame(width: 42, height: 42)
                                .background(p.secondaryBg, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                        .buttonStyle(.plain)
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

    private func toggleMute(_ ch: Channel) async {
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
                self.error = errorMessage(error)
            }
        }
    }
}

struct ChannelArticlesFeed: View {
    @ObservedObject var feed: PagedFeed<Article>

    var body: some View {
        LazyVStack(spacing: 10) {
            ForEach(feed.items) { a in
                ArticleCard(article: a) { Task { await feed.reload() } }
                    .onAppear { Task { await feed.loadMoreIfNeeded(current: a) } }
            }
            if feed.items.isEmpty && feed.loadedOnce {
                EmptyStateView(icon: "doc.text", title: "Записей пока нет", message: "Канал ещё не публиковал записи").frame(minHeight: 220)
            }
            LoadingMoreRow(isLoading: feed.isLoadingMore)
        }
        .padding(.horizontal, 12)
        .task { await feed.loadFirstIfNeeded() }
    }
}

// MARK: - Channels browse (subscriptions / managed / all)

struct ChannelsBrowseView: View {
    var initialTab: Int = 0
    @State private var tab = 0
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

            if tab == 0 && !session.isAuthorized {
                NeedAuthPane(title: "Подписки", message: "Войдите, чтобы видеть каналы, на которые вы подписаны.")
            } else {
                ChannelFeedPane(tab: tab).id(tab)
            }
        }
        .background(p.bg.ignoresSafeArea())
        .navigationTitle("Каналы")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { tab = initialTab }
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
